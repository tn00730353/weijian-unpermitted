#!/usr/bin/env python3
"""Make the dialogue voices for 違建.

Mandarin lines: Kokoro v1.1-zh (hexgrad, Apache-2.0), run through sherpa-onnx. It has a hundred
recorded voices, so every character gets a real voice of their own (no pitch shifting).
台語 lines: Meta's MMS Min Nan VITS (CC BY-NC 4.0), read from their Pe̍h-ōe-jī, one whole
sentence at a time so the tones run on naturally; sentences are joined with a short breath.

Run from the project root:
    python3 tools/make_voices.py <kokoro_dir> [taigi_dir]
kokoro_dir is kokoro-int8-multi-lang-v1_1 as sherpa-onnx ships it, taigi_dir vits-mms-nan.
It writes voice/<line id>.wav for every line in dialogue/lines.json. The game shows
subtitles alone for any line that has no wav, so a failure here never breaks the game.
"""
import json
import math
import os
import re
import sys
import unicodedata

import numpy as np
import sherpa_onnx
import soundfile as sf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KOKORO_DIR = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "build", "kokoro-int8-multi-lang-v1_1")
TAIGI_DIR = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "build", "vits-mms-nan")
OUT = os.path.join(ROOT, "voice")
RATE = 24000


def trim(x, rate, pad=0.1):
    """Cut leading and trailing near-silence, keep a short pad."""
    if x.size == 0:
        return x
    loud = np.where(np.abs(x) > 0.05 * max(1e-6, float(np.max(np.abs(x)))))[0]
    if loud.size == 0:
        return x
    a = max(0, loud[0] - int(pad * rate))
    b = min(x.size, loud[-1] + int(pad * rate))
    return x[a:b]


def resample(x, src, dst):
    if src == dst:
        return x
    import librosa
    return librosa.resample(x.astype(np.float32), orig_sr=src, target_sr=dst, res_type="soxr_vhq")


def kokoro():
    d = KOKORO_DIR
    need = ["model.int8.onnx", "voices.bin", "tokens.txt", "lexicon-zh.txt", "lexicon-us-en.txt", "espeak-ng-data", "dict"]
    if not all(os.path.exists(os.path.join(d, n)) for n in need):
        return None
    fsts = ",".join(os.path.join(d, f) for f in ("date-zh.fst", "phone-zh.fst", "number-zh.fst") if os.path.exists(os.path.join(d, f)))
    cfg = sherpa_onnx.OfflineTtsConfig(
        model=sherpa_onnx.OfflineTtsModelConfig(
            kokoro=sherpa_onnx.OfflineTtsKokoroModelConfig(
                model=os.path.join(d, "model.int8.onnx"), voices=os.path.join(d, "voices.bin"),
                tokens=os.path.join(d, "tokens.txt"),
                lexicon=os.path.join(d, "lexicon-us-en.txt") + "," + os.path.join(d, "lexicon-zh.txt"),
                data_dir=os.path.join(d, "espeak-ng-data"), dict_dir=os.path.join(d, "dict"), length_scale=1.0),
            num_threads=4, provider="cpu"),
        rule_fsts=fsts, max_num_sentences=1)
    return sherpa_onnx.OfflineTts(cfg)


def taigi(ns, nsw):
    model = os.path.join(TAIGI_DIR, "model.onnx")
    tokens = os.path.join(TAIGI_DIR, "tokens.txt")
    if not (os.path.exists(model) and os.path.exists(tokens)):
        return None
    cfg = sherpa_onnx.OfflineTtsConfig(
        model=sherpa_onnx.OfflineTtsModelConfig(
            vits=sherpa_onnx.OfflineTtsVitsModelConfig(model=model, lexicon="", tokens=tokens,
                                                       noise_scale=ns, noise_scale_w=nsw, length_scale=1.0),
            num_threads=4, provider="cpu"),
        max_num_sentences=1)
    return sherpa_onnx.OfflineTts(cfg)


def zh_text(t):
    """Mandarin as a person says it: no quote marks, the line breaks of the subtitles gone."""
    return t.replace("\n", "").replace("「", "").replace("」", "").replace("……", "，").replace("…", "，")


def render_zh(tts, text, sid, speed):
    # one sentence at a time keeps the model from rushing long lines; the pause after a sentence
    # depends on how it ends
    parts = [p for p in re.split(r"(?<=[。？！])", text) if p.strip()]
    out = []
    for p in parts:
        a = tts.generate(p, sid=sid, speed=speed)
        x = trim(np.asarray(a.samples, dtype=np.float32), a.sample_rate, 0.04)
        x = resample(x, a.sample_rate, RATE)
        if x.size:
            out.append(x)
            gap = 0.42 if p.endswith(("？", "！")) else 0.34
            out.append(np.zeros(int(RATE * gap), dtype=np.float32))
    return np.concatenate(out[:-1]) if out else np.zeros(0, dtype=np.float32)


def poj_sentences(poj):
    """Whole sentences for the model: lower case, the nasal ⁿ written nn, commas as a wider word
    gap (the model reads no punctuation), the full stops and question marks as breaks."""
    t = unicodedata.normalize("NFC", poj.replace("ⁿ", "nn").replace("…", "."))
    sents = [s.strip() for s in re.split(r"(?<=[.?!;])\s*", t) if s.strip()]
    out = []
    for s in sents:
        q = s.endswith("?")
        s = re.sub(r"[,，:：]+", "  ", s)
        s = re.sub(r"[^\w\s\-'\u0300-\u036f]", "", s.lower())
        s = re.sub(r"\s+", " ", s).strip()
        if s:
            out.append((s, q))
    return out


def take_score(x, rate, syl):
    """How natural a take sounds, as far as numbers can tell: an ordinary amount of pitch
    movement (about 2 to 3 semitones of spread, not flat, not sing-song), no sudden pitch leaps,
    and a speaking rate a person would use."""
    try:
        import librosa
        f0, v, _ = librosa.pyin(x, fmin=70, fmax=450, sr=rate, frame_length=1024)
        f = f0[v & ~np.isnan(f0)]
    except Exception:
        return 0.0, 0.0
    if f.size < 10:
        return -9.0, 0.0
    st = 12.0 * np.log2(f / np.median(f))
    spread = float(np.std(st))
    glitch = float(np.mean(np.abs(np.diff(st)) > 2.5))
    score = -abs(spread - 2.4) - 14.0 * glitch
    sps = syl / max(x.size / rate, 0.1)
    if sps < 2.8 or sps > 6.0:
        score -= 1.5
    return score, spread


def render_taigi(engines, poj, speed):
    out = []
    spreads = []
    for s, q in poj_sentences(poj):
        n = max(1, len(re.findall(r"[^\s\-]+", s.replace("-", " "))))
        best = None
        for tts in engines:
            for sp in (speed, speed * 0.94):
                a = tts.generate(s, sid=0, speed=sp)
                x = trim(np.asarray(a.samples, dtype=np.float32), a.sample_rate, 0.04)
                if x.size < a.sample_rate * 0.15:
                    continue
                sc, spr = take_score(x, a.sample_rate, n)
                if best is None or sc > best[0]:
                    best = (sc, spr, x, a.sample_rate)
        if best is None:
            continue
        spreads.append(best[1])
        out.append(resample(best[2], best[3], RATE))
        out.append(np.zeros(int(RATE * (0.4 if q else 0.32)), dtype=np.float32))
    if not out:
        return np.zeros(0, dtype=np.float32), 0.0
    return np.concatenate(out[:-1]), float(np.mean(spreads))


def finish(x):
    """A gentle high-pass against rumble, 10 ms fades, a peak level that leaves headroom."""
    try:
        from scipy.signal import butter, sosfilt
        x = sosfilt(butter(2, 70, "highpass", fs=RATE, output="sos"), x).astype(np.float32)
    except Exception:
        pass
    nf = max(1, int(RATE * 0.01))
    ramp = np.linspace(0.0, 1.0, nf, dtype=np.float32)
    x[:nf] *= ramp
    x[-nf:] *= ramp[::-1]
    peak = float(np.max(np.abs(x))) or 1.0
    return x / peak * 0.89


def write(line_id, x):
    path = os.path.join(OUT, line_id + ".wav")
    sf.write(path, x, RATE, subtype="PCM_16")
    # keep every line uncompressed: QOA's small loss is audible on a quiet voice in headphones
    with open(path + ".import", "w") as imp:
        imp.write("[remap]\n\nimporter=\"wav\"\ntype=\"AudioStreamWAV\"\n\n[deps]\n\n"
                  "source_file=\"res://voice/%s.wav\"\n\n[params]\n\n"
                  "force/8_bit=false\nforce/mono=false\nforce/max_rate=false\nforce/max_rate_hz=44100\n"
                  "edit/trim=false\nedit/normalize=false\nedit/loop_mode=0\nedit/loop_begin=0\nedit/loop_end=-1\n"
                  "compress/mode=0\n" % line_id)


def main():
    zh = kokoro()
    if zh is None:
        sys.exit("missing Kokoro model in " + KOKORO_DIR)
    print("Kokoro loaded: %d voices, %d Hz" % (zh.num_speakers, zh.sample_rate))
    nan = [e for e in (taigi(0.6, 0.8), taigi(0.667, 0.9), taigi(0.72, 1.0)) if e is not None]
    print("Taiwanese (MMS nan): %s" % ("loaded" if nan else "missing, 台語 lines are spoken in Mandarin"))
    with open(os.path.join(ROOT, "dialogue", "lines.json"), encoding="utf-8") as f:
        data = json.load(f)
    speakers = data["speakers"]
    only = set(os.environ.get("VOICE_ONLY", "").split(",")) - {""}
    os.makedirs(OUT, exist_ok=True)
    made = 0
    for line in data["lines"]:
        if only and line["id"] not in only:
            continue
        sp = speakers.get(line["speaker"], {})
        if line.get("lang") == "nan" and line.get("poj") and nan:
            x, spread = render_taigi(nan, line["poj"], float(sp.get("speed", 1.0)))
            pitch = float(sp.get("pitch", 1.0))
            # the one Min Nan voice is moved a little for each resident; only a little, since
            # a phase vocoder is what made the old voices sound processed
            if x.size and abs(pitch - 1.0) > 0.005:
                import librosa
                x = librosa.effects.pitch_shift(x, sr=RATE, n_steps=12.0 * math.log2(pitch), res_type="soxr_vhq")
            info = "nan, pitch spread %.1f st" % spread
            text = line["poj"]
        else:
            text = zh_text(line.get("zh", line["text"]) if line.get("lang") == "nan" else line["text"])
            sid = int(sp.get("kokoro", 60))
            if sid >= zh.num_speakers:
                sid = 60
            x = render_zh(zh, text, sid, float(sp.get("kspeed", 1.0)))
            info = "zh, voice %d" % sid
        if x.size < RATE * 0.3:
            print("  %s: no audio, subtitles only" % line["id"])
            continue
        write(line["id"], finish(x.astype(np.float32)))
        made += 1
        print("  %s  %.1fs  %s  %s" % (line["id"], x.size / RATE, info, text))
    print("made %d voices" % made)
    if made == 0:
        sys.exit(1)


if __name__ == "__main__":
    main()

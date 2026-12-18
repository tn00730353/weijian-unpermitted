#!/usr/bin/env python3
"""Make the dialogue voices for 違建 with MediaTek Research's Breeze2-VITS
(a Taiwanese-accent Mandarin text-to-speech model), run through sherpa-onnx.

Run from the project root:  python3 tools/make_voices.py [model_dir]
model_dir must hold breeze2-vits.onnx, lexicon.txt and tokens.txt
(from https://huggingface.co/MediaTek-Research/Breeze2-VITS-onnx).
It writes voice/<line id>.wav for every line in dialogue/lines.json.
The game plays subtitles alone for any line that has no wav, so a failure here
never breaks the game.
"""
import math
import json
import os
import re
import sys

import numpy as np
import sherpa_onnx
import soundfile as sf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODEL_DIR = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "build", "breeze2")
OUT = os.path.join(ROOT, "voice")


def load_lexicon_words(path):
    words = set()
    with open(path, encoding="utf-8") as f:
        for line in f:
            parts = line.split()
            if parts:
                words.add(parts[0])
    return words


def trim(samples, rate, pad=0.12):
    """Cut leading and trailing near-silence, keep a short pad."""
    if samples.size == 0:
        return samples
    loud = np.where(np.abs(samples) > 0.01)[0]
    if loud.size == 0:
        return samples
    a = max(0, loud[0] - int(pad * rate))
    b = min(samples.size, loud[-1] + int(pad * rate))
    return samples[a:b]


# Settings tried for every line. VITS picks pitch and timing with some randomness
# (noise_scale for the voice, noise_scale_w for rhythm); higher values give more
# lively intonation but can wobble, so we make several takes and keep the one
# with the most natural-looking pitch movement.
TAKES = [
    (0.667, 0.8), (0.75, 1.0), (0.8, 1.1), (0.75, 1.25), (0.85, 1.0), (0.7, 1.2),
]


def pitch_score(samples, rate):
    """Score a take by its intonation: more pitch movement is better, sudden jumps
    (glitches) and odd lengths are worse. Returns (score, std in semitones)."""
    try:
        import librosa
    except ImportError:
        return 0.0, 0.0
    f0, voiced, _ = librosa.pyin(samples, fmin=70, fmax=420, sr=rate, frame_length=1024)
    f0 = f0[voiced & ~np.isnan(f0)]
    if f0.size < 10:
        return -9.0, 0.0
    st = 12.0 * np.log2(f0 / np.median(f0))
    spread = float(np.std(st))
    jumps = np.abs(np.diff(st))
    glitch = float(np.mean(jumps > 3.0))   # share of frames that leap > 3 semitones
    score = min(spread, 4.5) - 12.0 * glitch
    if spread > 5.5:                       # wild wobble, sounds broken
        score -= (spread - 5.5) * 2.0
    return score, spread


def make_tts(model, lexicon, tokens, ns, nsw):
    cfg = sherpa_onnx.OfflineTtsConfig(
        model=sherpa_onnx.OfflineTtsModelConfig(
            vits=sherpa_onnx.OfflineTtsVitsModelConfig(
                model=model, lexicon=lexicon, tokens=tokens,
                noise_scale=ns, noise_scale_w=nsw, length_scale=1.0),
            num_threads=2, provider="cpu"),
        max_num_sentences=1,
        silence_scale=0.45,
    )
    return sherpa_onnx.OfflineTts(cfg)


def render(tts, text, sid, speed):
    audio = tts.generate(text, sid=sid, speed=speed)
    samples = np.asarray(audio.samples, dtype=np.float32)
    if samples.size < audio.sample_rate * 0.3:
        # Some front ends trip on punctuation: try once with plain pauses.
        plain = re.sub(r"[，。？！、：；…「」]", " ", text).strip()
        audio = tts.generate(plain, sid=sid, speed=speed)
        samples = np.asarray(audio.samples, dtype=np.float32)
    return samples, audio.sample_rate


def main():
    model = os.path.join(MODEL_DIR, "breeze2-vits.onnx")
    lexicon = os.path.join(MODEL_DIR, "lexicon.txt")
    tokens = os.path.join(MODEL_DIR, "tokens.txt")
    for p in (model, lexicon, tokens):
        if not os.path.exists(p):
            sys.exit("missing " + p)

    engines = [(ns, nsw, make_tts(model, lexicon, tokens, ns, nsw)) for ns, nsw in TAKES]
    tts0 = engines[0][2]
    n_spk = max(1, tts0.num_speakers)
    print("Breeze2-VITS loaded: %d speaker(s), %d Hz, %d settings per line" % (n_spk, tts0.sample_rate, len(engines)))

    words = load_lexicon_words(lexicon)
    with open(os.path.join(ROOT, "dialogue", "lines.json"), encoding="utf-8") as f:
        data = json.load(f)
    speakers = data["speakers"]
    os.makedirs(OUT, exist_ok=True)
    takes_per = int(os.environ.get("VOICE_TAKES", "1"))

    made = 0
    for line in data["lines"]:
        sp = speakers.get(line["speaker"], {})
        sid = int(sp.get("sid", 0))
        if sid >= n_spk:
            sid = 0
        speed = float(sp.get("speed", 1.0))
        text = line["text"].replace("\n", "")
        missing = sorted({c for c in text if re.match(r"[\u4e00-\u9fff]", c) and c not in words})
        if missing:
            print("  %s: not in lexicon: %s" % (line["id"], "".join(missing)))
        best = None
        base_spread = None
        for ns, nsw, tts in engines:
            for k in range(takes_per):
                samples, rate = render(tts, text, sid, speed)
                if samples.size < rate * 0.3:
                    continue
                samples = trim(samples, rate)
                secs = samples.size / rate
                cps = len(re.sub(r"[^\u4e00-\u9fff]", "", text)) / max(secs, 0.1)
                score, spread = pitch_score(samples, rate)
                if cps < 2.6 or cps > 7.0:
                    score -= 3.0
                if base_spread is None:
                    base_spread = spread
                if best is None or score > best[0]:
                    best = (score, spread, ns, nsw, samples, rate)
        if best is None:
            print("  %s: no audio, subtitles only" % line["id"])
            continue
        score, spread, ns, nsw, samples, rate = best
        # a speaker's pitch is changed here, keeping the timing, so a higher or lower voice
        # still talks at a natural speed (changing the pitch in the game would speed it up too)
        pitch = float(sp.get("pitch", 1.0))
        if abs(pitch - 1.0) > 0.005:
            try:
                import librosa
                samples = librosa.effects.pitch_shift(samples.astype(np.float32), sr=rate,
                                                      n_steps=12.0 * math.log2(pitch), res_type="soxr_hq")
            except Exception as ex:
                print("  %s: pitch shift skipped (%s)" % (line["id"], ex))
        # 8 ms fades so no line starts or stops with a click
        nf = max(1, int(rate * 0.008))
        ramp = np.linspace(0.0, 1.0, nf)
        samples[:nf] *= ramp
        samples[-nf:] *= ramp[::-1]
        peak = float(np.max(np.abs(samples))) or 1.0
        samples = samples / peak * 0.89
        path = os.path.join(OUT, line["id"] + ".wav")
        sf.write(path, samples, rate, subtype="PCM_16")
        # keep every line uncompressed: QOA's small loss is audible on a quiet voice in headphones
        with open(path + ".import", "w") as imp:
            imp.write("[remap]\n\nimporter=\"wav\"\ntype=\"AudioStreamWAV\"\n\n[deps]\n\n"
                      "source_file=\"res://voice/%s.wav\"\n\n[params]\n\n"
                      "force/8_bit=false\nforce/mono=false\nforce/max_rate=false\nforce/max_rate_hz=44100\n"
                      "edit/trim=false\nedit/normalize=false\nedit/loop_mode=0\nedit/loop_begin=0\nedit/loop_end=-1\n"
                      "compress/mode=0\n" % line["id"])
        made += 1
        print("  %s  %.1fs  pitch range %.2f st (first take %.2f)  ns=%.2f nsw=%.2f  %s"
              % (line["id"], samples.size / rate, spread, base_spread or 0.0, ns, nsw, text))
    print("made %d of %d voices" % (made, len(data["lines"])))
    if made == 0:
        sys.exit(1)


if __name__ == "__main__":
    main()

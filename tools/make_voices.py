#!/usr/bin/env python3
"""Make the dialogue voices for 違建.

Mandarin lines: ZipVoice (k2-fsa, Apache-2.0), a flow-matching voice model trained on a hundred
thousand hours of ordinary conversational speech, so it has the rise and fall of people talking,
and it gets the tones of 一, 不 and words read several ways right far more often than Kokoro did.
Each character's voice (timbre) comes from a short prompt spoken by their Kokoro v1.1-zh voice
(hexgrad, Apache-2.0); ZipVoice then speaks the whole line in that voice in one go. Three takes
of every line are made and a speech recogniser (Paraformer, Apache-2.0) listens to each: the take
it understands best, with the most ordinary intonation, is kept. Without ZipVoice the line is
spoken by Kokoro alone, as before.
台語 lines are spoken only by the Fish Audio voices in voice_fish/ (tools/fish_voices.py);
one without a Fish voice keeps its subtitle and no voice.

Run from the project root:
    python3 tools/make_voices.py <kokoro_dir> [taigi_dir] [zipvoice_dir] [asr_dir]
kokoro_dir is kokoro-int8-multi-lang-v1_1 as sherpa-onnx ships it, taigi_dir is no longer used (pass ""),
zipvoice_dir sherpa-onnx-zipvoice-distill-int8-zh-en-emilia with vocos_24khz.onnx put inside it,
asr_dir sherpa-onnx-paraformer-zh-small-2024-03-09.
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
ZIP_DIR = sys.argv[3] if len(sys.argv) > 3 else os.path.join(ROOT, "build", "sherpa-onnx-zipvoice-distill-int8-zh-en-emilia")
ASR_DIR = sys.argv[4] if len(sys.argv) > 4 else os.path.join(ROOT, "build", "sherpa-onnx-paraformer-zh-small-2024-03-09")
# the voice prompt: an everyday sentence, said casually, that gives ZipVoice each character's voice
PROMPT = "欸，我跟你讲，那个东西你先放着，等一下我再过去看。"
# words the voice models read the wrong way in these lines: 量 as a verb is liáng, 都更 is dū gēng,
# 麻將 is májiàng
# (simplified keys: the text is simplified before this is applied)
SAY = {"量完": "良完", "量一下": "良一下", "量到": "良到", "都更": "嘟耕", "麻将": "麻酱", "有空间": "有箜间", "著": "着"}
OUT = os.path.join(ROOT, "voice")
# Lines already spoken from a real person's recording (made on a workstation, see below) are
# kept in voice_rec/ and copied as they are; the recording itself never goes in the repo.
# To make them: VOICE_PROMPTS=prompts.json VOICE_SPEAKERS=主任,旁白 python3 tools/make_voices.py ...
# where prompts.json is {"主任": ["boss.wav", "what the clip says"], ...}; they are written to voice_rec/.
REC = os.path.join(ROOT, "voice_rec")
# Lines spoken by Fish Audio voices (tools/fish_voices.py, run where there is a key) are kept in
# voice_fish/ and copied as they are
FISH = os.path.join(ROOT, "voice_fish")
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


def zipvoice():
    d = ZIP_DIR
    need = ["encoder.int8.onnx", "decoder.int8.onnx", "tokens.txt", "lexicon.txt", "espeak-ng-data", "vocos_24khz.onnx"]
    if not all(os.path.exists(os.path.join(d, n)) for n in need):
        return None
    cfg = sherpa_onnx.OfflineTtsConfig(
        model=sherpa_onnx.OfflineTtsModelConfig(
            zipvoice=sherpa_onnx.OfflineTtsZipvoiceModelConfig(
                tokens=os.path.join(d, "tokens.txt"), encoder=os.path.join(d, "encoder.int8.onnx"),
                decoder=os.path.join(d, "decoder.int8.onnx"), vocoder=os.path.join(d, "vocos_24khz.onnx"),
                data_dir=os.path.join(d, "espeak-ng-data"), lexicon=os.path.join(d, "lexicon.txt")),
            num_threads=4, provider="cpu"))
    return sherpa_onnx.OfflineTts(cfg)


def recogniser():
    m = os.path.join(ASR_DIR, "model.int8.onnx")
    if not os.path.exists(m):
        return None
    return sherpa_onnx.OfflineRecognizer.from_paraformer(paraformer=m, tokens=os.path.join(ASR_DIR, "tokens.txt"), num_threads=4)


def _simplify(t):
    # the recogniser writes simplified characters; compare like with like
    try:
        from opencc import OpenCC
        t = OpenCC("t2s").convert(t)
    except Exception:
        pass
    return re.sub(r"[^\u4e00-\u9fff]", "", t)


def _edits(a, b):
    p = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        q = [i]
        for j, cb in enumerate(b, 1):
            q.append(min(p[j] + 1, q[j - 1] + 1, p[j - 1] + (ca != cb)))
        p = q
    return p[-1]


def heard(asr, x, rate, text):
    """How many characters the recogniser gets wrong (homophones count as right)."""
    if asr is None:
        return 0
    import librosa
    y = librosa.resample(x.astype(np.float32), orig_sr=rate, target_sr=16000)
    s = asr.create_stream()
    s.accept_waveform(16000, y)
    asr.decode_stream(s)
    try:
        from pypinyin import lazy_pinyin, Style
        ref = " ".join(lazy_pinyin(_simplify(text), style=Style.TONE3))
        hyp = " ".join(lazy_pinyin(_simplify(s.result.text), style=Style.TONE3))
        return _edits(ref.split(), hyp.split())
    except Exception:
        return _edits(_simplify(text), _simplify(s.result.text))


_LEX = {}


def _tone(ch):
    """The tone ZipVoice's lexicon gives a character on its own (5 = neutral, 0 = unknown)."""
    if not _LEX:
        f = os.path.join(ZIP_DIR, "lexicon.txt")
        if os.path.exists(f):
            for l in open(f, encoding="utf-8"):
                p = l.split()
                if len(p) > 1:
                    _LEX.setdefault(p[0], p[-1])
    t = _LEX.get(ch, "")
    return int(t[-1]) if t[-1:].isdigit() else 0


DIGITS = set("零一二三四五六七八九十百千万第")


def zv_text(text):
    """The words as ZipVoice should read them. Its lexicon is in simplified characters and reads
    each character one fixed way, so: simplified text; the words it gets wrong spelled with
    homophones (SAY); and the tone changes of 一 that every speaker makes but the lexicon does not
    (yí before a fourth tone, yì before the others; yī in numbers and at the end)."""
    t = text
    try:
        from opencc import OpenCC
        t = OpenCC("t2s").convert(t)
    except Exception:
        pass
    for k, v in SAY.items():
        t = t.replace(k, v)
    out = []
    for i, ch in enumerate(t):
        if ch == "一":
            prev = t[i - 1] if i > 0 else ""
            nxt = t[i + 1] if i + 1 < len(t) else ""
            if prev not in DIGITS and nxt and nxt not in DIGITS and "\u4e00" <= nxt <= "\u9fff":
                tn = _tone(nxt)
                if tn == 4:
                    ch = "移"
                elif tn in (1, 2, 3):
                    ch = "意"
        out.append(ch)
    return "".join(out)


def _sps(x, rate, syl):
    """Syllables a second over the time the voice is sounding (pauses left out)."""
    import librosa
    iv = librosa.effects.split(x, top_db=32)
    voiced = sum(int(b - a) for a, b in iv) / rate
    return syl / max(voiced, 0.1)


def _zip_once(zv, asr, prompt, ref, say, speed, rate_want, takes):
    px, pr = prompt
    syl = len(_simplify(ref))
    best = None
    for t in range(takes):
        sp = speed
        for _ in range(2):          # if the take came out too slow or too fast, say it again at the right pace
            a = zv.generate(say, PROMPT, px.tolist(), pr, sp, 8)
            x = trim(np.asarray(a.samples, dtype=np.float32), a.sample_rate, 0.04)
            if x.size < a.sample_rate * 0.2:
                break
            r = _sps(x, a.sample_rate, syl)
            if abs(r / rate_want - 1.0) < 0.12:
                break
            sp = float(np.clip(sp * rate_want / r, 0.7, 1.4))
        if x.size < a.sample_rate * 0.2:
            continue
        err = heard(asr, x, a.sample_rate, ref)
        sc, _ = take_score(x, a.sample_rate, syl)
        pace = abs(_sps(x, a.sample_rate, syl) / rate_want - 1.0)
        key = (err, pace > 0.15, -sc)
        if best is None or key < best[0]:
            best = (key, x, a.sample_rate)
        if err == 0 and t >= 1:
            break
    if best is None:
        return None, 0
    return resample(best[1], best[2], RATE), best[0][0]


def render_zip(zv, asr, prompt, text, speed, takes=3):
    """One sentence at a time, each at an even speaking pace (about four and a half syllables a
    second while the voice is sounding, scaled by the speaker's kspeed), with the pause after it
    that a person leaves: longer after a question, shorter after a comma-break line."""
    rate_want = 4.6 * speed
    parts = [p for p in re.split(r"(?<=[。？！])", text) if _simplify(p)]
    out, errs = [], 0
    for p in parts:
        x, err = _zip_once(zv, asr, prompt, p, zv_text(p), 1.0, rate_want, takes)
        if x is None:
            continue
        errs += err
        out.append(x)
        gap = 0.45 if p.endswith(("？", "！")) else 0.36
        out.append(np.zeros(int(RATE * gap), dtype=np.float32))
    if not out:
        return np.zeros(0, dtype=np.float32), -1
    return np.concatenate(out[:-1]), errs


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


def haunted(x, line, much=0.85):
    """The voice with what lies under it (dialogue/acting.json, tools/haunt.py), at the usual level."""
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import acting
    import haunt
    kind = acting.layer(line)
    return finish(haunt.haunt(x, RATE, kind, line["id"], much)) if kind else x


def write(line_id, x):
    path = os.path.join(OUT, line_id + ".wav")
    line = next((l for l in json.load(open(os.path.join(ROOT, "dialogue", "lines.json"), encoding="utf-8"))["lines"] if l["id"] == line_id), None)
    if line and OUT != REC:
        x = haunted(x, line)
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
    zv = zipvoice()
    asr = recogniser() if zv else None
    print("ZipVoice: %s; recogniser: %s" % ("loaded" if zv else "missing, Kokoro speaks the Mandarin", "loaded" if asr else "missing"))
    prompts = {}
    # 台語 lines are spoken only by Fish Audio voices (voice_fish/); a 台語 line without one is
    # left to its subtitle rather than read by another engine
    with open(os.path.join(ROOT, "dialogue", "lines.json"), encoding="utf-8") as f:
        data = json.load(f)
    speakers = data["speakers"]
    only = set(os.environ.get("VOICE_ONLY", "").split(",")) - {""}
    own = {}
    if os.environ.get("VOICE_PROMPTS"):
        for k, (wav, txt) in json.load(open(os.environ["VOICE_PROMPTS"], encoding="utf-8")).items():
            px, pr = sf.read(wav, dtype="float32")
            if px.ndim > 1:
                px = px.mean(axis=1)
            own[k] = (trim(px, pr, 0.05), pr, zv_text(zh_text(txt)))
    # Taiwan Mandarin: a speaker with "prompt" takes its voice (and with it the Taiwanese way of
    # saying things: no 兒化, flat ㄓㄔㄕ, the neutral tones a Taiwanese speaker uses) from a clip in
    # voice_prompts/ instead of a Kokoro voice, which speaks the mainland standard
    if zv:
        for k, sp in speakers.items():
            pp = sp.get("prompt")
            if k in own or not pp:
                continue
            wav = os.path.join(ROOT, pp[0])
            if os.path.exists(wav):
                px, pr = sf.read(wav, dtype="float32")
                if px.ndim > 1:
                    px = px.mean(axis=1)
                own[k] = (trim(px, pr, 0.05), pr, zv_text(zh_text(pp[1])))
                print("%s: voice from %s" % (k, pp[0]))
    speakers_only = set(os.environ.get("VOICE_SPEAKERS", "").split(",")) - {""}
    global OUT
    if os.environ.get("VOICE_PROMPTS"):
        OUT = REC
        os.makedirs(OUT, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    made = 0
    for line in data["lines"]:
        if only and line["id"] not in only:
            continue
        sp = speakers.get(line["speaker"], {})
        if speakers_only and line["speaker"] not in speakers_only:
            continue
        fish = os.path.join(FISH, line["id"] + ".wav")
        if not os.environ.get("VOICE_PROMPTS") and os.path.exists(fish):
            x, _ = sf.read(fish, dtype="float32")
            write(line["id"], x)
            made += 1
            print("  %s  %.1fs  Fish Audio voice (voice_fish/)" % (line["id"], x.size / RATE))
            continue
        if line.get("lang") == "nan" and not os.environ.get("VOICE_PROMPTS"):
            print("  %s  no Fish Audio voice in voice_fish/: subtitle only" % line["id"])
            continue
        rec = os.path.join(REC, line["id"] + ".wav")
        if not own and sp.get("recorded") and os.path.exists(rec):
            x, _ = sf.read(rec, dtype="float32")
            write(line["id"], x)
            made += 1
            print("  %s  %.1fs  recorded voice (voice_rec/)" % (line["id"], x.size / RATE))
            continue
        if line["speaker"] in own:
            global PROMPT
            px, pr, PROMPT = own[line["speaker"]]
            x, err = render_zip(zv, asr, (px, pr), zh_text(line["text"]), float(sp.get("kspeed", 1.0)))
            info = "zh, ZipVoice in the voice of %s, %d misheard" % (speakers[line["speaker"]].get("prompt", ["a recording"])[0], err)
            text = line["text"]
        else:
            text = zh_text(line.get("zh", line["text"]) if line.get("lang") == "nan" else line["text"])
            sid = int(sp.get("kokoro", 60))
            if sid >= zh.num_speakers:
                sid = 60
            if zv:
                if sid not in prompts:
                    a = zh.generate(PROMPT, sid=sid, speed=1.0)
                    prompts[sid] = (trim(np.asarray(a.samples, dtype=np.float32), a.sample_rate, 0.05), a.sample_rate)
                x, err = render_zip(zv, asr, prompts[sid], text, float(sp.get("kspeed", 1.0)))
                info = "zh, ZipVoice in voice %d, %d misheard" % (sid, err)
            else:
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

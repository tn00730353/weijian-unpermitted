#!/usr/bin/env python3
"""Speak the Mandarin lines of 違建 with Fish Audio (fish.audio), on a machine that has a key.

The voices made here are kept in voice_fish/<line id>.wav and committed: the build machine has no
key, and tools/make_voices.py copies these as they are (they take the place of the ZipVoice take).
Each speaker that has a "fish" entry in dialogue/lines.json is spoken by that Fish Audio voice:
  "fish": {"ref": "<model id from fish.audio/m/...>"}            a voice from the public library
  "fish": {"wav": "voice_prompts/x.wav", "text": "what it says"}   a clip of our own as the voice
台語 lines: Fish Audio has no Taiwanese Hokkien of its own. Given 台語漢字 it reads them as
Cantonese or Mandarin, whichever library voice speaks. So each 台語 line is first spoken by MMS Min
Nan from its 白話字 (poj), turned into the resident's voice (the "guide" of the line's "fish":
pitch in semitones, formant ratio, slow), and Fish Audio speaks the line after that guide, with the
白話字 as the text. Of the takes, the one whose sounds lie closest to the guide is kept, and with
a language recogniser (SENSE_VOICE_DIR) any take that sounds Cantonese is thrown away.
Needs TAIGI_DIR (vits-mms-nan) and pyworld, only here, never on the build machine.

The text sent to the voice is the subtitle with a few words rewritten so they are read the Taiwan
way (SAY), with the directions of dialogue/acting.json in it (tools/acting.py: whispering, afraid, a
pause before the last sentence). Five takes of every line are made; a speech recogniser (Paraformer) listens and the
take it understands best is kept (Mandarin lines).

    FISH_API_KEY=... python3 tools/fish_voices.py [asr_dir] [line ids or speakers ...]
Without FISH_API_KEY the request goes out with a placeholder key, for a proxy that adds the real one.
"""
import concurrent.futures
import io
import json
import os
import sys
import threading
import urllib.error
import urllib.request

import msgpack
import numpy as np
import soundfile as sf

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import acting  # noqa: E402
import make_voices as mv  # noqa: E402  (trim, finish, heard, recogniser, RATE)

ROOT = mv.ROOT
OUT = os.path.join(ROOT, "voice_fish")
MODEL = os.environ.get("FISH_MODEL", "s2.1-pro-free")
KEY = os.environ.get("FISH_API_KEY", "placeholder")
# read the Taiwan way: 都更 is ㄉㄨ更 (督 has only that reading), and 街 is ㄐㄧㄝ, not the
# Cantonese-sounding gāi the voice falls into after 永泰
SAY = {"都更": "督更", "永泰街": "永泰接",
       # 量 as a verb (and in 測量) is ㄌㄧㄤˊ; the voice reads 量 as liàng, so it is sent as 良
       "測量": "測良", "量完": "良完", "量到": "良到", "量一下": "良一下"}


def say(text):
    t = text.replace("\n", "")
    for a, b in SAY.items():
        t = t.replace(a, b)
    if not any(w in t for w in ("數量", "重量", "力量", "音量")):
        t = t.replace("量", "良")      # everything the inspector does here is ㄌㄧㄤˊ
    return t


def guide_voice(line):
    """The 台語 line as MMS Min Nan speaks it, in the voice of the resident who says it."""
    import librosa
    import pyworld
    g = line["fish"]["guide"]
    mv.TAIGI_DIR = os.environ.get("TAIGI_DIR", mv.TAIGI_DIR)
    global _engines
    if _engines is None:
        _engines = [mv.taigi(0.5, 0.6), mv.taigi(0.6, 0.7)]
        if _engines[0] is None:
            sys.exit("no vits-mms-nan in " + mv.TAIGI_DIR)
    x, _ = mv.render_taigi(_engines, line["poj"], 0.95 / float(g.get("slow", 1.0)))
    y = x.astype(np.float64)
    f0, tm = pyworld.harvest(y, mv.RATE, f0_floor=60, f0_ceil=420)
    sp = pyworld.cheaptrick(y, f0, tm, mv.RATE)
    ap = pyworld.d4c(y, f0, tm, mv.RATE)
    k = float(g.get("formant", 1.0))
    n = sp.shape[1]
    src = np.clip(np.arange(n) / k, 0, n - 1)
    sp = np.stack([np.exp(np.interp(src, np.arange(n), np.log(r))) for r in sp])
    ap = np.stack([np.interp(src, np.arange(n), r) for r in ap])
    y = pyworld.synthesize(f0 * 2 ** (float(g.get("pitch", 0.0)) / 12.0), np.ascontiguousarray(sp), np.ascontiguousarray(ap), mv.RATE)
    y = (y / max(1e-6, np.abs(y).max()) * 0.8).astype(np.float32)
    return y


_engines = None
_sense = None


def sounds(x):
    """What is said, without whose voice says it: cepstra with the speaker's average taken off."""
    import librosa
    m = librosa.feature.mfcc(y=librosa.resample(x, orig_sr=mv.RATE, target_sr=16000), sr=16000, n_mfcc=14, hop_length=160)[1:]
    return (m - m.mean(1, keepdims=True)) / (m.std(1, keepdims=True) + 1e-6)


def apart(a, b):
    import librosa
    d, path = librosa.sequence.dtw(a, b)
    return float(d[-1, -1] / len(path))


def language(x):
    """zh / yue / ... by SenseVoice, or "" without it (it knows no 台語 and calls it zh)."""
    global _sense
    d = os.environ.get("SENSE_VOICE_DIR", "")
    if not d:
        return ""
    if _sense is None:
        import sherpa_onnx
        _sense = sherpa_onnx.OfflineRecognizer.from_sense_voice(model=os.path.join(d, "model.int8.onnx"),
                                                                tokens=os.path.join(d, "tokens.txt"), num_threads=2)
    s = _sense.create_stream()
    s.accept_waveform(16000, mv.resample(x, mv.RATE, 16000))
    _sense.decode_stream(s)
    return s.result.lang.strip("<|>")


def speak_taigi(line, takes=6):
    """The best of the takes and how far it lies from the guide (about 1.5 good, over 2.5 wrong)."""
    g = guide_voice(line)
    f = io.BytesIO()
    sf.write(f, g, mv.RATE, format="WAV", subtype="PCM_16")
    voice = {"clip": f.getvalue(), "text": line["poj"]}
    with concurrent.futures.ThreadPoolExecutor(3) as ex:
        got = list(ex.map(lambda _: tts(line["poj"], voice), range(takes)))
    want = sounds(g)
    best = None
    for x in got:
        x = mv.trim(x, mv.RATE, 0.12)
        if x.size < g.size * 0.6 or x.size > g.size * 1.6:
            continue
        d = apart(sounds(x), want)
        if d > 2.0 and language(x) == "yue":     # (a short true line is now and then called yue too)
            continue
        if best is None or d < best[1]:
            best = (x, d)
    return best


def tts(text, voice):
    req = {"text": text, "format": "wav", "sample_rate": 44100, "normalize": True, "latency": "normal",
           "temperature": 0.7, "top_p": 0.7}
    if voice.get("ref"):
        req["reference_id"] = voice["ref"]
    if voice.get("wav"):
        req["references"] = [{"audio": open(os.path.join(ROOT, voice["wav"]), "rb").read(), "text": voice["text"]}]
    if voice.get("clip"):
        req["references"] = [{"audio": voice["clip"], "text": voice["text"]}]
        req["normalize"] = False
    if voice.get("refs"):
        req["references"] = voice["refs"]
    r = urllib.request.Request("https://api.fish.audio/v1/tts", data=msgpack.packb(req), method="POST",
                               headers={"Authorization": "Bearer " + KEY, "Content-Type": "application/msgpack", "model": MODEL})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(r, timeout=300) as resp:
                x, rate = sf.read(io.BytesIO(resp.read()), dtype="float32")
                if x.ndim > 1:
                    x = x.mean(axis=1)
                return mv.resample(x, rate, mv.RATE)
        except urllib.error.HTTPError as e:
            print("    Fish Audio said %d: %s" % (e.code, e.read()[:200]))
            if e.code in (401, 402, 403):
                sys.exit(1)
        except Exception as e:
            print("    %s, trying again" % e)
    return np.zeros(0, dtype=np.float32)


_asr_lock = threading.Lock()


def speak_mandarin(asr, line, voice):
    text = say(line["text"])
    played = acting.directed(text, line["id"])
    best, best_err = None, 1 << 30
    for take in range(5):
        x = mv.trim(tts(played, voice), mv.RATE, 0.12)
        if x.size < mv.RATE * 0.3:
            continue
        with _asr_lock:
            err = mv.heard(asr, x, mv.RATE, text)
        if err < best_err:
            best, best_err = x, err
        if err == 0 or asr is None:
            break
    if best is None:
        return 0, "%s: no audio" % line["id"]
    sf.write(os.path.join(OUT, line["id"] + ".wav"), mv.finish(best), mv.RATE, subtype="PCM_16")
    return 1, "%s  %.1fs  %d misheard  %s" % (line["id"], best.size / mv.RATE, best_err, played)


def main():
    asr_dir = sys.argv[1] if len(sys.argv) > 1 and os.path.isdir(sys.argv[1]) else mv.ASR_DIR
    pick = set(a for a in sys.argv[1:] if not os.path.isdir(a))
    mv.ASR_DIR = asr_dir
    asr = mv.recogniser()
    print("recogniser:", "loaded" if asr else "missing, the first take is kept")
    data = json.load(open(os.path.join(ROOT, "dialogue", "lines.json"), encoding="utf-8"))
    os.makedirs(OUT, exist_ok=True)
    made = 0
    mandarin = []
    for line in data["lines"]:
        sp = data["speakers"].get(line["speaker"], {})
        voice = line.get("fish") or (sp.get("fish") if line.get("lang") != "nan" else None)
        if not voice:
            continue
        if pick and line["id"] not in pick and line["speaker"] not in pick:
            continue
        if line.get("lang") == "nan":
            got = speak_taigi(line)
            if got is None:
                print("  %s: no take that sounds 台語" % line["id"])
                continue
            sf.write(os.path.join(OUT, line["id"] + ".wav"), mv.finish(got[0]), mv.RATE, subtype="PCM_16")
            made += 1
            print("  %s  %.1fs  %.2f from the guide  %s" % (line["id"], got[0].size / mv.RATE, got[1], line["text"]), flush=True)
            continue
        mandarin.append((line, voice))
    with concurrent.futures.ThreadPoolExecutor(4) as ex:
        for ok, info in ex.map(lambda j: speak_mandarin(asr, *j), mandarin):
            made += ok
            print("  " + info, flush=True)
    print("made %d voices" % made)


if __name__ == "__main__":
    main()

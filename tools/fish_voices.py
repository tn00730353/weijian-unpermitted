#!/usr/bin/env python3
"""Speak the Mandarin lines of 違建 with Fish Audio (fish.audio), on a machine that has a key.

The voices made here are kept in voice_fish/<line id>.wav and committed: the build machine has no
key, and tools/make_voices.py copies these as they are (they take the place of the ZipVoice take).
Each speaker that has a "fish" entry in dialogue/lines.json is spoken by that Fish Audio voice:
  "fish": {"ref": "<model id from fish.audio/m/...>"}            a voice from the public library
  "fish": {"wav": "voice_prompts/x.wav", "text": "what it says"}   a clip of our own as the voice
Taiwanese (台語) lines are left to make_voices.py.

The text sent to the voice is the subtitle with a few words rewritten so they are read the Taiwan
way (SAY). Three takes of every line are made; a speech recogniser (Paraformer) listens and the
take it understands best is kept.

    FISH_API_KEY=... python3 tools/fish_voices.py [asr_dir] [line ids or speakers ...]
Without FISH_API_KEY the request goes out with a placeholder key, for a proxy that adds the real one.
"""
import json
import os
import sys
import urllib.error
import urllib.request

import msgpack
import numpy as np
import soundfile as sf

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_voices as mv  # noqa: E402  (trim, finish, heard, recogniser, RATE)

ROOT = mv.ROOT
OUT = os.path.join(ROOT, "voice_fish")
MODEL = os.environ.get("FISH_MODEL", "s2.1-pro-free")
KEY = os.environ.get("FISH_API_KEY", "placeholder")
# read the Taiwan way: 都更 is ㄉㄨ更 (督 has only that reading), and 街 is ㄐㄧㄝ, not the
# Cantonese-sounding gāi the voice falls into after 永泰
SAY = {"都更": "督更", "永泰街": "永泰接"}


def say(text):
    t = text.replace("\n", "")
    for a, b in SAY.items():
        t = t.replace(a, b)
    return t


def tts(text, voice):
    req = {"text": text, "format": "wav", "sample_rate": 44100, "normalize": True, "latency": "normal",
           "temperature": 0.7, "top_p": 0.7}
    if voice.get("ref"):
        req["reference_id"] = voice["ref"]
    if voice.get("wav"):
        req["references"] = [{"audio": open(os.path.join(ROOT, voice["wav"]), "rb").read(), "text": voice["text"]}]
    r = urllib.request.Request("https://api.fish.audio/v1/tts", data=msgpack.packb(req), method="POST",
                               headers={"Authorization": "Bearer " + KEY, "Content-Type": "application/msgpack", "model": MODEL})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(r, timeout=300) as resp:
                path = os.path.join(OUT, ".take.wav")
                open(path, "wb").write(resp.read())
                x, rate = sf.read(path, dtype="float32")
                os.remove(path)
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


def main():
    asr_dir = sys.argv[1] if len(sys.argv) > 1 and os.path.isdir(sys.argv[1]) else mv.ASR_DIR
    pick = set(a for a in sys.argv[1:] if not os.path.isdir(a))
    mv.ASR_DIR = asr_dir
    asr = mv.recogniser()
    print("recogniser:", "loaded" if asr else "missing, the first take is kept")
    data = json.load(open(os.path.join(ROOT, "dialogue", "lines.json"), encoding="utf-8"))
    os.makedirs(OUT, exist_ok=True)
    made = 0
    for line in data["lines"]:
        sp = data["speakers"].get(line["speaker"], {})
        voice = sp.get("fish")
        if not voice or line.get("lang") == "nan":
            continue
        if pick and line["id"] not in pick and line["speaker"] not in pick:
            continue
        text = say(line["text"])
        best, best_err = None, 1 << 30
        for take in range(3):
            x = mv.trim(tts(text, voice), mv.RATE, 0.12)
            if x.size < mv.RATE * 0.3:
                continue
            err = mv.heard(asr, x, mv.RATE, text)
            if err < best_err:
                best, best_err = x, err
            if err == 0 or asr is None:
                break
        if best is None:
            print("  %s: no audio" % line["id"])
            continue
        sf.write(os.path.join(OUT, line["id"] + ".wav"), mv.finish(best), mv.RATE, subtype="PCM_16")
        made += 1
        print("  %s  %.1fs  %d misheard  %s" % (line["id"], best.size / mv.RATE, best_err, text))
    print("made %d voices" % made)


if __name__ == "__main__":
    main()

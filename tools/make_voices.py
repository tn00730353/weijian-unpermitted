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


def main():
    model = os.path.join(MODEL_DIR, "breeze2-vits.onnx")
    lexicon = os.path.join(MODEL_DIR, "lexicon.txt")
    tokens = os.path.join(MODEL_DIR, "tokens.txt")
    for p in (model, lexicon, tokens):
        if not os.path.exists(p):
            sys.exit("missing " + p)

    cfg = sherpa_onnx.OfflineTtsConfig(
        model=sherpa_onnx.OfflineTtsModelConfig(
            vits=sherpa_onnx.OfflineTtsVitsModelConfig(
                model=model, lexicon=lexicon, tokens=tokens,
                noise_scale=0.6, noise_scale_w=0.7, length_scale=1.0),
            num_threads=2, provider="cpu"),
        max_num_sentences=4,
        silence_scale=0.35,
    )
    tts = sherpa_onnx.OfflineTts(cfg)
    n_spk = max(1, tts.num_speakers)
    print("Breeze2-VITS loaded: %d speaker(s), %d Hz" % (n_spk, tts.sample_rate))

    words = load_lexicon_words(lexicon)
    with open(os.path.join(ROOT, "dialogue", "lines.json"), encoding="utf-8") as f:
        data = json.load(f)
    speakers = data["speakers"]
    os.makedirs(OUT, exist_ok=True)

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
        audio = tts.generate(text, sid=sid, speed=speed)
        samples = np.asarray(audio.samples, dtype=np.float32)
        if samples.size < audio.sample_rate * 0.3:
            # Some front ends trip on punctuation: try once with plain pauses.
            plain = re.sub(r"[，。？！、：；…]", " ", text).strip()
            audio = tts.generate(plain, sid=sid, speed=speed)
            samples = np.asarray(audio.samples, dtype=np.float32)
        if samples.size < audio.sample_rate * 0.3:
            print("  %s: no audio, subtitles only" % line["id"])
            continue
        samples = trim(samples, audio.sample_rate)
        peak = float(np.max(np.abs(samples))) or 1.0
        samples = samples / peak * 0.89
        path = os.path.join(OUT, line["id"] + ".wav")
        sf.write(path, samples, audio.sample_rate, subtype="PCM_16")
        made += 1
        print("  %s  %.1fs  sid=%d  %s" % (line["id"], samples.size / audio.sample_rate, sid, text))
    print("made %d of %d voices" % (made, len(data["lines"])))
    if made == 0:
        sys.exit(1)


if __name__ == "__main__":
    main()

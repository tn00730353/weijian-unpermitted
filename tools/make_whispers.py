#!/usr/bin/env python3
"""The whispering in the walls: the residents themselves, audio/S_Whisper.wav.

Their 台語 lines (voice_fish/) without the voice, several people at once, near and far, a phrase
here and there the wrong way round, so that you hear somebody talking and never what is said.
Forty-eight seconds, joined end to beginning without a seam.

    python3 tools/make_whispers.py"""
import glob
import os
import sys

import numpy as np
import soundfile as sf

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fetch_sounds as fs  # noqa: E402
import haunt  # noqa: E402
import make_voices as mv  # noqa: E402

RATE = 32000
SEC = 51


def main():
    rng = np.random.default_rng(1976)
    lines = []
    for f in sorted(glob.glob(os.path.join(mv.FISH, "[gb]_*.wav"))):
        x, r = sf.read(f, dtype="float32")
        lines.append(mv.resample(x, r, RATE).astype(np.float64))
    out = np.zeros(SEC * RATE)
    for person in range(4):
        near = (1.0, 0.62, 0.4, 0.27)[person]
        size = (1.0, 0.92, 1.1, 0.96)[person]        # a bigger or smaller mouth
        at = int(rng.uniform(0.0, 2.0) * RATE)
        todo = []
        while at < out.size:
            if not todo:
                todo = list(rng.permutation(len(lines)))
            x = lines[todo.pop()]
            x = np.interp(np.arange(0, x.size - 1, size * rng.uniform(0.97, 1.03)), np.arange(x.size), x)
            y = haunt._breathed(x, RATE, rng)
            if rng.random() < 0.3:
                y = y[::-1]
            y = haunt._band(y, RATE, 500.0, 2600.0 + 5200.0 * near)
            if person:
                y = haunt._room(y, RATE, rng, 0.5 + 0.4 * person, 3500.0) * 0.6 + np.pad(y, (0, int((0.5 + 0.4 * person) * RATE) - 1)) * 0.7
            y *= near * 0.1 / (np.sqrt(np.mean(y ** 2)) + 1e-9) * rng.uniform(0.7, 1.15)
            n = min(y.size, out.size - at)
            out[at: at + n] += y[:n]
            at += x.size + int(rng.uniform(0.25, 1.9) * RATE)
    y = fs.seamless(out.astype(np.float32), RATE)
    y = y / np.abs(y).max() * 0.62
    dst = os.path.join(mv.ROOT, "audio", "S_Whisper.wav")
    sf.write(dst, y, RATE, subtype="PCM_16")
    print("S_Whisper.wav  %.1f s, level at the join %+.1f dB, rms %.1f dB" % (y.size / RATE, fs.seam(y, RATE), 20 * np.log10(np.sqrt(np.mean(y ** 2)))))


if __name__ == "__main__":
    main()

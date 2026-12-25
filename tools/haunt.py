#!/usr/bin/env python3
"""What lies under a voice, so that it does not sound like a person standing in the room.

  ghost   the residents and the bride: the same words breathed a moment early, a deeper voice
          saying them underneath, the room answering backwards before the first word and dying
          away slowly after the last. A breath is drawn first, close by, and the last word sags
          as if the tape were running down
  under   the supervisor when he knows too much: only the deeper voice and the breath, faint, as if
          someone held the other end of the line with him. His last word sags too
  answer  under, and when he has finished somebody on the channel breathes the end of it once
          more. Kept for the few lines that matter most
  echo    the narrator's last sentence: somebody repeats it, whispering, just after

The words stay on top and clear. Used by tools/make_voices.py (the original voices, whose dry takes
are in voice_fish/) and tools/fish_dub.py. The same line always comes out the same."""
import zlib

import numpy as np
from scipy.signal import butter, fftconvolve, istft, sosfilt, stft

KINDS = ("ghost", "under", "answer", "echo")


def _band(x, rate, lo=0.0, hi=0.0):
    if lo:
        x = sosfilt(butter(2, lo, "highpass", fs=rate, output="sos"), x)
    if hi:
        x = sosfilt(butter(2, hi, "lowpass", fs=rate, output="sos"), x)
    return x


def _breathed(x, rate, rng):
    """The same words without a voice: the shape of each sound kept, its pitch gone."""
    n = 512
    _, _, z = stft(x, rate, nperseg=n, noverlap=n * 3 // 4)
    m = np.abs(z)
    k = np.hanning(15)
    m = np.apply_along_axis(lambda c: np.convolve(c, k / k.sum(), "same"), 0, m)
    _, y = istft(m * np.exp(2j * np.pi * rng.random(m.shape)), rate, nperseg=n, noverlap=n * 3 // 4)
    y = _band(np.resize(np.pad(y, (0, max(0, x.size - y.size))), x.size), rate, 900.0)
    return y / (np.sqrt(np.mean(y ** 2)) + 1e-9) * np.sqrt(np.mean(x ** 2))


def _deeper(x, rate, semitones):
    import librosa
    return _band(librosa.effects.pitch_shift(x.astype(np.float32), sr=rate, n_steps=semitones), rate, 60.0, 1700.0)


def _room(x, rate, rng, sec, dark):
    n = int(sec * rate)
    ir = rng.standard_normal(n) * np.exp(-np.arange(n) / rate * 6.0 / sec)
    ir = _band(ir, rate, 180.0, dark)
    ir /= np.sqrt(np.sum(ir ** 2))
    return fftconvolve(x, ir)


def _sag(x, rate, sec, to):
    """The last moment slows down and sinks, like a tape machine losing its power."""
    loud = np.where(np.abs(x) > 0.06 * np.abs(x).max())[0]
    end = int(loud[-1]) if loud.size else x.size - 1
    n = min(int(sec * rate), end // 2)
    speed = np.concatenate([np.ones(end - n), np.linspace(1.0, to, n) , np.full(int((x.size - end) / to) + 1, to)])
    at = np.cumsum(speed) - speed[0]
    at = at[at < x.size - 1]
    return np.interp(at, np.arange(x.size), x)


def _intake(rate, rng, sec):
    """A breath drawn in through dry lips, right beside you: air that rises in pitch and stops."""
    n = int(sec * rate)
    t = np.linspace(0.0, 1.0, n)
    w = rng.standard_normal(n)
    y = _band(w, rate, 700.0, 2600.0) * (1.0 - t) + _band(w, rate, 1500.0, 6500.0) * t
    y *= np.sin(np.pi * t ** 1.7) ** 1.4 * np.interp(t, np.linspace(0, 1, 14), rng.uniform(0.7, 1.0, 14))
    return y / (np.sqrt(np.mean(y ** 2)) + 1e-9)


def haunt(x, rate, kind, name, much=1.0):
    """much: how loud what lies under it is; less for a line whose words it would drown."""
    if kind not in KINDS:
        return x
    rng = np.random.default_rng(zlib.crc32(name.encode()))
    x = np.asarray(x, dtype=np.float64)
    if kind == "echo":
        late = int(0.55 * rate)
        half = x[x.size // 3:]           # not all of it: the end, by someone else
        b = _band(_room(_breathed(half, rate, rng), rate, rng, 0.5, 5000.0), rate, 500.0)
        out = np.zeros(x.size + late + b.size)
        out[: x.size] += x
        at = x.size // 3 + x.size // 2 + late // 2
        end = min(out.size, at + b.size)
        out[at:end] += b[: end - at] * 0.75
        return _fade(out, rate, 0.4)
    ghost = kind == "ghost"
    x = _sag(x, rate, 0.6, 0.84 if ghost else 0.93)
    level = np.sqrt(np.mean(x ** 2))
    low = _deeper(x, rate, -7.0 if ghost else -5.0) * (0.3 if ghost else 0.26) * much
    br = _breathed(x, rate, rng) * (0.22 if ghost else 0.18) * much
    lead = int((0.85 if ghost else 0.08) * rate)
    # who says it again, on the radio: the last second or so of him, breathed
    again = _band(_breathed(x[-min(x.size, int(1.1 * rate)):], rate, rng), rate, 700.0) if kind == "answer" else np.zeros(0)
    late = int(rng.uniform(0.45, 0.8) * rate)
    tail = int(1.5 * rate) if ghost else late + again.size + int(0.15 * rate) if again.size else int(0.25 * rate)
    out = np.zeros(lead + x.size + tail)

    def put(y, at, g=1.0):
        a = max(0, at)
        b = min(out.size, at + y.size)
        out[a:b] += y[a - at: b - at] * g

    # the first word stays bare: what is under it comes up while it is being said
    up = np.minimum(1.0, 0.15 + np.arange(x.size) / (0.45 * rate))
    low, br = low * up, br * up
    put(x, lead)
    put(br, lead - int((0.09 if ghost else 0.03) * rate))
    put(low, lead + int((0.045 if ghost else 0.025) * rate))
    if again.size:
        n = int(0.25 * rate)
        again[:n] *= np.linspace(0.0, 1.0, n)
        put(again, lead + x.size + late, 0.42)
    if ghost:
        take = _intake(rate, rng, rng.uniform(0.5, 0.7))
        put(take * level, lead - take.size - int(0.05 * rate), 0.34)
        # the room before the voice: the first half second backwards, swelling into the first word
        head = x[: int(0.5 * rate)][::-1]
        back = _room(head, rate, rng, 0.9, 3000.0)[::-1]
        put(back, lead + int(0.02 * rate) - back.size, 0.45 * much)
        put(_room(x, rate, rng, 1.4, 2600.0), lead + int(0.03 * rate), 0.13 * much)
    return _fade(out, rate, 0.8 if ghost else 0.12)


def _fade(x, rate, sec):
    n = min(x.size, int(sec * rate))
    x = x.copy()
    x[-n:] *= np.linspace(1.0, 0.0, n) ** 1.5
    x[: int(0.02 * rate)] *= np.linspace(0.0, 1.0, int(0.02 * rate))
    return x.astype(np.float32)

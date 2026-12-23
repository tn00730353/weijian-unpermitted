#!/usr/bin/env python3
"""The tapes in the radio-cassette recorders: four instrumentals in the manner of old Taiwanese
songs (yonanuki minor, waltz / slow four), written for this game and played here by small
synthesised instruments, then worn down like an old cassette. No existing melody, lyric, recording
or sample is used, so there is no licence to clear. Needs numpy, scipy, ffmpeg."""
import os, subprocess, sys
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio", "radio")
NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
rng = np.random.default_rng(1977)

def hz(n):
    if isinstance(n, (int, float)):
        return 440.0 * 2 ** ((n - 69) / 12)
    k = NOTE[n[0]] + (1 if "#" in n else 0) + 12 * (int(n[-1]) + 1)
    return 440.0 * 2 ** ((k - 69) / 12)

def env(n, a, r):
    e = np.ones(n)
    a = min(int(a * SR), n // 2); r = min(int(r * SR), n - a)
    if a: e[:a] = np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    if r: e[-r:] *= np.cos(np.linspace(0, np.pi / 2, r)) ** 2
    return e

def pluck(f, dur, bright=0.5, decay=0.996):
    """Karplus-Strong: a moon lute or a guitar string."""
    n = int(SR * dur); p = SR / f; N = int(p)
    b = rng.uniform(-1, 1, N); k = np.ones(3) / 3
    for _ in range(int((1 - bright) * 6)): b = np.convolve(np.r_[b[-1], b, b[0]], k, "valid")
    b -= b.mean(); out = np.zeros(n); prev = b.copy(); i = 0
    while i < n:
        m = min(N, n - i); out[i:i + m] = prev[:m]
        prev = decay * 0.5 * (prev + np.roll(prev, 1)); i += N
    t = np.arange(n) * (f / (SR / N))            # exact pitch
    out = np.interp(t, np.arange(n), out, right=0.0)
    return out / (np.abs(out).max() + 1e-9) * env(n, 0.001, 0.08)

def tone(fs, amps, vib_hz=5.3, vib=0.006, breath=0.0):
    """Harmonics under a moving pitch fs (Hz per sample)."""
    n = len(fs); t = np.arange(n) / SR
    d = np.clip((t - 0.22) / 0.4, 0, 1)
    ph = 2 * np.pi * np.cumsum(fs * (1 + vib * d * np.sin(2 * np.pi * vib_hz * t))) / SR
    y = np.zeros(n)
    for h, a in enumerate(amps, 1):
        if fs.max() * h < SR * 0.45: y += a * np.sin(h * ph)
    if breath: y += breath * rng.normal(0, 1, n)
    return y

def formants(f0, peaks):
    f = f0 * np.arange(1, 26)
    a = sum(g * np.exp(-0.5 * ((f - c) / w) ** 2) for c, w, g in peaks)
    return a / np.arange(1, 26) ** 0.35

def lead(kind, f, dur, prev=None):
    n = int(SR * (dur + 0.06)); fs = np.full(n, f)
    if prev and kind != "reed":                    # slide in from the last note, as singers of the time did
        k = int(SR * 0.09); fs[:k] = np.geomspace(prev ** 0.35 * f ** 0.65, f, k)
    if kind == "violin":
        a = [1, .62, .5, .3, .26, .16, .12, .08, .06, .04]
        return tone(fs, a, 5.6, 0.0075, 0.012) * env(n, 0.07, 0.12) * 0.42
    if kind == "horn":
        a = [.7, 1, .8, .62, .4, .25, .14, .08]
        return tone(fs, a, 5.0, 0.006, 0.01) * env(n, 0.045, 0.1) * 0.34
    if kind == "voice":                            # a woman humming; no words
        a = formants(f, [(420, 160, 1.0), (980, 180, .42), (2700, 300, .1)])
        return tone(fs, a, 5.1, 0.011, 0.018) * env(n, 0.12, 0.2) * 0.75
    a = [1, .1, .55, .06, .35, .04, .2, .03, .1]    # reed organ
    return tone(fs, a, 6.1, 0.002) * env(n, 0.05, 0.09) * 0.4

def song(bpm, beats, melody, chords, kind, style, second=None):
    q = 60.0 / bpm; L = int(SR * (beats * q + 2.5)); y = np.zeros(L)
    def put(x, at, g):
        i = int(SR * max(0, at)); m = min(len(x), L - i)
        if m > 0: y[i:i + m] += x[:m] * g
    def line(mel, k, g, shift=0):
        at = 0.0; prev = None
        for nm, d in mel:
            if nm != "-":
                f = hz(nm) * 2 ** (shift / 12)
                put(pluck(f, max(1.4, d * q + .5), .8, .997) if k == "lute" else lead(k, f, d * q, prev), at * q + rng.normal(0, .008), g)
                if k == "lute" and d >= 2:       # the long notes trembled, as on a moon lute
                    for j in range(2, int(d * 4)): put(pluck(f, .5, .7), (at + j / 4) * q, g * .42)
                prev = f
            else: prev = None
            at += d
        assert abs(at - beats) < 1e-6, (at, beats)
    line(melody, kind, 1.0)
    if second: line(*second)
    for b in range(beats):
        c = chords[min(b // style["bar"], len(chords) - 1)]
        k = b % style["bar"]; v = [hz(x) for x in c]
        for step, idx, g, ln in style["pat"][k]:
            for i in (idx if isinstance(idx, tuple) else (idx,)):
                put(pluck(v[i], ln, .35 if i == 0 else .55), (b + step) * q + rng.normal(0, .006) + .008 * i, g)
        if style.get("pad") and k == 0:
            for x in v[1:]: put(lead("reed", x, q * style["bar"]), b * q, style["pad"])
    return y

def tape(y, wow=.004, hiss=.004, crackle=1.0, sag=None):
    n = len(y); t = np.arange(n) / SR
    y = y / np.abs(y).max()
    ir = rng.normal(0, 1, int(SR * .9)) * np.exp(-np.arange(int(SR * .9)) / (SR * .2))
    y = y + .22 * fftconvolve(y, ir / np.sqrt((ir ** 2).sum()))[:n]
    speed = 1 + wow * np.sin(2 * np.pi * .55 * t) + wow * .35 * np.sin(2 * np.pi * 5.7 * t)
    if sag:
        for at, ln, dep in sag: speed -= dep * np.exp(-.5 * ((t - at) / ln) ** 2)
    y = np.interp(np.cumsum(speed), np.arange(n), y, right=0.0)
    y = np.tanh(1.5 * y / np.abs(y).max())
    y = sosfilt(butter(2, [190, 4300], "band", fs=SR, output="sos"), y)
    y /= np.abs(y).max()
    y += hiss * rng.normal(0, 1, n)
    c = np.zeros(n); at = rng.integers(0, n, int(n / SR * 5 * crackle)); c[at] = rng.normal(0, .16, len(at))
    y += sosfilt(butter(1, [700, 6000], "band", fs=SR, output="sos"), c)
    k = int(SR * .03); y[:k] *= np.linspace(0, 1, k); y[-int(SR * .6):] *= np.linspace(1, 0, int(SR * .6)) ** 2
    y *= .1 / np.sqrt((y ** 2).mean())
    return np.clip(y, -.95, .95)

Am, Dm, E, F, C, Bd = ("A2", "C4", "E4", "A3"), ("D3", "D4", "F4", "A3"), ("E2", "B3", "E4", "G#3"), ("F2", "C4", "F4", "A3"), ("C3", "C4", "E4", "G3"), ("B2", "B3", "F4", "D4")
WALTZ = {"bar": 3, "pat": [[(0, 0, .55, 1.4)], [(0, (1, 2, 3), .2, .5)], [(0, (1, 2, 3), .17, .5)]], "pad": .07}
SLOW4 = {"bar": 4, "pat": [[(0, 0, .5, 1.2), (.5, 3, .22, .8)], [(0, 1, .22, .8), (.5, 2, .22, .8)], [(0, 0, .36, 1.), (.5, 3, .2, .8)], [(0, 2, .22, .8), (.5, 1, .18, .8)]]}
SPARSE = {"bar": 4, "pat": [[(0, 0, .4, 2.6)], [], [(0, (1, 2), .13, 1.8)], []]}

def m(s):
    out = []
    for w in s.split():
        a, b = w.split(":"); out.append((a, float(b)))
    return out

# 1 巷尾的燈: a waltz, violin over guitar and a reed organ
A1 = "E4:2 F4:1 E4:3 C4:1.5 B3:.5 C4:1 A3:3 B3:1.5 C4:.5 E4:1 F4:2 A4:1 E4:3 E4:2 -:1 "
A2 = "A4:2 B4:1 A4:3 F4:1.5 E4:.5 F4:1 E4:3 C4:1.5 E4:.5 C4:1 B3:2 C4:1 A3:3 A3:2 -:1 "
B1 = "C5:2 B4:1 A4:2 E4:1 F4:1 A4:1 B4:1 A4:3 E4:1.5 F4:.5 A4:1 C5:2 A4:1 B4:3 B4:2 -:1 "
s1 = song(88, 96, m(A1 + A2 + B1 + A2), [Am, Am, F, Am, E, Dm, E, E, Dm, Dm, Dm, Am, F, E, Am, Am,
    F, Am, Dm, Am, C, F, E, E, Dm, Dm, Dm, Am, F, E, Am, Am], "violin", WALTZ)
# 2 雨停彼暝: slow four, a muted horn over a guitar
A = "A4:1.5 B4:.5 C5:1 B4:1 A4:3 E4:1 F4:1.5 E4:.5 C4:1 B3:1 E4:4 "
B = "C4:1.5 E4:.5 F4:1 A4:1 B4:2 A4:1 F4:1 E4:1 F4:.5 E4:.5 C4:1 B3:1 A3:3 -:1 "
D = "E5:2 C5:1 B4:1 A4:1.5 B4:.5 C5:2 B4:1 A4:1 F4:1 A4:1 B4:3 -:1 "
s2 = song(74, 64, m(A + B + D + B), [Am, Am, Dm, E, F, E, Dm, Am, Am, F, Dm, E, F, E, E, Am], "horn", SLOW4)
# 3 樓頂的月: a moon lute by itself, and halfway a woman begins to hum along
P = "A3:2 C4:1 E4:1 F4:1 E4:3 C4:1 B3:1 C4:1 E4:1 B3:4 "
Q = "E4:2 F4:1 A4:1 B4:1 A4:3 F4:1 E4:1 C4:1 B3:1 A3:4 "
s3 = song(63, 64, m(P + Q + P + Q), [Am, F, C, E, Dm, F, E, Am], "lute", SPARSE,
          (m("-:32 " + P + Q), "voice", .5, 12))
# 4 no label: the first tune again on a tape that has stretched, hummed a little flat, then backwards
W = m("E4:2 F4:1 E4:3 C4:1.5 B3:.5 C4:1 A3:3 B3:1.5 C4:.5 E4:1 F4:2 A4:1 E4:3 E4:2 -:1 A4:2 B4:1 A4:3 F4:1.5 E4:.5 F4:1 E4:3 C4:1.5 E4:.5 C4:1 B3:2 C4:1 A3:3 A3:2 -:1")
s4 = song(66, 48, W, [Am, Am, F, Am, E, Dm, E, E, Dm, Dm, Dm, Am, F, E, Am, Am], "lute", {"bar": 3, "pat": [[(0, 0, .4, 2.)], [], []]}, (W, "voice", .55, 11.75))
k = int(len(s4) * .62); s4[k:k + SR * 6] = s4[k:k + SR * 6][::-1] * np.hanning(SR * 6) ** .3

os.makedirs(OUT, exist_ok=True)
for i, (y, kw) in enumerate([(s1, {}), (s2, {"sag": [(39, .5, .05)]}), (s3, {"wow": .006}),
        (s4, {"wow": .014, "crackle": 2, "hiss": .009, "sag": [(14, .8, .16), (31, 1.4, .3), (41, .5, .2)]})], 1):
    w = tape(y, **kw)
    f = os.path.join(OUT, "Song_%d.ogg" % i)
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-",
        "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "4", f], input=w.astype(np.float32).tobytes(), check=True)
    print(f, "%.1f s" % (len(w) / SR), os.path.getsize(f) // 1024, "KB  peak %.2f" % np.abs(w).max())

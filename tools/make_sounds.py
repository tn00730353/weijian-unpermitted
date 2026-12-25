#!/usr/bin/env python3
"""Make the building's extra sounds from scratch (numpy only), into audio/S_<name>.wav.

    python3 tools/make_sounds.py

Loops: Drip (bathrooms), FanHum (old ceiling fans), TVStatic (a CRT left on), Mahjong
(behind a wall on 3F), Pump (the roof water pump), Wind (across the tin roofs).
One-shots: Scooter (a two-stroke going past on 永泰街), Dog (a dog a few streets away),
Drop (single drops of water), Squelch (the walkie-talkie's key), Knock (three knocks from inside a wall), Tiles (麻將 being shuffled, close).
"""
import os
import numpy as np
import soundfile as sf

SR = 32000
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "audio")
rng = np.random.default_rng(1977)


def t(sec):
    return np.arange(int(sec * SR)) / SR


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def fft_band(x, lo, hi):
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    X[(f < lo) | (f > hi)] = 0
    return np.fft.irfft(X, len(x))


def reverb(x, room=0.35, decay=1.2):
    n = int(decay * SR)
    ir = rng.standard_normal(n) * np.exp(-np.arange(n) / (SR * decay / 6.0))
    ir = fft_band(ir, 150, 6000)
    ir /= np.abs(ir).max() + 1e-9
    m = len(x) + n
    L = 1 << (m - 1).bit_length()
    wet = np.fft.irfft(np.fft.rfft(x, L) * np.fft.rfft(ir, L), L)[:m] * room * 0.05
    out = np.zeros(m)
    out[: len(x)] += x
    return out + wet


def loopify(x, fade=0.4):
    """Seamless loop: crossfade the tail into the head."""
    n = int(fade * SR)
    head, tail = x[:n].copy(), x[-n:].copy()
    w = np.linspace(0, 1, n)
    x = x[:-n].copy()
    x[:n] = head * w + tail * (1 - w)
    return x


def save(name, x, peak=0.8, loop=False):
    x = np.asarray(x, dtype=np.float64)
    if loop:
        x = loopify(x)
    m = np.abs(x).max()
    if m > 0:
        x = x / m * peak
    path = os.path.join(OUT, "S_%s.wav" % name)
    sf.write(path, x.astype(np.float32), SR, subtype="PCM_16")
    with open(path + ".import", "w") as f:
        f.write('[remap]\n\nimporter="wav"\ntype="AudioStreamWAV"\n\n[params]\n\n')
        f.write("force/8_bit=false\nforce/mono=false\nforce/max_rate=false\nforce/max_rate_hz=44100\n")
        f.write("edit/trim=false\nedit/normalize=false\nedit/loop_mode=%d\nedit/loop_begin=0\nedit/loop_end=-1\ncompress/mode=0\n" % (2 if loop else 0))
    print("S_%s.wav  %.1f s" % (name, len(x) / SR))


def drip():
    dur = 9.0
    x = np.zeros(int(dur * SR))
    pos = 0.3
    while pos < dur - 0.4:
        n = int(0.09 * SR)
        tt = np.arange(n) / SR
        f0 = rng.uniform(700, 1100)
        f = f0 * (1 + 1.4 * (1 - np.exp(-tt * 90)))
        ph = 2 * np.pi * np.cumsum(f) / SR
        d = np.sin(ph) * np.exp(-tt * 55) * rng.uniform(0.5, 1.0)
        i = int(pos * SR)
        x[i : i + n] += d
        pos += rng.choice([0.9, 1.3, 1.7, 2.4]) * rng.uniform(0.8, 1.2)
    x = reverb(x, room=0.9, decay=1.0)[: len(x)]
    save("Drip", x, 0.6, loop=True)


def fan_hum():
    dur = 8.0
    tt = t(dur)
    hum = sum(np.sin(2 * np.pi * 60 * k * tt) / k ** 1.3 for k in range(1, 7))
    blade = 3.0  # blade passes per second, whole number of cycles in 8 s
    whoosh = fft_band(rng.standard_normal(len(tt)), 200, 1800) * (0.55 + 0.45 * np.sin(2 * np.pi * blade * tt) ** 2)
    tick = np.zeros(len(tt))
    for k in range(int(dur * 0.75)):
        i = int((k / 0.75 + 0.2) * SR)
        if i + 400 < len(tt):
            tick[i : i + 400] += rng.standard_normal(400) * np.exp(-np.arange(400) / 60) * 0.6
    x = hum * 0.25 + whoosh * 0.6 + tick
    save("FanHum", x, 0.5, loop=True)


def tv_static():
    dur = 6.0
    tt = t(dur)
    n = rng.standard_normal(len(tt))
    hiss = fft_band(n, 400, 9000) * (0.8 + 0.2 * np.sin(2 * np.pi * 0.5 * tt))
    buzz = np.sign(np.sin(2 * np.pi * 59.94 * tt)) * 0.04
    whine = np.sin(2 * np.pi * 15734 * tt) * 0.02
    # a voice-ish murmur under the snow: an old drama that nobody is watching
    mur = fft_band(rng.standard_normal(len(tt)), 250, 900) * (0.5 + 0.5 * np.sin(2 * np.pi * 2.7 * tt + np.sin(2 * np.pi * 0.4 * tt) * 3)) * 0.35
    save("TVStatic", hiss + buzz + whine + mur, 0.55, loop=True)


def tile_click(n=None):
    n = n or int(0.03 * SR)
    tt = np.arange(n) / SR
    c = np.zeros(n)
    for f in (2400, 3700, 5200):
        c += np.sin(2 * np.pi * f * rng.uniform(0.92, 1.08) * tt) * np.exp(-tt * rng.uniform(180, 260))
    c += rng.standard_normal(n) * np.exp(-tt * 600) * 0.6
    return c


def mahjong():
    """Tiles behind a wall: a click now and then, a shuffle every so often. Muffled."""
    dur = 16.0
    x = np.zeros(int(dur * SR))
    pos = 0.4
    while pos < dur - 3.5:
        if rng.random() < 0.16:
            # 洗牌: dense clatter for two seconds
            end = pos + rng.uniform(1.6, 2.4)
            while pos < end:
                i = int(pos * SR)
                c = tile_click()
                x[i : i + len(c)] += c * rng.uniform(0.2, 0.6)
                pos += rng.uniform(0.008, 0.035)
            pos += 0.8
        else:
            i = int(pos * SR)
            c = tile_click()
            x[i : i + len(c)] += c * rng.uniform(0.6, 1.0)
            if rng.random() < 0.4:  # the tile goes down on the table
                j = i + int(rng.uniform(0.08, 0.16) * SR)
                c2 = tile_click()
                x[j : j + len(c2)] += c2 * 0.8
            pos += rng.uniform(0.6, 2.2)
    x = lowpass(lowpass(x, 1800), 1800) * 3.0
    x = reverb(x, room=0.6, decay=0.6)[: len(x)]
    save("Mahjong", x, 0.55, loop=True)


def tiles_close():
    dur = 3.0
    x = np.zeros(int(dur * SR))
    pos = 0.05
    while pos < 2.4:
        i = int(pos * SR)
        c = tile_click()
        x[i : i + len(c)] += c * rng.uniform(0.3, 1.0)
        pos += rng.uniform(0.006, 0.03)
    x = reverb(x, room=0.5, decay=0.8)[: len(x)]
    save("Tiles", x, 0.7)


def pump():
    dur = 6.0
    tt = t(dur)
    hum = sum(np.sin(2 * np.pi * 100 * k * tt + k) / k for k in range(1, 9))
    rattle = fft_band(rng.standard_normal(len(tt)), 300, 2500) * (0.5 + 0.5 * np.sin(2 * np.pi * 25 * tt))
    water = fft_band(rng.standard_normal(len(tt)), 80, 600) * 0.6
    save("Pump", hum * 0.3 + rattle * 0.25 + water, 0.5, loop=True)


def wind():
    dur = 14.0
    tt = t(dur)
    n = fft_band(rng.standard_normal(len(tt)), 60, 1400)
    gust = 0.35 + 0.65 * (0.5 + 0.5 * np.sin(2 * np.pi * tt / dur * 2 + np.sin(2 * np.pi * tt / dur * 3) * 1.5)) ** 2
    # tin sheets rattling in the gusts
    rattle = np.zeros(len(tt))
    for _ in range(40):
        i = int(rng.uniform(0, dur - 0.2) * SR)
        k = int(0.12 * SR)
        rattle[i : i + k] += fft_band(rng.standard_normal(k), 900, 4000) * np.exp(-np.arange(k) / (SR * 0.03))
    save("Wind", n * gust + rattle * 0.25 * gust, 0.5, loop=True)


def scooter():
    """A two-stroke scooter coming down the lane and gone."""
    dur = 6.5
    tt = t(dur)
    pass_t = 3.0
    dist = np.sqrt(((tt - pass_t) * 9.0) ** 2 + 6.0 ** 2)
    vel = np.gradient(dist) * SR
    dop = 343.0 / (343.0 + vel)
    f0 = (95 + 25 * np.clip((tt - 0.5) / 2.0, 0, 1)) * dop
    ph = 2 * np.pi * np.cumsum(f0) / SR
    eng = sum(np.sin(k * ph) / k ** 0.8 for k in range(1, 14))
    eng = np.tanh(eng * 1.8)
    eng += fft_band(rng.standard_normal(len(tt)), 300, 4000) * 0.25
    amp = 1.0 / (dist / 6.0) ** 1.4
    x = eng * amp
    x = lowpass(x, 3500)
    x = reverb(x, room=0.5, decay=1.4)[: len(x)]
    save("Scooter", x, 0.6)


def dog():
    dur = 4.0
    x = np.zeros(int(dur * SR))
    pos = 0.2
    for k in range(rng.integers(2, 4)):
        n = int(0.22 * SR)
        tt = np.arange(n) / SR
        f = 520 * (1 + 0.5 * np.exp(-tt * 25)) * rng.uniform(0.9, 1.1)
        ph = 2 * np.pi * np.cumsum(f) / SR
        src = np.sign(np.sin(ph)) * 0.6 + rng.standard_normal(n) * 0.4
        b = fft_band(src, 400, 2200) * np.exp(-tt * 14) * (1 - np.exp(-tt * 300))
        i = int(pos * SR)
        x[i : i + n] += b
        pos += rng.uniform(0.35, 0.6)
    x = lowpass(x, 1500)
    x = reverb(x, room=1.2, decay=2.0)[: len(x)]
    save("Dog", x, 0.5)


def knock():
    dur = 2.2
    x = np.zeros(int(dur * SR))
    for k, p in enumerate([0.1, 0.42, 0.74]):
        n = int(0.18 * SR)
        tt = np.arange(n) / SR
        th = np.sin(2 * np.pi * 95 * tt) * np.exp(-tt * 30) + fft_band(rng.standard_normal(n), 80, 900) * np.exp(-tt * 60) * 0.7
        i = int(p * SR)
        x[i : i + n] += th * (1.0 if k < 2 else 0.8)
    x = lowpass(x, 900)
    x = reverb(x, room=0.8, decay=0.9)[: len(x)]
    save("Knock", x, 0.85)


def flush():
    """An old high-pressure tank toilet: the flap goes, the rush off the rim, the bowl emptying with a
    gulp and its last gargle, then the tank filling thinly behind the wall."""
    dur = 9.6
    n = int(dur * SR)
    tt = np.arange(n) / SR
    s = lambda a, b: np.clip((tt - a) / (b - a), 0, 1) ** 2 * (3 - 2 * np.clip((tt - a) / (b - a), 0, 1))
    w = rng.standard_normal(n)
    slow = np.interp(tt, np.arange(0, dur + 0.05, 0.05), 1 + 0.35 * rng.standard_normal(len(np.arange(0, dur + 0.05, 0.05))))
    # the rush: wide at first, darker as the bowl fills
    rush = (fft_band(w, 180, 900) * 1.0 + fft_band(w, 900, 3200) * 0.55 * (1 - 0.6 * s(0.6, 2.4)) + fft_band(w, 3200, 8000) * 0.22 * (1 - s(0.5, 2.0)))
    x = rush * slow * s(0.10, 0.42) * (1 - s(2.3, 3.7))
    # bubbles: short sines whose pitch climbs, thick while it turns, single ones at the end
    def bubble(at, f, a, d):
        m = int(d * SR)
        i = int(at * SR)
        m = min(m, n - i)
        if m <= 8:
            return
        q = np.arange(m) / SR
        x[i:i + m] += a * np.sin(2 * np.pi * (f * q + f * 1.4 * q * q / d * 0.5)) * np.exp(-q / (d * 0.28)) * np.clip(q / 0.003, 0, 1)
    for _ in range(260):
        bubble(rng.uniform(0.3, 3.0), rng.uniform(260, 950), rng.uniform(0.04, 0.16), rng.uniform(0.03, 0.09))
    for k in range(17):                                  # the gulp and the gargle
        at = 2.35 + k * 0.085 + rng.uniform(-0.02, 0.02)
        bubble(at, rng.uniform(95, 190), 0.75 * (1 - k / 24.0), rng.uniform(0.09, 0.16))
    air = fft_band(rng.standard_normal(n), 250, 1400) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 11.5 * tt)))
    x += air * 0.5 * s(2.9, 3.1) * (1 - s(3.4, 4.0))
    # the tank filling, a thin hiss with a note in it that rises and shuts off
    fill = fft_band(rng.standard_normal(n), 1100, 5200) * 0.10 + fft_band(rng.standard_normal(n), 380, 620) * 0.10
    x += fill * s(1.4, 3.8) * (1 - s(8.2, 8.9))
    ph = 2 * np.pi * np.cumsum(620 + 240 * (tt / dur) ** 2) / SR
    x += 0.012 * np.sin(ph) * s(4.0, 6.0) * (1 - s(8.3, 8.8))
    # the flap at the start, the float valve at the end
    for at, f, a in ((0.02, 140, 0.9), (3.9, 110, 0.35), (8.75, 300, 0.12)):
        m = int(0.12 * SR)
        i = int(at * SR)
        q = np.arange(m) / SR
        x[i:i + m] += a * np.sin(2 * np.pi * f * q) * np.exp(-q * 45)
    x = reverb(x, room=0.9, decay=0.7)[:n]              # a small tiled room
    x[-int(0.3 * SR):] *= np.linspace(1, 0, int(0.3 * SR))
    save("Flush", x, 0.75)


def sewing():
    """Two runs on an old electric sewing machine heard through a wall: motor, needle bar, a stop."""
    dur = 7.0
    n = int(dur * SR)
    x = np.zeros(n)
    tt = np.arange(n) / SR
    speed = np.zeros(n)
    for a, b, v in ((0.2, 2.9, 15.0), (3.5, 4.1, 9.0), (4.5, 6.5, 17.0)):
        up = np.clip((tt - a) / 0.35, 0, 1) * np.clip((b - tt) / 0.22, 0, 1)
        speed = np.maximum(speed, v * up)
    ph = np.cumsum(speed) / SR
    for k in range(int(ph[-1])):
        i = int(np.searchsorted(ph, k + 0.5))
        m = int(0.045 * SR)
        if i + m >= n:
            break
        q = np.arange(m) / SR
        a = 0.75 + 0.25 * rng.random()
        x[i:i + m] += a * (np.sin(2 * np.pi * 210 * q) * np.exp(-q * 120) + fft_band(rng.standard_normal(m), 700, 3800) * np.exp(-q * 190) * 0.5)
        j = min(n - m, i + int(0.45 * SR / max(speed[i], 4.0)))
        x[j:j + m] += a * 0.55 * (np.sin(2 * np.pi * 330 * q) * np.exp(-q * 160) + fft_band(rng.standard_normal(m), 900, 4500) * np.exp(-q * 260) * 0.35)
    mot = np.cumsum(speed * 9.0) / SR
    x += (np.sin(2 * np.pi * mot) * 0.16 + np.sin(4 * np.pi * mot) * 0.10 + np.sin(14 * np.pi * mot) * 0.03) * (speed / 17.0)
    x = reverb(lowpass(x, 3200), room=0.8, decay=0.9)[:n]
    save("Sewing", x, 0.7)


def tin_rattle():
    """A gust under loose corrugated sheets: they lift, chatter on their nails, and moan."""
    dur = 4.6
    n = int(dur * SR)
    tt = np.arange(n) / SR
    env = np.clip(tt / 1.1, 0, 1) ** 2 * np.clip((dur - tt) / 1.7, 0, 1) ** 1.5
    x = fft_band(rng.standard_normal(n), 120, 700) * env * 0.25
    modes = [173, 262, 391, 548, 803, 1130, 1710, 2360]
    at = 0.5
    while at < dur - 0.7:
        i = int(at * SR)
        m = min(int(0.42 * SR), n - i)
        q = np.arange(m) / SR
        a = env[i] * rng.uniform(0.35, 1.0)
        hit = sum(np.sin(2 * np.pi * f * rng.uniform(0.985, 1.015) * q + rng.uniform(0, 6)) * np.exp(-q * (9 + f / 90.0)) / (1 + k * 0.45) for k, f in enumerate(modes))
        x[i:i + m] += a * (hit * 0.5 + fft_band(rng.standard_normal(m), 900, 6000) * np.exp(-q * 80) * 0.5)
        at += rng.uniform(0.045, 0.23) / (0.4 + env[i])
    f = 196 + 34 * np.sin(2 * np.pi * 0.33 * tt - 0.8)
    ph = 2 * np.pi * np.cumsum(f) / SR
    x += (np.sin(ph) + 0.4 * np.sin(2 * ph) + 0.18 * np.sin(3 * ph)) * env ** 2 * 0.28     # a voice, nearly
    x = reverb(x, room=0.5, decay=1.1)[:n]
    save("TinRattle", x, 0.75)


def hollow_knock():
    """Two knuckles on a thin wall with an empty room behind it: the room answers."""
    dur = 1.5
    n = int(dur * SR)
    x = np.zeros(n)
    for at in (0.03, 0.30):
        m = int(0.5 * SR)
        i = int(at * SR)
        q = np.arange(m) / SR
        x[i:i + m] += (np.sin(2 * np.pi * 118 * q) * np.exp(-q * 13) + 0.6 * np.sin(2 * np.pi * 187 * q) * np.exp(-q * 19)
                       + fft_band(rng.standard_normal(m), 200, 1600) * np.exp(-q * 95) * 0.7)
    x = reverb(x, room=1.3, decay=1.2)[:n]
    save("HollowKnock", x, 0.8)


def drop():
    """One drop into standing water: the little tick as it lands, then the bubble ringing upward."""
    for k in range(4):
        s = t(0.5)
        f = rng.uniform(820, 1250)
        x = np.sin(2 * np.pi * np.cumsum(f * (1 + 0.55 * s / 0.09 * (s < 0.09) + 0.55 * (s >= 0.09))) / SR) * np.exp(-s / rng.uniform(0.022, 0.04))
        x += 0.35 * np.sin(2 * np.pi * f * 2.7 * s) * np.exp(-s / 0.006)
        x = reverb(x, room=0.5, decay=0.7)[: int(0.8 * SR)]
        x *= np.linspace(1, 0, len(x)) ** 0.7
        save("Drop" + ("_%d" % k if k else ""), x, 0.6)


def squelch():
    """The walkie-talkie's key: a click, the noise of the open channel, cut off by the squelch.
    Six of them, none alike, since it is heard before and after every word the supervisor says."""
    for k in range(6):
        sec = rng.uniform(0.09, 0.34)
        s = t(sec)
        n = fft_band(rng.standard_normal(len(s)), 420, 3100)
        n /= np.abs(n).max()
        lumps = np.interp(s, np.linspace(0, sec, 7), rng.uniform(0.35, 1.0, 7))
        x = n * lumps * 0.5
        x += np.sin(2 * np.pi * rng.uniform(900, 1500) * s) * np.exp(-s / 0.004) * 0.8
        end = int(0.012 * SR)
        x[-end:] *= np.linspace(1, 0, end)
        x[: int(0.002 * SR)] *= np.linspace(0, 1, int(0.002 * SR))
        save("Squelch" + ("_%d" % k if k else ""), np.concatenate([x, np.zeros(int(0.02 * SR))]), 0.5)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    import sys
    only = sys.argv[1:]          # names to make, all of them when none is given
    for fn in (drip, fan_hum, tv_static, mahjong, tiles_close, pump, wind, scooter, dog, knock, flush, sewing, tin_rattle, hollow_knock, drop, squelch):
        if not only or fn.__name__ in only:
            fn()

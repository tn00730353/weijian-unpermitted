#!/usr/bin/env python3
"""Cloth for the beds and sofas -> assets/bedding/tex.

huabu, huabu_blue   the old Taiwanese printed cotton (花布): big peonies, leaves and plum blossom on
                    vermilion or indigo; drawn here, the project's own
stripe, check       plain bed linen, faded with washing
weave_nor           the thread of the cloth, for all of the above (Poly Haven cotton_jersey, CC0)
corduroy, leather, fleece   Poly Haven scans (CC0), fetched here: --fetch
"""
import json
import math
import os
import random
import sys
import urllib.request

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "bedding", "tex")
JERSEY = os.path.join(ROOT, "assets", "clothes", "tex", "cotton_jersey_")
N = 2048                 # pixels for 0.78 m: three repeats of the weave


def petal_shape(cx, cy, a, r0, r1, wid, lobes, rng):
    """A peony petal: narrow at the heart, a frilled outer edge."""
    pts = []
    for i in range(41):
        t = i / 40 * 2 - 1
        rr = r0 + (r1 - r0) * (1 - abs(t) ** 2.6) ** 0.5
        rr += (r1 - r0) * 0.05 * math.sin(t * math.pi * lobes + rng) * (1 - t * t)
        th = a + t * wid * (0.55 + 0.45 * (rr - r0) / (r1 - r0 + 1e-6))
        pts.append((cx + math.cos(th) * rr, cy + math.sin(th) * rr))
    pts.append((cx + math.cos(a) * r0 * 0.5, cy + math.sin(a) * r0 * 0.5))
    return pts


class Cloth:
    def __init__(self, ground):
        self.n = N
        self.im = np.zeros((N, N, 3), np.float32) + np.array(ground, np.float32)

    def shape(self, pts, inner, outer, c, r0, r1, edge=None, soft=0.6):
        """Fill a polygon, shaded from inner to outer by the distance from c; wraps at the borders."""
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        x0, x1, y0, y1 = int(min(xs)) - 4, int(max(xs)) + 5, int(min(ys)) - 4, int(max(ys)) + 5
        w, h = x1 - x0, y1 - y0
        m = Image.new("L", (w * 2, h * 2), 0)
        d = ImageDraw.Draw(m)
        q = [((x - x0) * 2, (y - y0) * 2) for x, y in pts]
        d.polygon(q, fill=255)
        a = np.asarray(m.resize((w, h), Image.BOX).filter(ImageFilter.GaussianBlur(soft)), np.float32)[..., None] / 255
        yy, xx = np.mgrid[y0:y1, x0:x1]
        t = np.clip((np.hypot(xx - c[0], yy - c[1]) - r0) / (r1 - r0 + 1e-6), 0, 1)[..., None]
        col = np.array(inner, np.float32) * (1 - t) + np.array(outer, np.float32) * t
        if edge is not None:
            e = Image.new("L", (w * 2, h * 2), 0)
            ImageDraw.Draw(e).line(q + [q[0]], fill=255, width=5, joint="curve")
            ea = np.asarray(e.resize((w, h), Image.BOX), np.float32)[..., None] / 255
            col = col * (1 - ea) + np.array(edge, np.float32) * ea
        iy = np.arange(y0, y1) % N
        ix = np.arange(x0, x1) % N
        sub = self.im[np.ix_(iy, ix)]
        self.im[np.ix_(iy, ix)] = sub * (1 - a) + col * a

    def leaf(self, x, y, a, ln, wd, dark, light):
        for sd, c in ((1, dark), (-1, light)):
            pts = []
            for i in range(21):
                t = i / 20
                off = wd * math.sin(math.pi * t ** 0.8) * (1 + 0.08 * math.sin(t * 25)) * sd
                bend = 0.12 * ln * math.sin(math.pi * t)
                pts.append((x + math.cos(a) * t * ln - math.sin(a) * (off + bend), y + math.sin(a) * t * ln + math.cos(a) * (off + bend)))
            for i in range(20, -1, -1):
                t = i / 20
                bend = 0.12 * ln * math.sin(math.pi * t)
                pts.append((x + math.cos(a) * t * ln - math.sin(a) * bend, y + math.sin(a) * t * ln + math.cos(a) * bend))
            self.shape(pts, c, [min(255, v * 1.25) for v in c], (x, y), 0, ln)

    def peony(self, x, y, R, deep, mid, pale, rng):
        for ring, (k, n) in enumerate([(1.0, 9), (0.86, 8), (0.7, 7), (0.54, 6), (0.38, 5)]):
            a0 = rng.random() * 6.28
            order = list(range(n))
            rng.shuffle(order)
            for i in order:
                a = a0 + i * 2 * math.pi / n + rng.uniform(-0.1, 0.1)
                r1 = R * k * rng.uniform(0.92, 1.06)
                self.shape(petal_shape(x, y, a, R * 0.05, r1, 2.0 * math.pi / n * 0.72, 3 + i % 2, rng.random() * 6),
                           deep, pale if ring < 3 else mid, (x, y), r1 * 0.25, r1, edge=[(p + 255) / 2 for p in pale])
        for i in range(26):
            a = rng.random() * 6.28
            r = R * 0.15 * math.sqrt(rng.random())
            self.dot(x + math.cos(a) * r, y + math.sin(a) * r, R * 0.022, (238, 190, 60))

    def dot(self, x, y, r, c):
        self.shape([(x + math.cos(t * 0.5236) * r, y + math.sin(t * 0.5236) * r) for t in range(12)], c, c, (x, y), 0, r)

    def plum(self, x, y, r, c, rng):
        a0 = rng.random() * 6.28
        for i in range(5):
            a = a0 + i * 1.2566
            px, py = x + math.cos(a) * r * 0.62, y + math.sin(a) * r * 0.62
            self.shape([(px + math.cos(t * 0.35) * r * 0.46, py + math.sin(t * 0.35) * r * 0.46) for t in range(18)],
                       [v * 0.72 for v in c], c, (x, y), 0, r, edge=(255, 250, 240))
        self.dot(x, y, r * 0.17, (240, 196, 70))
        for i in range(10):
            a = i * 0.628
            self.dot(x + math.cos(a) * r * 0.36, y + math.sin(a) * r * 0.36, r * 0.05, (240, 196, 70))


def finish(im, name, fade=0.17, seed=1):
    """The thread of the cloth and years of washing."""
    w = np.asarray(Image.open(JERSEY + "diff.jpg").convert("L").resize((N // 3 + 1, N // 3 + 1), Image.LANCZOS), np.float32)
    w = np.tile(w, (3, 3))[:N, :N]
    w = 1 + (w / w.mean() - 1) * 1.1
    rs = np.random.default_rng(seed)
    g = np.tile((rs.random((6, 6)) * 255).astype(np.uint8), (3, 3))
    blot = np.asarray(Image.fromarray(g).resize((N * 3, N * 3), Image.BICUBIC), np.float32)[N:2 * N, N:2 * N] / 255
    k = (fade + 0.10 * blot)[..., None]
    im = im * (1 - k) + np.array([214, 200, 180], np.float32) * k
    im = np.clip(im * w[..., None], 0, 255).astype(np.uint8)
    Image.fromarray(im).resize((1536, 1536), Image.LANCZOS).save(os.path.join(OUT, name + "_diff.jpg"), quality=90)


def huabu(name, ground, tones, green, seed):
    rng = random.Random(seed)
    c = Cloth(ground)
    spots = [(0.27, 0.27, 0.215), (0.78, 0.70, 0.225), (0.80, 0.20, 0.15), (0.26, 0.77, 0.16)]
    for x, y, r in spots:
        n = 7
        for i in range(n):
            a = i * 6.283 / n + rng.uniform(-0.25, 0.25)
            c.leaf((x + math.cos(a) * r * 0.75) * N, (y + math.sin(a) * r * 0.75) * N, a + rng.uniform(-0.4, 0.4),
                   r * N * rng.uniform(0.6, 0.85), r * N * 0.17, *green)
    for i in range(400):
        x, y = rng.random(), rng.random()
        ok = all(math.hypot((x - a + 0.5) % 1 - 0.5, (y - b + 0.5) % 1 - 0.5) > r + 0.05 for a, b, r in spots)
        if ok:
            r = rng.uniform(0.030, 0.045)
            c.plum(x * N, y * N, r * N, rng.choice([(250, 238, 225), (246, 214, 120), (248, 190, 195)]), rng)
            spots.append((x, y, r + 0.01))
    for (x, y, r), t in zip(spots[:4], tones):
        c.peony(x * N, y * N, r * N, *t, rng)
    finish(c.im, name, seed=seed)


def stripe():
    x = np.arange(N) / N
    im = np.zeros((N, N, 3), np.float32) + np.array([226, 218, 200], np.float32)
    for k in range(12):
        for off, w, col in ((0.0, 0.016, (132, 160, 176)), (0.030, 0.004, (196, 120, 118)), (0.042, 0.004, (132, 160, 176))):
            m = np.clip(1 - np.abs(((x - k / 12 - off) + 0.5) % 1 - 0.5) / w * 2 + 1, 0, 1)[None, :, None]
            im = im * (1 - m) + np.array(col, np.float32) * m
    finish(im, "stripe", seed=3)


def check():
    x = np.arange(N) / N
    def band(n, w, o):
        return (((x * n + o) % 1) < w).astype(np.float32)
    im = np.zeros((N, N, 3), np.float32) + np.array([66, 84, 120], np.float32)
    for n, w, o, col, k in ((6, 0.34, 0, (196, 200, 206), 0.55), (6, 0.05, 0.62, (170, 60, 56), 0.7), (6, 0.05, 0.78, (220, 196, 130), 0.55)):
        b = band(n, w, o)
        for m in (b[None, :, None], b[:, None, None]):
            im = im * (1 - m * k) + np.array(col, np.float32) * m * k
    finish(im, "check", seed=4)


def fetch():
    ua = {"User-Agent": "game-build"}
    for asset, name in (("ribbed_corduroy", "corduroy"), ("brown_leather", "leather"), ("polar_fleece", "fleece")):
        d = json.load(urllib.request.urlopen(urllib.request.Request("https://api.polyhaven.com/files/" + asset, headers=ua)))
        for key, suf in (("Diffuse", "diff"), ("nor_gl", "nor"), ("Rough", "rough")):
            u = d[key]["1k"]["jpg"]["url"]
            open(os.path.join(OUT, "%s_%s.jpg" % (name, suf)), "wb").write(urllib.request.urlopen(urllib.request.Request(u, headers=ua)).read())


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    if "--fetch" in sys.argv:
        fetch()
    nor = np.asarray(Image.open(JERSEY + "nor.jpg").convert("RGB").resize((512, 512), Image.LANCZOS))
    Image.fromarray(np.tile(nor, (3, 3, 1))).save(os.path.join(OUT, "weave_nor.jpg"), quality=90)
    pink = ((176, 22, 62), (232, 110, 140), (253, 226, 226))
    white = ((222, 96, 120), (248, 214, 214), (255, 248, 240))
    gold = ((206, 104, 24), (240, 176, 70), (254, 236, 190))
    huabu("huabu", (186, 20, 26), (pink, white, white, pink), ((18, 84, 62), (60, 140, 92)), 5)
    huabu("huabu_blue", (28, 48, 104), (white, pink, gold, white), ((22, 92, 88), (84, 156, 120)), 11)
    stripe()
    check()
    sys.path.insert(0, os.path.join(ROOT, "tools"))
    from fetch_assets import write_import
    for f in sorted(os.listdir(OUT)):
        if f.endswith(".jpg") and not os.path.exists(os.path.join(OUT, f + ".import")):
            write_import(os.path.join(OUT, f), "_nor" in f, hq=False)

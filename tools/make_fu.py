"""The 符 in the building, written the way they are written in Taiwan: 三清 (three hooks) at the
head, 勅令 with the last stroke of 令 swept right down round the body, 奉 and the name of whoever
is called on, the 符膽 (the coiled heart, done in one breath), what it is asked to do small on
either side, and the 符腳 with 罡 at the foot; vermilion on yellow paper, a square seal over it.
They follow the general layout only: no temple's own 符 is copied.

    python3 tools/make_fu.py FONT.ttf KAI.ttf   ->  textures/T_Fu_0..3.png, T_Fu_Line.png

FONT: Yuji Boku (Kinuta Font Factory, SIL Open Font License, github.com/google/fonts/ofl/yujiboku).
KAI: LXGW WenKai TC (SIL Open Font License), for the words Yuji Boku does not have (煞, 罡).
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from fontTools.ttLib import TTFont

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "textures")
W, H, K = 256, 742, 3        # drawn K times larger
FONT, KAI = sys.argv[1:3]
HAS = [set(TTFont(f).getBestCmap()) for f in (FONT, KAI)]

# who is called on (down the middle), what for (right, left), the coil, a word at the foot
KINDS = [
    ("奉太上老君", "鎮宅光明", "合家平安", "coil", "罡"),
    ("五雷", "驅邪", "押煞", "bolt", "罡"),
    ("玉皇", "六丁神將", "六甲神兵", "chain", "安"),
    ("普庵", "百無禁忌", "諸煞退避", "coil", "鎮"),
]


class Pad:
    def __init__(self, seed):
        self.im = Image.new("L", (W * K, H * K), 0)
        self.d = ImageDraw.Draw(self.im)
        self.r = np.random.default_rng(seed)

    def stroke(self, pts, w0, w1, belly=0.35):
        """One pull of the brush through pts (Catmull-Rom), thick where it is pressed."""
        p = np.array([pts[0]] + list(pts) + [pts[-1]], float) * K
        line = []
        for i in range(1, len(p) - 2):
            a, b, c, e = p[i - 1:i + 3]
            n = max(8, int(np.hypot(*(c - b)) / 2))
            for t in np.linspace(0, 1, n, endpoint=False):
                line.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - e) * t * t + (3 * b - a - 3 * c + e) * t ** 3))
        line.append(p[-1])
        n = len(line)
        wob = 0.0
        for i, q in enumerate(line):
            t = i / max(1, n - 1)
            wob = wob * 0.97 + self.r.normal(0, 0.012)
            w = (w0 + (w1 - w0) * t) * (1 + belly * math.sin(math.pi * min(1, t * 1.15)) + wob) * K / 2
            # a round brush held at a slant
            self.d.ellipse((q[0] - w, q[1] - w * 0.86, q[0] + w, q[1] + w * 0.86), fill=255)

    def word(self, t, cx, cy, size, sx=1.0, sy=1.0, turn=0.0):
        kai = ord(t) not in HAS[0]
        assert not kai or ord(t) in HAS[1], "no font writes " + t
        f = ImageFont.truetype(KAI if kai else FONT, int(size * K))
        w = max(1, int(size * K * (0.045 if kai else 0.012)))      # the thinner hand, pressed harder
        g = Image.new("L", (int(size * K * 1.5),) * 2, 0)
        ImageDraw.Draw(g).text((g.width / 2, g.height / 2), t, font=f, fill=255, anchor="mm", stroke_width=w, stroke_fill=255)
        g = g.resize((int(g.width * sx), int(g.height * sy)), Image.LANCZOS).rotate(turn, Image.BICUBIC)
        self.im.paste(255, (int(cx * K - g.width / 2), int(cy * K - g.height / 2)), g)


def write(kind, seed):
    who, right, left, heart, foot = KINDS[kind]
    p = Pad(seed)
    s = p.stroke
    # 三清: a dot and a hook, three times, the middle one highest
    for x, y in ((128, 22), (82, 34), (174, 34)):
        s([(x - 7, y - 8), (x - 1, y + 2), (x + 3, y + 14), (x - 3, y + 26), (x - 12, y + 24)], 7, 2.5)
    # 勅令
    p.word("勅", 128, 100, 92, 1.25, 0.86)
    p.word("令", 128, 172, 92, 1.5, 0.92)
    # the last stroke of 令 swept out and down either side of the whole body
    s([(70, 176), (44, 210), (27, 290), (24, 400), (29, 510), (40, 588), (62, 612)], 7.5, 3.5, .15)
    s([(186, 176), (212, 210), (229, 290), (232, 400), (227, 510), (216, 588), (194, 612)], 7.5, 3.5, .15)
    # whoever is called on, close together, run into one another
    n = len(who)
    size = 54 if n > 3 else 78
    top, bot = 226, 408
    step = (bot - top) / n
    for i, c in enumerate(who):
        p.word(c, 128, top + step * (i + .5), size, 1.25 if n > 3 else 1.35, step / size * 1.02)
    # what it is asked for, small, on either side
    for x, t in ((196, right), (60, left)):
        k = 176 / max(4, len(t))
        for i, c in enumerate(t):
            p.word(c, x, 262 + k * (i + .5) * (4 / max(4, len(t)) if len(t) > 3 else 1.6), 31)
    # 符膽
    if heart == "coil":
        pts = [(128, 412)]
        for i in range(74):
            a = -math.pi / 2 + i * 0.36
            r = 47 * (1 - i / 86)
            pts.append((128 + math.cos(a) * r * 1.2, 474 + math.sin(a) * r))
        s(pts, 7, 4.5, .1)
        s([(128, 470), (127, 520), (131, 575), (127, 618)], 8, 6)
    elif heart == "bolt":
        s([(96, 418), (164, 424), (88, 458), (172, 468), (84, 502), (174, 514), (92, 548), (150, 562), (128, 616)], 9, 5, .25)
        for y in (442, 488, 532):
            for x in (66, 190):
                s([(x - 6, y - 7), (x, y), (x + 4, y + 9)], 6, 3)
    else:
        pts = []
        for i in range(61):
            t = i / 60
            pts.append((128 + math.sin(t * math.pi * 8) * 44, 414 + t * 200 + math.cos(t * math.pi * 16) * 10))
        s(pts, 7, 5, .1)
        for y in (438, 488, 538, 588):
            s([(120, y), (134, y + 4)], 8, 5)
    # 符腳: 罡, and three strokes let down from it
    p.word(foot, 128, 640, 74, 1.4, .82)
    s([(80, 664), (70, 692), (52, 716), (36, 714)], 8, 2.5)
    s([(128, 672), (130, 700), (126, 726)], 8, 3.5)
    s([(176, 664), (186, 692), (204, 716), (222, 710)], 8, 2.5)
    return p.im


def dry(mask, seed):
    """The brush running out: streaks along the paper's grain."""
    r = np.random.default_rng(seed)
    g = r.normal(0, 1, (H, W))
    im = Image.fromarray(np.uint8(np.clip(128 + 60 * g, 0, 255))).filter(ImageFilter.GaussianBlur(1.1)).resize(mask.size, Image.BICUBIC)
    lo = Image.fromarray(np.uint8(r.uniform(0, 255, (22, 9)))).resize(mask.size, Image.BICUBIC)
    g = (np.asarray(im, float) - 128) / 25 + (np.asarray(lo, float) - 128) / 70
    a = np.asarray(mask, float) / 255
    return a * np.clip(1.12 - np.clip(g - 1.0, 0, 1) * 0.75, 0.25, 1)


def seal(d, x, y, n):
    """A square 朱印: seal-script-like bars, not a real temple's."""
    r = np.random.default_rng(40 + n)
    d.rectangle((x, y, x + n, y + n), outline=230, width=K * 2)
    c = n / 3
    for i in range(3):
        for j in range(3):
            x0, y0 = x + c * i + K * 3, y + c * j + K * 3
            w = c - K * 5
            for q in range(3):
                d.line((x0, y0 + q * w / 2, x0 + w, y0 + q * w / 2), fill=215, width=K)
            for q in range(3):
                if r.random() < .6:
                    d.line((x0 + q * w / 2, y0, x0 + q * w / 2, y0 + w), fill=215, width=K)


def main():
    for kind in range(len(KINDS)):
        r = np.random.default_rng(90 + kind)
        m = write(kind, 7 + kind)
        a = dry(m, kind)
        # 黃紙: long fibres, a fold across, darker and frayed at the rim
        fib = np.asarray(Image.fromarray(np.uint8(r.uniform(0, 255, (H // 7, W)))).resize((W * K, H * K), Image.BICUBIC), float) / 255 - .5
        blot = np.asarray(Image.fromarray(np.uint8(r.uniform(0, 255, (9, 4)))).resize((W * K, H * K), Image.BICUBIC), float) / 255 - .5
        v = 1 + fib * .09 + blot * .16
        yy, xx = np.mgrid[0:H * K, 0:W * K]
        rim = np.minimum(np.minimum(xx, W * K - xx), np.minimum(yy, H * K - yy)) / K
        v *= 1 - .22 * np.exp(-rim / 7)
        for f in (.33, .66):
            v *= 1 - .10 * np.exp(-np.abs(yy / (H * K) - f) * H / 1.4)
        col = np.stack([222 * v, 172 * v, 52 * v], -1)
        ink = np.array([158, 18, 12])
        col = col * (1 - a[..., None] * .93) + ink * a[..., None] * .93
        s = Image.new("L", (W * K, H * K), 0)
        seal(ImageDraw.Draw(s), 100 * K, 292 * K, 58 * K)
        s = np.asarray(s.rotate(3, center=(128 * K, 320 * K)), float) / 255 * np.clip(.75 + fib, .3, 1)
        col = col * (1 - s[..., None] * .7) + np.array([196, 34, 22]) * s[..., None] * .7
        im = Image.fromarray(np.uint8(np.clip(col, 0, 255))).resize((W, H), Image.LANCZOS)
        im.save(os.path.join(OUT, "T_Fu_%d.png" % kind))
        if kind == 0:
            line = Image.new("RGBA", (W, H), (255, 255, 255, 0))
            line.putalpha(Image.fromarray(np.uint8(np.clip(a * 255, 0, 255))).resize((W, H), Image.LANCZOS))
            line.save(os.path.join(OUT, "T_Fu_Line.png"))


main()

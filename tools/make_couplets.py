#!/usr/bin/env python3
"""春聯 as they are pasted up in Taiwan: a pair of strips (上聯 on the viewer's right, 下聯 on the
left), the 橫批 over the door read from right to left, and 斗方 for the leaf of the door; brush
writing in ink, or in gold beside an altar, on 萬年紅 paper flecked with gold. And the lettering and
carving of the 公媽牌 (the ancestors' tablet). The words are the old, common ones, nobody's own.

    python3 tools/make_couplets.py FONT.ttf [KAI.ttf]
        ->  textures/T_Chunlian_D.jpg, T_ChunlianOld_D.jpg, T_Tablet_D.jpg

FONT: Yuji Boku (Kinuta Font Factory, SIL Open Font License, github.com/google/fonts/ofl/yujiboku).
KAI: LXGW WenKai TC (SIL Open Font License): writes the 歷 of the tablet, which Yuji Boku draws the Japanese way.
Where each piece lies in the picture is written down again in scripts/chunlian.gd.
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "textures")
FONT = sys.argv[1]
KAI = sys.argv[2] if len(sys.argv) > 2 else FONT
from fontTools.ttLib import TTFont  # noqa: E402
HAS = TTFont(FONT).getBestCmap()
S = 2048
SW, SH_ = 168, 1160            # a strip
HW, HH = 680, 168              # a 橫批
DW = 340                       # a 斗方
# 上聯, 下聯, 橫批, gold writing?
PAIRS = [
    ("向陽門第春常在", "積善人家慶有餘", "五福臨門", False),
    ("一帆風順年年好", "萬事如意步步高", "吉星高照", False),
    ("春臨大地百花艷", "節至人間萬象新", "萬事如意", False),
    ("春滿人間歡樂地", "福臨宅第吉祥家", "萬象更新", False),
    ("佛力永扶家安宅吉", "祖宗長佑子孝孫賢", "佛光普照", True),
    ("祖德流芳思木本", "宗功浩大想水源", "祖德流芳", True),
]
FANG = [("春", False), ("福", False), ("滿", True), ("福", True)]

rnd = np.random.default_rng(66)


def cloud(w, h, blur):
    n = Image.fromarray(rnd.integers(0, 256, (max(2, h // 4), max(2, w // 4)), dtype=np.uint8)).resize((w, h), Image.BICUBIC)
    a = np.asarray(n.filter(ImageFilter.GaussianBlur(blur)), float)
    return (a - a.mean()) / (a.std() + 1e-6)


def paper(w, h):
    """Red paper: laid fibres, blotches, flecks of gold leaf."""
    a = np.zeros((h, w, 3)) + (172, 24, 18)
    a *= (1 + 0.035 * cloud(w, h, 14) + 0.02 * cloud(w, h, 2))[..., None]
    im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    for _ in range(w * h // 900):
        x, y, r = rnd.uniform(0, w), rnd.uniform(0, h), rnd.uniform(0.8, 3.2)
        an = rnd.uniform(0, 6.3)
        pts = [(x + r * math.cos(an + k) * rnd.uniform(0.5, 1.3), y + r * math.sin(an + k) * rnd.uniform(0.5, 1.3)) for k in (0, 1.6, 3.1, 4.7)]
        d.polygon(pts, fill=(int(rnd.uniform(186, 224)), int(rnd.uniform(134, 164)), 62))
    return im


def word(im, ch, cx, cy, size, gold, turn=0.0):
    assert ord(ch) in HAS, "the font cannot write " + ch
    k = 3
    n = int(size * 1.5) * k
    g = Image.new("L", (n, n), 0)
    f = ImageFont.truetype(FONT, int(size * k))
    ImageDraw.Draw(g).text((n / 2, n / 2), ch, font=f, fill=255, anchor="mm", stroke_width=int(size * k * 0.014), stroke_fill=255)
    g = g.rotate(turn + rnd.uniform(-1.2, 1.2), Image.BICUBIC)
    # 飛白: the brush running dry, streaks along the stroke at the edge of the ink
    dry = np.clip(1.35 + 0.42 * cloud(n, n, 5) + 0.25 * cloud(n, n, 1.2), 0.0, 1.0)
    g = Image.fromarray((np.asarray(g, float) * dry).astype(np.uint8)).resize((n // k, n // k), Image.LANCZOS)
    x, y = int(cx - g.width / 2), int(cy - g.height / 2)
    if gold:
        sh = Image.new("RGB", g.size, (70, 6, 4))
        im.paste(sh, (x + 2, y + 2), g.point(lambda v: int(v * 0.6)))
        a = np.zeros((g.height, g.width, 3)) + (214, 166, 74)
        a *= (1 + 0.07 * cloud(g.width, g.height, 6))[..., None]
        im.paste(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)), (x, y), g)
    else:
        im.paste(Image.new("RGB", g.size, (14, 10, 9)), (x, y), g.point(lambda v: int(v * 0.95)))


def border(im, m):
    d = ImageDraw.Draw(im)
    w, h = im.size
    d.rectangle([m, m, w - 1 - m, h - 1 - m], outline=(196, 146, 62), width=2)
    d.rectangle([m + 5, m + 5, w - 6 - m, h - 6 - m], outline=(150, 82, 34), width=1)


def strip(t, gold):
    im = paper(SW, SH_)
    border(im, 7)
    top, bot = 46.0, SH_ - 46.0
    step = (bot - top) / len(t)
    for i, ch in enumerate(t):
        word(im, ch, SW / 2 + rnd.uniform(-2, 2), top + step * (i + 0.5), min(126, step * 0.86), gold)
    return im


def banner(t, gold):
    im = paper(HW, HH)
    border(im, 7)
    step = (HW - 60) / 4
    for i, ch in enumerate(t):                    # from right to left
        word(im, ch, HW - 30 - step * (i + 0.5), HH / 2, 126, gold)
    return im


def fang(ch, gold):
    """The square as it is cut; it hangs on a corner, so the word is written across the diagonal."""
    im = paper(DW, DW)
    border(im, 9)
    word(im, ch, DW / 2, DW / 2, 218, gold, 45.0)
    return im


def aged(im):
    """Years on an outside wall: the red gone to a chalky pink, the ink grey, water run down it."""
    a = np.asarray(im, float)
    h, w = a.shape[:2]
    lum = a.mean(axis=2, keepdims=True)
    pale = np.array([186, 120, 104.0]) * (0.45 + 0.55 * np.clip(a[..., :1] / 172.0, 0, 1.25))
    k = np.clip(0.62 + 0.13 * cloud(w, h, 26), 0.3, 0.92)[..., None]
    out = a * (1 - k) + pale * k
    ink = np.clip((60 - lum) / 45, 0, 1)
    out = out * (1 - ink) + (out * 0.25 + np.array([58, 44, 42.0]) * 0.75) * ink
    st = np.asarray(Image.fromarray(np.clip(cloud(w, 8, 3) * 40 + 128, 0, 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), float) / 255
    out *= (0.8 + 0.34 * st)[..., None]
    # bare patches where the top layer peeled to the white of the paper
    peel = np.clip((cloud(w, h, 7) - 2.1) * 3, 0, 1)[..., None]
    out = out * (1 - peel) + np.array([196, 178, 160.0]) * peel
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def atlas():
    im = Image.new("RGB", (S, S), (150, 24, 18))
    for i, (up, down, over, gold) in enumerate(PAIRS):
        im.paste(strip(up, gold), (i * 2 * 170 + 1, 1))
        im.paste(strip(down, gold), (i * 2 * 170 + 171, 1))
        im.paste(banner(over, gold), ((i % 3) * 682 + 1, 1164 + (i // 3) * 170))
    for i, (ch, gold) in enumerate(FANG):
        im.paste(fang(ch, gold), (i * 342 + 1, 1506))
    im.save(os.path.join(OUT, "T_Chunlian_D.jpg"), quality=90)
    aged(im).save(os.path.join(OUT, "T_ChunlianOld_D.jpg"), quality=88)


# ---- 公媽牌 ----
TW, TH = 512, 1024


def relief(height, base, light=(-0.45, -0.62, 0.64), rough=3.2):
    """Colour a carved surface: lit from the upper left, the hollows dark with old smoke."""
    gy, gx = np.gradient(height)
    n = np.dstack([-gx * rough, -gy * rough, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    lit = np.clip(n @ np.array(light), 0, 1)
    low = np.asarray(Image.fromarray(np.clip(height * 20, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(7)), float) / 20
    hollow = np.clip((low - height) * 0.13, 0, 0.6)
    return base * (0.42 + 0.85 * lit)[..., None] * (1 - hollow)[..., None]


def scroll(d, cx, cy, r, turn, way, w):
    """A curl of cloud, the way they are cut on a tablet's frame."""
    pts = []
    for i in range(70):
        t = i / 69
        a = turn + way * t * 4.6
        q = r * (1 - 0.86 * t)
        pts.append((cx + q * math.cos(a), cy + q * math.sin(a)))
    for i, p in enumerate(pts):
        ww = w * (1 - 0.45 * i / 69)
        d.ellipse([p[0] - ww, p[1] - ww, p[0] + ww, p[1] + ww], fill=255)


# half the tablet's width at each height, both as parts of the picture (small_things.gd cuts the wood
# to the same line)
LINE = [(0.03, 0.0), (0.036, 0.07), (0.06, 0.125), (0.10, 0.16), (0.135, 0.22), (0.165, 0.31), (0.19, 0.39), (0.21, 0.445), (0.25, 0.475), (0.30, 0.49), (1.0, 0.49)]


def tablet():
    """The front of the tablet: the carved frame (sun and clouds over it, clouds down both sides,
    a lotus under), and the red panel with the words cut in and gilded."""
    k = 2
    m = Image.new("L", (TW * k, TH * k), 0)
    d = ImageDraw.Draw(m)
    px0, px1, py0, py1 = 118, 394, 236, 884        # the red panel
    # the sun on its clouds at the head
    cx = TW * k / 2
    d.ellipse([cx - 92, 96, cx + 92, 280], fill=255)
    d.ellipse([cx - 70, 118, cx + 70, 258], fill=150)
    d.ellipse([cx - 52, 136, cx + 52, 240], fill=225)
    for sx in (-1, 1):
        for x, y, r, t in ((150, 300, 62, 0.4), (238, 352, 58, 0.9), (330, 398, 54, 1.2), (404, 440, 40, 1.4), (118, 398, 40, 2.0), (236, 440, 30, 2.4)):
            a = t if sx > 0 else math.pi - t
            scroll(d, cx + sx * x, y, r, a, sx, 9)
        # clouds down the side posts, turning one way and the other
        for j in range(8):
            y = 540 + j * 164
            scroll(d, cx + sx * (392 + (10 if j % 2 else -10)), y, 56, (2.2 if j % 2 else -1.1) if sx > 0 else (0.9 if j % 2 else 4.2), sx * (1 if j % 2 else -1), 10)
            d.ellipse([cx + sx * 392 - 13, y + 69, cx + sx * 392 + 13, y + 95], fill=235)
    # the lotus it stands on
    for j in range(-4, 5):
        x = cx + j * 100
        d.pieslice([x - 62, 1812, x + 62, 2050], 180, 360, fill=230 - abs(j) * 6)
        d.arc([x - 40, 1846, x + 40, 2020], 180, 360, fill=120, width=8)
    h = np.asarray(m.resize((TW, TH), Image.LANCZOS).filter(ImageFilter.GaussianBlur(1.3)), float) / 255 * 10
    # mouldings round the panel and the rim
    dd = np.zeros((TH, TW))
    yy, xx = np.mgrid[0:TH, 0:TW]
    for (x0, x1, y0, y1, w, up) in ((px0 - 12, px1 + 12, py0 - 12, py1 + 12, 5.5, 9), (px0 - 3, px1 + 3, py0 - 3, py1 + 3, 2.5, 5)):
        e = np.maximum(np.maximum(x0 - xx, xx - x1), np.maximum(y0 - yy, yy - y1))
        dd = np.maximum(dd, up * np.exp(-(e / w) ** 2))
    h = np.maximum(h, dd)
    # a beaded rim along the line the wood is cut to
    half = np.interp(np.arange(TH) / TH, [p[0] for p in LINE], [p[1] for p in LINE]) * TW
    mask = (np.abs(xx - TW / 2) < half[:, None]).astype(np.uint8) * 255
    e = np.asarray(Image.fromarray(np.pad(mask, 20)).filter(ImageFilter.GaussianBlur(7)), float)[20:-20, 20:-20] / 255
    h = np.maximum(h, 8 * np.exp(-((e - 0.76) / 0.15) ** 2) * (mask > 0))
    gold = np.zeros((TH, TW, 3)) + (196, 140, 58)
    red = np.zeros((TH, TW, 3)) + (104, 15, 12)
    lay = np.clip((h - 1.2) / 1.6, 0, 1)[..., None]          # leaf on what stands up, lacquer between
    worn = np.clip(0.94 + 0.05 * cloud(TW, TH, 9), 0.6, 1)[..., None]
    out = relief(h, (red * (1 - lay) + gold * lay) * worn)
    inside = (xx > px0) & (xx < px1) & (yy > py0) & (yy < py1)
    lac = np.zeros((TH, TW, 3)) + (122, 14, 11)
    lac *= (1 + 0.05 * cloud(TW, TH, 20))[..., None]
    out[inside] = lac[inside]
    im = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))

    def cut(ch, x, y, size):
        assert ord(ch) in HAS, "the font cannot write " + ch
        g = Image.new("L", (int(size * 1.6) * 3,) * 2, 0)
        ImageDraw.Draw(g).text((g.width / 2,) * 2, ch, font=ImageFont.truetype(KAI if ch == "歷" else FONT, int(size * 3)), fill=255, anchor="mm", stroke_width=6 if ch == "歷" else 2, stroke_fill=255)
        g = g.resize((g.width // 3,) * 2, Image.LANCZOS)
        at = (int(x - g.width / 2), int(y - g.height / 2))
        im.paste(Image.new("RGB", g.size, (52, 5, 4)), (at[0] - 1, at[1] - 2), g)
        im.paste(Image.new("RGB", g.size, (222, 172, 78)), at, g)

    # counted 生老病死苦 round and round, the middle must end on 老 (7 or 12 words), the sides on 生 (6)
    mid = "歷代祖考妣神位"
    for i, ch in enumerate(mid):
        cut(ch, 256, 296 + i * 88, 76)
    # 右: when it was set up; 左: who keeps it (no family's name: it is nobody's in particular)
    for i, ch in enumerate("民國丁巳年置"):
        cut(ch, 352, 290 + i * 42, 34)
    for i, ch in enumerate("陽世子孫奉祀"):
        cut(ch, 160, 612 + i * 42, 34)
    im.save(os.path.join(OUT, "T_Tablet_D.jpg"), quality=92)


def brush():
    """The same brush for the couplets on the title and in the menu: only the characters they use."""
    from fontTools import subset
    o = subset.Options()
    o.name_IDs = [0, 13, 14]
    o.notdef_outline = True
    f = subset.load_font(FONT, o)
    sub = subset.Subsetter(o)
    sub.populate(text="".join("".join(p[:3]) for p in PAIRS) + "風調雨順國泰民安須知春福滿出入平安")
    sub.subset(f)
    for i, v in ((1, "Weijian Brush"), (2, "Regular"), (4, "Weijian Brush"), (6, "WeijianBrush-Regular")):
        f["name"].setName(v, i, 3, 1, 0x409)
    f.save(os.path.join(os.path.dirname(OUT), "fonts", "WeijianBrush.ttf"))


atlas()
tablet()
brush()

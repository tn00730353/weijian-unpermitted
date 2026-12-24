#!/usr/bin/env python3
"""The papers you can pick up and read: newspapers, magazine pages, posters, advertisements, forms.

Each belongs to its years: the papers of 民國六十五, 六十六 are set in lead, all in columns, black only;
a cram sheet is cut by hand on a stencil and mimeographed; 八十七 has colour and level headlines; the
posters after the earthquake are lettered with a marker; the builder's flyer is tonight's.

Every one is laid out here the way its kind is printed in Taiwan; publications, firms and people
are made up. What the 3.5F papers say about the Urban Renewal Act (都市更新條例) is what happened:
passed 87.10.22, in force 87.11.11 (62 articles); rebuilding after the 921 earthquake; the Shilin
demolition of 101.3.28; Interpretation No. 709 of 102.4.26; the full revision of 108.1.30 (88).

    python3 tools/make_papers.py FONTDIR [id ...]     -> textures/papers/ID.jpg and ID_s.jpg
FONTDIR holds NotoSerifTC, NotoSansTC (variable), Iansui-Regular and YujiBoku-Regular (all OFL).
"""
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "textures", "papers")
FD = sys.argv[1]
_fc = {}


def F(name, size):
    """serif / serifb / sans / sansb / black / hand / brush"""
    k = (name, size)
    if k not in _fc:
        f, w = {"serif": ("NotoSerifTC", 500), "serifb": ("NotoSerifTC", 900), "sans": ("NotoSansTC", 400), "sansb": ("NotoSansTC", 700),
                "black": ("NotoSansTC", 900), "hand": ("Iansui-Regular", 0), "brush": ("YujiBoku-Regular", 0)}[name]
        ft = ImageFont.truetype(os.path.join(FD, f + ".ttf"), size)
        if w:
            ft.set_variation_by_axes([w])
        _fc[k] = ft
    return _fc[k]


INK = (38, 35, 32)
RED = (176, 32, 28)
BLUE = (36, 52, 118)
PENCIL = (92, 90, 92)


class Page:
    def __init__(self, w, h, paper=(226, 217, 194), seed=1):
        self.w, self.h = w, h
        self.im = Image.new("RGB", (w, h), paper)
        self.d = ImageDraw.Draw(self.im)
        self.r = random.Random(seed)
        self.paper = paper

    def t(self, x, y, s, f="serif", z=30, c=INK, a="la", sp=0):
        if not sp:
            self.d.text((x, y), s, font=F(f, z), fill=c, anchor=a)
            return
        w = len(s) * z + (len(s) - 1) * sp
        x0 = x - (w / 2 if a[0] == "m" else w if a[0] == "r" else 0)
        for i, ch in enumerate(s):
            self.d.text((x0 + i * (z + sp) + z / 2, y), ch, font=F(f, z), fill=c, anchor="m" + a[1])

    def para(self, x, y, w, s, f="serif", z=28, lh=1.5, c=INK):
        for line in s.split("\n"):
            cur = ""
            for ch in line:
                if F(f, z).getlength(cur + ch) > w and ch not in "，。、；：！？」）":
                    self.t(x, y, cur, f, z, c)
                    y += z * lh
                    cur = ""
                cur += ch
            self.t(x, y, cur, f, z, c)
            y += z * lh
        return y

    def v(self, xr, y, h, s, f="serif", z=28, gap=1.45, c=INK, sp=1.06):
        """Vertical text: columns from xr leftward, each h tall. Returns the left end."""
        n = max(1, int(h // (z * sp)))
        x = xr - z / 2
        for line in s.split("\n"):
            k = 0
            for ch in line:
                if k >= n and ch not in "，。、；：」）":
                    x -= z * gap
                    k = 0
                self.vch(x, y + k * z * sp, ch, f, z, c)
                k += 1
            x -= z * gap
        return x + z * gap - z / 2

    def vch(self, x, y, ch, f, z, c):
        if ch in "，。、":
            self.d.text((x + z * 0.12, y - z * 0.5), ch, font=F(f, z), fill=c, anchor="lt" if False else "la")
        elif ch in "「」『』（）—…《》〈〉－":
            g = Image.new("L", (z * 2, z * 2), 0)
            ImageDraw.Draw(g).text((z, z), ch, font=F(f, z), fill=255, anchor="mm")
            g = g.rotate(-90)
            self.im.paste(Image.new("RGB", g.size, c), (int(x - z), int(y + z / 2 - z)), g)
        else:
            self.d.text((x, y + z / 2), ch, font=F(f, z), fill=c, anchor="mm")

    def hand(self, x, y, s, z=40, c=BLUE, f="hand", tilt=0.0, wob=4.0, lh=1.35, w=10 ** 6):
        """Written by hand: every character a little off."""
        x0 = x
        for ch in s:
            if ch == "\n" or x - x0 > w:
                x = x0
                y += z * lh
                if ch == "\n":
                    continue
            zz = int(z * self.r.uniform(0.93, 1.07))
            g = Image.new("L", (zz * 2, zz * 2), 0)
            ImageDraw.Draw(g).text((zz, zz), ch, font=F(f, zz), fill=235, anchor="mm")
            g = g.rotate(self.r.uniform(-wob, wob) + tilt, resample=Image.BICUBIC)
            yy = y - (x - x0) * math.tan(math.radians(tilt))
            self.im.paste(Image.new("RGB", g.size, c), (int(x + z / 2 - zz + self.r.uniform(-1, 1)), int(yy + z / 2 - zz + self.r.uniform(-2, 2))), g)
            x += z * (0.94 if ord(ch) > 255 else 0.58)
        return y + z * lh

    def rect(self, x0, y0, x1, y1, fill=None, out=None, w=2):
        self.d.rectangle([x0, y0, x1, y1], fill=fill, outline=out, width=w)

    def line(self, x0, y0, x1, y1, c=INK, w=2):
        self.d.line([(x0, y0), (x1, y1)], fill=c, width=w)

    def scrawl(self, pts, c=RED, w=7):
        q = []
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            n = max(2, int(math.hypot(x1 - x0, y1 - y0) / 14))
            for i in range(n):
                q.append((x0 + (x1 - x0) * i / n + self.r.uniform(-1.5, 1.5), y0 + (y1 - y0) * i / n + self.r.uniform(-1.5, 1.5)))
        q.append(pts[-1])
        self.d.line(q, fill=c, width=w, joint="curve")

    def ring(self, x, y, rx, ry, c=RED, w=8):
        a0 = self.r.uniform(-2.2, -1.6)
        self.scrawl([(x + rx * (1 + 0.05 * math.sin(i)) * math.cos(a0 + i * 0.22), y + ry * (1 + 0.012 * i / 6) * math.sin(a0 + i * 0.22)) for i in range(32)], c, w)

    def stamp(self, x, y, s, r=70, c=RED, square=False, z=30, tilt=-8):
        g = Image.new("L", (r * 3, r * 3), 0)
        d = ImageDraw.Draw(g)
        m = r * 1.5
        (d.rectangle if square else d.ellipse)([m - r, m - r * (0.5 if square == "wide" else 1), m + r, m + r * (0.5 if square == "wide" else 1)], outline=255, width=5)
        rows = s.split("\n")
        for i, t in enumerate(rows):
            d.text((m, m + (i - (len(rows) - 1) / 2) * z * 1.15), t, font=F("serifb", z), fill=255, anchor="mm")
        n = Image.effect_noise(g.size, 90).filter(ImageFilter.GaussianBlur(1.2)).point(lambda v: 255 if v > 104 else 60)
        g = ImageChops.multiply(g, n).rotate(tilt, resample=Image.BICUBIC).point(lambda v: int(v * 0.85))
        self.im.paste(Image.new("RGB", g.size, c), (int(x - m), int(y - m)), g)

    def photo(self, box, img, colour=False):
        x0, y0, x1, y1 = [int(q) for q in box]
        img = img.resize((x1 - x0, y1 - y0), Image.LANCZOS)
        if not colour:
            img = halftone(img.convert("L"), self.paper)
        self.im.paste(img, (x0, y0))
        self.rect(x0, y0, x1, y1, out=INK, w=2)

    def save(self, name, age=1.0, folds=(1, 1), stain=0, press=0.0):
        w, h = self.w, self.h
        im = self.im.filter(ImageFilter.GaussianBlur(0.45))
        a = np.asarray(im, np.float32)
        rs = np.random.default_rng(self.r.randint(0, 9999))
        if press:          # lead type and stencils: the ink takes unevenly and shows the paper through it
            pp = np.array(self.paper, np.float32)
            q = np.asarray(Image.fromarray((rs.random((h // 2, w // 2)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255
            b = np.asarray(Image.fromarray((rs.random((24, 18)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255
            m = np.clip(press * (0.10 + 0.55 * np.clip(q * 1.5 - 0.62, 0, 1) + 0.38 * np.clip(b - 0.45, 0, 1)), 0, 0.8)[..., None]
            a = a * (1 - m) + pp * m

        def smooth(n, amp):
            g = Image.fromarray((rs.random((n * h // w + 2, n + 2)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
            return (np.asarray(g, np.float32) / 255 - 0.5) * amp
        k = 1 + smooth(5, 0.16 * age) + smooth(30, 0.05 * age) + (rs.random((h, w)) - 0.5) * 0.05
        yy, xx = np.mgrid[0:h, 0:w]
        e = np.minimum(np.minimum(xx, w - xx), np.minimum(yy, h - yy)) / 60.0
        k *= 1 - 0.16 * age * np.exp(-e)
        for n, size, pos in ((folds[0], w, xx), (folds[1], h, yy)):
            for i in range(1, n + 1):
                f = pos - size * i / (n + 1) + 2.5 * np.sin((yy if size == w else xx) * 0.01)
                k *= 1 - 0.13 * np.exp(-(f / 5.0) ** 2) + 0.05 * np.exp(-((f - 9) / 9.0) ** 2)
        tint = np.array([1.0, 1 - 0.035 * age, 1 - 0.13 * age], np.float32)
        a = a * k[..., None] * tint
        for _ in range(stain):
            cx, cy, r = rs.uniform(0.1, 0.9) * w, rs.uniform(0.1, 0.9) * h, rs.uniform(50, 130)
            q = np.hypot(xx - cx, yy - cy) + r * 0.02 * np.sin(np.arctan2(yy - cy, xx - cx) * 2 + 1)
            s = 0.10 * (q < r) + 0.16 * np.exp(-((q - r) / 5.0) ** 2)
            a *= 1 - s[..., None] * np.array([0.6, 0.9, 1.3])
        im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
        im.save(os.path.join(OUT, name + ".jpg"), quality=83)
        im.resize((int(w * 512 / max(w, h)), int(h * 512 / max(w, h))), Image.LANCZOS).save(os.path.join(OUT, name + "_s.jpg"), quality=84)
        print(name, w, h, os.path.getsize(os.path.join(OUT, name + ".jpg")) // 1024, "KB")


def halftone(g, paper, cell=5):
    w, h = g.size
    a = np.asarray(g, np.float32) / 255
    yy, xx = np.mgrid[0:h, 0:w]
    u = (xx + yy) * math.pi / cell / 1.414
    v = (xx - yy) * math.pi / cell / 1.414
    s = (np.cos(u) * np.cos(v) + 1) / 2
    m = np.clip((a - s * 0.86 - 0.05) * 5 + 0.5, 0, 1)[..., None]
    m = m * 0.75 + a[..., None] * 0.25
    return Image.fromarray((np.array(paper, np.float32) * m + np.array(INK, np.float32) * (1 - m)).astype(np.uint8))


# ---------------- pictures ----------------

def grain(im, amt=0.10, blur=1.0, seed=1):
    a = np.asarray(im.convert("L").filter(ImageFilter.GaussianBlur(blur)), np.float32)
    rs = np.random.default_rng(seed)
    a = a * (1 + (rs.random(a.shape) - 0.5) * amt * 2)
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def pic_flats(w=700, h=480, seed=1, night=False, digger=False, extra=False):
    """An old four-storey walk-up with iron window cages and a tin roof on top."""
    r = random.Random(seed)
    sky = 40 if night else 205
    im = Image.new("L", (w, h), sky)
    d = ImageDraw.Draw(im)
    for y in range(h):
        d.line([(0, y), (w, y)], fill=int(sky - 40 * y / h if not night else 24 + 30 * y / h))
    x0, x1, y0 = int(w * 0.2), int(w * 0.78), int(h * 0.2)
    fh = (h * 0.92 - y0) / 4
    d.rectangle([0, h * 0.35, x0, h], fill=70)
    d.rectangle([x1, h * 0.28, w, h], fill=84)
    d.rectangle([x0, y0, x1, h * 0.92], fill=150 if not night else 74)
    for k in range(60):
        x, y = r.randint(x0, x1), r.randint(y0, int(h * 0.9))
        d.line([(x, y), (x + r.randint(-3, 3), y + r.randint(10, 60))], fill=118 if not night else 60, width=2)
    for f in range(4):
        y = y0 + f * fh
        d.line([(x0, y), (x1, y)], fill=96, width=4)
        for c in range(4):
            cw = (x1 - x0) / 4
            a, b = x0 + c * cw + cw * 0.14, x0 + (c + 1) * cw - cw * 0.14
            if f == 3:
                d.rectangle([a - 8, y + fh * 0.16, b + 8, y + fh], fill=58)
                for q in range(8):
                    d.line([(a - 8, y + fh * (0.2 + q * 0.1)), (b + 8, y + fh * (0.2 + q * 0.1))], fill=84)
                continue
            lit = night and (f, c) == (1, 2)
            d.rectangle([a, y + fh * 0.2, b, y + fh * 0.78], fill=230 if lit else 34)
            if lit:
                d.ellipse([(a + b) / 2 - 7, y + fh * 0.34, (a + b) / 2 + 7, y + fh * 0.34 + 16], fill=20)
                d.rectangle([(a + b) / 2 - 11, y + fh * 0.5, (a + b) / 2 + 11, y + fh * 0.78], fill=20)
            for q in range(9):
                xx = a + (b - a) * q / 8
                d.line([(xx, y + fh * 0.16), (xx, y + fh * 0.84)], fill=170 if not night else 96, width=2)
            for q in (0.16, 0.5, 0.84):
                d.line([(a, y + fh * q), (b, y + fh * q)], fill=170 if not night else 96, width=2)
    d.polygon([(x0 + 40, y0), (x0 + 60, y0 - h * 0.1), (x1 - 90, y0 - h * 0.12), (x1 - 60, y0)], fill=104)
    if extra:
        d.polygon([(x0 + 80, y0 - h * 0.1), (x0 + 96, y0 - h * 0.17), (x1 - 140, y0 - h * 0.18), (x1 - 120, y0 - h * 0.11)], fill=124)
    d.rectangle([0, h * 0.92, w, h], fill=60)
    if digger:
        d.polygon([(w * 0.02, h * 0.9), (w * 0.02, h * 0.72), (w * 0.2, h * 0.72), (w * 0.24, h * 0.9)], fill=24)
        d.line([(w * 0.16, h * 0.74), (w * 0.3, h * 0.38), (w * 0.48, h * 0.5)], fill=22, width=16)
        d.polygon([(w * 0.45, h * 0.47), (w * 0.54, h * 0.5), (w * 0.5, h * 0.62), (w * 0.43, h * 0.57)], fill=20)
        d.ellipse([w * 0.0, h * 0.86, w * 0.26, h * 0.99], fill=16)
        for k in range(160):
            x, y = r.gauss(w * 0.55, 60), r.gauss(h * 0.68, 50)
            q = r.randint(3, 16)
            d.polygon([(x, y), (x + q, y + q * 0.4), (x + q * 0.6, y + q), (x - q * 0.3, y + q * 0.7)], fill=r.randint(50, 180))
    return grain(im, 0.12, 1.2, seed)


def pic_typhoon(w=700, h=420):
    yy, xx = np.mgrid[0:h, 0:w]
    cx, cy = w * 0.5, h * 0.55
    dx, dy = xx - cx, (yy - cy) * 1.25
    r = np.hypot(dx, dy) + 1
    th = np.arctan2(dy, dx)
    a = 0.55 + 0.45 * np.sin(2 * th + np.log(r) * 4.4)
    a *= np.exp(-(r / (w * 0.36)) ** 2.2)
    a[r < 12] = 0
    rs = np.random.default_rng(3)
    cl = np.asarray(Image.fromarray((rs.random((40, 60)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255
    im = Image.fromarray(np.clip(46 + 200 * a * (0.55 + 0.7 * cl), 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    # the island's outline
    pts = [(0.60, 0.12), (0.635, 0.2), (0.62, 0.42), (0.585, 0.66), (0.555, 0.78), (0.54, 0.7), (0.52, 0.52), (0.535, 0.34), (0.57, 0.18)]
    d.line([(x * w, y * h) for x, y in pts + pts[:1]], fill=250, width=3)
    return grain(im, 0.10, 0.8, 4)


def pic_crowd(w=700, h=440, seed=2):
    """A line of helmets and shields before an old house, seen from behind and far off."""
    im = pic_flats(w, h, seed, digger=True).convert("L")
    d = ImageDraw.Draw(im)
    r = random.Random(seed)
    for row in range(4):
        y = h * (0.74 + row * 0.075)
        s = 9 + row * 4
        for k in range(46):
            x = k * w / 40 + r.uniform(-5, 5) + row * 7
            d.rectangle([x - s, y + s * 0.6, x + s, y + s * 4], fill=r.randint(18, 52))
            d.ellipse([x - s * 0.7, y - s * 0.7, x + s * 0.7, y + s * 0.8], fill=r.choice([26, 34, 150, 165]))
    return grain(im, 0.14, 1.3, seed)


def pic_quake(w=700, h=440):
    im = pic_flats(w, h, 8).convert("L").rotate(-13, resample=Image.BICUBIC, fillcolor=180)
    d = ImageDraw.Draw(im)
    r = random.Random(9)
    for k in range(420):
        x, y = r.uniform(0, w), h - abs(r.gauss(0, h * 0.13))
        q = r.randint(5, 30)
        d.polygon([(x, y), (x + q, y - q * 0.3), (x + q * 1.2, y + q * 0.6), (x + q * 0.2, y + q)], fill=r.randint(40, 190))
    return grain(im, 0.12, 1.2, 5)


# ---------------- the papers ----------------

def masthead(p, name, date, page, x1=None):
    """A vertical nameplate at the top right, the way Taiwanese papers had it."""
    w = p.w
    p.rect(w - 178, 40, w - 40, 470, out=INK, w=4)
    for i, ch in enumerate(name):
        p.d.text((w - 109, 108 + i * 98), ch, font=F("brush", 100), fill=INK, anchor="mm")
    p.rect(w - 178, 478, w - 40, 640, out=INK, w=2)
    p.v(w - 58, 488, 150, date, "serif", 21, 1.4)
    p.line(40, 34, w - 40, 34, w=5)
    p.t(44, 3, page, "sans", 19)


def small_ads(p, x, y, w, h, ads):
    n = len(ads)
    cw = w / n
    for i, (head, body) in enumerate(ads):
        a = x + i * cw
        p.rect(a, y, a + cw, y + h, out=INK, w=2)
        p.rect(a, y, a + cw, y + 46, fill=INK)
        p.t(a + cw / 2, y + 23, head, "black", 28, p.paper, "mm")
        p.v(a + cw - 12, y + 56, h - 62, body, "serif", 23, 1.32)


def news_typhoon():
    p = Page(1080, 1500, (222, 211, 184), 66)
    masthead(p, "南方晚報", "中華民國六十六年七月二十六日星期二　農曆六月十一", "第三版　地方新聞")
    p.v(886, 50, 630, "賽洛瑪橫掃高雄", "serifb", 84)
    p.v(786, 54, 600, "高壓鐵塔倒塌　全市大停電\n港區起重機吹倒", "serifb", 38, 1.3)
    p.v(672, 54, 600, "〔本報高雄訊〕颱風賽洛瑪昨日上午侵襲高雄，強風持續數小時，市區招牌、屋瓦滿天飛，路樹連根拔起。輸電鐵塔多座倒塌，全市停電，自來水也跟著停了。\n港區多座橋式起重機被風吹倒，碼頭作業全部停擺。搶修人員說，要恢復供電，恐怕還要好些日子。", "serif", 27)
    p.photo((60, 56, 400, 330), pic_typhoon(560, 450))
    p.t(230, 350, "賽洛瑪颱風昨日掠過高雄", "serif", 21, a="mm")
    p.rect(60, 384, 400, 650, out=INK, w=4)
    p.rect(68, 392, 392, 642, out=INK, w=1)
    p.v(384, 408, 230, "永泰新廈", "brush", 54)
    p.v(306, 408, 230, "僅餘一戶", "serifb", 40)
    p.v(246, 408, 230, "三樓之一　格局方正\n無對外門　價廉\n意者洽工地主任", "serif", 24, 1.7)
    p.line(60, 670, 1020, 670, w=3)
    p.v(1016, 690, 520, "永泰街新公寓　風中有人敲牆", "serifb", 50, 1.25)
    p.v(884, 700, 500, "〔本報訊〕苓雅區永泰街七十七號四層公寓，本月剛剛完工，住戶遷入不到半個月，就碰上颱風。住戶林老先生說，昨天風最大的時候，樓梯間一直有人在敲牆，三下、停一下，再三下。\n他以為有人被困住，拿著蠟燭下樓去看，只看到牆壁濕了一塊，像一個人的形狀。\n承造的營造廠表示，水泥還沒乾透，遇雨滲水，屬於正常現象，等天氣好就會乾。", "serif", 27)
    p.photo((60, 700, 400, 1010), pic_flats(500, 456, 77))
    p.v(396, 1026, 190, "永泰街七十七號昨日攝。四樓窗內人影經查該戶尚未售出。", "serif", 23, 1.4)
    p.line(60, 1236, 1020, 1236, w=3)
    small_ads(p, 60, 1250, 960, 210, [("徵小工", "永泰街工地收尾。日薪面議。膽大者優先。"), ("徵守夜", "同上工地。前三位皆做一晚。供宵夜。"), ("售冰塊", "停電不停冰。送到府。"), ("遺失", "男用膠鞋左腳一隻。盼還。家母囑要成雙下葬。")])
    p.save("typhoon", 1.3, (1, 2), 1, 0.75)


def news65():
    p = Page(1080, 1500, (220, 208, 180), 65)
    masthead(p, "南方晚報", "中華民國六十五年九月三日　星期五", "第三版　社會")
    p.v(886, 50, 648, "鷹架倒塌一死二傷", "serifb", 74)
    p.v(792, 54, 610, "永泰街新建公寓　綁鋼筋工人\n壓在樓梯間底下　灌漿照常趕工", "serifb", 37, 1.3)
    im = pic_flats(700, 480, 12).convert("L")
    d = ImageDraw.Draw(im)
    for k in range(26):
        d.line([(100 + k * 20, 60 + (k * 37) % 90), (160 + k * 17, 470)], fill=26, width=5)
        d.line([(80, 100 + k * 15), (640, 60 + k * 17)], fill=30, width=3 if k % 3 else 6)
    p.photo((60, 56, 500, 440), grain(im, 0.12, 1.0, 5))
    p.v(500, 456, 220, "倒塌的鷹架。遺體自樓梯間下方抬出。（本報記者攝）", "serif", 24, 1.4)
    p.v(676, 54, 640, "〔本報訊〕苓雅區永泰街一處四層樓公寓工地，昨日下午鷹架突然倒塌，一名綁鋼筋的工人被壓在剛灌好的樓梯間底下，送醫不治，另有兩人輕傷。", "serif", 28)
    p.line(60, 760, 1020, 760, w=2)
    p.v(1016, 780, 430, "工地主任表示，事發時正在趕工，預計明年完工交屋，樓梯間是承重的地方，不能停下來等。\n同鄉的工人說，死者再過半個月就要回鄉下結婚，喜餅都訂好了，身上帶著一雙要送給新娘的紅拖鞋。拖鞋只找到一隻。\n記者問起死者姓名，工地主任翻了名冊，說：「臨時工，沒有登記。」", "serif", 28)
    p.rect(60, 790, 420, 1200, out=INK, w=4)
    p.rect(69, 799, 411, 1191, out=INK, w=1)
    p.v(396, 830, 340, "永泰新廈", "brush", 76)
    p.v(298, 830, 340, "四層公寓　現正興建", "serifb", 31)
    p.v(244, 830, 340, "近市場、學校\n格局方正間間有窗\n磨石子樓梯百年不壞\n六十六年七月交屋", "serif", 27, 1.55)
    small_ads(p, 60, 1240, 960, 220, [("喜餅", "訂婚喜餅，兩斤起送。退訂恕不退款。"), ("尋屍", "高屏溪無名男屍一具。盼家屬認領。"), ("招工", "永泰街工地缺綁鋼筋工一名。即日上工。"), ("拜懺", "超度亡魂。無名者亦可。")])
    p.save("news65", 1.4, (1, 2), 1, 0.75)


def news105():
    p = Page(1080, 1500, (228, 222, 206), 105)
    p.rect(0, 0, 1080, 150, fill=(150, 30, 32))
    p.t(50, 76, "港都日報", "brush", 104, (250, 244, 230), "lm")
    p.t(1040, 50, "中華民國105年12月20日　星期二", "sansb", 26, (250, 244, 230), "rm")
    p.t(1040, 98, "A12　高雄綜合", "sansb", 34, (250, 244, 230), "rm")
    p.t(48, 176, "永泰街公寓稽查員離奇失蹤", "black", 78)
    p.t(48, 286, "市府：連日曠職　依規定辦理", "serifb", 46, RED)
    p.photo((48, 366, 700, 830), pic_flats(700, 480, 21, night=True, extra=True))
    p.t(48, 838, "失蹤當晚的永泰街77號。二樓亮燈的那一戶，早已無人居住。", "sans", 22)
    p.para(724, 370, 310, "〔本報訊〕市府一名違建稽查員，十八日晚間獨自前往苓雅區永泰街七十七號頂樓會勘後，失去聯繫。\n家屬表示，他當晚傳來最後一則訊息：「頂樓那間量起來怪怪的，差了十五公分。」", "serif", 28, 1.52)
    p.para(48, 890, 480, "警方調閱巷口監視器，只拍到他走進公寓，沒有拍到他出來。住戶均表示，當晚沒有聽到任何聲音。\n市府表示，該員已連續多日未到班，將依規定以曠職處理。\n記者詢問是誰派他去的，承辦科室翻了公文，說沒有這張派工單。", "serif", 28, 1.52)
    p.rect(552, 890, 1034, 1230, fill=(214, 206, 186))
    p.t(576, 910, "這棟樓的時間表", "black", 32)
    p.para(576, 962, 440, "65年　鷹架倒塌，一死二傷\n66年　完工交屋\n83年　首次遭檢舉違建\n87年　陽台外推，屋主拒簽\n96年　「那間本來就有。」\n105年　稽查員失蹤", "sansb", 27, 1.55)
    p.rect(48, 1262, 1034, 1452, out=RED, w=4)
    p.t(540, 1300, "你家也多了一間房嗎？", "black", 44, RED, "mm")
    p.t(540, 1362, "違建檢舉，請撥市民專線。檢舉人身分絕對保密。", "sansb", 28, a="mm")
    p.t(540, 1410, "（量測當日請勿獨自在場）", "sans", 26, a="mm")
    p.save("news105", 0.8, (1, 1))


def hearing():
    p = Page(1000, 1414, (238, 236, 228), 1)
    p.t(500, 78, "「永泰街77號更新單元」", "serifb", 40, a="mm")
    p.t(500, 134, "事業概要公聽會　開會通知單", "serifb", 44, a="mm")
    y = p.para(80, 190, 850, "受文者：永泰街七十七號各土地及合法建築物所有權人\n開會事由：說明更新單元範圍、辦理方式及住戶權益\n開會地點：永泰里活動中心二樓\n備註：不克出席者得以書面表示意見。未出席，不代表同意。", "serif", 29, 1.6)
    p.t(500, 456, "出　席　名　單", "serifb", 38, a="mm")
    rows = [("門牌", "所有權人", "簽名"), ("一樓", "林○○", "林"), ("二樓", "陳○○", "陳秀枝"), ("二樓之一", "許○○", "許"), ("三樓", "林○○", "林"),
            ("三樓之一", "（查無登記）", ""), ("四樓", "黃○○", "黃"), ("四樓之一", "黃○○", "代"), ("頂樓", "—", ""), ("　", "（未列戶）", "阿測")]
    for i, (a, b, c) in enumerate(rows):
        y = 490 + i * 78
        for x0, x1 in ((80, 270), (270, 560), (560, 920)):
            p.rect(x0, y, x1, y + 78, out=INK, w=2, fill=(224, 222, 212) if i == 0 else None)
        p.t(175, y + 39, a, "serif", 30, a="mm")
        p.t(415, y + 39, b, "serif", 30, a="mm")
        if i == 0:
            p.t(740, y + 39, c, "serif", 30, a="mm")
        elif c:
            p.hand(660 + p.r.randint(-10, 30), y + 12, c, 52, BLUE if i % 3 else INK)
    p.hand(600, 490 + 5 * 78 + 14, "在家，不方便", 42, (120, 40, 34))
    p.stamp(850, 1290, "永泰里\n辦公處", 74)
    p.t(80, 1300, "連署同意門檻：尚差一戶", "serifb", 32)
    p.para(80, 1346, 700, "最後一列的簽名，請本人確認筆跡。", "serif", 27, 1.4)
    p.save("hearing", 0.5, (0, 2))


def builder_ad(look=0):
    """The flyer of this year's builder: a night view that is only a drawing, gold on navy."""
    p = Page(1000, 1414, (20, 28, 48), 2)
    d = p.d
    for y in range(1414):
        t = min(1, y / 900)
        d.line([(0, y), (1000, y)], fill=(int(14 + 96 * t ** 2.4), int(22 + 54 * t ** 2.2), int(48 + 40 * t)))
    r = random.Random(4)
    for k in range(60):              # the city far off
        x = k * 18 + r.randint(-6, 6)
        h = r.randint(20, 120)
        d.rectangle([x, 960 - h, x + 22, 960], fill=(34, 38, 62))
        for q in range(h // 14):
            if r.random() < 0.4:
                d.rectangle([x + r.randint(2, 14), 964 - h + q * 14, x + r.randint(15, 18), 968 - h + q * 14], fill=(190, 150, 90))
    gold = (222, 188, 120)
    for i, (x, h, w) in enumerate([(210, 470, 150), (400, 600, 200), (640, 430, 160)]):
        y0 = 960 - h
        for k in range(w):           # glass that takes the last of the light
            t = k / w
            d.line([(x + k, y0), (x + k, 960)], fill=(int(44 + 50 * (1 - t)), int(56 + 50 * (1 - t)), int(88 + 44 * (1 - t))))
        d.polygon([(x + w, y0), (x + w + 34, y0 + 26), (x + w + 34, 960), (x + w, 960)], fill=(24, 30, 52))
        d.rectangle([x - 3, y0 - 10, x + w + 3, y0], fill=gold)
        nx = w // 34
        for yy in range(y0 + 16, 940, 30):
            d.rectangle([x, yy + 20, x + w, yy + 24], fill=(150, 140, 130))
            for j in range(nx):
                xx = x + 6 + j * (w - 8) / nx
                lit = r.random() < 0.55
                c = r.choice([(255, 220, 150), (250, 204, 126), (255, 236, 190)]) if lit else (40, 50, 80)
                d.rectangle([xx, yy, xx + 25, yy + 19], fill=c)
                if look and lit and r.random() < 0.9:      # looked at closely, there is someone in every lit window
                    d.ellipse([xx + 9, yy + 3, xx + 16, yy + 11], fill=(18, 14, 18))
                    d.rectangle([xx + 6, yy + 11, xx + 19, yy + 19], fill=(18, 14, 18))
    glow = Image.new("RGB", (1000, 1414), 0)
    ImageDraw.Draw(glow).rectangle([150, 880, 860, 990], fill=(120, 84, 36))
    p.im = ImageChops.add(p.im, glow.filter(ImageFilter.GaussianBlur(60)))
    p.d = d = ImageDraw.Draw(p.im)
    p.t(500, 66, "厝 邊 建 設", "serifb", 34, gold, "mm")
    p.line(350, 98, 650, 98, gold, 2)
    p.t(500, 186, "一坪換一坪", "serifb", 138, (250, 232, 196), "mm")
    p.t(500, 290, "老屋都更　原地成家", "serif", 46, gold, "mm", 6)
    p.t(984, 940, "3D示意圖，僅供參考", "sans", 18, (200, 200, 210), "rm")
    p.rect(0, 960, 1000, 1414, fill=(247, 244, 238))
    for i, (a, b) in enumerate([("0元", "免費鑑價"), ("90%", "住戶已同意"), ("1戶", "就差你")]):
        x = 170 + i * 330
        p.t(x, 1030, a, "black", 76, (150, 112, 48), "mm")
        p.t(x, 1096, b, "sansb", 32, (50, 48, 50), "mm")
        if i:
            p.line(x - 165, 1000, x - 165, 1112, (210, 200, 184), 2)
    p.line(60, 1140, 940, 1140, (210, 200, 184), 2)
    p.t(60, 1164, "永泰街專案", "sansb", 38, (36, 40, 60))
    p.t(60, 1222, "現場服務處：永泰街77號騎樓", "sans", 28, (60, 60, 66))
    p.para(60, 1276, 660, "※權利範圍以建照登載為準，未登載之房間恕不計入換算。\n※房間內若有人居住，請自行協調遷出；協調不成，本公司將連同房間一併保留。", "sans", 21, 1.55, (110, 108, 112))
    q = random.Random(18)            # something like a code to scan, and nothing it leads to
    for a in range(25):
        for b in range(25):
            corner = any(ca <= a < ca + 7 and cb <= b < cb + 7 for ca, cb in ((0, 0), (0, 18), (18, 0)))
            if corner:
                ca, cb = [(ca, cb) for ca, cb in ((0, 0), (0, 18), (18, 0)) if ca <= a < ca + 7 and cb <= b < cb + 7][0]
                m = max(abs(a - ca - 3), abs(b - cb - 3))
                on = m != 2
            else:
                on = q.random() < 0.48
            if on:
                d.rectangle([752 + a * 7.4, 1170 + b * 7.4, 752 + a * 7.4 + 7, 1170 + b * 7.4 + 7], fill=(24, 24, 30))
    p.t(844, 1376, "掃我預約", "sans", 22, (60, 60, 66), "mm")
    p.save("builder_ad_2" if look else "builder_ad", 0.25, (1, 1))


def missing():
    p = Page(1000, 1414, (240, 238, 232), 3)
    p.t(500, 110, "尋　人　啟　事", "black", 118, RED, "mm")
    p.rect(300, 200, 700, 700, fill=(206, 206, 202), out=INK, w=3)
    g = Image.new("L", (400, 500), 206)
    d = ImageDraw.Draw(g)
    d.ellipse([128, 90, 272, 280], fill=172)
    d.polygon([(40, 500), (70, 350), (160, 296), (240, 296), (330, 350), (360, 500)], fill=176)
    d.polygon([(110, 330), (150, 500), (110, 500), (74, 360)], fill=226)
    d.polygon([(290, 330), (250, 500), (290, 500), (326, 360)], fill=226)
    p.im.paste(g.filter(ImageFilter.GaussianBlur(9)).convert("RGB"), (300, 200))
    p.t(500, 724, "（照片洗了三次，都是這樣）", "sans", 24, PENCIL, "mm")
    p.para(90, 770, 830, "姓名：○○測（家人都叫他阿測）\n身分：市府違章建築稽查員\n最後身影：民國105年12月18日晚間，走進苓雅區永泰街七十七號\n特徵：螢光黃稽查背心（編號18），手上拿著測距儀和一張捲起來的建照圖", "sansb", 33, 1.5)
    p.hand(90, 1080, "他說量完最後一間就回來吃飯。", 54, INK)
    p.hand(90, 1156, "飯還在電鍋裡。", 54, INK)
    p.t(500, 1262, "仁人君子若有看到，請告訴他：回家了。", "black", 40, RED, "mm")
    p.hand(110, 1312, "我看過。每天晚上都在四樓，量同一面牆。", 40, BLUE, tilt=1.5)
    p.save("missing", 0.9, (0, 1), 1)


def doorman():
    p = Page(1000, 640, (250, 214, 40), 4)
    p.rect(14, 14, 986, 626, out=(180, 20, 16), w=12)
    p.t(500, 120, "代客找門", "black", 172, (180, 20, 16), "mm")
    p.t(500, 236, "開鎖．配鑰匙．２４小時", "black", 50, INK, "mm")
    p.t(500, 318, "門不見了？　房間多出來？", "black", 56, INK, "mm")
    p.t(500, 390, "免拆．免敲．找到為止", "black", 50, (180, 20, 16), "mm")
    p.t(500, 480, "０７─○○○─○○１８　阿義", "black", 60, INK, "mm")
    p.t(500, 556, "還沒找到之前，請不要敲牆。它會以為你要進來。", "sansb", 34, INK, "mm")
    p.save("doorman", 0.9, (0, 0))


def contact_book():
    p = Page(1400, 960, (236, 230, 208), 5)
    p.line(700, 0, 700, 960, (170, 160, 136), 4)
    grn = (70, 124, 96)
    data = [[("12月12日 一", "國語甲本第9課\n數學習作48、49", "許", "家豪說家裡來了一個哥哥，請問是親戚嗎？"), ("12月13日 二", "背第九課\n帶彩色筆", "許", "（家長）沒有。家裡只有他一個小孩。"), ("12月14日 三", "練習卷一張\n訂正", "許", "今天放學，是哥哥來接他回去的。")],
            [("12月15日 四", "國語乙本\n帶直笛", "", "哥哥站在走廊很久。鞋子都是濕的水泥，請提醒他先洗腳。"), ("12月16日 五", "週記：我的家人", "", "家豪的週記寫了四個人，畫了五個。"), ("12月18日 日", "量房間", "哥哥", "（今天沒有上課，這一欄不是老師寫的。）")]]
    for pg in range(2):
        x = 40 + pg * 700
        p.t(x + 310, 46, "家　庭　聯　絡　簿", "serifb", 34, grn, "mm")
        for r, (dt, hw, sg, note) in enumerate(data[pg]):
            y = 84 + r * 284
            p.rect(x, y, x + 620, y + 270, out=grn, w=3)
            p.line(x + 300, y, x + 300, y + 270, grn)
            p.line(x, y + 54, x + 620, y + 54, grn)
            p.line(x, y + 200, x + 300, y + 200, grn)
            p.t(x + 12, y + 10, dt, "serif", 28, grn)
            p.t(x + 312, y + 10, "老師的話／家長的話", "serif", 26, grn)
            p.t(x + 12, y + 218, "家長簽章", "serif", 26, grn)
            red = pg == 1 and r == 2
            p.hand(x + 18, y + 66, hw, 36, (110, 36, 30) if red else PENCIL, wob=8)
            if sg:
                p.hand(x + 150, y + 206, sg, 50, (110, 36, 30) if red else BLUE, wob=9 if red else 3)
            p.hand(x + 312, y + 66, note, 34, (110, 36, 30) if red else (BLUE if note.startswith("（家長") else RED), w=276, lh=1.3)
    p.save("contact_book", 0.7, (0, 0), 1)


def fan_ad():
    p = Page(1000, 1414, (236, 214, 164), 6)
    d = p.d
    d.rectangle([0, 0, 1000, 860], fill=(88, 156, 150))
    for k in range(24):
        a = k * math.pi / 12
        d.polygon([(500, 520), (500 + 900 * math.cos(a), 520 + 900 * math.sin(a)), (500 + 900 * math.cos(a + 0.13), 520 + 900 * math.sin(a + 0.13))], fill=(108, 176, 168))
    d.rectangle([0, 860, 1000, 1414], fill=(236, 214, 164))
    d.rectangle([486, 640, 514, 850], fill=(226, 220, 200))
    d.ellipse([360, 806, 640, 880], fill=(222, 96, 54), outline=(120, 40, 24), width=4)
    for k in range(3):
        a = k * 2.094 + 0.5
        d.polygon([(500 + 40 * math.cos(a - 0.6), 520 + 40 * math.sin(a - 0.6))] + [(500 + 200 * math.cos(a + q * 0.12 - 0.5), 520 + 200 * math.sin(a + q * 0.12 - 0.5)) for q in range(9)] + [(500 + 40 * math.cos(a + 0.6), 520 + 40 * math.sin(a + 0.6))], fill=(240, 234, 214))
    for q in range(30):
        a = q * math.pi / 15
        d.line([(500 + 48 * math.cos(a), 520 + 48 * math.sin(a)), (500 + 226 * math.cos(a), 520 + 226 * math.sin(a))], fill=(196, 206, 200), width=3)
    for r in (226, 150, 218):
        d.ellipse([500 - r, 520 - r, 500 + r, 520 + r], outline=(232, 236, 228), width=7 if r > 200 else 3)
    d.ellipse([450, 470, 550, 570], fill=(222, 96, 54), outline=(240, 234, 214), width=6)
    p.t(500, 520, "清風", "black", 38, (250, 240, 214), "mm")
    p.t(500, 116, "清風牌電扇", "black", 130, (250, 238, 206), "mm", 6)
    p.t(500, 214, "一台轉起來　全家都涼快", "serifb", 46, (250, 238, 206), "mm")
    p.t(60, 912, "三段風速．自動轉頭．保固一年", "black", 50, (150, 44, 26))
    p.t(60, 992, "使用注意", "black", 38, INK)
    p.para(60, 1044, 880, "一、請放在平穩的地方，離牆三十公分以上。\n二、睡覺時不要整夜對著人吹。\n三、請勿對空房間吹送。\n四、插頭未插而扇葉自行轉動時，請離開該房間，把門帶上。\n五、扇頭若固定朝向某一面牆，請勿扳回。", "serif", 33, 1.55)
    p.t(940, 1376, "《家庭良友》六十六年八月號　第41頁", "sans", 24, INK, "rm")
    p.save("fan_ad", 1.1, (0, 1))


def calendar(k=0):
    roc, year, wd, lunar, age, say = [("六十六", "丁巳　肖蛇", "日", "農曆十一月初八", 1.5, "今天量房子"), ("八十七", "戊寅　肖虎", "五", "農曆十月三十日", 1.1, "又來一個"), ("一〇五", "丙申　肖猴", "日", "農曆十一月二十日", 0.7, "他今天會來")][k]
    p = Page(900, 1260, (240, 234, 218), 7 + k)
    p.rect(0, 0, 900, 118, fill=(170, 28, 26))
    p.t(450, 60, "永泰米行　敬贈", "serifb", 52, (250, 236, 200), "mm")
    p.t(450, 172, "中華民國%s年　歲次%s" % (roc, year), "serifb", 36, RED, "mm")
    p.t(110, 270, "12", "black", 110, RED, "mm")
    p.t(110, 350, "月大", "serifb", 40, RED, "mm")
    p.t(790, 270, wd, "black", 110, RED, "mm")
    p.t(790, 350, "星期", "serifb", 40, RED, "mm")
    p.t(450, 560, "18", "black", 460, RED, "mm")
    p.t(450, 850, lunar, "serifb", 50, RED, "mm")
    p.line(60, 900, 840, 900, RED, 4)
    p.rect(60, 920, 440, 1170, out=RED, w=3)
    p.rect(460, 920, 840, 1170, out=RED, w=3)
    p.t(110, 976, "宜", "black", 60, RED, "mm")
    p.t(510, 976, "忌", "black", 60, INK, "mm")
    p.v(400, 936, 224, "祭祀　補垣塞穴\n嫁娶　入殮", "serifb", 34, 1.8, RED)
    p.v(800, 936, 224, "動土　拆卸\n丈量　開門", "serifb", 34, 1.8)
    p.ring(450, 570, 330, 230, (20, 24, 90), 10)
    p.hand(470, 1188, say, 62, (20, 24, 90), tilt=3)
    p.save("calendar_%d" % (k + 1), age, (0, 0))


def mahjong():
    p = Page(1000, 1200, (232, 226, 206), 8)
    for k in range(23):
        p.line(40, 90 + k * 50, 960, 90 + k * 50, (196, 200, 206))
    p.hand(60, 34, "六月十五　打到天亮", 46, INK)
    cols = ["阿土", "秀枝", "林伯", "他"]
    for i, c in enumerate(cols):
        p.hand(150 + i * 215, 112, c, 56, INK if i < 3 else (120, 30, 26))
    r = random.Random(4)
    tot = [0, 0, 0, 0]
    for k in range(12):
        lose = [r.choice([2, 3, 4, 5]) for _ in range(3)]
        for i in range(4):
            v = -lose[i] if i < 3 else sum(lose)
            tot[i] += v
            p.hand(160 + i * 215, 196 + k * 56, ("+" if v > 0 else "-") + str(abs(v)), 42, INK if i < 3 else (120, 30, 26))
        p.hand(56, 200 + k * 56, str(k + 1), 32, PENCIL)
    p.line(50, 878, 940, 878, INK, 4)
    for i in range(4):
        p.hand(156 + i * 215, 890, ("+" if tot[i] > 0 else "-") + str(abs(tot[i])), 54, INK if i < 3 else (120, 30, 26))
    p.hand(60, 972, "他每一把都胡，牌推倒，都是同一張：白板。", 40, INK)
    p.hand(60, 1034, "以後三缺一，不要對著樓梯間喊人。", 40, INK)
    p.hand(60, 1096, "真的會有人上來。", 40, (120, 30, 26))
    p.save("mahjong", 1.0, (1, 1), 2)


def piecework():
    p = Page(1000, 1300, (242, 226, 176), 9)
    b = (44, 70, 120)
    p.t(500, 70, "永順成衣廠　家庭代工單", "serifb", 52, b, "mm")
    p.t(70, 124, "代工戶：永泰街77號3樓之1", "serif", 32, b)
    p.t(930, 124, "民國六十八年三月", "serif", 32, b, "ra")
    xs = [70, 440, 560, 700, 930]
    rows = [("品　名", "件數", "工資", "備　註"), ("學生制服　卡其上衣", "200", "3元", ""), ("工作褲　車雙線", "120", "4元", "車線要直"), ("枕頭套", "80", "1元5", "花布自備"), ("女用洋裝　紅", "1", "免", "趕件"),
            ("壽衣　男", "1", "免", "不留線頭"), ("稽查背心　反光條", "1", "已付清", "肩45　胸96")]
    for i, row in enumerate(rows):
        y = 180 + i * 96
        for k in range(4):
            p.rect(xs[k], y, xs[k + 1], y + 96, out=b, w=2)
            if i == 0:
                p.t((xs[k] + xs[k + 1]) / 2, y + 48, row[k], "serifb", 32, b, "mm")
            elif row[k]:
                p.hand(xs[k] + 14, y + 26, row[k], 38 if k == 0 else 34, INK if i < 6 else (120, 30, 26), w=400)
    p.hand(80, 880, "背心的交貨日，老闆寫錯了吧？寫民國105年12月18日。", 38, INK, w=820)
    p.hand(80, 996, "我問他是誰要穿的，他說：到時候就會合身。", 38, INK, w=820)
    p.ring(816, 806, 130, 46, RED, 6)
    p.stamp(840, 1190, "驗　訖", 70, RED, "wide", 40)
    p.save("piecework", 1.0, (0, 1), 1)


def pattern():
    p = Page(1080, 1400, (236, 226, 204), 10)
    p.t(60, 40, "巧手裁縫", "brush", 104, (156, 40, 60))
    p.t(1020, 60, "六十七年春季號　附實物大紙型", "serif", 28, a="ra")
    p.t(1020, 104, "第12頁", "serif", 28, a="ra")
    p.line(60, 172, 1020, 172, (156, 40, 60), 5)
    p.t(60, 190, "自己做的嫁衣，一輩子穿一次", "serifb", 52)
    d = p.d
    c = (156, 40, 60)
    def poly(pts, name, x, y):
        q = [(x + a, y + b) for a, b in pts]
        d.line(q + q[:1], fill=INK, width=4)
        cx, cy = sum(a for a, _ in q) / len(q), sum(b for _, b in q) / len(q)
        in_ = [(cx + (a - cx) * 0.93, cy + (b - cy) * 0.95) for a, b in q]
        for (x0, y0), (x1, y1) in zip(in_, in_[1:] + in_[:1]):
            n = int(math.hypot(x1 - x0, y1 - y0) / 16) + 1
            for k in range(0, n, 2):
                d.line([(x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n), (x0 + (x1 - x0) * min(1, (k + 1) / n), y0 + (y1 - y0) * min(1, (k + 1) / n))], fill=c, width=2)
        ln = min(90, (max(b for _, b in q) - min(b for _, b in q)) * 0.3)
        d.line([(cx, cy - ln + (24 if ln < 90 else 0)), (cx, cy + ln)], fill=INK, width=2)
        p.t(cx, cy - (116 if ln == 90 else 10), name, "serifb", 32, a="mm")
    body = [(60, 0), (110, 30), (190, 24), (230, 60), (200, 170), (206, 280), (270, 620), (0, 620), (0, 60)]
    poly(body, "前片", 90, 290)
    poly([(270 - a, b) for a, b in body], "後片", 420, 290)
    poly([(0, 90), (110, 0), (220, 90), (190, 430), (30, 430)], "袖", 770, 290)
    poly([(0, 0), (240, 0), (240, 90), (0, 90)], "領", 760, 790)
    p.scrawl([(764, 786), (880, 800), (996, 782), (1016, 740), (990, 700)], RED, 5)
    p.hand(772, 890, "領口多留一圈紅線", 30, RED)
    p.para(60, 960, 560, "材料：紅緞六尺、裡布五尺、暗釦八副。\n裁法：前片取雙，摺線對齊布邊。\n車縫：領口先滾邊，袖山縮縫後接上。\n下襬放長一寸，走路時才不會露出腳。", "serif", 30, 1.55)
    p.rect(650, 960, 1020, 1220, out=c, w=3)
    p.t(835, 990, "量身尺寸", "serifb", 32, c, "mm")
    p.para(676, 1020, 330, "肩寬＿＿　胸圍＿＿\n腰圍＿＿　裙長＿＿", "serif", 30, 2.0)
    p.hand(60, 1230, "新娘的尺寸不用量，我記得。", 42, BLUE)
    p.hand(60, 1292, "新郎的還要再等等。肩45、胸96。這次一定剛剛好。", 42, BLUE)
    p.save("pattern", 1.0, (0, 1))


def rent():
    p = Page(900, 1260, (200, 40, 32), 11)
    p.t(450, 140, "雅房招租", "brush", 190, INK, "mm")
    p.para(70, 270, 780, "永泰街七十七號四樓\n限單身　水電外加\n月租八百元\n無窗　已有人住", "brush", 52, 1.5, INK)
    p.para(70, 610, 780, "一、已有人住，搬進來不用打招呼。\n二、不可敲牆。\n三、晚上聽到搬椅子的聲音，不用去看。\n四、房間若比你搬進來那天小，屬正常。\n　　若變大，請告知房東。", "hand", 38, 1.55, INK)
    for k in range(9):
        x = k * 100
        if k == 6:
            p.rect(x + 3, 970, x + 97, 1260, fill=(206, 48, 40))
            p.v(x + 78, 990, 260, "四樓雅房", "hand", 34, 1.2)
            p.v(x + 42, 990, 260, "洽房東", "hand", 34, 1.2)
        else:
            j = p.r.randint(960, 1010)
            p.rect(x, j, x + 100, 1260, fill=(190, 178, 150))
        p.line(x, 960, x, 1260, (90, 20, 16), 3)
    p.save("rent", 0.7, (0, 0))


def exam():
    """A cram sheet cut by hand on a stencil and run off on the school's mimeograph."""
    ink = (52, 50, 104)
    p = Page(1000, 1400, (232, 226, 208), 12)
    p.hand(150, 40, "大學聯考　數學總複習　講義十八", 50, ink, wob=1.2)
    p.scrawl([(60, 106), (940, 104)], ink, 4)
    p.hand(60, 124, "七、如圖，長方形房間ABCD，長580公分，寬350公分。", 36, ink, wob=1.5)
    p.hand(60, 178, "今由房內量得長為420公分，問：短少之160公分，", 36, ink, wob=1.5)
    p.hand(60, 232, "位於何處？", 36, ink, wob=1.5)
    d = p.d
    p.scrawl([(150, 306), (850, 302), (852, 682), (148, 684), (150, 306)], ink, 5)
    p.scrawl([(656, 304), (658, 682)], ink, 4)
    for (x, y), s in zip([(106, 262), (870, 262), (870, 682), (106, 682)], "ABCD"):
        p.hand(x, y, s, 44, ink, wob=2)
    p.hand(370, 694, "420", 40, ink, wob=2)
    p.hand(724, 694, "160", 40, ink, wob=2)
    p.hand(60, 760, "(A)牆內　(B)牆外　(C)圖上沒有　(D)以上皆是", 38, ink, wob=1.5)
    p.hand(690, 420, "？", 110, RED)
    p.hand(70, 834, "解：設門在x。", 42, BLUE)
    p.hand(70, 894, "因為每次回來x都不一樣，", 42, BLUE)
    p.hand(70, 954, "所以無解。", 42, BLUE)
    p.scrawl([(60, 984), (280, 976)], RED, 6)
    p.hand(300, 954, "門在我後面。", 42, RED)
    r = p.r
    for k in range(11):                    # the same door, drawn over and over
        s = 0.45 + k * 0.1
        x, y = 90 + (k * 173) % 760, 1040 + (k * 61) % 170
        w, h = 60 * s, 130 * s
        for _ in range(3):
            j = lambda: r.uniform(-3, 3)
            d.line([(x + j(), y + h + j()), (x + j(), y + j()), (x + w + j(), y + j()), (x + w + j(), y + h + j())], fill=PENCIL, width=3)
        d.ellipse([x + w * 0.76, y + h * 0.5, x + w * 0.9, y + h * 0.5 + w * 0.14], fill=PENCIL)
    for _ in range(500):                   # specks from the stencil
        x, y = r.uniform(0, 1000), r.uniform(0, 1400)
        d.ellipse([x, y, x + r.choice([1, 1, 2, 3]), y + r.choice([1, 2, 2])], fill=ink)
    p.save("exam", 0.9, (0, 1), 1, 0.9)


def law87():
    p = Page(1080, 1500, (224, 215, 190), 87)
    masthead(p, "港都日報", "中華民國八十七年十月二十三日星期五", "第一版　要聞")
    p.t(56, 56, "都市更新條例", "black", 128)
    p.t(56, 206, "立法院昨三讀通過", "serifb", 76)
    p.t(56, 312, "全文六十二條　老舊社區重建有了專法", "serifb", 40, RED)
    p.photo((56, 384, 640, 790), pic_flats(700, 486, 31))
    p.t(56, 798, "市區隨處可見的老公寓，未來可依新法整建、維護或重建。", "sans", 21)
    p.v(870, 384, 440, "〔本報台北訊〕立法院昨天三讀通過「都市更新條例」，將更新方式分成重建、整建、維護三種，並訂有容積獎勵與稅捐減免，鼓勵民間投入。", "serif", 28)
    p.line(56, 846, 1024, 846, w=3)
    p.v(1020, 866, 360, "多數人同意就可以做，不同意的人怎麼辦？", "serifb", 44, 1.25)
    p.v(842, 872, 360, "新法規定，土地及合法建築物所有權人的同意，達到法定的人數與面積比例，更新事業就可以報核實施。\n換句話說，沒有同意的住戶，房子也會一起更新。支持者認為，這樣才不會因為一兩戶停擺；也有學者提醒，少數住戶的居住權利，需要更周全的程序保障。\n條例待總統公布後施行。", "serif", 27)
    p.rect(56, 866, 330, 1220, fill=(208, 198, 170))
    p.t(193, 896, "地方反應", "black", 32, a="mm")
    p.para(76, 926, 240, "永泰街七十七號住戶昨開會，七戶都說贊成。\n記者請教第八戶。眾人說：「不用問，他不會搬。」", "serif", 26, 1.5)
    small_ads(p, 56, 1256, 968, 206, [("收購老屋", "屋況不拘。內有人居住者另議。"), ("泥水", "砌牆、封門、堵洞。夜間亦可。"), ("命理", "搬家擇日。多出來的房間勿入。"), ("徵代書", "熟建照圖者佳。")])
    p.save("law87", 1.1, (1, 2), 1)


def quake_poster():
    """Lettered by the volunteers with a flat marker on a half sheet, a news photograph pasted on."""
    p = Page(1000, 1414, (238, 232, 212), 921)
    red, blu = (178, 34, 30), (30, 52, 120)
    p.hand(60, 56, "九二一", 180, red, "brush", wob=2)
    p.hand(600, 80, "把家", 178, INK, "brush", wob=2)
    p.hand(270, 270, "蓋回來", 200, INK, "brush", wob=2)
    p.scrawl([(70, 496), (930, 488)], red, 12)
    p.photo((560, 520, 930, 780), pic_quake(560, 394))
    for x in (552, 880):
        p.d.polygon([(x, 512), (x + 60, 508), (x + 62, 534), (x + 2, 538)], fill=(214, 200, 150))
    p.hand(70, 530, "八十八年九月二十一日", 46, blu, wob=2)
    p.hand(70, 600, "凌晨一時四十七分", 46, blu, wob=2)
    p.hand(70, 690, "住戶說明會", 84, red, wob=2)
    y = 818
    for a, c in (("●大樓倒了，土地是大家的，要大家一起決定。", INK), ("●受災集合住宅，可以依「都市更新」的方式", INK), ("　辦理重建。", INK), ("●重建暫行條例，八十九年二月三日公布施行。", INK), ("●請帶：權狀、身分證、印章。", blu)):
        p.hand(60, y, a, 44, c, wob=1.8)
        y += 62
    p.hand(110, 1138, "一戶都不能少", 134, red, wob=2)
    p.t(920, 1306, "重建志工隊　張貼", "serifb", 28, a="rm")
    p.hand(80, 1336, "我們這棟沒倒。地震那天，它自己多長了一間。", 38, BLUE, tilt=0.6)
    p.save("quake_poster", 0.9, (1, 1), 1)


def wenlin():
    p = Page(1080, 1500, (228, 223, 208), 101)
    p.rect(0, 0, 1080, 140, fill=(28, 52, 96))
    p.t(48, 72, "港都日報", "brush", 100, (250, 246, 234), "lm")
    p.t(1040, 48, "中華民國101年3月29日　星期四", "sansb", 26, (250, 246, 234), "rm")
    p.t(1040, 94, "A3　焦點", "sansb", 34, (250, 246, 234), "rm")
    p.t(48, 162, "士林文林苑　強制拆除", "black", 92)
    p.t(48, 286, "近千警力進駐　聲援民眾遭抬離　兩戶民宅夷為平地", "serifb", 38, RED)
    p.photo((48, 356, 1032, 820), pic_crowd(984, 464))
    p.t(48, 828, "怪手昨天上午開進現場。（示意圖）", "sans", 22)
    p.para(48, 880, 480, "〔綜合報導〕台北市士林「文林苑」都更案，不同意參加更新的住戶不願搬遷，北市府昨天依都市更新條例，代為執行拆除。\n數百名學生與民眾前一晚就到現場守夜，手勾著手坐在屋內屋外，清晨起被警方陸續抬離。", "serif", 28, 1.55)
    p.para(552, 880, 480, "住戶說，祖先在這裡住了一百多年，從來沒有說過要參加。建商說，其他同意戶已搬離多年，等著回家。\n「多數人同意，可以拆掉少數人的家嗎？」這個問題，讓都更條例再度受到檢討。", "serif", 28, 1.55)
    p.rect(48, 1250, 1032, 1450, fill=(214, 208, 190))
    p.t(74, 1268, "都更小辭典｜代為拆除", "black", 34)
    p.para(74, 1320, 930, "更新範圍內應拆除的房屋，所有權人不拆，實施者得請求主管機關代為拆除。當時的條例規定，主管機關有代為拆除的義務。", "sans", 28, 1.5)
    p.hand(560, 1172, "今天拆別人，明天拆誰？", 44, (150, 24, 20), tilt=3)
    p.save("wenlin", 0.7, (1, 1))


def j709():
    p = Page(1080, 1400, (232, 226, 208), 709)
    p.rect(40, 40, 330, 210, fill=RED)
    p.t(185, 124, "號外", "black", 124, (250, 244, 226), "mm")
    p.t(360, 60, "港都日報", "brush", 84)
    p.t(360, 160, "中華民國102年4月26日　隨報附送", "serif", 30)
    p.t(540, 306, "都更條例部分違憲", "black", 118, a="mm")
    p.t(540, 414, "大法官釋字第七〇九號解釋今日公布", "serifb", 48, RED, "mm")
    p.line(40, 466, 1040, 466, w=4)
    p.para(56, 490, 970, "司法院大法官今天作成解釋，認為都市更新條例關於「事業概要」及「事業計畫」核准的部分規定，不符合憲法要求的正當行政程序，自解釋公布日起一年內檢討修正，逾期未完成者，失其效力。", "serif", 34, 1.6)
    for i, (h, s) in enumerate([("一", "沒有要求主管機關設適當組織來審議"), ("二", "沒有確保利害關係人能知悉資訊、適時表示意見"), ("三", "核定前，沒有規定以公開方式舉辦聽證")]):
        y = 790 + i * 116
        p.d.ellipse([60, y, 150, y + 90], fill=RED)
        p.t(105, y + 45, h, "black", 50, (250, 244, 226), "mm")
        p.t(180, y + 45, s, "sansb", 38, a="lm")
    p.line(40, 1150, 1040, 1150, w=2)
    p.para(56, 1168, 970, "本報記者電詢永泰街七十七號住戶。接電話的人說：「我們這裡，每一戶都有問過。有一戶是隔著牆問的。」", "serif", 32, 1.55)
    p.hand(300, 1318, "他有說話的權利。所以他一直在說。", 44, BLUE)
    p.save("j709", 0.8, (1, 1))


def amend():
    p = Page(1000, 1414, (236, 240, 232), 108)
    d = p.d
    d.rectangle([0, 0, 1000, 330], fill=(24, 116, 110))
    d.polygon([(0, 330), (1000, 330), (1000, 390)], fill=(24, 116, 110))
    p.t(500, 100, "都市更新條例", "black", 104, (250, 250, 240), "mm")
    p.t(500, 214, "全文修正　新制上路", "black", 72, (252, 220, 110), "mm")
    p.t(500, 290, "民國108年1月30日公布　共八十八條", "sansb", 34, (250, 250, 240), "mm")
    items = [("講清楚", "資訊要公開，計畫內容住戶都查得到。"), ("聽你說", "有爭議的案子，核定前要辦聽證。"), ("再協調", "要代為拆除，先由主管機關調處、協調，不能說拆就拆。"), ("有保障", "弱勢的住戶，要有安置或協助。")]
    for i, (h, s) in enumerate(items):
        y = 440 + i * 176
        p.rect(60, y, 940, y + 152, fill=(214, 228, 218))
        d.ellipse([84, y + 14, 208, y + 138], fill=(224, 122, 50))
        p.t(146, y + 76, h, "black", 38, (255, 250, 236), "mm")
        p.para(236, y + 32, 680, s, "sansb", 36, 1.3)
    p.t(500, 1190, "你的家，你也有一票。", "black", 64, (24, 116, 110), "mm")
    p.t(500, 1262, "里辦公處　張貼", "sansb", 30, a="mm")
    p.hand(70, 1310, "那沒有登記的呢？他也有一票嗎？", 44, RED, tilt=1)
    p.save("amend", 0.4, (1, 1))


def roster():
    p = Page(1000, 1414, (244, 236, 210), 77)
    p.hand(80, 34, "永泰街七十七號　自救會", 80, INK, "brush", wob=2)
    p.hand(210, 130, "反對強拆　連署名單", 66, RED, wob=2)
    p.hand(70, 222, "我們不是不要新房子。我們只是想先問：住在裡面的，", 36, INK, wob=2)
    p.hand(70, 274, "是不是每一個都願意？", 36, INK, wob=2)
    rows = [("一樓", "林金水"), ("二樓", "陳秀枝"), ("二樓之一", "許○○"), ("三樓", "林○○　阿土"), ("三樓之一", ""), ("四樓", "黃○○"), ("四樓之一", "黃○○")]
    for i, (a, b) in enumerate(rows):
        y = 350 + i * 118
        p.rect(70, y, 930, y + 118, out=INK, w=2)
        p.line(300, y, 300, y + 118)
        p.hand(185 - len(a) * 21, y + 34, a, 44, INK, wob=2)
        if b:
            p.hand(330, y + 28, b, 60, BLUE if i % 2 else INK)
            p.d.ellipse([800, y + 24, 864, y + 96], fill=(196, 60, 50))
            for q in range(5):
                p.d.arc([806 + q * 5, y + 32 + q * 6, 858 - q * 5, y + 90 - q * 5], 0, 360, fill=(224, 150, 130), width=2)
    y = 350 + 4 * 118
    p.hand(320, y + 14, "敲三次門，裡面說：等一下。", 30, PENCIL)
    p.hand(320, y + 62, "可是這一戶沒有門。", 32, PENCIL)
    g = Image.new("L", (300, 300), 0)      # a hand laid flat on the empty line
    dd = ImageDraw.Draw(g)
    dd.ellipse([96, 130, 204, 260], fill=170)
    for k, (dx, ln) in enumerate([(-56, 60), (-30, 100), (0, 112), (28, 98), (66, 40)]):
        dd.line([(150 + dx * 0.6, 170), (150 + dx * 1.2, 160 - ln)], fill=170, width=26)
    g = ImageChops.multiply(g.filter(ImageFilter.GaussianBlur(3)), Image.effect_noise((300, 300), 110)).point(lambda v: min(200, int(v * 1.8)))
    p.im.paste(Image.new("RGB", (300, 300), (110, 100, 88)), (700, y - 60), g)
    p.hand(210, 1200, "缺一戶，連署不算數。", 62, RED, wob=2)
    p.hand(330, 1296, "請住戶互相轉達", 44, INK, wob=2)
    p.save("roster", 1.0, (0, 1), 1)


def phonebill():
    p = Page(1000, 1414, (238, 240, 234), 14)
    g = (40, 96, 84)
    p.rect(0, 0, 1000, 130, fill=g)
    p.t(50, 66, "市內電話　通話明細表", "black", 56, (244, 246, 236), "lm")
    p.t(50, 160, "用戶：永泰街77號4樓之1　　發話明細（每年十二月）", "sans", 30)
    xs = [50, 330, 500, 760, 950]
    for i in range(12):
        y = 220 + i * 80
        if i % 2 == 0:
            p.rect(50, y, 950, y + 80, fill=(224, 232, 222))
        row = ("日期", "時間", "受話號碼", "通話") if i == 0 else ("%d年12月18日" % (104 + i), "01:00", "市府 分機18", "15秒")
        for k in range(4):
            p.t((xs[k] + xs[k + 1]) / 2, y + 40, row[k], "sansb" if i == 0 else "sans", 32, RED if i == 11 else INK, "mm")
    p.rect(50, 1200, 950, 1276, out=g, w=3)
    p.t(74, 1238, "每日 01:00 均有相同通話，僅列其一。", "sansb", 30, a="lm")
    p.hand(60, 1296, "這支電話，十年前就剪線了。", 42, BLUE)
    p.hand(60, 1352, "分機18，是我的。", 42, INK)
    p.save("phonebill", 0.8, (0, 2))


def house_tax():
    """The yearly house tax bill of 2F. An unlawful building is taxed as well, and the bill says so."""
    p = Page(1000, 1414, (243, 238, 226), 41)
    b = (34, 70, 128)
    p.rect(0, 0, 1000, 118, fill=b)
    p.t(50, 60, "房屋稅繳款書", "black", 62, (246, 244, 234), "lm")
    p.t(950, 60, "民國107年期", "sansb", 34, (246, 244, 234), "rm")
    p.t(50, 146, "納稅義務人：林○○　　房屋坐落：苓雅區永泰街77號2樓", "sans", 29)
    p.t(50, 190, "課稅所屬期間：106年7月1日至107年6月30日", "sans", 27, (70, 70, 74))
    xs = [50, 400, 610, 790, 950]
    rows = [("構造及用途", "起課年月", "面積", "本期稅額"), ("加強磚造　住家", "67年1月", "82.0㎡", "612元"), ("陽台外推　未辦保存登記", "69年3月", "9.6㎡", "72元"),
            ("鐵窗　未辦保存登記", "74年8月", "4.1㎡", "31元"), ("隔間　未辦保存登記", "82年12月", "6.5㎡", "49元"), ("房間　查無起造人", "每年12月", "6.5㎡", "49元")]
    for i, row in enumerate(rows):
        y = 246 + i * 74
        if i % 2 == 0:
            p.rect(50, y, 950, y + 74, fill=(222, 226, 230))
        for k in range(4):
            c = RED if i == 5 else INK
            if k == 0:
                p.t(xs[0] + 14, y + 37, row[k], "sansb" if i == 0 else "sans", 29, c, "lm")
            else:
                p.t((xs[k] + xs[k + 1]) / 2, y + 37, row[k], "sansb" if i == 0 else "sans", 29, c, "mm")
    p.rect(50, 712, 950, 790, out=b, w=3)
    p.t(74, 751, "本期應納稅額", "sansb", 34, a="lm")
    p.t(926, 751, "新臺幣　813　元", "black", 40, a="rm")
    p.para(50, 814, 900, "一、未辦保存登記之房屋（違章建築），仍應依法課徵房屋稅。\n二、繳納房屋稅，不得作為該房屋合法之證明。\n三、逾期未繳，每逾二日加徵百分之一滯納金。", "sans", 27, 1.55, (50, 50, 56))
    p.t(50, 978, "歷年繳納紀錄", "sansb", 30)
    for i in range(40):
        x = 50 + (i % 10) * 90
        y = 1022 + (i // 10) * 54
        p.rect(x, y, x + 86, y + 50, out=(150, 156, 166), w=2)
        p.t(x + 43, y + 25, "%d年" % (68 + i), "sans", 23, (90, 92, 100), "mm")
    p.stamp(300, 1130, "收訖", 62, RED, True, 46)
    p.stamp(760, 1112, "收訖", 62, RED, True, 46)
    p.hand(50, 1252, "四十年，一張都沒有欠。", 44, BLUE)
    p.hand(50, 1318, "多出來的那間不是我們蓋的，稅還是我們在繳。", 38, INK)
    p.save("house_tax", 0.8, (0, 2))


def weekly():
    p = Page(1060, 1400, (20, 20, 24), 15)
    im = pic_flats(1060, 1400, 40, night=True, extra=True)
    col = Image.merge("RGB", [im.point(lambda v: min(255, int(v * 1.25))), im.point(lambda v: int(v * 0.95)), im.point(lambda v: min(255, int(v * 0.95 + 16)))])
    p.im.paste(col, (0, 0))
    for dx in (4, 0):
        p.t(530 + dx, 130 + dx, "真有事週刊", "black", 178, (0, 0, 0) if dx else (250, 214, 20), "mm")
    p.t(1030, 236, "第618期　特價69元", "sansb", 28, (255, 255, 255), "rm")
    p.rect(0, 940, 1060, 1120, fill=(206, 20, 24))
    p.t(530, 1030, "會自己長房間的公寓", "black", 104, (255, 240, 60), "mm")
    p.t(530, 1174, "高雄苓雅老屋直擊　三十年多出十八間", "black", 52, (255, 255, 255), "mm")
    p.t(530, 1246, "鄰長：「不是蓋的，是它自己要的。」", "black", 46, (250, 214, 20), "mm")
    p.rect(40, 300, 440, 470, fill=(250, 214, 20))
    p.para(58, 314, 380, "水電工受訪後\n隔天搬走\n錄音只剩敲牆聲", "black", 40, 1.25, (160, 16, 16))
    p.t(530, 1336, "本刊記者進去量了三次，每次都少十五公分", "sansb", 38, (255, 255, 255), "mm")
    p.ring(610, 556, 70, 84, (240, 30, 24), 9)
    p.save("weekly", 0.35, (0, 0))


def inspector_note():
    p = Page(1000, 1400, (240, 236, 218), 16)
    for k in range(24):
        p.line(110, 120 + k * 54, 960, 120 + k * 54, (176, 196, 214))
    p.line(120, 0, 120, 1400, (222, 140, 130), 3)
    for k in range(20):
        p.d.ellipse([28, 40 + k * 70, 62, 74 + k * 70], fill=(60, 54, 48))
    y = 76
    for s, c in [("永泰街77號　第三次", INK), ("二樓：少160。門封死，後面有床。", INK), ("三樓：多一道牆。敲它，它回敲。", INK), ("四樓：圖上兩間，我走過五間。", INK), ("　", INK),
                 ("主任每次都說，最後一間了。", INK), ("我問他圖是誰畫的，他沒回。", INK), ("　", INK), ("今天在頂樓撿到一本筆記，", INK), ("寫得跟我一模一樣，連錯字都一樣。", INK), ("最後一頁寫：不要量第四次。", INK), ("　", INK),
                 ("背心上的編號也是18。", INK), ("　", INK), ("明天再去量一次，量完就辭職。", INK), ("　", INK), ("給下一個人：", RED), ("你的字，怎麼也跟我一樣？", RED)]:
        if s.strip("　"):
            p.hand(140, y, s, 46, c if c == RED else (34, 40, 60), wob=3)
        y += 54 if s.strip("　") else 40
    p.save("inspector_note", 0.9, (0, 0), 2)


def household():
    p = Page(1400, 980, (236, 226, 200), 17)
    b = (60, 60, 60)
    p.t(700, 56, "戶　口　名　簿", "serifb", 54, a="mm")
    p.t(60, 100, "戶長　黃○○　　　住址　高雄市苓雅區永泰里永泰街七十七號四樓之一", "serif", 30)
    heads = ["稱謂", "姓名", "出生年月日", "記　　事"]
    xs = [60, 230, 480, 800, 1340]
    rows = [("戶長", "黃○○", "民國19年", "民國66年7月15日遷入"), ("妻", "黃林○", "民國23年", "民國84年歿"), ("長子", "黃○○", "民國46年", "民國72年遷出"), ("寄居", "○○測", "（空白）", ""), ("寄居", "", "", "")]
    for i in range(6):
        y = 160 + i * 124
        for k in range(4):
            p.rect(xs[k], y, xs[k + 1], y + 124, out=b, w=2)
        if i == 0:
            for k in range(4):
                p.t((xs[k] + xs[k + 1]) / 2, y + 62, heads[k], "serifb", 34, a="mm")
        else:
            row = rows[i - 1]
            for k in range(4):
                if row[k]:
                    p.hand(xs[k] + 24, y + 40, row[k], 40, INK if i != 4 else (30, 30, 80), "brush" if False else "hand", w=480)
    p.stamp(1230, 470, "永泰里\n戶籍登記", 74, RED, False, 28)
    p.stamp(1230, 880, "預留", 60, RED, "wide", 40, 6)
    p.save("household", 1.0, (1, 0), 1)


def punchcard(done=False):
    p = Page(620, 1400, (236, 214, 160), 18)
    p.t(310, 60, "出勤卡", "black", 64, a="mm")
    p.para(50, 104, 540, "姓名：○○測　　編號18\n民國105年12月", "serif", 28, 1.5)
    xs = [40, 130, 355, 580]
    for i in range(20):
        y = 200 + i * 54
        for k in range(3):
            p.rect(xs[k], y, xs[k + 1], y + 54, out=(150, 60, 50), w=2)
        if i == 0:
            for k, s in enumerate(["日", "上班", "下班"]):
                p.t((xs[k] + xs[k + 1]) / 2, y + 27, s, "sansb", 30, (150, 60, 50), "mm")
            continue
        p.t(85, y + 27, str(i), "sansb", 28, (150, 60, 50), "mm")
        off = i in (3, 4, 10, 11, 17)
        if off or i == 19:
            continue
        a = "07:%02d" % p.r.randint(48, 59) if i != 18 else "19:42"
        p.t(242 + p.r.randint(-8, 8), y + 27 + p.r.randint(-3, 3), a, "sansb", 32, (44, 40, 110), "mm")
        if i != 18:
            p.t(467 + p.r.randint(-8, 8), y + 27 + p.r.randint(-3, 3), "17:%02d" % p.r.randint(31, 58), "sansb", 32, (44, 40, 110), "mm")
    p.ring(467, 200 + 18 * 54 + 27, 100, 34, RED, 6)
    if done:
        p.t(467, 200 + 18 * 54 + 27, "05:18", "sansb", 34, (170, 30, 26), "mm")
        p.stamp(430, 1300, "下　班", 84, RED, "wide", 54, -6)
        p.hand(50, 1290, "辛苦了。", 48, INK)
    else:
        p.hand(60, 1300, "18日　未打下班卡", 44, RED)
    p.save("punchcard_2" if done else "punchcard", 0.8, (0, 0))


MARK = (250, 226, 70)


def diary65():
    """The site foreman's log of the year the house went up. His words are tonight's on the radio."""
    p = Page(1000, 1414, (230, 218, 188), 20)
    p.t(500, 66, "永泰新廈　施工日誌", "serifb", 50, a="mm")
    p.t(70, 112, "民國六十五年九月", "serif", 30)
    p.t(930, 112, "工地主任　填寫", "serif", 30, a="ra")
    for k in range(20):
        p.line(60, 218 + k * 58, 940, 218 + k * 58, (190, 170, 140))
    y = 170
    rows = [("1日　晴", 0), ("樓梯間綁鋼筋。交代工人：", 0), ("「聽到有人叫你，不要回頭。」", 1), ("趕工，夜裡也要灌漿。", 0), ("2日　陰", 0), ("下午三點，鷹架倒。壓到一個，沒登記的。", 0), ("鋼筋都綁好了，漿也在路上。", 0),
            ("我叫他們先灌。", 0), ("3日　雨", 0), ("報紙來問，我說臨時工。", 0), ("晚上他的未婚妻來等他下班，穿紅的。", 0), ("我跟她說：", 0), ("「量完就下來，天快亮了。」", 1), ("18日", 0), ("驗收的人說，少一間。我說不會少。", 0), ("圖是我畫的。", 0), ("「報告明天再交，下樓收工吧。」", 1)]
    for t, m in rows:
        if m:
            w = int(len(t) * 44 * 0.94)
            p.rect(150, y - 2, 164 + w, y + 46, fill=MARK)
        p.hand(156 if m else (74 if "日" in t[:3] and len(t) < 6 else 120), y, t, 44, (40, 36, 50), wob=3)
        y += 58
    p.hand(120, 1240, "主任今晚在無線電裡，也是這樣講的。", 40, BLUE)
    p.hand(120, 1296, "一個字都沒有改。", 40, BLUE)
    p.save("diary65", 1.3, (0, 1), 2)


def plan_room():
    p = Page(1414, 1000, (196, 208, 220), 21)
    c = (34, 62, 128)
    p.rect(24, 24, 1390, 976, out=c, w=3)
    p.hand(60, 42, "永泰新廈　頂樓隔間圖", 52, c, wob=1)
    p.hand(60, 112, "民國六十五年　繪圖：工地主任", 32, c, wob=1)
    d = p.d
    x, y = 90, 210
    d.rectangle([x, y, 1320, 800], outline=c, width=12)
    names = ["一號房", "二號房", "三號房", "四號房", "五號房", "六號房", "七號房"]
    for i in range(8):
        a, b = x + (i % 4) * 307, y + (i // 4) * 295
        d.rectangle([a, b, a + 307, b + 295], outline=c, width=7)
        d.rectangle([a + 110, b + 288 if i < 4 else b - 6, a + 180, b + 302 if i < 4 else b + 8], fill=(196, 208, 220))
        d.arc([a + 40, b + 225 if i < 4 else b - 70, a + 180, b + 365 if i < 4 else b + 70], 270 if i < 4 else 0, 360 if i < 4 else 90, fill=c, width=3)
        if i < 7:
            p.hand(a + 96, b + 88, names[i], 40, c, wob=1)
            p.hand(a + 60, b + 150, ["拆", "拆", "拆", "拆", "拆", "拆", "已滿"][i], 44, RED)
    a, b = x + 3 * 307, y + 295
    p.hand(a + 96, b + 78, "八號房", 40, c, wob=1)
    p.hand(a + 34, b + 136, "留給量的人", 48, RED)
    d.ellipse([a + 118, b + 210, a + 142, b + 234], fill=RED)
    p.hand(60, 832, "說明：本圖未送審。每驗收一次，加繪一間。", 34, c, wob=1)
    p.hand(60, 884, "量到最後一間的人，負責住進去，房子才站得住。", 34, c, wob=1)
    p.save("plan_room", 0.9, (2, 1), 1)


def photo_back():
    """The other side of the family photograph on the 2F wall."""
    p = Page(1200, 860, (226, 214, 186), 22)
    p.t(1130, 800, "明光照相館　高雄", "serif", 30, (150, 130, 104), "ra")
    p.hand(80, 70, "民國六十八年　過年　全家福", 50, INK)
    for i, t in enumerate(["阿公", "阿嬤", "金水", "秀枝", "家豪"]):
        x = 90 + i * 180
        p.d.ellipse([x + 30, 230, x + 110, 330], outline=PENCIL, width=4)
        p.d.arc([x, 340, x + 140, 560], 180, 360, fill=PENCIL, width=4)
        p.hand(x + 20, 470, t, 48, INK)
    x = 990
    for _ in range(26):                    # one more, pencilled in later, gone over and over
        j = lambda: p.r.uniform(-9, 9)
        p.d.ellipse([x + 26 + j(), 226 + j(), x + 114 + j(), 334 + j()], outline=(70, 68, 70), width=2)
        p.d.arc([x + j(), 340 + j(), x + 140 + j(), 560 + j()], 180, 360, fill=(70, 68, 70), width=2)
    p.hand(x + 10, 470, "他", 60, (120, 30, 26))
    p.hand(80, 610, "正面五個人。背面數一數，六個。", 48, BLUE)
    p.hand(80, 690, "洗照片的說，他站在門那邊，沒有說話。", 48, BLUE)
    p.save("photo_back", 1.1, (0, 0), 1)


def notice_form():
    """The blank of the city's demolition notice; the game writes the lines in."""
    p = Page(1000, 1414, (240, 236, 222), 19)
    p.t(500, 90, "高雄市違章建築拆除通知單", "serifb", 58, a="mm")
    p.line(60, 140, 940, 140, w=4)
    for i, s in enumerate(["文　　號", "查報日期", "違建地點", "違建情形", "稽查員簽名", "備　　註"]):
        y = 190 + i * 150
        p.rect(60, y, 940, y + 150, out=INK, w=2)
        p.rect(60, y, 290, y + 150, out=INK, w=2, fill=(226, 221, 204))
        p.t(175, y + 75, s, "serifb", 36, a="mm")
    p.para(60, 1120, 880, "一、違建應於通知送達後，自行拆除。\n二、逾期未拆除者，依法強制拆除。\n三、拆除前，請確認屋內確無他人。", "serif", 30, 1.6)
    p.stamp(820, 1290, "違建查報\n專用章", 84, RED, True, 34)
    p.save("notice_form", 0.8, (0, 2))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    jobs = [news_typhoon, news65, news105, hearing, builder_ad, missing, doorman, contact_book, fan_ad, calendar, mahjong, piecework, pattern, rent, exam,
            law87, quake_poster, wenlin, j709, amend, roster, phonebill, house_tax, weekly, inspector_note, household, punchcard, notice_form, diary65, plan_room, photo_back]
    for j in jobs:
        if len(sys.argv) < 3 or j.__name__ in sys.argv[2:]:
            j()
            if j is builder_ad:
                j(1)
            elif j is calendar:
                j(1)
                j(2)
            elif j is punchcard:
                j(True)
    sys.path.insert(0, os.path.join(ROOT, "tools"))
    from fetch_assets import write_import
    for f in sorted(os.listdir(OUT)):
        if f.endswith(".jpg") and not os.path.exists(os.path.join(OUT, f + ".import")):
            write_import(os.path.join(OUT, f), False)
            if not f.endswith("_s.jpg"):       # the big ones are read one at a time: small on disk, no blocks in the letters
                i = os.path.join(OUT, f + ".import")
                s = open(i).read().replace("compress/mode=2", "compress/mode=1").replace("compress/lossy_quality=0.7", "compress/lossy_quality=0.86")
                open(i, "w").write(s)

#!/usr/bin/env python3
"""The paper things on desks and walls: a page of a child's writing practice, a faded folk-concert
poster, a lodger's letter home, and the cardboard of the moving boxes. Writes textures/T_Homework_D.jpg, T_Letter_D.jpg,
T_PosterFolk_D.jpg, T_Cardboard_D.jpg. All drawn here; the type is the game's own font."""
import math
import os
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "textures")
FONT = os.path.join(ROOT, "fonts", "WeijianSans.ttf")
if os.path.exists("/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"):
    FONT = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"      # the same type, with every character


def noise(w, h, amount, blur, rnd):
    im = Image.effect_noise((w, h), amount).filter(ImageFilter.GaussianBlur(blur))
    return im


def homework():
    rnd = random.Random(1977)
    w, h = 1024, 720                       # an open exercise book: two pages
    im = Image.new("RGB", (w, h), (226, 219, 196))
    d = ImageDraw.Draw(im)
    cell = 62
    # what was set, copied out ten times; the last lines are not what was set
    pages = [["一二三四五六七", "家家家家家家家", "人人人人人人人", "門門門門門門門", "樓樓樓樓樓樓樓", "上上上上上上上", "有有有有有有有", "人人人人人人人", "住住住住住住住"],
             ["我家住在二樓", "樓上沒有人住", "晚上有人走路", "媽媽說沒有人", "媽媽說沒有人", "他說他也沒有家", "他要住我們家", "", ""]]
    for pg in range(2):
        ox = 38 + pg * 512
        for r in range(10):
            for c in range(7):
                x0, y0 = ox + c * cell, 60 + r * cell
                d.rectangle([x0, y0, x0 + cell, y0 + cell], outline=(120, 160, 130), width=2)
                d.line([x0 + cell / 2, y0, x0 + cell / 2, y0 + cell], fill=(188, 205, 184), width=1)
                d.line([x0, y0 + cell / 2, x0 + cell, y0 + cell / 2], fill=(188, 205, 184), width=1)
        d.line([ox, 40, ox + 200, 40], fill=(120, 160, 130), width=2)
        for r, line in enumerate(pages[pg]):
            for c, ch in enumerate(line):
                f = ImageFont.truetype(FONT, rnd.randint(42, 50))
                g = Image.new("L", (80, 80), 0)
                ImageDraw.Draw(g).text((40, 40), ch, font=f, fill=255, anchor="mm")
                g = g.rotate(rnd.uniform(-9, 9), resample=Image.BICUBIC)
                red = pg == 1 and r >= 5
                col = (70, 72, 82) if not red else (96, 30, 28)
                im.paste(Image.new("RGB", g.size, col), (int(ox + c * cell - 9 + rnd.randint(-4, 4)), int(60 + r * cell - 9 + rnd.randint(-4, 4))), g.point(lambda v: int(v * 0.86)))
    # the teacher's red tick on the first page
    d.line([(300, 610), (340, 668), (450, 560)], fill=(176, 40, 34), width=7, joint="curve")
    # the gutter shadow and the dirt of the years
    sh = Image.new("L", (w, h), 0)
    ImageDraw.Draw(sh).rectangle([w // 2 - 26, 0, w // 2 + 26, h], fill=110)
    sh = sh.filter(ImageFilter.GaussianBlur(18))
    im = Image.composite(Image.new("RGB", (w, h), (120, 110, 90)), im, sh)
    n = noise(w, h, 60, 14, rnd)
    im = ImageChops.multiply(im, Image.merge("RGB", [n.point(lambda v: min(255, int(150 + v * 0.82)))] * 3))
    im.save(os.path.join(OUT, "T_Homework_D.jpg"), quality=88)


def letter():
    rnd = random.Random(66)
    w, h = 1024, 720                       # a pad of ruled letter paper, written on by hand
    im = Image.new("RGB", (w, h), (232, 226, 208))
    d = ImageDraw.Draw(im)
    left = ["爸、媽：", "　我在高雄很好，不用掛念。", "房租很便宜，因為隔壁那間", "沒有人敢住。學校的功課不", "難，民歌社的同學教我彈吉", "他，弦斷了一條，還沒買。"]
    right = ["　晚上隔壁會有人搬椅子。", "我去問房東，房東說，隔壁", "沒有門。", "　我昨天去看，真的沒有門。", "可是今天早上，我的房間", ""]
    for pg, lines in enumerate((left, right)):
        ox = 40 + pg * 512
        for r in range(9):
            d.line([ox, 116 + r * 70, ox + 432, 116 + r * 70], fill=(196, 120, 112), width=2)
        for r, line in enumerate(lines):
            x = ox + 2.0
            for ch in line:
                f = ImageFont.truetype(FONT, rnd.randint(30, 34))
                g = Image.new("L", (60, 60), 0)
                ImageDraw.Draw(g).text((30, 30), ch, font=f, fill=255, anchor="mm")
                g = g.rotate(rnd.uniform(-7, 5), resample=Image.BICUBIC)
                im.paste(Image.new("RGB", g.size, (40, 48, 92)), (int(x - 12), int(68 + r * 70 + rnd.randint(-3, 3))), g.point(lambda v: int(v * 0.88)))
                x += 34.6
    # the pen ran on by itself after the last word
    pts = [(552 + 350, 68 + 4 * 70 + 30)]
    for k in range(90):
        pts.append((902 + 40 * math.sin(k * 0.09) - k * 1.4, 378 + k * 2.6 + 6 * math.sin(k * 0.5)))
    d.line(pts, fill=(40, 48, 92), width=3, joint="curve")
    sh = Image.new("L", (w, h), 0)
    ImageDraw.Draw(sh).rectangle([w // 2 - 16, 0, w // 2 + 16, h], fill=90)
    im = Image.composite(Image.new("RGB", (w, h), (120, 110, 90)), im, sh.filter(ImageFilter.GaussianBlur(14)))
    n = noise(w, h, 60, 16, rnd)
    im = ImageChops.multiply(im, Image.merge("RGB", [n.point(lambda v: min(255, int(150 + v * 0.82)))] * 3))
    im.save(os.path.join(OUT, "T_Letter_D.jpg"), quality=88)


def poster():
    w, h = 512, 720
    im = Image.new("RGB", (w, h), (206, 178, 122))
    d = ImageDraw.Draw(im)
    for k in range(9):                     # a setting sun in bands
        r = 250 - k * 24
        d.ellipse([w / 2 - r, 330 - r, w / 2 + r, 330 + r], fill=[(196, 92, 52), (212, 142, 78)][k % 2])
    d.rectangle([0, 452, w, h], fill=(58, 74, 72))
    for k in range(5):
        d.polygon([(0, 452 + k * 9), (w, 440 + k * 12), (w, 446 + k * 12), (0, 457 + k * 9)], fill=(84, 100, 92))
    # a guitar standing in front of it
    ink = (38, 30, 26)
    d.ellipse([186, 420, 326, 560], fill=ink)
    d.ellipse([202, 338, 310, 450], fill=ink)
    d.rectangle([246, 130, 266, 360], fill=ink)
    d.polygon([(238, 84), (274, 84), (268, 134), (244, 134)], fill=ink)
    d.ellipse([234, 428, 278, 472], fill=(206, 178, 122))
    d.rectangle([228, 506, 284, 514], fill=(206, 178, 122))
    for k in range(4):
        d.line([(249 + k * 5, 90), (249 + k * 5, 508)], fill=(206, 178, 122), width=1)
    f1 = ImageFont.truetype(FONT, 78)
    f2 = ImageFont.truetype(FONT, 34)
    f3 = ImageFont.truetype(FONT, 26)
    d.text((w / 2, 46), "唱自己的歌", font=ImageFont.truetype(FONT, 72), fill=(120, 34, 26), anchor="mm")
    d.text((w / 2, 612), "民歌之夜", font=f1, fill=(226, 204, 150), anchor="mm")
    d.text((w / 2, 676), "民國六十六年　高雄", font=f2, fill=(226, 204, 150), anchor="mm")
    # sun-faded, creased in four where it was folded
    im = Image.blend(im, Image.new("RGB", (w, h), (214, 204, 178)), 0.34)
    d = ImageDraw.Draw(im)
    for x in (w // 2,):
        d.line([(x, 0), (x, h)], fill=(228, 220, 198), width=2)
    for y in (h // 3, 2 * h // 3):
        d.line([(0, y), (w, y)], fill=(228, 220, 198), width=2)
    n = noise(w, h, 70, 10, None)
    im = ImageChops.multiply(im, Image.merge("RGB", [n.point(lambda v: min(255, int(140 + v * 0.88)))] * 3))
    im.save(os.path.join(OUT, "T_PosterFolk_D.jpg"), quality=86)


def cardboard():
    rnd = random.Random(5)
    s = 512
    im = Image.new("RGB", (s, s), (164, 124, 82))
    px = im.load()
    for y in range(s):                     # the flutes showing through the liner
        v = 5 * math.sin(y * 2 * math.pi / 8)
        for x in range(s):
            px[x, y] = tuple(int(c + v) for c in (164, 124, 82))

    def wrap_noise(amount, blur):
        n = Image.effect_noise((s, s), amount)
        big = Image.new("L", (s * 3, s * 3))
        for a in range(3):
            for b in range(3):
                big.paste(n, (a * s, b * s))
        return big.filter(ImageFilter.GaussianBlur(blur)).crop((s, s, 2 * s, 2 * s))
    for amount, blur, base, k in ((46, 0.7, 205, 0.36), (120, 26, 60, 1.5)):
        n = wrap_noise(amount, blur)
        im = ImageChops.multiply(im, Image.merge("RGB", [n.point(lambda v: max(0, min(255, int(base + v * k))))] * 3))
    d = ImageDraw.Draw(im)
    for _ in range(26):                    # scuffs
        x, y = rnd.randint(20, s - 90), rnd.randint(20, s - 30)
        d.line([(x, y), (x + rnd.randint(8, 60), y + rnd.randint(-8, 8))], fill=(178, 142, 102), width=1)
    im.save(os.path.join(OUT, "T_Cardboard_D.jpg"), quality=86)


if __name__ == "__main__":
    homework()
    letter()
    poster()
    cardboard()

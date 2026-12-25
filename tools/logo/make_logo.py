#!/usr/bin/env python3
"""The game's own lettering and mark: the logo, the app icons, the splash.

    python3 tools/logo/make_logo.py FOLDER     (holds YujiBoku-Regular.ttf and ShipporiMincho-ExtraBold.ttf)

違建 in red brush writing (Yuji Boku), the English name under it to the same width (Shippori Mincho),
both SIL Open Font License. The icon is 違 on a red 斗方, the square of paper pasted cornerwise on doors.
Flat colours only. Writes icon.png, icon_fg.png, icon_bg.png, splash.png, textures/T_Logo.png, shell/logo.png."""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BONE, RED, INK = (236, 228, 210), (205, 50, 33), (16, 14, 12)
BRUSH, SERIF = (os.path.join(sys.argv[1], n) for n in ("YujiBoku-Regular.ttf", "ShipporiMincho-ExtraBold.ttf"))


def glyph(ch, size, colour):
    f = ImageFont.truetype(BRUSH, size)
    im = Image.new("RGBA", (size * 2, size * 2), colour + (0,))
    ImageDraw.Draw(im).text((size // 2, size // 4), ch, font=f, fill=colour + (255,))
    return im.crop(im.getbbox())


def logo():
    a, b = glyph("違", 1000, RED), glyph("建", 1000, RED)
    gap, w = 70, a.width + 70 + b.width
    h = max(a.height, b.height)
    im = Image.new("RGBA", (w, h + 270), RED + (0,))
    im.alpha_composite(a, (0, h - a.height))
    im.alpha_composite(b, (a.width + gap, h - b.height))
    f = ImageFont.truetype(SERIF, 150)
    d = ImageDraw.Draw(im)
    word = "UNPERMITTED"
    space = (w - 40 - sum(d.textlength(c, font=f) for c in word)) / (len(word) - 1)
    x = 20.0
    for c in word:
        d.text((x, h + 250), c, font=f, fill=BONE + (255,), anchor="ls")
        x += d.textlength(c, font=f) + space
    return im


def mark(size, scale):
    k = size * 2
    im = Image.new("RGBA", (k, k), RED + (0,))
    r = k * scale / 2
    c = k / 2
    ImageDraw.Draw(im).polygon([(c, c - r), (c + r, c), (c, c + r), (c - r, c)], fill=RED + (255,))
    g = glyph("違", 1400, INK)
    w = round(r * .92)
    g = g.resize((w, round(g.height * w / g.width)), Image.LANCZOS)
    im.alpha_composite(g, (round(c - g.width * .515), round(c - g.height * .535)))
    return im.resize((size, size), Image.LANCZOS)


def main():
    big = logo()
    sized = lambda w: big.resize((w, round(big.height * w / big.width)), Image.LANCZOS)
    out = lambda im, *p: im.save(os.path.join(ROOT, *p), optimize=True)
    out(sized(1024), "textures", "T_Logo.png")
    out(sized(560), "shell", "logo.png")
    icon = Image.new("RGBA", (1024, 1024), INK + (255,))
    icon.alpha_composite(mark(1024, .9))
    out(icon.convert("RGB"), "icon.png")
    out(mark(432, .62), "icon_fg.png")      # Android cuts this one to a circle or a square
    out(Image.new("RGB", (432, 432), INK), "icon_bg.png")
    s = Image.new("RGB", (1280, 720))
    m = sized(600)
    s.paste(m, ((1280 - m.width) // 2, (720 - m.height) // 2 - 10), m)
    out(s, "splash.png")
    print("logo", sized(1024).size)


main()

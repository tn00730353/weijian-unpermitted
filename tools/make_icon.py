"""Draws the app icon: the game's old apartment block with its rooftop
add-ons, as a black silhouette against a dusky red sky.
Writes icon.png (1024), icon_fg.png and icon_bg.png (432, Android adaptive)."""
import math, random
from PIL import Image, ImageDraw, ImageFilter

S = 4  # supersample


def sky(w, h):
    img = Image.new("RGB", (w, h))
    px = img.load()
    for y in range(h):
        t = y / (h - 1)
        # deep night at top, sodium-orange haze near the horizon
        top, mid, low = (10, 8, 16), (70, 14, 18), (196, 74, 30)
        if t < 0.55:
            k = t / 0.55
            c = [int(top[i] + (mid[i] - top[i]) * k) for i in range(3)]
        else:
            k = (t - 0.55) / 0.45
            c = [int(mid[i] + (low[i] - mid[i]) * k ** 0.8) for i in range(3)]
        for x in range(w):
            px[x, y] = tuple(c)
    return img


def silhouette(w, h, scale=1.0, ox=0, oy=0):
    """Black shapes on transparent, laid out on a 1000x1000 grid."""
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    k = w / 1000 * scale
    def P(x, y):
        return (ox * w / 1000 + x * k, oy * h / 1000 + y * k)
    def R(x0, y0, x1, y1, fill=(0, 0, 0, 255)):
        d.rectangle([P(x0, y0), P(x1, y1)], fill=fill)
    def poly(pts, fill=(0, 0, 0, 255)):
        d.polygon([P(*p) for p in pts], fill=fill)
    def line(a, b, wd, fill=(0, 0, 0, 255)):
        d.line([P(*a), P(*b)], fill=fill, width=max(1, int(wd * k)))
    BLK = (0, 0, 0, 255)
    rnd = random.Random(7)
    # far neighbours, lower and slightly lifted from black
    FAR = (22, 8, 12, 255)
    for x0, x1, top in [(0, 170, 640), (150, 260, 590), (760, 880, 610), (860, 1000, 660)]:
        R(x0, top, x1, 1000, FAR)
    # main block: five storeys
    R(250, 380, 760, 1000)
    # rooftop add-ons: stacked tin shacks with pitched corrugated roofs
    R(270, 250, 520, 380)
    poly([(255, 255), (395, 205), (535, 255)])
    R(540, 300, 740, 380)
    poly([(530, 305), (640, 270), (750, 305)])
    R(330, 150, 470, 250)          # the one that grew last night
    poly([(318, 155), (400, 118), (482, 155)])
    # water tanks on stilts
    for cx in (600, 690):
        R(cx - 34, 205, cx + 34, 262)
        d.ellipse([P(cx - 34, 192), P(cx + 34, 218)], fill=BLK)
        line((cx - 26, 262), (cx - 30, 300), 7)
        line((cx + 26, 262), (cx + 30, 300), 7)
    # antenna and laundry pole
    line((300, 250), (300, 150), 6); line((278, 172), (322, 172), 5); line((284, 192), (316, 192), 5)
    line((470, 150), (560, 110), 5)
    # cantilevered iron window cages sticking out of the facade
    for fy in (460, 590, 720):
        R(230, fy, 330, fy + 80)
        R(680, fy + 20, 780, fy + 100)
    # unlit windows with iron bars, barely lighter than the wall
    DIM = (34, 9, 12, 255)
    for row, fy in enumerate((420, 550, 680)):
        for col, fx in enumerate((350, 470, 590)):
            if (row, col) == (1, 1):
                continue  # the lit one is drawn later
            R(fx, fy + 20, fx + 70, fy + 80, DIM)
            for i in range(1, 5):
                line((fx + i * 14, fy + 20), (fx + i * 14, fy + 80), 3)
    # sign board hanging off the side
    R(780, 520, 800, 760)
    # ground floor arcade (騎樓) openings: lighter dark so it reads as depth
    for x0 in (275, 405, 535, 665):
        R(x0, 860, x0 + 85, 1000, (14, 4, 6, 255))
    # tangled power lines across the sky
    for (a, b, sag) in [((0, 470), (250, 430), 40), ((760, 440), (1000, 400), 35), ((0, 560), (1000, 520), 70)]:
        pts = []
        for i in range(41):
            t = i / 40
            x = a[0] + (b[0] - a[0]) * t
            y = a[1] + (b[1] - a[1]) * t + sag * 4 * t * (1 - t)
            pts.append(P(x, y))
        d.line(pts, fill=BLK, width=max(1, int(4 * k)))
    return img


def windows(w, h, scale=1.0, ox=0, oy=0):
    """The few lit windows, drawn above the silhouette with a soft glow."""
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    k = w / 1000 * scale
    def P(x, y):
        return (ox * w / 1000 + x * k, oy * h / 1000 + y * k)
    # the newest rooftop shack has a light on: the room that shouldn't exist
    d.rectangle([P(372, 182), P(428, 228)], fill=(255, 196, 110, 255))
    # one sickly-green fluorescent window low on the block
    d.rectangle([P(470, 570), P(540, 630)], fill=(150, 220, 170, 210))
    glow = img.filter(ImageFilter.GaussianBlur(18 * k))
    out = Image.alpha_composite(glow, img)
    # window bars over the lit rooftop window
    for i in range(4):
        x = 380 + i * 14
        d2 = ImageDraw.Draw(out)
        d2.line([P(x, 182), P(x, 228)], fill=(0, 0, 0, 255), width=max(1, int(3 * k)))
    return out


def compose(size, scale=1.0, ox=0, oy=0, with_sky=True):
    W = size * S
    base = sky(W, W).convert("RGBA") if with_sky else Image.new("RGBA", (W, W), (0, 0, 0, 0))
    if with_sky:
        # a faint low moon behind the haze
        m = Image.new("RGBA", (W, W), (0, 0, 0, 0))
        ImageDraw.Draw(m).ellipse([W * 0.62, W * 0.12, W * 0.80, W * 0.30], fill=(255, 210, 170, 90))
        base = Image.alpha_composite(base, m.filter(ImageFilter.GaussianBlur(W * 0.01)))
    base = Image.alpha_composite(base, silhouette(W, W, scale, ox, oy))
    base = Image.alpha_composite(base, windows(W, W, scale, ox, oy))
    return base.resize((size, size), Image.LANCZOS)


if __name__ == "__main__":
    compose(1024).convert("RGB").save("icon.png")
    # Android adaptive: launcher masks keep roughly the middle 66 %, so the
    # foreground silhouette is shrunk into that circle; the sky is the background.
    fg = compose(432, scale=0.78, ox=110, oy=220, with_sky=False)
    fg.save("icon_fg.png")
    W = 432 * S
    sky(W, W).resize((432, 432), Image.LANCZOS).save("icon_bg.png")
    print("icon.png, icon_fg.png, icon_bg.png written")

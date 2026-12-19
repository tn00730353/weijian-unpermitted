"""The 遺照 on the altars: a studio photograph of the old man (rendered by tools/portrait_render.gd),
made into a black-and-white print from the 1970s: soft focus, film grain, yellowed, foxing, the
white paper border. His face is mosaicked, the way the news hides the dead.

    python3 tools/make_portrait.py raw.png textures/T_Portrait_D.jpg [seed]
"""
import sys
import numpy as np
from PIL import Image, ImageFilter, ImageOps

src, out = sys.argv[1], sys.argv[2]
rng = np.random.default_rng(int(sys.argv[3]) if len(sys.argv) > 3 else 1977)   # each print ages its own way
img = Image.open(src).convert("L")
w, h = img.size
img = ImageOps.autocontrast(img, cutoff=1)
img = img.filter(ImageFilter.GaussianBlur(1.2))
a = np.asarray(img).astype(np.float32)

# find the face: the skin-toned region in the original, above the jacket
rgb = np.asarray(Image.open(src).convert("RGB")).astype(np.float32)
skin = (rgb[..., 0] > rgb[..., 2] + 18) & (rgb[..., 0] > 90)
top = float(sys.argv[4]) if len(sys.argv) > 4 else 0.62   # where the clothes start (a light collar reads as skin)
ys, xs = np.nonzero(skin[: int(h * top)])
x0, x1 = np.percentile(xs, 2), np.percentile(xs, 98)
y0, y1 = np.percentile(ys, 1), np.percentile(ys, 96)
pad = 0.06 * (x1 - x0)
x0, x1, y0, y1 = int(x0 - pad), int(x1 + pad), int(y0 - pad), int(y1 + pad * 0.5)
# mosaic: big square cells, each the mean of what it covers
cell = max(12, int((x1 - x0) / 9))
for yy in range(y0, y1, cell):
    for xx in range(x0, x1, cell):
        blk = a[yy:min(yy + cell, y1), xx:min(xx + cell, x1)]
        blk[...] = blk.mean()

# film: grain, vignette, slight fading of the blacks
a = a + rng.normal(0, 7.0, a.shape)
yy, xx = np.mgrid[0:h, 0:w]
vig = 1.0 - 0.35 * (((xx - w / 2) / (w / 2)) ** 2 + ((yy - h / 2) / (h / 2)) ** 2)
a = a * vig
a = 28 + a * (215 - 28) / 255.0
a = np.clip(a, 0, 255)
# toned print: warm sepia, the paper yellowed
r = a * 1.0
g = a * 0.93
b = a * 0.8
toned = np.stack([r, g, b], -1)
# foxing: brown spots and a water stain at one corner
spots = np.zeros((h, w), np.float32)
for _ in range(45):
    cx, cy, rr = rng.integers(0, w), rng.integers(0, h), rng.integers(2, 12)
    spots += np.exp(-(((xx - cx) ** 2 + (yy - cy) ** 2) / (2.0 * rr * rr))) * rng.uniform(0.1, 0.35)
stain = np.exp(-(((xx - w * 0.9) ** 2 + (yy - h * 0.12) ** 2) / (2.0 * (w * 0.18) ** 2))) * 0.25
spots = np.clip(spots + stain, 0, 0.6)[..., None]
toned = toned * (1 - spots * np.array([0.25, 0.4, 0.65]))
photo = Image.fromarray(np.clip(toned, 0, 255).astype(np.uint8))
# white paper border
framed = Image.new("RGB", (w + 44, h + 44), (214, 204, 182))
framed.paste(photo, (22, 22))
framed.resize((384, 512), Image.LANCZOS).save(out, quality=90)
print("portrait:", out, "face", (x0, y0, x1, y1), "cell", cell)

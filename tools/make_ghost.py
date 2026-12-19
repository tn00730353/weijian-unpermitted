#!/usr/bin/env python3
"""The woman in red (紅衣女): Microsoft Rocketbox's Female_Adult_11 (MIT), repainted as the dead
bride of the 冥婚 story. Her brown dress and boots dyed a deep wedding red, her skin drained to a
cold grey, the eyes milked over, sunk in bruise-dark sockets with dried blood run down from them,
the lips gone blue, the hair black.

    python3 tools/make_ghost.py <Rocketbox>/Assets/Avatars/Adults/Female_Adult_11

writes assets/ghost/bride.fbx and its textures.
"""
import os, shutil, sys
import numpy as np
from PIL import Image, ImageFilter

src = sys.argv[1]
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "ghost")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(1977)
T = os.path.join(src, "Textures")
N = 2048


def load(name, mode="RGB"):
    return np.asarray(Image.open(os.path.join(T, name)).convert(mode).resize((N, N), Image.LANCZOS)).astype(np.float32)


def lum(a):
    return a[..., 0] * 0.3 + a[..., 1] * 0.59 + a[..., 2] * 0.11


def skin_mask(a):
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    return ((r > b + 18) & (r > 95) & (r >= g)).astype(np.float32)


def blotch(scale, amount):
    """Low, uneven patches (livor, bruising), 0..1."""
    n = rng.random((N // scale, N // scale)).astype(np.float32)
    im = Image.fromarray((n * 255).astype(np.uint8)).resize((N, N), Image.BICUBIC).filter(ImageFilter.GaussianBlur(scale * 0.6))
    return (np.asarray(im).astype(np.float32) / 255.0 - 0.5) * 2.0 * amount


def drain(a, m):
    """Skin to a dead grey with a little blue and green in it, mottled."""
    L = lum(a)
    v = np.clip(L * 0.62 + 30 + blotch(96, 9), 0, 255)
    dead = np.stack([v * 0.9, v * 0.94, v * 0.97], -1)
    return a * (1 - m[..., None]) + dead * m[..., None]


def dye_red(a, m):
    """Cloth to wedding red, keeping its folds and weave."""
    L = lum(a)
    k = np.clip(L / 90.0, 0, 1.6)
    red = np.stack([22 + 88 * k, 3 + 7 * k, 5 + 9 * k], -1)
    return a * (1 - m[..., None]) + red * m[..., None]


def gauss(cx, cy, r):
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    return np.exp(-(((xx - cx) ** 2 + (yy - cy) ** 2) / (2 * r * r)))


# body: the dress, the belt and the boots go red; arms, hands and legs go grey
body = load("f011_body_color.tga")
sk = skin_mask(body)
sk = np.asarray(Image.fromarray((sk * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2))).astype(np.float32) / 255
body = drain(body, sk)
body = dye_red(body, (1 - sk) * (lum(body) < 150))
Image.fromarray(np.clip(body, 0, 255).astype(np.uint8)).save(os.path.join(OUT, "bride_body.jpg"), quality=92)

# head
head = load("f011_head_color.tga")
sk = skin_mask(head)
sk = np.asarray(Image.fromarray((sk * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3))).astype(np.float32) / 255
hair = (lum(head) < 70) & (sk < 0.3)
head[hair] *= 0.45                                        # black hair
head = drain(head, sk)
# sunken, bruised sockets
for ex in (932, 1160):
    g = gauss(ex, 582, 46)
    head = head * (1 - 0.72 * g[..., None]) + np.array([38, 22, 30]) * 0.72 * g[..., None]
# dried blood run down from each eye: a few thin streaks of different length, dark at the top
for ex in (932, 1160):
    for k in range(4):
        x = ex + rng.uniform(-22, 22)
        length = rng.uniform(90, 230)
        w = rng.uniform(2.5, 5.0)
        y0 = 600
        for y in range(int(y0), int(y0 + length)):
            t = (y - y0) / length
            xi = x + 6 * np.sin(t * 3.0 + k)
            ww = w * (1.0 - 0.6 * t) + (2.5 if y > y0 + length - 8 else 0)
            x0, x1 = int(xi - ww), int(xi + ww) + 1
            a = 0.85 * (1.0 - 0.45 * t)
            head[y, x0:x1] = head[y, x0:x1] * (1 - a) + np.array([62, 6, 8]) * a
# lips blue-grey
g = gauss(1024, 822, 60) * sk
L = lum(head)
lips = np.stack([L * 0.62, L * 0.66, L * 0.8], -1)
head = head * (1 - 0.8 * g[..., None]) + lips * 0.8 * g[..., None]
# the eyeball: the iris and pupil milked over (the eye texture sits low on the sheet)
eye_c = (552, 1880)
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
d = np.sqrt((xx - eye_c[0]) ** 2 + (yy - eye_c[1]) ** 2)
iris = (d < 64) & (lum(head) < 150)
milk = np.array([214, 214, 204]) + rng.normal(0, 5, (int(iris.sum()), 3))
head[iris] = head[iris] * 0.15 + milk * 0.85
head[(d < 22)] = np.array([196, 198, 190])               # a pale ghost of the pupil
Image.fromarray(np.clip(head, 0, 255).astype(np.uint8)).save(os.path.join(OUT, "bride_head.jpg"), quality=92)

# hair cards: black, alpha kept
hc = np.asarray(Image.open(os.path.join(T, "f011_opacity_color.tga")).convert("RGBA").resize((N, N), Image.LANCZOS)).astype(np.float32)
hc[..., :3] *= 0.4
Image.fromarray(np.clip(hc, 0, 255).astype(np.uint8)).save(os.path.join(OUT, "bride_hair.png"))

for part in ("body", "head"):
    Image.open(os.path.join(T, "f011_%s_normal.tga" % part)).convert("RGB").resize((1024, 1024), Image.LANCZOS).save(
        os.path.join(OUT, "bride_%s_normal.png" % part))
shutil.copy(os.path.join(src, "Export", "Female_Adult_11.fbx"), os.path.join(OUT, "bride.fbx"))
print("ghost written to", OUT)

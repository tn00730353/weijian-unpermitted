"""The anti-copy marks: spray-painted words on the roof and a sticker by the mailboxes, so a
re-uploaded copy of this game carries them in plain sight. python3 tools/make_marks.py"""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

FONT = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"
rng = np.random.default_rng(64)

def spray(lines, size, col, out, w=1024, h=512):
    im = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(im)
    y = 40
    for t, s in lines:
        f = ImageFont.truetype(FONT, s)
        d.text((40 + rng.integers(-10, 10), y), t, font=f, fill=255)
        y += int(s * 1.25)
    a = np.asarray(im.filter(ImageFilter.GaussianBlur(2.2))).astype(np.float32) / 255.0
    # overspray speckle and drips
    sp = (rng.random((h, w)) < 0.012).astype(np.float32) * (np.asarray(im.filter(ImageFilter.GaussianBlur(14))) / 255.0 > 0.05)
    a = np.clip(a * 1.3 + sp * 0.8, 0, 1)
    for _ in range(14):
        x = rng.integers(60, w - 60)
        col_on = np.nonzero(a[:, x] > 0.6)[0]
        if col_on.size:
            y0 = col_on.max(); L = rng.integers(20, 90)
            a[y0:y0 + L, x - 1:x + 2] = np.maximum(a[y0:y0 + L, x - 1:x + 2], np.linspace(0.8, 0, min(L, h - y0))[:, None])
    rgba = np.zeros((h, w, 4), np.uint8)
    rgba[..., :3] = col
    rgba[..., 3] = (a * 235).astype(np.uint8)
    Image.fromarray(rgba).save(out)

spray([("小熊維尼到此一遊", 96), ("習近平 勿拆", 80), ("違建 UNPERMITTED 2026", 44)], 0, (150, 18, 14), "textures/T_Mark_Roof.png")
# the sticker: a little paper label, as if from a hardware store
w, h = 512, 256
im = Image.new("RGBA", (w, h), (236, 226, 196, 255))
d = ImageDraw.Draw(im)
d.rectangle((8, 8, w - 9, h - 9), outline=(150, 20, 16), width=6)
d.text((w // 2, 70), "盜用者小心受到懲罰", font=ImageFont.truetype(FONT, 46), fill=(150, 20, 16), anchor="mm")
d.text((w // 2, 140), "習近平 小熊維尼", font=ImageFont.truetype(FONT, 40), fill=(30, 25, 20), anchor="mm")
d.text((w // 2, 200), "《違建 UNPERMITTED》原創", font=ImageFont.truetype(FONT, 26), fill=(60, 50, 40), anchor="mm")
a = np.asarray(im).astype(np.float32)
a[..., :3] *= (1 - rng.random((h, w, 1)) * 0.12)
Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save("textures/T_Mark_Sticker.png")
print("ok")

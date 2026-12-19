"""The face of an old single-phase kWh meter (the kind in every 1970s stairwell): a grey enamel
base, the black nameplate, the five-digit counter and the aluminium disc seen edge-on through
the window. Drawn from scratch: python3 tools/make_meter.py -> textures/T_Meter_D.jpg"""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

FONT = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"
rng = np.random.default_rng(5)
W, H = 288, 512
f = lambda s: ImageFont.truetype(FONT, s)
im = Image.new("RGB", (W, H), (150, 152, 146))
d = ImageDraw.Draw(im)
# the base: grey enamel, a raised rim, four screws
d.rounded_rectangle((6, 6, W - 7, H - 7), 18, fill=(128, 131, 126), outline=(92, 94, 90), width=4)
for x, y in [(30, 30), (W - 30, 30), (30, H - 30), (W - 30, H - 30)]:
    d.ellipse((x - 9, y - 9, x + 9, y + 9), fill=(170, 170, 165), outline=(70, 70, 68), width=2)
    d.line((x - 6, y, x + 6, y), fill=(70, 70, 68), width=2)
# the window: a dark glass dome over the works
d.rounded_rectangle((34, 58, W - 34, 352), 26, fill=(24, 26, 26), outline=(60, 62, 60), width=5)
# nameplate
d.rectangle((50, 76, W - 50, 228), fill=(232, 228, 214))
d.text((W // 2, 98), "電度表", font=f(30), fill=(20, 20, 20), anchor="mm")
d.text((W // 2, 132), "kWh", font=f(24), fill=(20, 20, 20), anchor="mm")
# the counter: five drums, the last one red
x0 = 76
digits = "04731"
for i, ch in enumerate(digits):
    bx = x0 + i * 28
    d.rectangle((bx, 150, bx + 24, 186), fill=(20, 20, 20) if i < 4 else (170, 30, 25))
    d.text((bx + 12, 168), ch, font=f(26), fill=(240, 240, 235), anchor="mm")
d.text((W // 2, 206), "單相二線  110V  10(40)A", font=f(15), fill=(30, 30, 30), anchor="mm")
d.text((W // 2, 222), "1200 rev/kWh   No. 660812", font=f(12), fill=(50, 50, 50), anchor="mm")
# the disc, edge-on: a thin bright band with its black mark, and the brake magnet behind it
d.rectangle((60, 262, W - 60, 300), fill=(44, 44, 42))
d.rectangle((54, 276, W - 54, 286), fill=(196, 198, 196))
d.rectangle((150, 276, 168, 286), fill=(15, 15, 15))
d.rectangle((110, 300, 178, 330), fill=(90, 70, 40))
# a sheen across the glass
gl = Image.new("L", (W, H), 0)
gd = ImageDraw.Draw(gl)
gd.polygon([(60, 70), (110, 70), (60, 230)], fill=60)
im = Image.composite(Image.new("RGB", (W, H), (255, 255, 255)), im, gl.filter(ImageFilter.GaussianBlur(8)))
d = ImageDraw.Draw(im)
# the terminal cover below, sealed with a lead seal and wire
d.rounded_rectangle((40, 372, W - 40, H - 56), 10, fill=(112, 114, 110), outline=(80, 82, 78), width=3)
for k in range(4):
    d.rectangle((70 + k * 42, 400, 96 + k * 42, 418), fill=(60, 60, 58))
d.ellipse((W // 2 - 8, 430, W // 2 + 8, 446), fill=(120, 118, 116))
d.line((W // 2, 446, W // 2 - 20, 470), fill=(90, 90, 90), width=1)
# grime: dust in the lower corners, streaks, noise
a = np.asarray(im).astype(np.float32)
y, x = np.mgrid[0:H, 0:W]
dust = np.clip((y / H) ** 3 * 0.35 + rng.normal(0, 0.03, (H, W)), 0, 0.5)[..., None]
a = a * (1 - dust) + np.array([96, 84, 64], np.float32) * dust
a += rng.normal(0, 5, a.shape[:2])[..., None]
Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save("textures/T_Meter_D.jpg", quality=92)
print("textures/T_Meter_D.jpg")

"""What the old CRTs show when you switch them on: one broadcast per flat, the altar every set
tunes to once all six are on, and the face. 1977 Taiwan TV, gone wrong.
python3 tools/make_tv.py  ->  textures/T_TV_0..7.png (320x240)"""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

FONT = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"
W, H = 320, 240
rng = np.random.default_rng(1977)

def F(s):
    return ImageFont.truetype(FONT, s)

def finish(im, i, grain=18, blur=0.7):
    im = im.filter(ImageFilter.GaussianBlur(blur))
    a = np.asarray(im).astype(np.float32)
    a += rng.normal(0, grain, a.shape[:2])[..., None]
    # 70s colour: washed, a little warm
    a = a * 0.86 + np.array([18, 10, 0])
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(f"textures/T_TV_{i}.png")

def caption(d, t, y=206, s=20, fill=(255, 255, 255)):
    for dx, dy in [(-2, 0), (2, 0), (0, -2), (0, 2)]:
        d.text((W // 2 + dx, y + dy), t, font=F(s), fill=(0, 0, 0), anchor="mm")
    d.text((W // 2, y), t, font=F(s), fill=fill, anchor="mm")

def person(d, cx, top, h, coat, head=(214, 190, 160), hair=(20, 16, 14), back=False):
    w = h * 0.36
    d.polygon([(cx - w * 0.45, top + h * 0.22), (cx + w * 0.45, top + h * 0.22), (cx + w * 0.6, top + h), (cx - w * 0.6, top + h)], fill=coat)
    r = h * 0.1
    d.ellipse((cx - r, top, cx + r, top + r * 2.3), fill=hair if back else head)
    if not back:
        d.rectangle((cx - r, top - r * 0.1, cx + r, top + r * 0.6), fill=hair)

# 0 — 2F A: the evening news, dated tomorrow
im = Image.new("RGB", (W, H), (40, 58, 96)); d = ImageDraw.Draw(im)
d.rectangle((0, 150, W, H), fill=(92, 70, 52))
person(d, 110, 60, 120, (40, 40, 52))
d.rectangle((190, 40, 300, 120), fill=(18, 18, 22)); d.rectangle((194, 44, 296, 116), fill=(70, 74, 66))
person(d, 245, 52, 66, (196, 120, 40), back=True)                  # a man in a vest, seen from behind
d.rectangle((0, 0, W, 24), fill=(150, 20, 16)); d.text((8, 3), "新聞快報", font=F(17), fill=(255, 240, 200))
d.text((W - 8, 4), "明日", font=F(15), fill=(255, 240, 200), anchor="ra")
caption(d, "苓雅區稽查員　夜間失聯", 196, 21)
caption(d, "民國六十六年　現場只尋獲噴漆一罐", 222, 13, (230, 220, 180))
finish(im, 0)

# 1 — 2F B: 歌仔戲, the actress never turns round; a face painted on the back of her head
im = Image.new("RGB", (W, H), (110, 14, 16)); d = ImageDraw.Draw(im)
for x in range(0, W, 22):
    d.rectangle((x, 0, x + 10, 150), fill=(140, 22, 20))
d.rectangle((0, 150, W, H), fill=(60, 40, 30)); d.rectangle((40, 0, 280, 14), fill=(200, 160, 50))
person(d, 160, 54, 140, (230, 210, 220), back=True)
d.ellipse((147, 58, 173, 86), fill=(232, 226, 220))
d.ellipse((152, 66, 158, 72), fill=(0, 0, 0)); d.ellipse((162, 66, 168, 72), fill=(0, 0, 0)); d.rectangle((156, 78, 165, 81), fill=(150, 0, 0))
caption(d, "莫閣起去矣", 210, 24)
finish(im, 1)

# 2 — 3F A: 布袋戲, the puppet hangs by its strings, mid-air, and there's an empty seat
im = Image.new("RGB", (W, H), (20, 14, 10)); d = ImageDraw.Draw(im)
d.rectangle((40, 20, 280, 170), fill=(160, 110, 30)); d.rectangle((60, 40, 260, 150), fill=(30, 20, 14))
for x in (70, 120, 170, 220, 250):
    d.rectangle((x, 20, x + 4, 40), fill=(200, 40, 30))
d.line((160, 40, 160, 76), fill=(220, 220, 200), width=1)
person(d, 160, 76, 70, (40, 90, 150))
d.ellipse((154, 70, 166, 84), fill=(240, 230, 210))
d.line((154, 92, 140, 120), fill=(240, 230, 210), width=3); d.line((166, 92, 180, 120), fill=(240, 230, 210), width=3)
d.rectangle((96, 120, 134, 148), fill=(40, 100, 60)); d.text((100, 124), "亡", font=F(22), fill=(200, 20, 20))
caption(d, "三缺一　等你來坐", 206, 22)
finish(im, 2)

# 3 — 3F B: a piecework advert; the material column says hair
im = Image.new("RGB", (W, H), (230, 214, 170)); d = ImageDraw.Draw(im)
d.text((W // 2, 30), "家庭代工", font=F(34), fill=(170, 20, 20), anchor="mm")
d.text((W // 2, 66), "在家輕鬆賺　免經驗", font=F(16), fill=(40, 30, 20), anchor="mm")
for k in range(5):
    x = 40 + k * 52
    d.rectangle((x, 90, x + 34, 150), fill=(245, 240, 230), outline=(60, 50, 40))
    d.ellipse((x + 8, 96, x + 26, 114), fill=(240, 236, 226), outline=(60, 50, 40))
    d.ellipse((x + 11, 106, x + 15, 110), fill=(220, 60, 80)); d.ellipse((x + 19, 106, x + 23, 110), fill=(220, 60, 80))
    for j in range(8):
        d.line((x + 4 + j * 4, 150, x + 2 + j * 4 + rng.integers(-3, 3), 168), fill=(20, 16, 14))
d.text((30, 182), "材料：頭髮", font=F(18), fill=(120, 10, 10))
d.text((30, 208), "論件計酬　洽：苓雅區　本樓", font=F(15), fill=(40, 30, 20))
finish(im, 3, 14, 0.5)

# 4 — 4F A: sign-off colour bars; someone in red stands in them
im = Image.new("RGB", (W, H), (0, 0, 0)); d = ImageDraw.Draw(im)
bars = [(192, 192, 192), (192, 192, 0), (0, 192, 192), (0, 192, 0), (192, 0, 192), (192, 0, 0), (0, 0, 192)]
for k, c in enumerate(bars):
    d.rectangle((k * W // 7, 0, (k + 1) * W // 7, 170), fill=c)
person(d, 205, 70, 100, (150, 8, 8), back=True)
d.rectangle((0, 170, W, H), fill=(14, 14, 20))
d.text((W // 2, 188), "本台節目播映完畢", font=F(18), fill=(230, 230, 230), anchor="mm")
d.text((W // 2, 216), "晚安　阿測", font=F(20), fill=(220, 40, 30), anchor="mm")
finish(im, 4, 10)

# 5 — 4F B: a security camera on this floor's corridor: you, from behind, and her behind you
im = Image.new("L", (W, H), 30); d = ImageDraw.Draw(im)
d.polygon([(0, H), (110, 90), (210, 90), (W, H)], fill=60)
d.rectangle((110, 20, 210, 90), fill=22)
person(d, 160, 96, 120, 120, 160, 20, back=True)
person(d, 186, 70, 128, 14, 210, 4, back=True)
d.rectangle((182, 86, 192, 150), fill=4)
d.text((10, 8), "LIVE  4F", font=F(16), fill=220); d.ellipse((92, 12, 102, 22), fill=200)
d.text((W - 10, H - 22), "03:14:07", font=F(15), fill=220, anchor="ra")
im = im.convert("RGB")
finish(im, 5, 26, 0.9)

# 6 — every set at once: the altar; the newest tablet carries your name
im = Image.new("RGB", (W, H), (26, 6, 4)); d = ImageDraw.Draw(im)
d.rectangle((40, 150, 280, 200), fill=(120, 18, 12))
for k in range(5):
    x = 70 + k * 40
    hh = 70 if k != 2 else 90
    d.rectangle((x, 150 - hh, x + 24, 150), fill=(60, 34, 14), outline=(200, 160, 60))
d.rectangle((150, 60, 174, 150), fill=(150, 120, 60), outline=(240, 200, 80))
for j, ch in enumerate("阿測之位"):
    d.text((162, 72 + j * 19), ch, font=F(16), fill=(30, 10, 5), anchor="mm")
for x in (52, 262):
    d.rectangle((x, 112, x + 8, 150), fill=(230, 220, 200)); d.ellipse((x - 2, 98, x + 10, 114), fill=(255, 200, 80))
d.text((W // 2, 24), "六台全開　開壇", font=F(24), fill=(240, 200, 80), anchor="mm")
caption(d, "借殼鎮基　稽查員歸位", 220, 18, (255, 220, 160))
finish(im, 6, 16)

# 7 — the face, too close
im = Image.new("RGB", (W, H), (6, 4, 4)); d = ImageDraw.Draw(im)
d.ellipse((70, 10, 250, 260), fill=(196, 186, 176))
for x in (118, 202):
    d.ellipse((x - 22, 92, x + 22, 128), fill=(4, 2, 2))
d.ellipse((140, 170, 180, 214), fill=(30, 4, 4))
d.rectangle((60, 0, 100, H), fill=(6, 4, 4)); d.rectangle((222, 0, 262, H), fill=(6, 4, 4)); d.rectangle((60, 0, 262, 34), fill=(6, 4, 4))
finish(im, 7, 22, 1.2)
print("ok")

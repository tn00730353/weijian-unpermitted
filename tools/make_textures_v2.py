"""Extra textures for build 2: portrait, newspaper, calendar, notices, grime decals.
Run from the repo root: python3 tools/make_textures_v2.py
All images are drawn here from scratch; the only outside asset is the WenQuanYi font (GPL w/ font exception)."""
import numpy as np, random
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = "textures/"
FONT = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"
rng = np.random.default_rng(77)
random.seed(77)

def font(sz):
    return ImageFont.truetype(FONT, sz)

def grain(img, amt=18):
    a = np.asarray(img).astype(np.float32)
    n = rng.normal(0, amt, a.shape[:2])[..., None]
    return Image.fromarray(np.clip(a + n, 0, 255).astype(np.uint8))

def age(img, yellow=(232, 214, 170), strength=0.55):
    a = np.asarray(img.convert("RGB")).astype(np.float32)
    h, w = a.shape[:2]
    y, x = np.mgrid[0:h, 0:w]
    r = np.sqrt(((x - w / 2) / (w / 2)) ** 2 + ((y - h / 2) / (h / 2)) ** 2)
    vig = np.clip(1.0 - 0.45 * r ** 2.2, 0.35, 1.0)[..., None]
    tint = np.array(yellow, np.float32) / 255.0
    a = a * (1 - strength) + a * tint * strength
    # foxing spots
    spots = np.zeros((h, w), np.float32)
    for _ in range(40):
        cx, cy, rr = rng.integers(0, w), rng.integers(0, h), rng.integers(2, 14)
        spots += np.exp(-(((x - cx) ** 2 + (y - cy) ** 2) / (2.0 * rr * rr))) * rng.uniform(0.1, 0.4)
    a = a * vig * (1 - np.clip(spots, 0, 0.6)[..., None] * np.array([0.3, 0.45, 0.7]))
    return grain(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)), 10)

def portrait():
    w, h = 512, 660
    img = Image.new("L", (w, h), 150)
    d = ImageDraw.Draw(img)
    # studio backdrop gradient
    for yy in range(h):
        d.line([(0, yy), (w, yy)], fill=int(165 - 50 * yy / h))
    # shoulders in a dark tunic, a head with no features (the photo has been rubbed)
    d.ellipse([60, 430, 452, 900], fill=38)
    d.rectangle([200, 380, 312, 470], fill=70)
    d.ellipse([150, 140, 362, 430], fill=96)
    d.ellipse([150, 120, 362, 260], fill=30)          # hair
    img = img.filter(ImageFilter.GaussianBlur(6))
    d = ImageDraw.Draw(img)
    # the face has been scratched out
    for _ in range(140):
        x0 = rng.integers(175, 335); y0 = rng.integers(220, 400)
        d.line([(x0, y0), (x0 + rng.integers(-60, 60), y0 + rng.integers(-12, 12))], fill=int(rng.integers(150, 230)), width=1)
    img = img.filter(ImageFilter.GaussianBlur(0.8))
    rgb = Image.merge("RGB", [img, img.point(lambda v: v * 0.93), img.point(lambda v: v * 0.78)])
    rgb = age(rgb, (226, 200, 160), 0.6)
    # white paper border
    framed = Image.new("RGB", (w + 40, h + 40), (214, 204, 182))
    framed.paste(rgb, (20, 20))
    framed.resize((384, 512), Image.LANCZOS).save(OUT + "T_Portrait_D.jpg", quality=88)

def newspaper():
    w, h = 512, 704
    img = Image.new("RGB", (w, h), (214, 208, 190))
    d = ImageDraw.Draw(img)
    d.text((24, 14), "港都晚報", font=font(64), fill=(30, 28, 26))
    d.line([(16, 92), (w - 16, 92)], fill=(40, 40, 40), width=3)
    d.text((24, 104), "都市更新條例 三讀", font=font(40), fill=(25, 25, 25))
    # a grey halftone photo block
    d.rectangle([24, 160, 300, 360], fill=(120, 116, 108))
    for yy in range(164, 356, 6):
        for xx in range(28, 296, 6):
            v = 0.5 + 0.5 * np.sin(xx * 0.03) * np.cos(yy * 0.04)
            d.ellipse([xx, yy, xx + 3 * v + 1, yy + 3 * v + 1], fill=(60, 58, 55))
    # columns of text, set as unreadable grey lines (vertical columns like a real paper)
    body = font(15)
    filler = "本市舊公寓頂樓加蓋問題嚴重住戶表示不知情里長呼籲儘速申報違章建築拆除隊將於年底前完成第一階段清查"
    for col in range(9):
        x = w - 34 - col * 21
        if x < 320:
            y0 = 380
        else:
            y0 = 160
        for row in range((h - 30 - y0) // 16):
            ch = filler[(col * 31 + row * 7) % len(filler)]
            d.text((x, y0 + row * 16), ch, font=body, fill=(55, 52, 48))
    for col in range(14):
        x = 290 - col * 21
        for row in range(18):
            ch = filler[(col * 13 + row * 5) % len(filler)]
            d.text((x, 384 + row * 16), ch, font=body, fill=(55, 52, 48))
    age(img, (230, 220, 190), 0.35).save(OUT + "T_Newspaper_D.jpg", quality=86)

def calendar(name="T_Calendar_D.jpg", year="民國六十六年", month="七月", day="15", week="星期五", line1="農曆 五月 廿九", line2="宜：入宅　忌：動土 修造", aged=0.45):
    """A leaf of a tear-off calendar. The lunar day is the real one for that date; weekdays are green."""
    w, h = 360, 520
    img = Image.new("RGB", (w, h), (226, 222, 210))
    d = ImageDraw.Draw(img)
    ink = (24, 84, 58)
    d.rectangle([0, 0, w, 70], fill=(150, 22, 20))
    d.text((w / 2, 35), year, font=font(40), fill=(245, 220, 160), anchor="mm")
    d.text((30, 108), month, font=font(44), fill=ink, anchor="lm")
    d.text((w - 30, 108), week, font=font(34), fill=ink, anchor="rm")
    d.text((w / 2, 262), day, font=font(236), fill=ink, anchor="mm")
    d.line([(24, 396), (w - 24, 396)], fill=ink, width=2)
    d.text((w / 2, 424), line1, font=font(30), fill=ink, anchor="mm")
    d.text((w / 2, 468), line2, font=font(23), fill=(150, 20, 18), anchor="mm")
    age(img, (230, 210, 170), aged).save(OUT + name, quality=86)

def notice(name, title, lines, accent):
    w, h = 384, 512
    img = Image.new("RGB", (w, h), (232, 230, 222))
    d = ImageDraw.Draw(img)
    d.text((24, 22), title, font=font(46), fill=accent)
    d.line([(20, 86), (w - 20, 86)], fill=accent, width=3)
    y = 104
    for ln in lines:
        d.text((26, y), ln, font=font(26), fill=(35, 35, 35))
        y += 40
    # tape at the corners
    for cx in (10, w - 70):
        d.rectangle([cx, 0, cx + 60, 22], fill=(210, 200, 160))
    age(img, (235, 225, 195), 0.4).save(OUT + name, quality=86)

def grime():
    """RGBA water stain that runs down a wall (for Decal nodes; Godot decals project along -Y)."""
    w, h = 256, 512
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    a = np.zeros((h, w), np.float32)
    for _ in range(18):
        cx = rng.uniform(30, w - 30)
        width = rng.uniform(4, 22)
        length = rng.uniform(0.3, 1.0) * h
        top = rng.uniform(0, 40)
        wob = cx + 6 * np.sin(y * rng.uniform(0.01, 0.03) + rng.uniform(0, 6))
        streak = np.exp(-((x - wob) ** 2) / (2 * width * width))
        fade = np.clip(1 - (y - top) / length, 0, 1) * (y > top)
        a += streak * fade * rng.uniform(0.25, 0.6)
    # a band of damp along the top edge
    a += np.exp(-(y / 50.0)) * 0.7
    noise = np.asarray(Image.fromarray((rng.random((h // 8, w // 8)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)).astype(np.float32) / 255
    a = np.clip(a * (0.55 + 0.6 * noise), 0, 0.92)
    rgb = np.zeros((h, w, 3), np.float32)
    rgb[..., 0] = 52; rgb[..., 1] = 46; rgb[..., 2] = 32
    rgba = np.dstack([rgb, a * 255]).astype(np.uint8)
    Image.fromarray(rgba, "RGBA").save(OUT + "T_Grime_D.png")

def mould():
    """Round damp patch for ceilings and corners."""
    s = 256
    y, x = np.mgrid[0:s, 0:s].astype(np.float32)
    r = np.sqrt((x - s / 2) ** 2 + (y - s / 2) ** 2) / (s / 2)
    noise = np.asarray(Image.fromarray((rng.random((s // 6, s // 6)) * 255).astype(np.uint8)).resize((s, s), Image.BICUBIC)).astype(np.float32) / 255
    a = np.clip((1 - r + 0.35 * (noise - 0.5)) * 1.6, 0, 1)
    ring = np.exp(-((r - 0.75 + 0.2 * (noise - 0.5)) ** 2) / 0.004) * 0.6
    a = np.clip(a * 0.55 + ring, 0, 0.9)
    rgb = np.dstack([np.full((s, s), 46.0), np.full((s, s), 44.0), np.full((s, s), 30.0)])
    Image.fromarray(np.dstack([rgb, a * 255]).astype(np.uint8), "RGBA").save(OUT + "T_Mould_D.png")

def flyers():
    """Sheet of 通水管 / 搬家 stickers stuck on stair walls."""
    w, h = 512, 256
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    items = [("通水管", "抓漏 防水"), ("搬家", "免費估價"), ("收購", "舊家具"), ("開鎖", "24小時"), ("抽化糞池", "")]
    cols = [(240, 230, 60), (250, 250, 250), (90, 200, 90), (250, 120, 40), (240, 230, 60)]
    for i, (a, b) in enumerate(items):
        x = 10 + (i % 3) * 168 + random.randint(-6, 6)
        y = 10 + (i // 3) * 124 + random.randint(-6, 6)
        d.rectangle([x, y, x + 150, y + 108], fill=cols[i] + (255,))
        d.text((x + 8, y + 6), a, font=font(34), fill=(200, 20, 20, 255))
        d.text((x + 8, y + 50), b, font=font(22), fill=(20, 20, 20, 255))
        d.text((x + 8, y + 80), "0" + "".join(str(random.randint(0, 9)) for _ in range(3)) + "-XXX-XXX", font=font(16), fill=(20, 20, 20, 255))
    img.save(OUT + "T_Flyers_D.png")

portrait(); newspaper(); calendar()
calendar("T_CalendarNew_D.jpg", "民國一一五年", "十二月", "18", "星期五", "農曆 十一月 初十", "宜：搬家　忌：開光 安床", 0.2)
notice("T_Notice_Water_D.jpg", "停水通知", ["本大樓水塔清洗", "十二月二十日", "上午九時至下午五時", "請住戶事先儲水", "", "　　　管理委員會"], (20, 60, 150))
notice("T_Notice_Survey_D.jpg", "都更測量公告", ["本棟將進行現況測量", "請住戶配合開門", "未申報之增建", "一律依法拆除", "", "　　違章建築查報隊"], (150, 20, 18))
grime(); mould(); flyers()
print("ok")

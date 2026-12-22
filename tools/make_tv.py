"""What the old CRTs show when you switch them on: real photographs, cut together like a broadcast
of the time (four shots to a channel; scripts/eggs.gd pans across them and cuts), and two pieces
filmed in the game itself (the security camera on 4F and the face, tools/tv_render.gd).

    python3 tools/make_tv.py [cache dir] [dir with tv_render.gd's frames]
        ->  textures/T_TV_0..7.jpg, tv-credits.txt

The photographs are CC BY 2.0, from Flickr by way of Google's Open Images. Nobody in them has
anything to do with this story: they are shown as they were taken, every face is under a mosaic,
and no one is put into a scene they were not in. Gods, their processions and their temples are shown
plainly: no ghost story is written over them.
"""
import os
import sys
import urllib.request

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "build", "tv")
FILM = sys.argv[2] if len(sys.argv) > 2 else CACHE
FONT = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"
W, H = 512, 384
rng = np.random.default_rng(1977)

# name: (Open Images id, set, title, photographer, page on Flickr, faces [(cx, cy, w, h)] as
# fractions of the picture)
PHOTOS = {
    "opera_two": ("c577e98cee20c324", "train", "Chinese Opera", "Kheoh Yee Wei", "yeewei/364155536",
                  [(.198, .39, .105, .15), (.808, .455, .10, .16)]),
    "opera_stage": ("68fff0db187ba786", "train", "Chinese Opera", "insatiablemunch", "insatiablemunchies/14685798259",
                    [(.656, .585, .06, .09)]),
    "opera_three": ("265a2d714dabc537", "test", "Peking Opera: The Legend of the White Snake", "Just some dust", "craigallen/6986544727",
                    [(.29, .23, .11, .19), (.565, .34, .10, .17), (.72, .345, .10, .16)]),
    "lanterns": ("9f029d968cc14eed", "train", "Pingxi Sky Lantern Festival 2014 in Taiwan", "Jirka Matousek", "jirka_matousek/12431705994", []),
    "night_street": ("1d6b1369685ebaf9", "train", "Tainan Sacrificial Rites Martial Temple", "keiichiro shikano", "k16/6930792353", [(.424, .775, .03, .05)]),
    "altar_men": ("5ab06fb9c4c4d4b6", "train", "Hong Lu Di Temple, Taipei, Taiwan", "Jirka Matousek", "jirka_matousek/9205373245",
                  [(.742, .475, .06, .10), (.125, .465, .06, .10)]),
    "god": ("366f49b867abab37", "train", "台南 / Tainan - 祭典武廟", "Blowing Puffer Fish", "changyisheng/11515622623",
            [(.07, .62, .09, .08), (.155, .635, .08, .08), (.275, .62, .08, .08), (.735, .615, .05, .05), (.885, .62, .05, .06), (.96, .615, .06, .06)]),
    "generals": ("79e9a91bc0bf40c6", "train", "Baoan Temple, Yeliu, Taiwan", "yeowatzup", "yeowatzup/2364623710",
                 [(.235, .345, .38, .25), (.77, .69, .34, .26)]),
    "smoke": ("9f8d132f39449cb7", "train", "Longshan Temple, Taipei", "Jirka Matousek", "jirka_matousek/16259889186",
              [(.635, .40, .05, .08), (.68, .37, .05, .08), (.18, .41, .05, .08), (.40, .43, .05, .06), (.335, .42, .04, .06), (.45, .43, .04, .06)]),
    "crowd": ("3ceca3e8dd57ac44", "train", "Temple in Taipei", "Jirka Matousek", "jirka_matousek/9213166816",
              [(.135, .62, .17, .24), (.335, .35, .08, .11), (.48, .37, .06, .10), (.60, .37, .10, .13), (.77, .28, .15, .24), (.95, .20, .16, .28), (.02, .37, .10, .12), (.21, .41, .10, .10), (.33, .60, .16, .2)]),
    "sewing": ("06af440abff5af5f", "train", "sewing", "James Creegan", "lostseouls/1855573736", [(.69, .27, .24, .36)]),
    "silk": ("f3777d274980066d", "train", "china tour suzhou silk factory dead worm from cocoon", "Ben Burkland Carolyn Cook", "chinaspree/2093411097", []),
    "machines": ("7119f20a94c5f628", "test", "China Factory Making Bottles", "The China Sourcing Experts", "thechinasourcingexperts/14078168982", []),
}

# channel: four shots, each (photograph, crop x0 y0 x1 y1, big caption, small caption)
SHOW = {
    0: [("night_street", (0, .1, 1, .98), "新聞快報", "苓雅區稽查員　夜間失聯"),
        ("smoke", (.0, .05, 1, 1), "地方消息", "附近廟宇　香火照常"),
        ("night_street", (.12, .45, .62, .95), "最後出現地點", "永泰街　播出日期：明日"),
        ("crowd", (0, .0, 1, 1), "生活新聞", "信眾進香　祈求平安")],
    1: [("opera_two", (0, .08, 1, 1), "", "郎君啊　夜深矣"),
        ("opera_three", (.05, 0, .95, 1), "", "莫閣起去矣"),
        ("opera_stage", (.18, .02, .98, 1), "地方戲曲", "今晚　千秋戲"),
        ("opera_two", (.55, .22, 1, .92), "", "伊佇你後壁")],
    2: [("god", (.05, .02, .95, .92), "遶境實況", "神將出巡"),
        ("generals", (0, .05, 1, .85), "", "陣頭開路　熱鬧非凡"),
        ("altar_men", (0, 0, 1, 1), "", "信眾參香　祈求平安"),
        ("night_street", (.0, .1, .9, .98), "路線異動", "隊伍繞過永泰街")],
    3: [("sewing", (.05, 0, 1, 1), "家庭代工", "在家輕鬆賺　免經驗"),
        ("silk", (.05, .1, 1, 1), "", "一條一條　用手抽"),
        ("machines", (0, 0, 1, 1), "論件計酬", "材料：頭髮"),
        ("silk", (.6, .3, 1, .75), "意者請洽", "苓雅區　本樓")],
    4: [("lanterns", (0, 0, .95, 1), "", "本台節目　全部播映完畢"),
        ("lanterns", (.3, .0, .85, .6), "晚安", ""),
        ("BARS", None, "", "請記得關閉電視機"),
        ("lanterns", (0, .45, .7, 1), "晚安", "阿測")],
    6: [("lanterns", (.1, .0, .8, .7), "六台全開", ""),
        ("night_street", (.1, .2, .95, .98), "下一個節目", "永泰街七十七號"),
        ("lanterns", (.4, .05, .72, .4), "", "阿測"),
        ("BARS", None, "", "請不要關閉電視機")],
}


def F(s):
    return ImageFont.truetype(FONT, s)


def photo(name):
    pid, part = PHOTOS[name][:2]
    p = os.path.join(CACHE, pid + ".jpg")
    if not os.path.exists(p):
        os.makedirs(CACHE, exist_ok=True)
        urllib.request.urlretrieve("https://open-images-dataset.s3.amazonaws.com/%s/%s.jpg" % (part, pid), p)
    return Image.open(p).convert("RGB")


def mosaic(im, faces):
    """Every face in nine or so flat blocks: no one can be told by it."""
    iw, ih = im.size
    for cx, cy, w, h in faces:
        x0, y0, x1, y1 = [int(v) for v in ((cx - w / 2) * iw, (cy - h / 2) * ih, (cx + w / 2) * iw, (cy + h / 2) * ih)]
        x0, y0, x1, y1 = max(0, x0), max(0, y0), min(iw, x1), min(ih, y1)
        n = 7 if w > 0.1 else 5
        bit = im.crop((x0, y0, x1, y1))
        bit = bit.resize((n, max(3, round(n * (y1 - y0) / (x1 - x0)))), Image.BOX).resize(bit.size, Image.NEAREST)
        im.paste(bit, (x0, y0))
    return im


def fit(im, box):
    iw, ih = im.size
    x0, y0, x1, y1 = box[0] * iw, box[1] * ih, box[2] * iw, box[3] * ih
    want = W / H
    if (x1 - x0) / (y1 - y0) > want:
        c, half = (x0 + x1) / 2, (y1 - y0) * want / 2
        x0, x1 = c - half, c + half
    else:
        c, half = (y0 + y1) / 2, (x1 - x0) / want / 2
        y0, y1 = c - half, c + half
    return im.crop((int(x0), int(y0), int(x1), int(y1))).resize((W, H), Image.LANCZOS)


def broadcast(im):
    """The set's own colours: faded, a little warm, the colour smeared sideways, soft."""
    y, cb, cr = im.convert("YCbCr").split()
    y = y.resize((330, H), Image.BILINEAR).resize((W, H), Image.BICUBIC)
    smear = lambda c: c.resize((90, H // 3), Image.BILINEAR).resize((W, H), Image.BICUBIC)
    im = Image.merge("YCbCr", (y, smear(cb), smear(cr))).convert("RGB")
    im = ImageEnhance.Color(im).enhance(0.82)
    a = np.asarray(im).astype(np.float32)
    a = 255 * np.clip(a / 255, 0, 1) ** 0.92 * 0.86 + np.array([20, 13, 6])
    a += rng.normal(0, 5, a.shape[:2])[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def caption(im, big, small):
    d = ImageDraw.Draw(im)
    def put(x, y, t, s, fill, anchor):
        d.text((x, y), t, font=F(s), fill=fill, anchor=anchor, stroke_width=3, stroke_fill=(12, 10, 14))
    if big:
        w = d.textlength(big, font=F(30)) + 28
        d.rectangle((42, 38, 42 + w, 82), fill=(150, 24, 20))
        d.text((56, 60), big, font=F(30), fill=(250, 238, 200), anchor="lm")
    if small:
        put(W // 2, H - 62, small, 32, (250, 248, 238), "mm")
    return im


def bars():
    im = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(im)
    for k, c in enumerate([(190, 190, 190), (190, 190, 0), (0, 190, 190), (0, 190, 0), (190, 0, 190), (190, 0, 0), (0, 0, 190)]):
        d.rectangle((k * W / 7, 0, (k + 1) * W / 7, H * .72), fill=c)
    for k, c in enumerate([(0, 0, 190), (16, 16, 16), (190, 0, 190), (16, 16, 16), (0, 190, 190), (16, 16, 16), (190, 190, 190)]):
        d.rectangle((k * W / 7, H * .72, (k + 1) * W / 7, H), fill=c)
    return im


def main():
    for ch, shots in SHOW.items():
        sheet = Image.new("RGB", (W * 2, H * 2))
        for i, (name, box, big, small) in enumerate(shots):
            im = bars() if name == "BARS" else fit(mosaic(photo(name), PHOTOS[name][5]), box)
            sheet.paste(caption(broadcast(im), big, small), (W * (i % 2), H * (i // 2)))
        sheet.save(os.path.join(ROOT, "textures", "T_TV_%d.jpg" % ch), quality=88)
    # filmed in the game: eight pictures of the corridor camera, four of the face
    for ch, n, cols, rows, size in ((5, 8, 4, 2, (256, 192)), (7, 4, 2, 2, (512, 384))):
        if not os.path.exists(os.path.join(FILM, "tv%d_0.png" % ch)):
            print("no film for", ch)
            continue
        sheet = Image.new("RGB", (cols * size[0], rows * size[1]))
        for i in range(n):
            im = Image.open(os.path.join(FILM, "tv%d_%d.png" % (ch, i))).convert("RGB")
            im = im.resize(size, Image.LANCZOS)
            if ch == 5:
                a = np.asarray(im.convert("L")).astype(np.float32)
                a = np.clip(255 * (a / 255) ** 0.62 * 1.15 + 8 + rng.normal(0, 9, a.shape), 0, 255)
                im = Image.merge("RGB", [Image.fromarray((a * k).clip(0, 255).astype(np.uint8)) for k in (.86, 1.0, .9)])
                d = ImageDraw.Draw(im)
                d.text((14, 12), "4F 走廊", font=F(15), fill=(225, 240, 228))
                d.text((size[0] - 14, size[1] - 14), "03:14:%02d" % (7 + i), font=F(14), fill=(225, 240, 228), anchor="rs")
            sheet.paste(im, ((i % cols) * size[0], (i // cols) * size[1]))
        sheet.save(os.path.join(ROOT, "textures", "T_TV_%d.jpg" % ch), quality=88)
    used = {s[0] for sh in SHOW.values() for s in sh}
    with open(os.path.join(ROOT, "tv-credits.txt"), "w", encoding="utf-8") as w:
        w.write("電視畫面用的真實照片（《違建 UNPERMITTED》）\n"
                "授權：CC BY 2.0　https://creativecommons.org/licenses/by/2.0/\n"
                "改動：裁切、調色、加字幕、臉部打馬賽克。照片裡的人和遊戲故事無關。\n\n")
        for k, (pid, _, title, who, page, _f) in PHOTOS.items():
            if k in used:
                w.write("%s — %s\n  https://www.flickr.com/photos/%s\n" % (title, who, page))


if __name__ == "__main__":
    main()

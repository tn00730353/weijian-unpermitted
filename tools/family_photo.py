# Builds textures/T_Family{1,2,3}_D.jpg: old studio group photos from the six mosaic portraits.
# Usage: python3 tools/family_photo.py .
import random, glob, sys
from PIL import Image, ImageFilter, ImageOps, ImageDraw, ImageChops
root = sys.argv[1]
def longer(im):
    # the studio portraits stop at the chest: carry the clothes on down so a body continues
    w, h = im.size
    out = Image.new("RGB", (w, int(h * 1.5)))
    out.paste(im.crop((0, 0, w, h - 24)), (0, 0))
    strip = im.crop((0, h - 30, w, h - 24)).resize((w, out.size[1] - h + 24))
    out.paste(strip.filter(ImageFilter.GaussianBlur(2)), (0, h - 24))
    return out
src = [longer(Image.open(f"{root}/textures/T_Portrait{s}_D.jpg").convert("RGB")) for s in ["", "2", "3", "4", "5", "6"]]
def cut(im):
    # a person-shaped matte for the studio portraits: head, neck, shoulders down to the bottom
    w, H0 = im.size
    h = H0 / 1.5
    m = Image.new("L", (w, H0), 0)
    d = ImageDraw.Draw(m)
    d.ellipse((w*0.29, h*0.06, w*0.71, h*0.56), fill=255)
    d.rectangle((w*0.40, h*0.45, w*0.60, h*0.64), fill=255)
    d.polygon([(w*0.02, H0), (w*0.06, h*0.74), (w*0.18, h*0.63), (w*0.38, h*0.58), (w*0.62, h*0.58),
               (w*0.82, h*0.63), (w*0.94, h*0.74), (w*0.98, H0)], fill=255)
    return m.filter(ImageFilter.GaussianBlur(5))
W, H = 768, 512
for n in range(1, 4):
    rnd = random.Random(n * 31)
    bgc = (196, 178, 146)
    out = Image.new("RGB", (W, H), bgc)
    d = ImageDraw.Draw(out)
    # painted studio backdrop: soft lighter centre
    glow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(glow).ellipse((W*0.15, H*0.05, W*0.85, H*0.95), fill=255)
    out = Image.composite(Image.new("RGB", (W, H), (222, 205, 172)), out, glow.filter(ImageFilter.GaussianBlur(90)))
    order = list(range(6)); rnd.shuffle(order)
    back = order[:3] if n != 2 else order[:4]
    front = order[3:5] if n != 2 else order[4:6]
    people = []
    # back row standing: bigger, higher
    bw = 200 if len(back) == 3 else 165
    for i, k in enumerate(back):
        x = W/2 - (len(back)-1)*bw*0.5 + i*bw
        people.append((k, x, 0.6, 30 + rnd.randint(-8, 8)))
    for i, k in enumerate(front):
        x = W/2 - (len(front)-1)*bw*0.55 + i*bw*1.1
        people.append((k, x, 0.64, 190 + rnd.randint(-5, 5)))
    for j, (k, x, sc, y) in enumerate(people):
        im = src[k]
        im = im.resize((int(384*sc), int(768*sc)))
        m = cut(src[k]).resize(im.size)
        out.paste(im, (int(x - im.size[0]/2), int(y)), m)
    # front row's knees and the bench: a dark band
    d = ImageDraw.Draw(out)
    d.rectangle((0, H-36, W, H), fill=(70, 58, 46))
    # the scratched face: the person at the edge of the back row, scraped to the paper
    k, x, sc, y = people[0] if n % 2 else people[len(back)-1]
    fx, fy = x, y + 512*sc*0.3
    for t in range(140):
        a = rnd.uniform(-1, 1)
        x0 = fx + rnd.uniform(-30, 24); y0 = fy + rnd.uniform(-34, 34)
        d.line((x0, y0, x0 + rnd.uniform(8, 26), y0 + a*rnd.uniform(10, 30)), fill=(236, 228, 210), width=rnd.randint(2, 4))
    # age: sepia, grain, faded edges, a white border
    g = ImageOps.grayscale(out)
    out = ImageOps.colorize(g, (48, 34, 22), (236, 220, 188))
    noise = Image.effect_noise((W, H), 18).convert("L")
    out = Image.blend(out, ImageOps.colorize(noise, (60, 50, 40), (220, 205, 180)), 0.08)
    vig = Image.new("L", (W, H), 0)
    ImageDraw.Draw(vig).ellipse((-W*0.1, -H*0.15, W*1.1, H*1.15), fill=255)
    out = Image.composite(out, Image.new("RGB", (W, H), (150, 120, 80)), vig.filter(ImageFilter.GaussianBlur(70)))
    card = Image.new("RGB", (W + 48, H + 48), (226, 214, 188))
    card.paste(out, (24, 24))
    # a water stain in one corner
    st = Image.new("L", card.size, 0)
    ImageDraw.Draw(st).ellipse((card.size[0]*0.7, card.size[1]*0.62, card.size[0]*1.1, card.size[1]*1.1), fill=90)
    card = Image.composite(Image.new("RGB", card.size, (150, 118, 70)), card, st.filter(ImageFilter.GaussianBlur(30)))
    card.resize((512, 352), Image.LANCZOS).save(f"{root}/textures/T_Family{n}_D.jpg", quality=88)

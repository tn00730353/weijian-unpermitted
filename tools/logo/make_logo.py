#!/usr/bin/env python3
"""The game's own lettering and mark: the logo, the app icons, the splash.

    python3 tools/logo/make_logo.py FOLDER_WITH_NotoSansTC.ttf     (needs node with playwright, Pillow)

Two flat colours, no shading, no textures. 違建 is drawn here stroke by stroke, not set in a font:
two old blocks of flats on one foundation. The 口 in 違 is the one window still lit, and on 建
somebody has put up one more floor, in tin, without asking. The icon is that house: three floors
as on the plan, a red one on top that is not, one light on.

Writes icon.png (1024), icon_fg.png, icon_bg.png (432, Android's two layers), splash.png,
textures/T_Logo.png, shell/logo.png."""
import os
import subprocess
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
TMP = os.path.join(ROOT, "build", "logo")
os.makedirs(TMP, exist_ok=True)

BONE, RED, INK = "#ece4d2", "#cf3522", "#16130f"

# ---- the two words
h, v = 6.4, 8.6                      # a horizontal stroke is thinner than an upright one
def H(x0,x1,y,t=h): return f"M{x0} {y-t/2}H{x1}V{y+t/2}H{x0}Z "
def V(x,y0,y1,t=v): return f"M{x-t/2} {y0}H{x+t/2}V{y1}H{x-t/2}Z "
def Q(*p):
    a=sum(p[i-1][0]*p[i][1]-p[i][0]*p[i-1][1] for i in range(len(p)))
    if a<0: p=p[::-1]
    return "M"+" L".join("%g %g"%q for q in p)+"Z "
G=121                            # the ground
WIN=(43.5,46.2,41.5,30.6)
def wei(o=""):
    d=Q((3.5,5),(9.5,1.4),(20.5,13.6),(14.2,18.6))                                      # 點
    d+=H(0,18.3,42)+V(14,38.8,G+1)                                                          # 折
    d+=V(54,-3,32)+H(38,90.3,13.5)+V(86,13.5,32)                                         # 丨 ㇕
    d+=H(29,99,31.6)
    x,y,w,hh=WIN; d+=H(x-7.4,x+w+7.4,y-h/2)+H(x-7.4,x+w+7.4,y+hh+h/2)+V(x-7.4+v/2-.6,y-2,y+hh+2,7.4)+V(x+w+7.4-v/2+.6,y-2,y+hh+2,7.4)
    d+=H(33,95,91.5)+V(44,91.5,104)+H(39.7,99,106)+V(69,84,G+1)
    return d
def jian():
    d=H(1,27,16.5)+Q((17.2,18),(26.6,18),(14.4,55),(5,55))+H(4.6,27,56)     # 廴
    d+=Q((18.4,58),(27,52.8),(27,57),(22.6,86),(9.4,G+1),(-1.2,G+1),(13.6,86))
    d+=Q((2.6,74),(10,69.5),(37.2,G+1),(25.2,G+1))
    d+=H(42,91.3,16.5)+V(87,16.5,50)+H(31,100,33.4)+H(42,91.3,50.2)+H(40,93,67)+H(33,99,83.6)
    d+=V(65,14,107)
    return d


def lit():
    x, y, w, hh = WIN
    p = (w - 3 * 2.3) / 4      # four panes between three bars
    return "".join(f'<rect x="{x + i * (p + 2.3):.3f}" y="{y}" width="{p:.3f}" height="{hh}" fill="{RED}"/>' for i in range(4))


def shed(cx, y):
    return f'''<g transform="translate({cx} {y})rotate(-3)" fill="{RED}">
    <path fill-rule="evenodd" d="M-15.5 .6V-19L15.5 -23V.6H11.4V-12.4H5.4V.6Z M-10 -12.6V-5.2H-.4V-12.6Z"/><path d="M-21.5 -16.6L21.5 -22.2V-27.6L-21.5 -22Z"/>
    <path d="M11 -25V-41M4.6 -38h13M6.4 -33.6h9.4" stroke="{RED}" stroke-width="1.9" fill="none"/></g>'''


def logo():
    gap = 113
    one = wei() + H(-6, gap + 104, G + 3.2, 7.4) + Q((gap + 103, G + 1), (gap + 103, G - .5), (gap + 110, G - 6.5), (gap + 110, G + 6.9), (gap + 103, G + 6.9))
    return f'''{lit()}<path fill="{BONE}" d="{one}"/><path transform="translate({gap} 0)" fill="{BONE}" d="{jian()}"/>{shed(gap + 65, 13.6)}
    <text x="-7.2" y="146" font-family="Noto" font-weight="700" font-size="12.4" letter-spacing="14.05" fill="{BONE}">UNPERMITTED</text>'''


# ---- the house, in a box of 1024
def house():
    x0, x1, y0 = 232, 792, 452
    s = f'<path fill="{BONE}" d="M{x0} {y0}H{x1}V1600H{x0}Z"/>'
    for r in range(6):
        for c in range(2):
            x, y = x0 + 62 + c * 236, y0 + 70 + r * 206
            s += f'<rect x="{x}" y="{y}" width="200" height="136" fill="{RED if (r, c) == (1, 0) else INK}"/>'
            s += "".join(f'<path d="M{x + 50 * k} {y}v136" stroke="{BONE}" stroke-width="13"/>' for k in (1, 2, 3))
    return s + f'''<g transform="translate(556 {y0 + 2})rotate(-5)" fill="{RED}">
    <path fill-rule="evenodd" d="M-206 18V-180L206 -240V18Z M-138 -122V-30H-4V-122Z"/><path fill="{INK}" d="M66 6v-156h88V-2Z"/><path d="M-280 -154L280 -230V-288L-280 -212Z"/>
    <path d="M150 -262V-392M70 -366h160M92 -318h116" stroke="{RED}" stroke-width="22" fill="none"/></g>'''


def at(scale, y):
    return f'<g transform="translate(512 {y})scale({scale})translate(-512 -512)">{house()}</g>'


SVG = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="%s" width="%d" height="%d">%s</svg>'
SHOT = """const {chromium}=require('playwright');(async()=>{const b=await chromium.launch();for(const a of process.argv.slice(1)){
const [f,w,h]=a.split(',');const p=await b.newPage({viewport:{width:+w,height:+h}});await p.goto('file://'+f+'.html');await p.waitForTimeout(400);
await p.screenshot({path:f+'.png',omitBackground:true});await p.close()}await b.close()})()"""


def draw(name, box, w, h, body):
    style = "<style>@font-face{font-family:Noto;src:url(file://%s)}</style>" % os.path.join(os.path.abspath(sys.argv[1]), "NotoSansTC.ttf")
    p = os.path.join(TMP, name)
    open(p + ".html", "w", encoding="utf-8").write("<meta charset=utf-8>" + style + '<body style="margin:0">' + SVG % (box, w, h, body))
    subprocess.run(["node", "-e", SHOT, "%s,%d,%d" % (p, w, h)], check=True)
    return Image.open(p + ".png").convert("RGBA")


def main():
    wide = draw("logo", "-12 -34 241 186", 1928, 1488, logo())
    box = wide.getbbox()
    wide = wide.crop((box[0] - 8, box[1] - 8, box[2] + 8, box[3] + 8))
    sized = lambda w: wide.resize((w, round(wide.height * w / wide.width)), Image.LANCZOS)
    sized(1024).save(os.path.join(ROOT, "textures", "T_Logo.png"), optimize=True)
    sized(560).save(os.path.join(ROOT, "shell", "logo.png"), optimize=True)
    full = "0 0 1024 1024"
    wall = f'<rect width="1024" height="1024" fill="{INK}"/>'
    draw("icon", full, 1024, 1024, wall + at(1, 540)).convert("RGB").save(os.path.join(ROOT, "icon.png"), optimize=True)
    # Android shows the middle two thirds of these, cut to a circle or a square
    draw("fg", full, 1024, 1024, at(.62, 548)).resize((432, 432), Image.LANCZOS).save(os.path.join(ROOT, "icon_fg.png"), optimize=True)
    Image.new("RGB", (432, 432), INK).save(os.path.join(ROOT, "icon_bg.png"), optimize=True)
    s = Image.new("RGB", (1280, 720), (0, 0, 0))
    m = sized(600)
    s.paste(m, ((1280 - m.width) // 2, (720 - m.height) // 2 - 20), m)
    s.save(os.path.join(ROOT, "splash.png"), optimize=True)
    print("logo", sized(1024).size, "icons and splash written")


main()

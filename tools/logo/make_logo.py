#!/usr/bin/env python3
"""The game's own lettering and picture: the logo, the app icons, the splash.

    python3 tools/logo/make_logo.py FOLDER_WITH_NotoSansTC.ttf     (needs node with playwright, Pillow)

違建 is drawn here stroke by stroke, not set in a font: two old blocks of flats on one foundation.
The 口 in 違 is a lit window with a cage on it, and she stands in it; on 建 somebody has put up one
more floor, in tin, without asking. The icon is that window by itself, its two middle bars pushed
apart. woman.png is the game's own model of her (Microsoft Rocketbox, MIT) rendered by her.gd, with
her hair let down by hair.py. Concrete, plaster and tiles are the game's textures.

Writes icon.png (1024), icon_fg.png, icon_bg.png (432, Android's two layers), splash.png,
textures/T_Logo.png, shell/logo.png."""
import base64
import os
import subprocess
import sys

import numpy as np
from PIL import Image, ImageOps

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
TMP = os.path.join(ROOT, "build", "logo")
os.makedirs(TMP, exist_ok=True)


def tex(src, out, lo, hi, p, size=900):
    t = ImageOps.autocontrast(Image.open(os.path.join(ROOT, "textures", src)).convert("L").resize((size, size), Image.LANCZOS), cutoff=1)
    a = lo + (hi - lo) * (np.asarray(t).astype(float) / 255) ** p
    Image.fromarray((a.clip(0, 1) * 255).astype("uint8")).convert("RGB").save(os.path.join(TMP, out), quality=92)


tex("T_Plaster_D.jpg", "plaster.jpg", .50, 1.12, .9)
tex("T_Concrete_D.jpg", "concrete.jpg", .58, 1.13, .8)
Image.open(os.path.join(ROOT, "textures", "T_Mosaic_D.jpg")).convert("L").convert("RGB").resize((700, 700)).save(os.path.join(TMP, "tile.jpg"), quality=90)


def b64(p):
    p = os.path.join(HERE if p == "woman.png" else TMP, p)
    return "data:image/png;base64," + base64.b64encode(open(p, "rb").read()).decode()


BONE="#dcd2bd"; RED="#c42a1c"
h,v=6.4,8.6                      # a horizontal stroke is thinner than an upright one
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
    d+=H(0,18.3,42)+V(14,38.8,G-.5)                                                          # 折
    d+=V(54,-3,32)+H(38,90.3,13.5)+V(86,13.5,32)                                         # 丨 ㇕
    d+=H(29,99,31.6)
    x,y,w,hh=WIN; d+=H(x-7.4,x+w+7.4,y-h/2)+H(x-7.4,x+w+7.4,y+hh+h/2)+V(x-7.4+v/2-.6,y-2,y+hh+2,7.4)+V(x+w+7.4-v/2+.6,y-2,y+hh+2,7.4)
    d+=H(33,95,91.5)+V(44,91.5,104)+H(39.7,99,106)+V(69,84,G-.5)
    return d
def jian():
    d=H(1,27,16.5)+Q((17.2,19),(27,13.3),(27,16.5),(14.6,56),(4.4,56))+H(4.6,27,56)     # 廴
    d+=Q((18.4,58),(27,52.8),(27,57),(22.6,86),(9.4,G-.5),(-1.2,G-.5),(13.6,86))
    d+=Q((2.6,74),(10,69.5),(37.2,G-.5),(25.2,G-.5))
    d+=H(42,91.3,16.5)+V(87,16.5,50)+H(31,100,33.4)+H(42,91.3,50.2)+H(40,93,67)+H(33,99,83.6)
    d+=V(65,14,107)
    return d
def shed(cx,y):
    # corrugated tin, put up without asking: nothing about it is level
    w,hh=31,17.5
    n=9; rib="".join(f'<path d="M{-w/2+w*(i+.5)/n:.2f} {-hh-3} V0" stroke="#8e180f" stroke-width="1.1"/>' for i in range(n))
    roof=f"M{-w/2-5.5} {-hh+1.6} L{w/2+5.5} {-hh-4.2} V{-hh-9.4} L{-w/2-5.5} {-hh-3.6}Z"
    return f'''<g transform="translate({cx} {y})rotate(-3)"><clipPath id="roof"><path d="{roof}"/></clipPath><clipPath id="wall"><path d="M{-w/2} 0 V{-hh} L{w/2} {-hh-3.2} V0Z"/></clipPath>
      <g clip-path="url(#wall)"><rect x="-20" y="-24" width="40" height="24" fill="{RED}"/>{rib}<rect x="-20" y="-22.5" width="40" height="7" fill="#3a0a07" opacity=".55" transform="rotate(-6)"/><rect x="-20" y="-24" width="40" height="24" fill="url(#pla)" style="mix-blend-mode:multiply" opacity=".7"/></g>
      <rect x="-9.6" y="-12" width="11" height="7.6" fill="#12060a"/><path d="M-4.1 -12v7.6" stroke="{RED}" stroke-width="1"/>
      <path d="M6.4 0v-12.4h6V0Z" fill="#12060a"/>
      <path d="{roof}" fill="#dd3b2b"/><g clip-path="url(#roof)">{"".join(f'<path d="M{-w/2-5.5+ (w+11)*(i+.86)/12:.2f} {-hh-2.4-(w+11)*(i+.86)/12*.138:.2f}m0 -12v24" stroke="#8e180f" stroke-width="1"/>' for i in range(12))}</g><path d="{roof}" fill="url(#pla)" style="mix-blend-mode:multiply" opacity=".75"/>
      <path d="M{w/2-4.5} {-hh-7} V{-hh-24} M{w/2-10.5} {-hh-21}h12 M{w/2-8.7} {-hh-17}h8.4" stroke="#d8392a" stroke-width="1.3" fill="none"/></g>'''
def window(idp=""):
    x,y,w,hh=WIN
    def bar(f,push):
        X=x+w*f; m=y+hh*.60
        d=f"M{X:.2f} {y-.4}C{X:.2f} {y+hh*.3:.2f} {X+push:.2f} {y+hh*.3:.2f} {X+push:.2f} {m:.2f}S{X:.2f} {y+hh*.8:.2f} {X:.2f} {y+hh+.4}"
        return f'<path d="{d}" stroke="#0a0607" stroke-width="1.35" fill="none"/>'
    bars=bar(.13,0)+bar(.37,-3.3)+bar(.63,3.3)+bar(.87,0)+f'<path d="M{x} {y+hh*.135:.2f}h{w}" stroke="#0a0607" stroke-width="1.2"/>'
    k=43
    return f'''<g><clipPath id="wc{idp}"><rect x="{x-.3}" y="{y-.3}" width="{w+.6}" height="{hh+.6}"/></clipPath><g clip-path="url(#wc{idp})">
      <rect x="{x-1}" y="{y-1}" width="{w+2}" height="{hh+2}" fill="url(#glow)"/>
      <image href="{b64('woman.png')}" x="{x+w/2-k*.503:.2f}" y="{y-1.4}" width="{k}" height="{k}"/>{bars}
      <rect x="{x}" y="{y}" width="{w}" height="{hh}" fill="none" stroke="#ff3b1e" stroke-width="1" opacity=".6"/></g></g>'''
FONT=f'@font-face{{font-family:Noto;src:url(file://%FONT%)}}'
DEFS=f'''<pattern id="con" width="150" height="150" patternUnits="userSpaceOnUse"><image href="{b64('concrete.jpg')}" width="150" height="150"/></pattern><pattern id="pla" width="120" height="120" patternUnits="userSpaceOnUse"><image href="{b64('plaster.jpg')}" width="120" height="120"/></pattern><radialGradient id="glow" cx=".55" cy=".42" r=".72"><stop offset="0" stop-color="#ff7a45"/><stop offset=".35" stop-color="#ea3216"/><stop offset="1" stop-color="#6b0a07"/></radialGradient>
 <linearGradient id="bone" gradientUnits="userSpaceOnUse" x1="0" y1="-10" x2="0" y2="128"><stop offset="0" stop-color="#e9e1cf"/><stop offset=".7" stop-color="#d6cbb4"/><stop offset="1" stop-color="#a89c86"/></linearGradient>
 <radialGradient id="spill"><stop offset="0" stop-color="#ff3a1c" stop-opacity=".55"/><stop offset="1" stop-color="#ff3a1c" stop-opacity="0"/></radialGradient>
 <filter id="worn" x="-5%" y="-5%" width="110%" height="110%"><feTurbulence type="fractalNoise" baseFrequency=".16 .22" numOctaves="4" seed="11" result="n"/><feColorMatrix in="n" type="matrix" values="0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 -9 7.05" result="m"/><feComposite in="SourceGraphic" in2="m" operator="in"/></filter>'''
def logo(sub=True,worn=True):
    gap=113
    one=wei()+H(-6,gap+104,G+3.2,7.4)+Q((gap+103,G-.5),(gap+110,G-6.5),(gap+110,G+6.9),(gap+103,G+6.9)); two=jian()
    t="".join(f'''<g style="isolation:isolate"><path fill="url(#bone)" d="{one}"/><path transform="translate({gap} 0)" fill="url(#bone)" d="{two}"/>
      <path fill="url(#con)" style="mix-blend-mode:multiply" d="{one}"/><path transform="translate({gap} 0)" fill="url(#con)" style="mix-blend-mode:multiply" d="{two}"/></g>''' for _ in [0])
    s=f'''<g stroke="#8b8171" stroke-width=".8"><path d="M-6 141.3h22M201 141.3h22M-6 137.8v7M223 137.8v7"/></g>
    <text x="110" y="146" text-anchor="middle" font-family="Noto" font-weight="600" font-size="13.6" letter-spacing="7.6" fill="#a79c88">UNPERMITTED</text>''' if sub else ''
    x,y,w,hh=WIN
    return f'''{window()}{t}<ellipse cx="{x+w/2}" cy="{y+hh/2}" rx="46" ry="42" fill="url(#spill)" style="mix-blend-mode:multiply" opacity=".0"/>{shed(gap+65,13.6)}{s}'''


def emblem():
    # 1024 box, about 640 wide
    X,Y,W,H=262,356,500,470; fr=54
    def bar(x,push):
        m=Y+300
        d=f"M{x} {Y-4}C{x} {Y+120} {x+push} {Y+150} {x+push} {m}S{x} {Y+H-110} {x} {Y+H+4}"
        return f'<path d="{d}" stroke="#0a0607" stroke-width="19" fill="none"/><path d="{d}" transform="translate(-4 0)" stroke="#8a4638" stroke-width="3.2" opacity=".6" fill="none"/>'
    bars=bar(X+W*.18,0)+bar(X+W*.395,-46)+bar(X+W*.605,46)+bar(X+W*.82,0)
    bars+=f'<rect x="{X}" y="{Y+72}" width="{W}" height="17" fill="#0a0607"/><rect x="{X}" y="{Y+75}" width="{W}" height="3" fill="#8a4638" opacity=".55"/>'
    n=17; rx0,rx1=158,876
    def ry(x): return 334-(x-rx0)*.088
    rib=""
    for i in range(n):
        a=rx0+(rx1-rx0)*i/n; b=rx0+(rx1-rx0)*(i+1)/n; m=(a+b)/2
        rib+=f'<path d="M{a:.1f} {ry(a):.1f}L{b:.1f} {ry(b):.1f}L{b+6:.1f} {ry(b)-98:.1f}L{a+6:.1f} {ry(a)-98:.1f}Z" fill="url(#tin)"/>'
    import math
    pts=[(rx0+(rx1-rx0)*i/(12*n),i) for i in range(12*n+1)]
    lip="M"+" ".join(f"{x:.1f} {ry(x)+4-7*math.cos(i/12*2*math.pi):.1f}" for x,i in pts)
    return f'''<defs>
    <radialGradient id="g" cx=".5" cy=".42" r=".72"><stop offset="0" stop-color="#ff6a35"/><stop offset=".42" stop-color="#e02a12"/><stop offset="1" stop-color="#5e0906"/></radialGradient>
    <linearGradient id="fr" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#efe7d6"/><stop offset=".55" stop-color="#d9ceb8"/><stop offset="1" stop-color="#a2957e"/></linearGradient>
    <linearGradient id="tin" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#8f1a10"/><stop offset=".38" stop-color="#e2402e"/><stop offset=".55" stop-color="#d23323"/><stop offset="1" stop-color="#7c130b"/></linearGradient>
    <linearGradient id="shade" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#000" stop-opacity=".72"/><stop offset="1" stop-color="#000" stop-opacity="0"/></linearGradient>
    <linearGradient id="in" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2a0403" stop-opacity=".85"/><stop offset=".3" stop-color="#2a0403" stop-opacity="0"/><stop offset=".8" stop-color="#1a0203" stop-opacity="0"/><stop offset="1" stop-color="#1a0203" stop-opacity=".6"/></linearGradient>
    <filter id="worn" x="-2%" y="-2%" width="104%" height="104%"><feTurbulence type="fractalNoise" baseFrequency=".035 .05" numOctaves="5" seed="4" result="n"/><feColorMatrix in="n" type="matrix" values="0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 -9 6.9" result="m"/><feComposite in="SourceGraphic" in2="m" operator="in"/></filter>
    <filter id="sh" x="-20%" y="-20%" width="140%" height="150%"><feGaussianBlur stdDeviation="16"/></filter>
    <pattern id="con" width="640" height="640" patternUnits="userSpaceOnUse" x="180" y="300"><image href="{b64('concrete.jpg')}" width="640" height="640"/></pattern><pattern id="pla" width="760" height="760" patternUnits="userSpaceOnUse" x="150" y="100"><image href="{b64('plaster.jpg')}" width="760" height="760"/></pattern><clipPath id="c"><rect x="{X}" y="{Y}" width="{W}" height="{H}"/></clipPath></defs>
    <rect x="{X-fr-8}" y="{Y-30}" width="{W+2*fr+16}" height="{H+100}" fill="#000" opacity=".75" filter="url(#sh)"/>
    <g clip-path="url(#c)"><rect x="{X}" y="{Y}" width="{W}" height="{H}" fill="url(#g)"/><image href="{b64('woman.png')}" x="{X+W/2-322}" y="{Y-22}" width="640" height="640"/><rect x="{X}" y="{Y}" width="{W}" height="{H}" fill="url(#in)"/>{bars}</g>
    <g><path id="frame" fill="url(#fr)" fill-rule="evenodd" d="M{X-fr} {Y-44}H{X+W+fr}V{Y+H+44}H{X-fr}Z M{X} {Y}V{Y+H}H{X+W}V{Y}Z"/>
    <path fill="url(#con)" fill-rule="evenodd" style="mix-blend-mode:multiply" d="M{X-fr} {Y-44}H{X+W+fr}V{Y+H+44}H{X-fr}Z M{X} {Y}V{Y+H}H{X+W}V{Y}Z"/>
    <path d="M{X-fr} {Y+H+44}h{W+2*fr}" stroke="#4b4236" stroke-width="7"/><path d="M{X-fr+2.5} {Y-44}V{Y+H+44}" stroke="#fffaf0" stroke-width="5" opacity=".5"/></g>
    <path d="M{X} {Y}h{W}v{H}h-{W}Z" fill="none" stroke="#ff3b1e" stroke-width="7" opacity=".45"/>
    <path fill="url(#shade)" d="M{X-fr} {Y-44}H{X+W+fr}V{Y+26}H{X-fr}Z"/>
    <path d="M{X-20} {Y-60}L{X-8} {Y-20}M{X+W+30} {Y-100}V{Y-30}" stroke="#1a0b0a" stroke-width="13"/><g style="isolation:isolate">{rib}<path d="M{rx0} {ry(rx0)}L{rx1} {ry(rx1)}L{rx1+6} {ry(rx1)-98}L{rx0+6} {ry(rx0)-98}Z" fill="url(#pla)" style="mix-blend-mode:multiply" opacity=".8"/><path d="{lip} L{rx1} {ry(rx1)-6} L{rx0} {ry(rx0)-6}Z" fill="#5a0d07"/><path d="M{rx0+6} {ry(rx0)-98}L{rx1+6} {ry(rx1)-98}" stroke="#ff8a70" stroke-width="5" opacity=".8"/></g>'''
def page(size,body,bg): return f'<body style="margin:0;{"background:#000" if bg else ""}"><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="{size}" height="{size}">{body}</svg>'
WALL=f'''<defs><pattern id="tp" width="620" height="620" patternUnits="userSpaceOnUse"><image href="{b64('tile.jpg')}" width="620" height="620"/></pattern>
 <radialGradient id="lit" cx=".5" cy=".56" r=".62"><stop offset="0" stop-color="#ff3416" stop-opacity=".62"/><stop offset=".6" stop-color="#7c120a" stop-opacity=".35"/><stop offset="1" stop-color="#000" stop-opacity="0"/></radialGradient>
 <radialGradient id="vig" cx=".5" cy=".55" r=".75"><stop offset=".35" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".82"/></radialGradient></defs>
 <rect width="1024" height="1024" fill="#0d1112"/><rect width="1024" height="1024" fill="url(#tp)" opacity=".24"/><rect width="1024" height="1024" fill="url(#lit)" style="mix-blend-mode:screen" opacity=".55"/><rect width="1024" height="1024" fill="url(#vig)"/>'''

SVG = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="%s" width="%d" height="%d">%s</svg>'
SHOT = """const {chromium}=require('playwright');(async()=>{const b=await chromium.launch();for(const a of process.argv.slice(1)){
const [f,w,h]=a.split(',');const p=await b.newPage({viewport:{width:+w,height:+h}});await p.goto('file://'+f+'.html');await p.waitForTimeout(400);
await p.screenshot({path:f+'.png',omitBackground:true});await p.close()}await b.close()})()"""


def draw(name, box, w, h, body):
    style = "<style>%s</style>" % FONT.replace("%FONT%", os.path.join(os.path.abspath(sys.argv[1]), "NotoSansTC.ttf"))
    p = os.path.join(TMP, name)
    open(p + ".html", "w", encoding="utf-8").write("<meta charset=utf-8>" + style + '<body style="margin:0">' + SVG % (box, w, h, body))
    subprocess.run(["node", "-e", SHOT, "%s,%d,%d" % (p, w, h)], check=True)
    return Image.open(p + ".png").convert("RGBA")


def main():
    wide = draw("logo", "-12 -34 241 186", 1928, 1488, "<defs>%s</defs>%s" % (DEFS, logo()))
    box = wide.getbbox()
    wide = wide.crop((box[0] - 8, box[1] - 8, box[2] + 8, box[3] + 8))
    k = 1024 / wide.width
    big = wide.resize((1024, round(wide.height * k)), Image.LANCZOS)
    big.save(os.path.join(ROOT, "textures", "T_Logo.png"), optimize=True)
    small = wide.resize((560, round(wide.height * 560 / wide.width)), Image.LANCZOS)
    small.save(os.path.join(ROOT, "shell", "logo.png"), optimize=True)
    full = "0 0 1024 1024"
    draw("icon", full, 1024, 1024, WALL + '<g transform="translate(512 512)scale(1.13)translate(-517 -560)">%s</g>' % emblem()).convert("RGB").save(os.path.join(ROOT, "icon.png"), optimize=True)
    # Android shows the middle two thirds of these, cut to a circle or a square
    draw("fg", full, 1024, 1024, '<g transform="translate(512 512)scale(.665)translate(-517 -556)">%s</g>' % emblem()).resize((432, 432), Image.LANCZOS).save(os.path.join(ROOT, "icon_fg.png"), optimize=True)
    draw("bg", full, 1024, 1024, WALL).convert("RGB").resize((432, 432), Image.LANCZOS).save(os.path.join(ROOT, "icon_bg.png"), optimize=True)
    s = Image.new("RGB", (1280, 720), (0, 0, 0))
    m = wide.resize((620, round(wide.height * 620 / wide.width)), Image.LANCZOS)
    s.paste(m, ((1280 - m.width) // 2, (720 - m.height) // 2 - 20), m)
    s.save(os.path.join(ROOT, "splash.png"), optimize=True)
    print("logo", big.size, "icons and splash written")


main()

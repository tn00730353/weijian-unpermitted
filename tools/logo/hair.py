# her hair, strand by strand, over the picture that her.gd made (her.png)
import random,math,base64
random.seed(1976)
def strand(side,back=False):
    # t: 0 = the strand that lies nearest the face, 1 = the outermost
    t=random.random()**.8
    cx=313; top=138+ (1-t)*62 if not back else 142
    px=cx+random.uniform(-2,2)+(1-t)*2
    edge=(236-7*t-6*random.random()) if side<0 else (391+7*t+6*random.random())
    inner=(262 if side<0 else 372)
    x1=edge*t+inner*(1-t) + random.uniform(-3,3)
    y1=255+random.uniform(-8,14)
    x2=x1+side*random.uniform(-4,10); y2=390+random.uniform(-20,20)
    x3=(232 if side<0 else 398)+side*(t*26-10)+random.uniform(-9,9); y3=random.gauss(560,36)
    c1=(px+side*(28+30*t),top-4+26*(1-t)); c2=(x1+side*4,y1-62+10*(1-t))
    wob=random.uniform(-7,7)
    d=f"M{px:.1f} {top:.1f}C{c1[0]:.1f} {c1[1]:.1f} {c2[0]:.1f} {c2[1]:.1f} {x1:.1f} {y1:.1f}S{x2-side*3:.1f} {y2-50:.1f} {x2:.1f} {y2:.1f}S{x3+wob:.1f} {y3-70:.1f} {x3:.1f} {y3:.1f}"
    v=random.random(); g=int(9+v**5*80)
    col=f"rgb({g+4},{int(g*.80)},{int(g*.80)})"
    return f'<path d="{d}" stroke="{col}" stroke-width="{random.uniform(.45,1.7):.2f}" opacity="{random.uniform(.75,1):.2f}"/>'
back='<path d="M313 136C262 132 228 170 226 250C222 340 212 420 206 520L236 566L300 560L300 420H345L350 560L404 566L424 520C418 420 408 340 402 250C400 170 364 132 313 136Z" fill="#0a0506"/>'
back+="".join(f'<path d="M{x} 470C{x+random.uniform(-5,5):.1f} 520 {x+random.uniform(-9,9):.1f} 560 {x+random.uniform(-11,11):.1f} {random.gauss(585,18):.1f}" stroke="#0b0607" stroke-width="{random.uniform(1.5,4):.1f}"/>' for x in list(range(206,262,2))+list(range(372,426,2)))
front="".join(strand(s) for i in range(900) for s in (-1,1))
# a few that have come loose, over the face
loose=""
for i in range(7):
    x0=random.uniform(292,340); xe=x0+random.uniform(-26,26)
    loose+=f'<path d="M{312+random.uniform(-5,5):.1f} 166C{x0:.1f} 200 {x0+random.uniform(-14,14):.1f} 270 {xe:.1f} {random.uniform(330,420):.1f}" stroke="#0d0708" stroke-width="{random.uniform(.6,1.3):.2f}" opacity=".85"/>'
from PIL import Image, ImageDraw, ImageFilter
im=Image.open("her.png").convert("RGBA")
m=Image.new("L",im.size,255); d=ImageDraw.Draw(m); k=3.2
d.polygon([(0,0),(2048,0),(2048,250*k),(393*k,250*k),(388*k,190*k),(360*k,150*k),(313*k,139*k),(268*k,152*k),(243*k,190*k),(236*k,262*k),(0,262*k)],fill=0)
m=m.filter(ImageFilter.GaussianBlur(3)); a=im.split()[3]
from PIL import ImageChops
im.putalpha(ImageChops.multiply(a,m)); im.save("herc.png")
her="data:image/png;base64,"+base64.b64encode(open("herc.png","rb").read()).decode()
svg=f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 640 640" width="2048" height="2048" fill="none" stroke-linecap="round">{back}<image href="{her}" width="640" height="640"/>{front}{loose}</svg>'
open("hair.html","w").write('<body style="margin:0">'+svg)   # shot at 2048 x 2048, cropped to 300,330,1700,1730, sized 1100: woman.png

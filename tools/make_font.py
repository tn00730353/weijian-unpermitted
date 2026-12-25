"""Rebuild fonts/WeijianSans.ttf, the subset of 文泉驛正黑 the UI draws with: every character the
game's scripts, dialogue and docs use, plus what the old subset had. Run it after adding text with
new characters (a missing glyph shows as a box). python3 tools/make_font.py [folder]

With a folder that holds NotoSansJP[wght].ttf and NotoSansKR[wght].ttf from github.com/google/fonts
(saved there as NotoSansJP.ttf, NotoSansKR.ttf) it makes the fonts of the other languages too:
WeijianJP.ttf (Japanese, English) and WeijianKR.ttf, of what lang/*.json use."""
import glob
import json
import os
import sys
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools import subset
from fontTools.ttLib import TTFont

SRC = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"
OUT = "fonts/WeijianSans.ttf"
chars = set(chr(c) for c in range(0x20, 0x7F))
chars |= set(chr(c) for c in TTFont(OUT).getBestCmap())
for pat in ["scripts/*.gd", "dialogue/*.json", "docs/*.md", "README.md", "tests/*.gd", "shell/*.gd"]:
    for p in glob.glob(pat):
        chars |= set(open(p, encoding="utf-8").read())
chars |= set("，。、；：？！「」『』（）《》〈〉…—～・／％＋－＝　")
opts = subset.Options()
opts.font_number = 0
opts.layout_features = ["*"]
opts.name_IDs = ["*"]
opts.notdef_outline = True
f = subset.load_font(SRC, opts)
s = subset.Subsetter(opts)
s.populate(text="".join(c for c in chars if c.isprintable()))
s.subset(f)
subset.save_font(f, OUT, opts)
print(len(TTFont(OUT).getBestCmap()), "glyphs")

# the first page of the small app draws with fonts of its own, which hold only its words
boot = open("shell/boot.gd", encoding="utf-8").read()
f = subset.load_font(SRC, opts)
s = subset.Subsetter(opts)
s.populate(text="".join(c for c in set(boot) if c.isprintable()))
s.subset(f)
subset.save_font(f, "shell/boot_zh.ttf", opts)

if len(sys.argv) > 1:
    papers = json.load(open("lang/papers.json", encoding="utf-8"))
    words = lambda c: open("lang/%s.json" % c, encoding="utf-8").read() + "".join("".join(d[c]) for d in papers.values())
    ascii_ = "".join(chr(c) for c in range(0x20, 0x7F)) + "×·•–—‘’“”…°²→←©"
    kana = "".join(chr(c) for c in range(0x3000, 0x3100)) + "".join(chr(c) for c in range(0xFF01, 0xFF5F))
    for name, text, out in [("JP", words("ja") + words("en") + ascii_ + kana + "0123456789年月日", "fonts/WeijianJP.ttf"), ("KR", words("ko") + ascii_ + "년월일「」《》", "fonts/WeijianKR.ttf"), ("JP", boot, "shell/boot_ja.ttf"), ("KR", boot, "shell/boot_ko.ttf")]:
        f = TTFont(os.path.join(sys.argv[1], "NotoSans%s.ttf" % name))
        f = instantiateVariableFont(f, {"wght": 450})
        o = subset.Options()
        o.layout_features = ["kern", "ccmp", "locl", "mark", "mkmk"]
        o.name_IDs = ["*"]
        o.notdef_outline = True
        s = subset.Subsetter(o)
        s.populate(text="".join(c for c in set(text) if c.isprintable()))
        s.subset(f)
        subset.save_font(f, out, o)
        print(out, len(f.getBestCmap()), "glyphs", os.path.getsize(out))

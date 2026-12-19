"""Rebuild fonts/WeijianSans.ttf, the subset of 文泉驛正黑 the UI draws with: every character the
game's scripts, dialogue and docs use, plus what the old subset had. Run it after adding text with
new characters (a missing glyph shows as a box). python3 tools/make_font.py"""
import glob
from fontTools import subset
from fontTools.ttLib import TTFont

SRC = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"
OUT = "fonts/WeijianSans.ttf"
chars = set(chr(c) for c in range(0x20, 0x7F))
chars |= set(chr(c) for c in TTFont(OUT).getBestCmap())
for pat in ["scripts/*.gd", "dialogue/*.json", "docs/*.md", "README.md", "tests/*.gd"]:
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

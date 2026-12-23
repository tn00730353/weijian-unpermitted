#!/usr/bin/env python3
"""fonts/WeijianHand.ttf: the handwriting the game writes with on its papers (scripts/papers.gd): the
characters of the mailbox notices (eggs.gd) and of a date, from Iansui (芫荽, SIL Open Font License).

    python3 tools/make_hand_font.py path/to/Iansui-Regular.ttf
"""
import os
import re
import sys

from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    src = open(os.path.join(ROOT, "scripts/eggs.gd"), encoding="utf-8").read()
    body = src[src.index("func _make_notices"):]
    body = body[:body.index("\nfunc ", 10)]
    want = set("".join(re.findall(r'"([^"]*)"', body))) | set("0123456789第張／民國年月日遷入　 ，。、：（）－")
    f = TTFont(sys.argv[1])
    o = subset.Options()
    o.layout_features = ["*"]
    o.name_IDs = ["*"]
    s = subset.Subsetter(o)
    s.populate(text="".join(want))
    s.subset(f)
    for n in f["name"].names:
        if n.nameID in (1, 3, 4, 6, 16):
            n.string = "WeijianHand"
    f.save(os.path.join(ROOT, "fonts/WeijianHand.ttf"))
    print(len(f.getGlyphOrder()), "glyphs")


if __name__ == "__main__":
    main()

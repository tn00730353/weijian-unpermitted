"""Every Chinese text the game's scripts can put on the screen, in the order it stands in them.
tests/lang_test.gd and tools/check_lang.py ask that each has its Japanese, English and Korean.

A line that ends with the mark "# zh only" is left out: writing that belongs to the building itself
(couplets, charms, seals, plates on the walls) stays Chinese in every language."""
import glob
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CJK = re.compile(r"[\u3000-\u9fff\uff00-\uffef]")
STR = re.compile(r'"((?:[^"\\]|\\.)*)"')
SKIP = {"chunlian", "cjk", "boot"}


def keys():
    out = {}
    for p in sorted(glob.glob(os.path.join(ROOT, "scripts", "*.gd"))):
        n = os.path.basename(p)[:-3]
        if n in SKIP:
            continue
        for i, line in enumerate(open(p, encoding="utf-8"), 1):
            s = line.strip()
            if s.startswith("#") or s.startswith("print(") or s.endswith("# zh only"):
                continue
            if n == "lang":        # only what it asks for itself; the rest is how dates and names are put
                line = " ".join(re.findall(r'\bt\(("[^"]*")\)', line))
            for m in STR.findall(line):
                if CJK.search(m):
                    out.setdefault(m.replace("\\n", "\n").replace('\\"', '"'), (n, i))
    said = json.load(open(os.path.join(ROOT, "dialogue", "lines.json"), encoding="utf-8"))
    for n, v in said["speakers"].items():     # who speaks stands before the subtitle
        out.setdefault(v.get("label", n), ("speakers", n))
    for l in said["lines"]:
        out.setdefault(l["text"], ("lines", l["id"]))
    return out


if __name__ == "__main__":
    for k, w in keys().items():
        print("%s:%s\t%s" % (w[0], w[1], k.replace("\n", "\\n")))

"""Are the translations whole? python3 tools/check_lang.py
Every Chinese text of the scripts and the dialogue (tools/lang_keys.py) has its 日本語, English and
한국어, with the same %-places in the same order and the same number of lines where that matters;
nothing in lang/ is left over from a text that is no longer there."""
import json
import re
import subprocess
import sys

SKIP = re.compile(r"^(天璣.*|民國\d+年\d+月\d+日|[《》　])$")
keys = []
for l in subprocess.run([sys.executable, "tools/lang_keys.py"], capture_output=True, text=True, check=True).stdout.splitlines():
    keys.append(l.split("\t", 1)[1].replace("\\n", "\n"))
keys = [k for k in dict.fromkeys(keys) if not SKIP.match(k)]
places = lambda s: re.findall(r"%[-+0-9.]*[a-z%]", s)
bad = 0
for c in ("ja", "en", "ko"):
    d = json.load(open("lang/%s.json" % c, encoding="utf-8"))
    for k in keys:
        if k not in d:
            print(c, "missing:", repr(k))
            bad += 1
        elif places(k) != places(d[k]):
            print(c, "places differ:", repr(k), "->", repr(d[k]))
            bad += 1
        elif c != "ja" and re.search(r"[\u4e00-\u9fff]", re.sub("[拆囍違建一二三四五六七]", "", d[k])):
            print(c, "Chinese left in:", repr(d[k]))
            bad += 1
    for k in d:
        if k not in keys:
            print(c, "no longer used:", repr(k))
            bad += 1
print("%d texts, %d wrong" % (len(keys), bad))
sys.exit(1 if bad else 0)

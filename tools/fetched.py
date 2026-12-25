#!/usr/bin/env python3
"""Are the fetched things (hd/, audio/real/, the spoken lines) the ones these tools would fetch now?

    python3 tools/fetched.py        exit 0 if they are, so the build need not fetch them again
    python3 tools/fetched.py --keep mark them, if nothing is missing
"""
import glob
import hashlib
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from fetch_sounds import GAME_SOUNDS      # noqa: E402

MARK = os.path.join(ROOT, ".godot", "fetched")
TOOLS = ["tools/fetch_assets.py", "tools/fetch_sounds.py", "tools/make_voices.py", "tools/tw_lexicon.py", "tools/make_whispers.py", "assets/manifest.json"]


def want():
    h = hashlib.sha256()
    for p in TOOLS + sorted(glob.glob("voice_fish/*") + glob.glob("dialogue/*")):
        h.update(p.encode() + b"\0" + open(p, "rb").read())
    return h.hexdigest()


def missing():
    out = []
    man = json.load(open(os.path.join(ROOT, "assets", "manifest.json"), encoding="utf-8"))
    try:
        hd = json.load(open(os.path.join(ROOT, "hd", "index.json"), encoding="utf-8"))
        out += [k for k in man["textures"] if k not in hd["textures"]] + [k for k in man["models"] if k not in hd["models"]]
    except OSError:
        out.append("hd")
    try:
        got = json.load(open(os.path.join(ROOT, "audio", "real", "index.json"), encoding="utf-8"))
        out += [k for k in GAME_SOUNDS if k not in got]
    except OSError:
        out.append("audio/real")
    if not glob.glob(os.path.join(ROOT, "voice", "*.wav")):
        out.append("voice")
    return out


if __name__ == "__main__":
    os.chdir(ROOT)
    if "--keep" in sys.argv:
        gone = missing()
        print("not marked, missing: " + ", ".join(gone) if gone else "everything fetched, marked")
        if not gone:
            open(MARK, "w").write(want())
        elif os.path.exists(MARK):
            os.remove(MARK)
        sys.exit(0)
    ok = os.path.exists(MARK) and open(MARK).read() == want() and not missing()
    print("fetched things: " + ("the same as last time" if ok else "to be fetched"))
    sys.exit(0 if ok else 1)

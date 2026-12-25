#!/usr/bin/env python3
"""The directions of dialogue/acting.json, put into the text a voice engine reads."""
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_plays = None


def plays():
    global _plays
    if _plays is None:
        _plays = json.load(open(os.path.join(ROOT, "dialogue", "acting.json"), encoding="utf-8"))
    return _plays


def directed(text, line_id):
    """[how it starts] ... [pause][how the last sentence is said] ..."""
    a = plays()["lines"].get(line_id, ["", ""])
    parts = [p for p in re.split(r"(?<=[。？！?!.])\s*(?=[^\s。？！?!.])", text.strip()) if p.strip()]
    if a[0]:
        parts[0] = "[%s]%s" % (a[0], parts[0])
    if a[1] and len(parts) > 1:
        parts[-1] = "[pause][%s]%s" % (a[1], parts[-1])
    return " ".join(parts) if re.search(r"[a-z가-힣]", text) else "".join(parts)


def layer(line):
    a = plays()["lines"].get(line["id"], [])
    return a[2] if len(a) > 2 else plays()["speakers"].get(line["speaker"], "")

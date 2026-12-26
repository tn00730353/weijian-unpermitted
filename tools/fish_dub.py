#!/usr/bin/env python3
"""The dubbed voices: everyone in the house in 日本語, English and 한국어.

Same Fish Audio voices as the original (dialogue/lines.json, "fish"), speaking the translation in
lang/<language>.json. A resident, the bride and the woman at the intercom have no library voice:
their own 台語 lines (voice_fish/) are the sample, so each is the same person in every language.
How a line is played comes from dialogue/acting.json, and what lies under it from tools/haunt.py.
The takes go to voice_<language>/<line id>.ogg and are committed; the game picks them up there.
A speech recogniser that knows the three languages (SenseVoice) listens to each take: the one it
understands best is kept, and a take in the wrong language is made again.

    SENSE_VOICE_DIR=... python3 tools/fish_dub.py ja|en|ko [line ids]
Lines that already have a file are left alone unless they are named."""
import io
import json
import os
import re
import sys
import threading
from concurrent.futures import ThreadPoolExecutor

import numpy as np
import soundfile as sf

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import acting  # noqa: E402
import fish_voices as fv  # noqa: E402
import make_voices as mv  # noqa: E402

# what is spoken differs from the subtitle where a name or a sign would be read wrongly
SAY = {
    "ja": {"阿測": "アーツォ", "永泰街七十七号": "えいたいがい七十七号", "余分な壁には全部「拆」と吹きつけろ": "余分な壁には、全部、印を吹きつけろ",
           "「拆」の字を吹きつける": "取り壊しの印を吹きつける", "市の": "しの", "上がりにしよう": "あがりにしよう", "今夜": "こんや", "上だ": "うえだ",
           "二階": "にかい", "三階半": "さんがいはん", "三階": "さんがい", "四階": "よんかい", "四時": "よじ", "八号室": "はちごうしつ", "その階": "そのかい",
           "民国一一五年、十二月十八日、午前一時。": "みんこくひゃくじゅうごねん、じゅうにがつじゅうはちにち。ごぜんいちじ。",
           "民国六十六年": "みんこくろくじゅうろくねん", "民国六十五年": "みんこくろくじゅうごねん", "一戸": "いっこ", "明かりが、今": "明かりが、いま、", "開けろ": "あけろ", "検査員": "けんさいん", "許可図面": "きょかずめん", "午前一時": "ごぜんいちじ"},
    "en": {"Ah-Tse": "Ah-Tseh", "77 Yongtai": "seventy-seven Yongtai",
           "Minguo 115": "Min-gwoh one hundred and fifteen", "Minguo 66": "Min-gwoh sixty-six", "Minguo 65": "Min-gwoh sixty-five"},
    "ko": {"77호": "칠십칠 호", "「拆」 자를 뿌려야": "철거 표시를 뿌려야", "민국 66년": "민국 육십육년", "민국 65년": "민국 육십오년", "민국 115년 12월 18일": "민국 백십오년 십이월 십팔일"},
}
# a line with next to nothing but 漢字 in it is spoken with a Chinese voice's Chinese accent: these are
# made from the speaker's own take of another line in that language
LIKE = {"ja": {"n_intro1": "n_intro3"}}
_lock = threading.Lock()
_rec = None
_kks = None


def hear(x, lang):
    global _rec
    import sherpa_onnx
    y = mv.resample(x, mv.RATE, 16000)
    with _lock:
        if _rec is None:
            d = os.environ["SENSE_VOICE_DIR"]
            _rec = sherpa_onnx.OfflineRecognizer.from_sense_voice(model=os.path.join(d, "model.int8.onnx"), tokens=os.path.join(d, "tokens.txt"), num_threads=2, use_itn=True)
        s = _rec.create_stream()
        s.accept_waveform(16000, y)
        _rec.decode_stream(s)
        return s.result.lang.strip("<|>"), s.result.text


NUM = {"seventy seven": "77", "nineteen seventy seven": "1977", "twenty twenty six": "2026"}


def plain(t, lang):
    global _kks
    t = t.lower()
    if lang == "ja":
        import pykakasi
        if _kks is None:
            _kks = pykakasi.kakasi()
        t = "".join(w["hira"] for w in _kks.convert(t))
    t = re.sub(r"[^\w]", " " if lang == "en" else "", t)
    if lang == "en":
        t = re.sub(r"\s+", " ", t)
        for a, b in NUM.items():
            t = t.replace(a, b)
        t = t.replace(" ", "")
    return t


def wrong(text, got, lang):
    a, b = plain(text, lang), plain(got, lang)
    return mv._edits(a, b) / max(1, len(a))


def own_voice(line, data):
    """Up to about ten seconds of the same person speaking 台語, the longest lines first."""
    who = (line["speaker"], line["fish"]["name"])
    same = [l for l in data["lines"] if l.get("lang") == "nan" and (l["speaker"], l["fish"]["name"]) == who]
    clips = [(sf.read(os.path.join(fv.OUT, l["id"] + ".wav"), dtype="float32")[0], l["poj"]) for l in same]
    clips.sort(key=lambda c: -c[0].size)
    refs, got = [], 0.0
    for x, poj in clips:
        if refs and got + x.size / mv.RATE > 10.0:
            break
        f = io.BytesIO()
        sf.write(f, x, mv.RATE, format="WAV", subtype="PCM_16")
        refs.append({"audio": f.getvalue(), "text": poj})
        got += x.size / mv.RATE
    return {"refs": refs}


def like(lid, lang, data, words, out):
    x, rate = sf.read(os.path.join(out, lid + ".ogg"), dtype="float32")
    f = io.BytesIO()
    sf.write(f, x, rate, format="WAV", subtype="PCM_16")
    return {"refs": [{"audio": f.getvalue(), "text": words[next(l["text"] for l in data["lines"] if l["id"] == lid)].replace("\n", " ")}]}


def clear(x, line, text, lang):
    """The take with what lies under it (tools/haunt.py), as much of it as leaves the words clear."""
    x = mv.finish(x)
    if not acting.layer(line):
        return x
    bare = wrong(text, hear(x, lang)[1], lang)
    best = None
    for much in (1.0, 0.75, 0.5, 0.3):
        y = mv.haunted(x, line, much)
        l, got = hear(y, lang)
        # (somebody saying the end of it again is not a word misheard)
        err = min(wrong(text, got, lang), wrong(text, got[: len(got) * 3 // 4], lang) if acting.layer(line) in ("answer", "echo") else 9.0) + (1.0 if l != lang else 0.0)
        if best is None or err < best[1] - 0.02:
            best = (y, err)
        if err <= bare + 0.12:
            break
    return best[0]


def make(line, lang, voice, words, out):
    text = words[line["text"]].replace("\n", " ")
    # the western year behind 民國 is a note for the eye: nobody says it
    text = re.sub(r"（[〇一二三四五六七八九]{4}年）| ?\(\d{4}년?\)", "", text)
    for a, b in SAY[lang].items():
        text = text.replace(a, b)
    played = acting.directed(text, line["id"])
    best = None
    for take in range(5):
        x = mv.trim(fv.tts(played, voice), mv.RATE, 0.12)
        if x.size < mv.RATE * 0.3:
            continue
        l, got = hear(x, lang)
        err = wrong(text, got, lang) + (1.0 if l != lang else 0.0)
        # far too long for its words: the voice wandered off or left a hole
        rate = x.size / mv.RATE / max(1, len(plain(text, lang)))
        err += 0.5 if rate > {"ja": 0.32, "en": 0.16, "ko": 0.38}[lang] and x.size > 3 * mv.RATE else 0.0
        if best is None or err < best[1]:
            best = (x, err, got)
        if err <= 0.1:
            break
    if best is None:
        return line["id"], 9.0, "no audio", text
    if os.environ.get("DRY_DIR"):        # the bare take, to lay other things under it without asking again
        os.makedirs(os.path.join(os.environ["DRY_DIR"], lang), exist_ok=True)
        sf.write(os.path.join(os.environ["DRY_DIR"], lang, line["id"] + ".wav"), mv.finish(best[0]), mv.RATE, subtype="PCM_16")
    sf.write(os.path.join(out, line["id"] + ".ogg"), clear(best[0], line, text, lang), mv.RATE, format="OGG", subtype="VORBIS")
    return line["id"], best[1], best[2], played


def main():
    lang, pick = sys.argv[1], set(sys.argv[2:])
    data = json.load(open(os.path.join(mv.ROOT, "dialogue", "lines.json"), encoding="utf-8"))
    words = json.load(open(os.path.join(mv.ROOT, "lang", lang + ".json"), encoding="utf-8"))
    out = os.path.join(mv.ROOT, "voice_" + lang)
    os.makedirs(out, exist_ok=True)
    jobs = []
    for line in data["lines"]:
        voice = own_voice(line, data) if line.get("lang") == "nan" else line.get("fish") or data["speakers"].get(line["speaker"], {}).get("fish")
        if not voice:
            continue
        if line["id"] in LIKE.get(lang, {}):
            voice = like(LIKE[lang][line["id"]], lang, data, words, out)
        if line["id"] in pick or not pick and not os.path.exists(os.path.join(out, line["id"] + ".ogg")):
            jobs.append((line, voice))
    with ThreadPoolExecutor(4) as ex:
        for lid, err, got, text in ex.map(lambda j: make(j[0], lang, j[1], words, out), jobs):
            print("%-4s %-12s %.2f  %s\n%25s%s" % ("ok" if err <= 0.2 else "??", lid, err, text, "", got), flush=True)


if __name__ == "__main__":
    main()

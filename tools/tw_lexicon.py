#!/usr/bin/env python3
"""Turn ZipVoice's Mandarin lexicon (the mainland standard) into the way Taiwan says the words.

    python3 tools/tw_lexicon.py <zipvoice_dir>/lexicon.txt

The lexicon gives each word its syllables as "initial0 final<tone>", e.g. 意思 y0 i4 s0 i5.
Two differences make most of what people hear as a mainland accent:
  1. 輕聲: the mainland standard makes the second syllable of thousands of everyday words
     toneless (意思 yìsi, 清楚 qīngchu, 時候 shíhou, 東西 dōngxi). Taiwan says them with their
     full tones (yìsī, qīngchǔ, shíhòu, dōngxī), as the Ministry of Education dictionary gives
     them. Only the grammatical particles and suffixes stay light (們 麼 子 的 了 嗎 呢 吧 啊 著 頭 個).
  2. Words Taiwan reads another way (教育部《國語辭典》): 認識 rènshì, 消息 xiāoxí, 垃圾 lèsè,
     星期 xīngqí, 頭髮 tóufǎ, 危險 wéixiǎn, 研究 yánjiù, 企業 qìyè ...
The file is rewritten in place; the original is kept beside it as lexicon.txt.orig.
"""
import os
import re
import shutil
import sys

from pypinyin import Style, pinyin

LIGHT = set("们么子的了吗呢吧啊呀着头个嘛哪哟啦喽")

# whole words, mainland -> Taiwan (simplified keys, as the lexicon has them)
TW = {
    "认识": "r0 en4 sh0 i4", "知识": "zh0 i1 sh0 i4", "常识": "ch0 ang2 sh0 i4", "意识": "y0 i4 sh0 i4",
    "消息": "x0 iao1 x0 i2", "休息": "x0 iu1 x0 i2", "利息": "l0 i4 x0 i2", "信息": "x0 in4 x0 i2",
    "垃圾": "l0 e4 s0 e4", "星期": "x0 ing1 q0 i2", "期间": "q0 i2 j0 ian1", "日期": "r0 i4 q0 i2",
    "头发": "t0 ou2 f0 a3", "理发": "l0 i3 f0 a3", "危险": "w0 ei2 x0 ian3", "危机": "w0 ei2 j0 i1",
    "微笑": "w0 ei2 x0 iao4", "研究": "y0 an2 j0 iu4", "企业": "q0 i4 y0 e4", "质量": "zh0 i2 l0 iang4",
    "品质": "p0 in3 zh0 i2", "血液": "x0 ie3 y0 i4", "暂时": "zh0 an4 sh0 i2", "档案": "d0 ang3  an4",
    "拥有": "y0 ong3 y0 ou3", "亚洲": "y0 a3 zh0 ou1", "寻找": "x0 un2 zh0 ao3", "包括": "b0 ao1 k0 uo4",
    "比较": "b0 i3 j0 iao3", "法国": "f0 a3 g0 uo2", "号码": "h0 ao4 m0 a3", "角色": "j0 iao3 s0 e4",
    "期待": "q0 i2 d0 ai4", "时期": "sh0 i2 q0 i2", "跟踪": "g0 en1 z0 ong1", "从容": "c0 ong1 r0 ong2",
    "播放": "b0 o4 f0 ang4", "似的": "s0 i4 d0 e5",
}

# single characters Taiwan reads differently wherever the lexicon lists them alone
TW_CHAR = {"期": "q0 i2", "微": "w0 ei2", "危": "w0 ei2", "质": "zh0 i2", "液": "y0 i4", "暂": "zh0 an4",
           "档": "d0 ang3", "拥": "y0 ong3", "垃": "l0 e4", "圾": "s0 e4", "播": "b0 o4", "寻": "x0 un2"}


def full_tone(ch):
    t = pinyin(ch, style=Style.FINALS_TONE3, heteronym=False, neutral_tone_with_five=True)
    s = t[0][0] if t and t[0] else ""
    return s[-1] if s and s[-1] in "1234" else None


def convert(word, phones):
    if word in TW:
        return TW[word]
    if len(word) == 1 and word in TW_CHAR:
        return TW_CHAR[word]
    # change only the tone digits, keeping the file's spacing (a syllable with no initial is
    # written after two spaces)
    finals = [m for m in re.finditer(r"\S+", phones) if m.group()[-1] in "12345"]
    if len(finals) != len(word):
        return phones
    out = list(phones)
    for ch, m in zip(word, finals):
        if m.group().endswith("5") and ch not in LIGHT:
            tone = full_tone(ch)
            if tone:
                out[m.end() - 1] = tone
    return "".join(out)


def main(path):
    orig = path + ".orig"
    if not os.path.exists(orig):
        shutil.copyfile(path, orig)
    out, changed = [], 0
    with open(orig, encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split(" ", 1)
            if len(parts) != 2:
                out.append(line.rstrip("\n"))
                continue
            w, ph = parts
            nph = convert(w, ph)
            changed += nph != ph
            out.append(w + " " + nph)
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")
    print("Taiwan readings: %d of %d words changed" % (changed, len(out)))


if __name__ == "__main__":
    main(sys.argv[1])

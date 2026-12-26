#!/usr/bin/env python3
"""The game's own site: one page in four languages, with the downloads; the game itself stands in
play/, or at an address of its own.

    python3 tools/home.py OUT [--url https://.../] [--repo owner/name] [--files build] [--play https://.../]
    python3 tools/home.py --font FOLDER     cut the headline fonts anew after a change of the words

web/home/index.html is the page, web/home/text.json its words: {{word}} is put in as text,
{{@word}} is made here. The sizes of the downloads are read from the files themselves.
FOLDER holds NotoSerifTC.ttf, NotoSerifJP.ttf, NotoSerifKR.ttf (github.com/google/fonts, OFL).
"""
import argparse
import html
import json
import os
import re
import shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HOME = os.path.join(ROOT, "web", "home")
BODY = {"zh": '"PingFang TC","Microsoft JhengHei","Noto Sans TC"', "ja": '"Hiragino Sans","Yu Gothic Medium","Noto Sans JP"',
        "en": 'system-ui,"Segoe UI",Roboto', "ko": '"Apple SD Gothic Neo","Malgun Gothic","Noto Sans KR"'}
# parts of the papers of the game, without the lines that give the story away: file, what it is
PAPERS = [("fan_ad", "清風牌電扇廣告"), ("builder_ad", "都更建案廣告"), ("house_tax", "房屋稅繳款書"),
          ("piecework", "家庭代工單")]
ROOMS = ["room1", "room2", "room3", "room4", "room5"]
HEADS = ("lead", "h2", "h3", "h4", "h5", "h6", "d1", "d2", "d3", "d4", "a1", "a2", "web", "first")
PLAN_M, REAL_M = 5.88, 4.28      # the living room of 3F-1: 12 to 600 cm on the plan, the false wall at 440


def words():
    return json.load(open(os.path.join(HOME, "text.json"), encoding="utf-8"))


def fonts(src):
    from fontTools import subset
    from fontTools.ttLib import TTFont
    from fontTools.varLib.instancer import instantiateVariableFont
    for k, face in (("zh", "TC"), ("ja", "JP"), ("en", "TC"), ("ko", "KR")):
        t = words()[k]
        text = "".join(t[h] for h in HEADS) + "WindowsMac"
        f = instantiateVariableFont(TTFont(os.path.join(src, "NotoSerif%s.ttf" % face)), {"wght": 900})
        o = subset.Options()
        o.flavor = "woff2"
        o.layout_features = ["kern", "palt", "liga"]
        s = subset.Subsetter(o)
        s.populate(text=text)
        s.subset(f)
        f.flavor = "woff2"
        p = os.path.join(HOME, "font", "head-%s.woff2" % k)
        f.save(p)
        lost = [c for c in set(text) if not c.isspace() and ord(c) not in f.getBestCmap()]
        print(k, os.path.getsize(p), "bytes", "NOT IN THE FONT: " + "".join(lost) if lost else "")


def size(folder, name, else_):
    p = os.path.join(folder or "", name)
    if not folder or not os.path.exists(p):
        return else_
    mb = os.path.getsize(p) / 1e6
    return "%.1f GB" % (mb / 1000) if mb >= 950 else "%d MB" % round(mb)


def picture(name):
    from PIL import Image
    return Image.open(os.path.join(HOME, "img", name)).size


def main():
    a = argparse.ArgumentParser()
    a.add_argument("out", nargs="?")
    a.add_argument("--url", default="https://tn00730353.github.io/weijian-unpermitted/")
    a.add_argument("--repo", default="tn00730353/weijian-unpermitted")
    a.add_argument("--files")
    a.add_argument("--play", help="where the game in the browser stands, if not in play/")
    a.add_argument("--report", action="store_true", help="with the form for reports (web/report.js has to stand behind it)")
    a.add_argument("--parts", help="the web version's parts.json, for its size")
    a.add_argument("--font")
    o = a.parse_args()
    if o.font:
        return fonts(o.font)
    # the app that downloads the game inside, and the one with everything in it (the builds up to 64
    # called them otherwise, and the site can go out before the next build)
    small, whole = "Weijian.apk", "Weijian-offline.apk"
    if o.files and os.path.exists(os.path.join(o.files, "Weijian-mini.apk")):
        small, whole = "Weijian-mini.apk", "Weijian.apk"
    all_ = words()
    page = open(os.path.join(HOME, "index.html"), encoding="utf-8").read()
    if o.report:
        page = re.sub(r"<!--/?report-->|/\*!?report\*/", "", page)
    else:
        page = re.sub(r"<!--report-->.*?<!--/report-->|/\*report\*/.*?/\*!report\*/", "", page, flags=re.S)
    web = 0
    p = o.parts or os.path.join(o.out, "play", "parts.json")
    if os.path.exists(p):
        web = sum(sum(f["gz"]) for f in json.load(open(p)).values()) / 1e6
    where = {k: "" if k == "zh" else k + "/" for k in all_}
    os.makedirs(o.out, exist_ok=True)
    for d in ("img", "font"):
        shutil.copytree(os.path.join(HOME, d), os.path.join(o.out, d), dirs_exist_ok=True)
    for k, t in all_.items():
        assert set(t) == set(all_["zh"]), (k, set(t) ^ set(all_["zh"]))
        up = "../" if where[k] else ""
        esc = lambda s: html.escape(s).replace("\n", "<br>")
        t = {n: esc(v) for n, v in t.items()}
        t["lang_file"] = k
        t["cap2"] = t["cap2"].format(plan="%.2f" % PLAN_M, real="%.2f" % REAL_M)
        made = {
            "url": o.url + where[k], "root_url": o.url, "up": up, "body_font": BODY[k], "break": t["break"],
            "alternates": "\n".join('<link rel="alternate" hreflang="%s" href="%s">' % (all_[n]["lang"], o.url + where[n]) for n in all_) + '\n<link rel="alternate" hreflang="x-default" href="%sen/">' % o.url,
            "langs": "".join('<a href="%s" lang="%s"%s>%s</a>' % ((up + where[n]) or "./", all_[n]["lang"], ' aria-current="page"' if n == k else "", all_[n]["name"]) for n in all_),
            "papers": "".join('<li><button type="button" data-big="%simg/%s.webp"><img src="%simg/%s_s.webp" alt="%s" lang="zh-Hant" width="%d" height="%d" loading="lazy"></button></li>'
                              % ((up, p, up, p, alt) + picture(p + "_s.webp")) for p, alt in PAPERS),
            "rooms": "".join('<img src="%simg/%s.webp" alt="%s" loading="lazy">' % (up, r, t["r%d" % (i + 1)]) for i, r in enumerate(ROOMS)),
            "dl": "https://github.com/%s/releases/latest/download/" % o.repo,
            "f_small": small, "f_whole": whole, "s_mini": size(o.files, small, "26 MB"), "s_apk": size(o.files, whole, "2.0 GB"),
            "s_win": size(o.files, "Weijian-Windows.zip", "1.5 GB"), "s_mac": size(o.files, "Weijian-macOS.zip", "1.4 GB"),
            "s_web": "%d MB" % round(web) if web else "92 MB",
            "play": o.play or up + "play/",
            "get_os": json.dumps({n: all_[k]["get_" + n] for n in ("android", "windows", "mac")}, ensure_ascii=False),
            **{n: json.dumps(all_[k][n], ensure_ascii=False) for n in ("short", "busy", "sent", "many", "bad")},
            "hero_at": "50% 60%", "hero_at_small": "66% 50%",
        }
        s = re.sub(r"\{\{@(\w+)\}\}", lambda m: made[m.group(1)], page)
        s = re.sub(r"\{\{(\w+)\}\}", lambda m: t[m.group(1)], s)
        assert "{{" not in s
        os.makedirs(os.path.join(o.out, where[k]), exist_ok=True)
        open(os.path.join(o.out, where[k], "index.html"), "w", encoding="utf-8").write(s)
    open(os.path.join(o.out, "sitemap.xml"), "w").write('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">'
                                                         + "".join("<url><loc>%s</loc></url>" % (o.url + w) for w in where.values()) + "</urlset>\n")
    print("home: %d languages" % len(all_))


main()

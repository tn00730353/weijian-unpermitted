#!/usr/bin/env python3
"""Print what BigSoundBank sounds are: the page title for ids, and the hits of a word search.
Used by the sound-check workflow to pick recordings (the site is not reachable from every machine).

    python3 tools/probe_bsb.py --ids 0606 0376 --search "wooden fish" spray mahjong
"""
import argparse, html, re, sys, urllib.parse, urllib.request

UA = "weijian-build/1.0 (game build script)"


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read().decode("utf-8", "replace")


def title(sid):
    try:
        h = get("https://bigsoundbank.com/sound-%s.html" % sid)
    except Exception as e:
        try:
            h = get("https://bigsoundbank.com/detail-%s.html" % sid)
        except Exception:
            return "?? (%s)" % e
    t = re.search(r"<h1[^>]*>(.*?)</h1>", h, re.S) or re.search(r"<title>(.*?)</title>", h, re.S)
    d = re.search(r'<meta name="description" content="([^"]*)"', h)
    return html.unescape(re.sub(r"<[^>]+>|\s+", " ", t.group(1)).strip() if t else "?") + \
        ("  |  " + html.unescape(d.group(1))[:160] if d else "")


def search(q):
    found = {}
    for url in ("https://bigsoundbank.com/search?q=%s", "https://bigsoundbank.com/search.php?q=%s",
                "https://bigsoundbank.com/?s=%s", "https://bigsoundbank.com/search/%s"):
        try:
            h = get(url % urllib.parse.quote(q))
        except Exception as e:
            print("    (%s: %s)" % (url % q, e))
            continue
        for m in re.finditer(r'href="[^"]*?(?:sound|detail)-(\d{4})(?:-([a-z0-9-]+))?\.html"', h):
            found.setdefault(m.group(1), m.group(2) or "")
        if found:
            print("    via " + url % q)
            break
    return found


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ids", nargs="*", default=[])
    ap.add_argument("--search", nargs="*", default=[])
    ap.add_argument("--sitemap", nargs="*", default=[], help="words to look for in the site map's page names")
    a = ap.parse_args()
    for sid in a.ids:
        print("%s: %s" % (sid, title(sid)))
    if a.sitemap:
        pages = set()
        for url in ("https://bigsoundbank.com/sitemap.xml", "https://bigsoundbank.com/sitemap_index.xml", "https://bigsoundbank.com/sitemap-sounds.xml"):
            try:
                x = get(url)
            except Exception as e:
                print("  (%s: %s)" % (url, e))
                continue
            for sub in re.findall(r"<loc>([^<]+\.xml)</loc>", x)[:30]:
                try:
                    x += get(sub)
                except Exception:
                    pass
            pages |= set(re.findall(r"<loc>([^<]+)</loc>", x))
        print("site map: %d pages" % len(pages))
        for w in a.sitemap:
            hits = sorted(p for p in pages if w.lower().replace(" ", "-") in p.lower())
            print("map '%s': %s" % (w, " ".join(hits[:25])))
    for q in a.search:
        print("search '%s':" % q)
        hits = search(q)
        for sid, slug in list(hits.items())[:14]:
            print("  %s %s :: %s" % (sid, slug, title(sid)))
    return 0


if __name__ == "__main__":
    sys.exit(main())

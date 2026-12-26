#!/usr/bin/env python3
"""Make the two sites for Cloudflare Pages.

    python3 tools/web_site.py game build/web/play build/site-game               the game, out of the web export
    python3 tools/web_site.py home build/home build/site-home https://GAME/     the pages in front of it

What the export needs a service worker for on a plain host (cross-origin isolation, so the game may
use threads) the game's site says with real headers, so that goes, and the first visit no longer
loads the page twice. Every page lists the scripts it may run by their SHA-256; nothing else runs,
nothing is loaded from elsewhere, and no other site can put the page in a frame. web/worker.js
guards the game's files, web/report.js takes in what players report.
"""
import base64
import hashlib
import json
import os
import re
import secrets
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

HEAD = {
    "Cross-Origin-Opener-Policy": "same-origin",
    "Cross-Origin-Embedder-Policy": "require-corp",
    "Cross-Origin-Resource-Policy": "same-origin",
    "Strict-Transport-Security": "max-age=31536000",
    "X-Content-Type-Options": "nosniff",
    "Referrer-Policy": "same-origin",
    "X-Robots-Tag": "noarchive, noimageindex",
}


def page_head(scripts):
    csp = ["default-src 'none'", "script-src 'self' 'wasm-unsafe-eval' " + " ".join("'sha256-%s'" % s for s in sorted(scripts)),
           "connect-src 'self'", "img-src 'self' data: blob:", "media-src 'self' data: blob:", "style-src 'self' 'unsafe-inline'",
           "worker-src 'self' blob:", "manifest-src 'self'", "font-src 'self' data:", "base-uri 'none'", "form-action 'none'", "frame-ancestors 'none'"]
    return {
        "Content-Security-Policy": "; ".join(csp),
        "X-Frame-Options": "DENY",
        "Permissions-Policy": "camera=(), microphone=(), geolocation=(), payment=(), usb=(), serial=(), hid=(), midi=(), display-capture=(), browsing-topics=()",
    }


def inline_scripts(p):
    """The SHA-256 of every script that stands in the page itself."""
    s = open(p, encoding="utf-8").read()
    assert not re.search(r"\son\w+\s*=\s*[\"']", re.sub(r"<script.*?</script>", "", s, flags=re.S)), "a script in an attribute would not run"
    return {base64.b64encode(hashlib.sha256(b.encode("utf-8")).digest()).decode()
            for b in re.findall(r"<script(?![^>]*\bsrc=)[^>]*>(.*?)</script>", s, re.S)}


def finish(site, headers):
    with open(os.path.join(site, "_headers"), "w", encoding="utf-8") as f:
        f.write(headers)
    assert max(map(len, headers.splitlines())) < 2000, "Cloudflare Pages takes no line over 2,000 characters in _headers"
    open(os.path.join(site, "404.html"), "w", encoding="utf-8").write(
        '<!DOCTYPE html><html lang="zh-Hant"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>找不到這個頁面</title>'
        '<body style="margin:0;height:100vh;display:grid;place-content:center;text-align:center;background:#050505;color:#c8bea8;font:20px sans-serif">'
        '<p style="font-size:34px;color:#c42a1c;margin:0 0 12px">找不到這個頁面</p><a href="/" style="color:inherit">回首頁</a></body></html>\n')
    big = [(n, os.path.getsize(os.path.join(r, n))) for r, _, fs in os.walk(site) for n in fs if os.path.getsize(os.path.join(r, n)) > 25 * 1024 * 1024]
    assert not big, "Cloudflare Pages takes no file over 25 MiB: %s" % big
    print("web_site: %s, %d files" % (site, sum(len(fs) for _, _, fs in os.walk(site))))


def lines(head):
    return "".join("  %s: %s\n" % kv for kv in head.items())


def worker(site, name, scripts=()):
    w = open(os.path.join(ROOT, "web", name), encoding="utf-8").read()
    for a, b in (("%KEY%", secrets.token_hex(32)), ("%HEAD%", json.dumps(HEAD, indent=2)), ("%PAGE%", json.dumps(page_head(scripts), indent=2))):
        assert w.count(a) == (a != "%PAGE%" or name == "worker.js"), a
        w = w.replace(a, b)
    open(os.path.join(site, "_worker.js"), "w", encoding="utf-8").write(w)


def game(web, site):
    shutil.rmtree(site, ignore_errors=True)
    shutil.copytree(web, site)
    scripts = set()
    for d in ("", "lite"):
        for n in ("index.service.worker.js", "index.offline.html", "parts.json"):
            p = os.path.join(site, d, n)
            if os.path.exists(p):
                os.remove(p)
        p = os.path.join(site, d, "index.html")
        s = re.sub(r'"serviceWorker":"[^"]*",?', "", open(p, encoding="utf-8").read())
        open(p, "w", encoding="utf-8").write(s)
        scripts |= inline_scripts(p)
    worker(site, "worker.js", scripts)
    # only the pages and the game's files go through the door; the engine's small scripts are plain files
    json.dump({"version": 1, "include": ["/", "/index.html", "/g/*", "/lite", "/lite/", "/lite/index.html", "/lite/g/*"], "exclude": []},
              open(os.path.join(site, "_routes.json"), "w"))
    open(os.path.join(site, "robots.txt"), "w").write("User-agent: *\nDisallow: /g/\nDisallow: /lite/\nAllow: /\n")
    finish(site, "/*\n  ! Access-Control-Allow-Origin\n" + lines(HEAD))


def home(web, site, play):
    shutil.rmtree(site, ignore_errors=True)
    shutil.copytree(web, site)
    scripts = set()
    for d in ("", "en", "ja", "ko"):
        scripts |= inline_scripts(os.path.join(site, d, "index.html"))
    url = re.search(r"<loc>(.*?)</loc>", open(os.path.join(site, "sitemap.xml")).read()).group(1)
    open(os.path.join(site, "robots.txt"), "w").write("User-agent: *\nAllow: /\nSitemap: %ssitemap.xml\n" % url)
    open(os.path.join(site, "_redirects"), "w").write("/play %s 302\n/play/* %s 302\n" % (play, play))
    if 'id="report"' in open(os.path.join(site, "index.html"), encoding="utf-8").read():
        worker(site, "report.js")
        json.dump({"version": 1, "include": ["/api/*"], "exclude": []}, open(os.path.join(site, "_routes.json"), "w"))
    finish(site, "/*\n  ! Access-Control-Allow-Origin\n" + lines(HEAD) + lines(page_head(scripts)))


{"game": game, "home": home}[sys.argv[1]](*sys.argv[2:])

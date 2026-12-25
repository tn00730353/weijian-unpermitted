#!/usr/bin/env python3
"""Make the site for Cloudflare Pages out of the web export.

    python3 tools/web_site.py build/web build/site https://NAME.pages.dev/

What the export needs a service worker for on a plain host (cross-origin isolation, so the game may
use threads) this site says with real headers, so that goes, and the first visit no longer loads the
page twice. Every page lists the scripts it may run by their SHA-256; nothing else runs, nothing is
loaded from elsewhere, and no other site can put the page in a frame. web/worker.js guards the
game's files.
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


def main(web, site, url):
    shutil.rmtree(site, ignore_errors=True)
    shutil.copytree(web, site)
    shutil.rmtree(os.path.join(site, "lite"), ignore_errors=True)      # the way from the game's old place, on GitHub Pages only
    scripts = set()
    for d in ("", "play", "play/lite") + tuple(l for l in ("en", "ja", "ko") if os.path.isdir(os.path.join(site, l))):
        for n in ("index.service.worker.js", "index.offline.html", "parts.json", ".nojekyll"):
            p = os.path.join(site, d, n)
            if os.path.exists(p):
                os.remove(p)
        p = os.path.join(site, d, "index.html")
        s = open(p, encoding="utf-8").read()
        s = re.sub(r'"serviceWorker":"[^"]*",?', "", s)
        open(p, "w", encoding="utf-8").write(s)
        for body in re.findall(r"<script(?![^>]*\bsrc=)[^>]*>(.*?)</script>", s, re.S):
            scripts.add(base64.b64encode(hashlib.sha256(body.encode("utf-8")).digest()).decode())
        assert not re.search(r"\son\w+\s*=\s*[\"']", re.sub(r"<script.*?</script>", "", s, flags=re.S)), "a script in an attribute would not run"
    page = page_head(scripts)
    w = open(os.path.join(ROOT, "web", "worker.js"), encoding="utf-8").read()
    for a, b in (("%KEY%", secrets.token_hex(32)), ("%HEAD%", json.dumps(HEAD, indent=2)), ("%PAGE%", json.dumps(page, indent=2))):
        assert w.count(a) == 1
        w = w.replace(a, b)
    open(os.path.join(site, "_worker.js"), "w", encoding="utf-8").write(w)
    # only the pages and the game's files go through the door; pictures and the engine's small scripts are plain files
    json.dump({"version": 1, "include": ["/", "/index.html", "/en/*", "/ja/*", "/ko/*", "/play", "/play/", "/play/index.html", "/play/lite", "/play/lite/", "/play/lite/index.html", "/play/g/*"], "exclude": []}, open(os.path.join(site, "_routes.json"), "w"))
    with open(os.path.join(site, "_headers"), "w") as f:
        f.write("/*\n  ! Access-Control-Allow-Origin\n" + "".join("  %s: %s\n" % kv for kv in HEAD.items()))
    open(os.path.join(site, "robots.txt"), "w").write("User-agent: *\nDisallow: /play/g/\nDisallow: /play/lite/\nAllow: /\nSitemap: %ssitemap.xml\n" % url)
    open(os.path.join(site, "404.html"), "w", encoding="utf-8").write(
        '<!DOCTYPE html><html lang="zh-Hant"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>這一層不在建照上</title>'
        '<body style="margin:0;height:100vh;display:grid;place-content:center;text-align:center;background:#050505;color:#c8bea8;font:20px sans-serif">'
        '<p style="font-size:34px;color:#c42a1c;margin:0 0 12px">這一層不在建照上</p><a href="/" style="color:inherit">回一樓</a></body></html>\n')
    big = [(n, os.path.getsize(os.path.join(r, n))) for r, _, fs in os.walk(site) for n in fs if os.path.getsize(os.path.join(r, n)) > 25 * 1024 * 1024]
    assert not big, "Cloudflare Pages takes no file over 25 MiB: %s" % big
    n = sum(len(fs) for _, _, fs in os.walk(site))
    print("web_site: %d files, %d scripts named in the policy" % (n, len(scripts)))


main(*sys.argv[1:4])

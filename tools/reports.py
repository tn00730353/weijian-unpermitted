#!/usr/bin/env python3
"""Fetch what players reported on the site (web/report.js) and make an issue of each.

    python3 tools/reports.py owner/repo        (gh has to be signed in; the Cloudflare token as for tools/cf_site.py)

Only into a private repository: a stranger's words do not belong in public under the maker's name.
Until it is private the reports stay in the store, for half a year. What a report says is put into
the issue as a quoted block, so nothing in it can link, mention or be taken for the maker's words.
"""
import json
import os
import re
import subprocess
import sys
import urllib.parse
import urllib.request

import cf_site as cf


def gh(*args, data=None):
    return subprocess.run(["gh", "api", *args], input=data and json.dumps(data), text=True, capture_output=True, check=True).stdout


def text_of(path):
    req = urllib.request.Request(cf.API + path, headers={"Authorization": "Bearer " + os.environ["CLOUDFLARE_API_TOKEN"].strip()})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read().decode("utf-8")


def issue(r):
    fence = "`" * max(4, 1 + max([len(m) for m in re.findall(r"`+", json.dumps(r))] or [0]))
    first = re.sub(r"[^\w\s，。、：；？！（）()%./-]", " ", r["text"].split("\n")[0])
    title = "回報：%s" % (" ".join(first.split())[:60] or "（沒有標題）")
    about = "時間 %s\n平台 %s\n版本 %s\n裝置 %s\n語言 %s" % tuple(str(r.get(k) or "沒有寫") for k in ("at", "where", "build", "device", "lang"))
    return {"title": title, "body": "玩家在官網寫的，內容沒有查證過。\n\n%s\n%s\n%s\n\n%s\n%s\n%s\n" % (fence, about, fence, fence, r["text"], fence), "labels": ["回報"]}


def main(repo):
    acc = cf.account()
    base = "/accounts/%s/storage/kv/namespaces/%s" % (acc, cf.store(acc))
    keys = sorted(k["name"] for k in cf.call(base + "/keys?prefix=report%3A&limit=1000")["result"])
    print("%d reports" % len(keys))
    if not keys:
        return
    if json.loads(gh("repos/" + repo))["private"] is not True:
        print("::notice::%d reports wait in Cloudflare (KV, unpermitted-reports): they become issues once this repository is private" % len(keys))
        return
    for k in keys:
        at = base + "/values/" + urllib.parse.quote(k, safe="")
        n = json.loads(gh("repos/%s/issues" % repo, "--input", "-", data=issue(json.loads(text_of(at)))))["number"]
        cf.call(at, "DELETE")      # only once the issue is there
        print("issue", n)


if __name__ == "__main__":
    main(sys.argv[1])

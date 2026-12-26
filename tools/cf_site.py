#!/usr/bin/env python3
"""The game's own free address at Cloudflare Pages.

    python3 tools/cf_site.py            prints  name  host  account   (makes the project if there is none)

Needs CLOUDFLARE_API_TOKEN (a token that may only edit Cloudflare Pages) in the environment.
CLOUDFLARE_ACCOUNT_ID is needed only when the token can see more than one account. A free address
is NAME.pages.dev, and names are first come, first served: when somebody has the name, Cloudflare
puts a random tail on it, so the next name is tried.
"""
import json
import os
import sys
import urllib.error
import urllib.request

API = os.environ.get("CLOUDFLARE_API", "https://api.cloudflare.com/client/v4")
NAMES = ["weijian77", "unpermitted", "weijian-unpermitted", "weijian-horror"]      # weijian itself is somebody else's


def call(path, method="GET", data=None):
    req = urllib.request.Request(API + path, method=method, data=json.dumps(data).encode() if data is not None else None,
                                 headers={"Authorization": "Bearer " + os.environ["CLOUDFLARE_API_TOKEN"].strip(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        try:
            said = "; ".join("%s %s" % (x.get("code"), x.get("message")) for x in json.load(e).get("errors", []))
        except ValueError:
            said = ""
        raise SystemExit("Cloudflare said %d to %s %s: %s" % (e.code, method, path.split("/")[-1] or path, said))


def account():
    a = os.environ.get("CLOUDFLARE_ACCOUNT_ID", "").strip()
    if a:
        return a
    all_ = call("/accounts?per_page=50")["result"]
    if len(all_) != 1:
        raise SystemExit("the token sees %d accounts: set CLOUDFLARE_ACCOUNT_ID" % len(all_))
    return all_[0]["id"]


def main():
    acc = account()
    base = "/accounts/%s/pages/projects" % acc
    have = {p["name"]: p["subdomain"] for p in call(base)["result"]}
    for n in NAMES:
        if n in have:
            return n, have[n], acc
    first = None
    for n in NAMES:
        p = call(base, "POST", {"name": n, "production_branch": "main"})["result"]
        if p["subdomain"] == n + ".pages.dev":
            if first:
                call("%s/%s" % (base, first[0]), "DELETE")
            return n, p["subdomain"], acc
        # made just now and empty: keep the first for the case that every name is taken
        if first is None:
            first = (n, p["subdomain"])
        else:
            call("%s/%s" % (base, n), "DELETE")
    return first[0], first[1], acc


if __name__ == "__main__":
    print(*main())
    sys.exit(0)

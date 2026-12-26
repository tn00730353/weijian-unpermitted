#!/usr/bin/env python3
"""The game's own free addresses at Cloudflare Pages: one for its site, one for the game in the browser.

    python3 tools/cf_site.py       makes what is missing, and prints
                                   account  site  site's host  game  game's host  store of the reports (or -)

Needs CLOUDFLARE_API_TOKEN in the environment: a token that may only edit Cloudflare Pages and
Workers KV Storage. Without the second there is no form for reports, and all else works.
CLOUDFLARE_ACCOUNT_ID is needed only when the token can see more than one account. A free address
is NAME.pages.dev, and names are first come, first served: when somebody has the name, Cloudflare
puts a random tail on it, so the next name is tried. A project of the same name that was not put up
by this repository's builds is left alone.
"""
import json
import os
import sys
import urllib.error
import urllib.request

API = os.environ.get("CLOUDFLARE_API", "https://api.cloudflare.com/client/v4")
SITE = ["unpermitted", "unpermitted-horror", "unpermitted-tw", "unpermitted77"]
GAME = ["unpermitted-online", "play-unpermitted", "unpermitted-web", "unpermitted77-online"]
STORE = "unpermitted-reports"
OURS = "build "      # how the message of every deployment of ours begins (build.yml, site.yml)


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


def ours(p):
    d = p.get("latest_deployment") or p.get("canonical_deployment")
    if not d:
        return True      # made, and nothing put up yet
    said = ((d.get("deployment_trigger") or {}).get("metadata") or {}).get("commit_message") or ""
    return said.startswith(OURS)


def address(base, names):
    have = {p["name"]: p for p in call(base)["result"]}
    for n in names:
        if n in have and ours(have[n]):
            return n, have[n]["subdomain"]
    first = None
    for n in names:
        if n in have:
            continue
        p = call(base, "POST", {"name": n, "production_branch": "main"})["result"]
        if p["subdomain"] == n + ".pages.dev":
            if first:
                call("%s/%s" % (base, first[0]), "DELETE")
            return n, p["subdomain"]
        # made just now and empty: keep the first for the case that every name is taken
        if first is None:
            first = (n, p["subdomain"])
        else:
            call("%s/%s" % (base, n), "DELETE")
    if first is None:
        raise SystemExit("every name is in use in this account by something else: " + ", ".join(names))
    return first


def store(acc):
    """The id of the store that players' reports go into (web/report.js)."""
    base = "/accounts/%s/storage/kv/namespaces" % acc
    for n in call(base + "?per_page=100")["result"]:
        if n["title"] == STORE:
            return n["id"]
    return call(base, "POST", {"title": STORE})["result"]["id"]


def main():
    acc = account()
    base = "/accounts/%s/pages/projects" % acc
    site, game = address(base, SITE), address(base, GAME)
    try:
        kv = store(acc)
        call("%s/%s" % (base, site[0]), "PATCH", {"deployment_configs": {"production": {"kv_namespaces": {"REPORTS": {"namespace_id": kv}}}}})
    except SystemExit as e:
        print("no store for reports: %s" % e, file=sys.stderr)
        kv = "-"
    return (acc,) + site + game + (kv,)


if __name__ == "__main__":
    print(*main())
    sys.exit(0)

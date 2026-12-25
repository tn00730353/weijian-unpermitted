#!/usr/bin/env python3
"""Pack the web export's big files small, cut them into parts, and teach the page to join them.

    python3 tools/web_split.py build/web [MiB per part, default 8] [--share-pck ..]

With --share-pck DIR (relative to the folder), its own index.pck is dropped and the page reads
DIR's parts instead (the threaded and the lite build carry the same game data). The parts stand in
g/, a folder of their own, so that the site can keep a door on it (web/worker.js).

index.pck and index.wasm become g/<hash>.gz.0, .1, ... (gzip; a plain host like GitHub Pages
does not compress them itself) and g/<hash>.raw.0, ... for a browser that cannot unpack. The
script put into index.html ahead of Godot's own hands the engine one stream of the whole file:
the parts come four at a time, a failed one is asked for again, and each is kept in the browser's
own cache under its hash, so the next visit downloads nothing until the game really changes. How
far the download is stands on the page in 中文.
"""
import gzip
import hashlib
import json
import os
import sys

JOIN = """<script>
(function () {
  var files = %s;
  var STORE = "weijian-game";
  var plain = window.fetch.bind(window);
  var zip = typeof DecompressionStream !== "undefined";
  var got = 0, all = 0, fresh = 0, note = null, finished = false;
  function sum(a) { return a.reduce(function (x, y) { return x + y; }, 0); }
  var urls = {};
  for (var k in files) {
    var f = files[k], kind = zip ? "gz" : "raw";
    f.parts = f[kind].map(function (n, i) {
      var u = new URL(f.url + "." + kind + "." + i, location.href).href;
      urls[u] = 1;
      return { url: u, size: n };
    });
    all += sum(f[kind]);
  }
  function mb(n) { return (n / 1048576).toFixed(0); }
  function say() {
    var box = document.getElementById("status");
    if (!box) return;
    if (!note) {
      note = document.createElement("div");
      note.style.cssText = "position:absolute;left:0;right:0;bottom:4%%;text-align:center;font:16px sans-serif;color:#d8cfb8;text-shadow:0 0 4px #000";
      box.appendChild(note);
    }
    note.textContent = finished ? "啟動中…" : fresh ? "下載遊戲 " + mb(got) + " / " + mb(all) + " MB（只有第一次要下載）" : "讀取遊戲 " + Math.floor(got * 100 / all) + "%%";
  }
  var store = (window.caches ? caches.open(STORE) : Promise.reject()).catch(function () { return null; });
  // what an older version of the game left behind goes
  store.then(function (c) {
    if (c) c.keys().then(function (ks) { ks.forEach(function (r) { if (!urls[r.url]) c.delete(r); }); });
  }).catch(function () {});
  async function part(p) {
    var c = await store, hit = null;
    try { hit = c && await c.match(p.url); } catch (e) {}
    if (hit) {
      var h = new Uint8Array(await hit.arrayBuffer());
      if (h.length === p.size) { got += h.length; say(); return h; }
    }
    for (var go = 0; ; go++) {
      var mine = 0;
      try {
        fresh = 1;
        var r = await plain(p.url);
        if (r.status === 403) {      // the pass this page was given has run out: the page gives a new one
          await plain(location.href, { cache: "no-store" });
          r = await plain(p.url);
        }
        if (!r.ok) throw new Error(p.url + " " + r.status);
        var out = new Uint8Array(p.size), rd = r.body.getReader();
        for (;;) {
          var x = await rd.read();
          if (x.done) break;
          out.set(x.value, mine);
          mine += x.value.length; got += x.value.length; say();
        }
        if (mine !== p.size) throw new Error("short part");
        if (c) c.put(p.url, new Response(out.slice(0), { headers: { "Content-Type": "application/octet-stream" } })).catch(function () {});
        return out;
      } catch (e) {
        got -= mine;
        if (go >= 4) throw e;
        await new Promise(function (ok) { setTimeout(ok, 800 * (go + 1)); });
      }
    }
  }
  function whole(f) {
    var i = 0, next = 0, ahead = [];
    function fill() { while (ahead.length < 3 && next < f.parts.length) { var q = part(f.parts[next++]); q.catch(function () {}); ahead.push(q); } }
    fill();
    return new ReadableStream({
      pull: async function (c) {
        if (!ahead.length) { c.close(); return; }
        try {
          var d = await ahead.shift();
          fill();
          c.enqueue(d);
          if (++i >= f.parts.length) { f.done = true; finished = Object.keys(files).every(function (k) { return files[k].done; }); say(); }
        } catch (e) { c.error(e); }
      }
    });
  }
  window.fetch = function (u, o) {
    var s = (typeof u === "string" ? u : (u && u.url) || "").split("?")[0];
    for (var k in files) {
      if (s === k || s.slice(-k.length - 1) === "/" + k) {
        var body = whole(files[k]);
        if (zip) body = body.pipeThrough(new DecompressionStream("gzip"));
        var type = k.slice(-5) === ".wasm" ? "application/wasm" : "application/octet-stream";
        return Promise.resolve(new Response(body, { status: 200, headers: { "Content-Type": type } }));
      }
    }
    return plain(u, o);
  };
})();
</script>
"""


def cut(data, base, kind, size):
    sizes = []
    for i in range(0, max(1, len(data)), size):
        chunk = data[i:i + size]
        with open("%s.%s.%d" % (base, kind, len(sizes)), "wb") as w:
            w.write(chunk)
        sizes.append(len(chunk))
    return sizes


def main():
    args = sys.argv[1:]
    share = None
    if "--share-pck" in args:
        i = args.index("--share-pck")
        share = args[i + 1].rstrip("/")
        del args[i:i + 2]
    out = args[0]
    size = int(float(args[1]) * 1024 * 1024) if len(args) > 1 else 8 * 1024 * 1024
    files = {}
    os.makedirs(os.path.join(out, "g"), exist_ok=True)
    if share:
        there = json.load(open(os.path.join(out, share, "parts.json"), encoding="utf-8"))
        files["index.pck"] = dict(there["index.pck"], url=share + "/" + there["index.pck"]["url"])
        pck = os.path.join(out, "index.pck")
        if os.path.exists(pck):
            os.remove(pck)
    for name in ("index.pck", "index.wasm"):
        p = os.path.join(out, name)
        if not os.path.exists(p):
            continue
        data = open(p, "rb").read()
        os.remove(p)
        url = "g/%s" % hashlib.sha256(data).hexdigest()[:20]
        base = os.path.join(out, url)
        files[name] = {"url": url, "gz": cut(gzip.compress(data, 9, mtime=0), base, "gz", size),
                       "raw": cut(data, base, "raw", size)}
    json.dump(files, open(os.path.join(out, "parts.json"), "w", encoding="utf-8"))
    html = os.path.join(out, "index.html")
    s = open(html, encoding="utf-8").read()
    i = s.find("<script")
    s = s[:i] + (JOIN % json.dumps(files)) + s[i:]
    open(html, "w", encoding="utf-8").write(s)
    # a new version of the page's service worker takes over at once, not when every tab is shut
    sw = os.path.join(out, "index.service.worker.js")
    if os.path.exists(sw):
        t = open(sw, encoding="utf-8").read()
        t += "\nself.addEventListener('install', () => self.skipWaiting());\n"
        open(sw, "w", encoding="utf-8").write(t)
    print("web_split:", {k: "%.1f MB to download" % (sum(v["gz"]) / 1e6) for k, v in files.items()})


if __name__ == "__main__":
    main()

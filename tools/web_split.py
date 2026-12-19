#!/usr/bin/env python3
"""Cut the web export's big files into parts any static host takes, and teach the page to join them.

    python3 tools/web_split.py build/web [MiB per part, default 30]

index.pck and index.wasm become index.pck.part0, .part1, ... and a small script goes into
index.html ahead of Godot's own: when the engine fetches index.pck or index.wasm, it is
handed one stream that reads the parts in order, so the engine sees the whole file.
"""
import json
import os
import sys

JOIN = """<script>
(function () {
  var parts = %s;
  var plain = window.fetch.bind(window);
  window.fetch = function (u, o) {
    var s = typeof u === "string" ? u : (u && u.url) || "";
    var base = s.split("?")[0];
    for (var k in parts) {
      if (base === k || base.slice(-k.length - 1) === "/" + k) {
        var n = parts[k], i = 0, cur = null;
        var body = new ReadableStream({
          pull: async function (c) {
            for (;;) {
              if (!cur) {
                if (i >= n) { c.close(); return; }
                var r = await plain(base + ".part" + (i++), o);
                if (!r.ok) { c.error(new Error("missing " + base + " part")); return; }
                cur = r.body.getReader();
              }
              var x = await cur.read();
              if (x.done) { cur = null; continue; }
              c.enqueue(x.value);
              return;
            }
          }
        });
        var type = k.slice(-5) === ".wasm" ? "application/wasm" : "application/octet-stream";
        return Promise.resolve(new Response(body, { status: 200, headers: { "Content-Type": type } }));
      }
    }
    return plain(u, o);
  };
})();
</script>
"""


def main():
    out = sys.argv[1]
    size = int(float(sys.argv[2]) * 1024 * 1024) if len(sys.argv) > 2 else 30 * 1024 * 1024
    parts = {}
    for name in ("index.pck", "index.wasm"):
        p = os.path.join(out, name)
        if not os.path.exists(p):
            continue
        n = 0
        with open(p, "rb") as f:
            while True:
                chunk = f.read(size)
                if not chunk:
                    break
                with open("%s.part%d" % (p, n), "wb") as w:
                    w.write(chunk)
                n += 1
        os.remove(p)
        parts[name] = n
    html = os.path.join(out, "index.html")
    s = open(html, encoding="utf-8").read()
    i = s.find("<script")
    s = s[:i] + (JOIN % json.dumps(parts)) + s[i:]
    open(html, "w", encoding="utf-8").write(s)
    print("web_split:", parts)


if __name__ == "__main__":
    main()

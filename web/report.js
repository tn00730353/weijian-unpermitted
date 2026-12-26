// The letter box of the game's site (Cloudflare Pages runs this for /api/report; tools/web_site.py
// fills in the marked words). A player's report goes into the store REPORTS, from where
// tools/reports.py fetches it. Nothing is kept about who wrote: the address a report came from is
// only counted, as a keyed hash that is gone after an hour, so that nobody can flood the box.
const KEY = "%KEY%";
const HEAD = %HEAD%;
const WHERE = ["Android", "Windows", "Mac", "Web"];
const PER_HOUR = 5, PER_DAY = 200;

const answer = (status) => new Response(JSON.stringify({ ok: status === 200 }), { status, headers: { ...HEAD, "Content-Type": "application/json", "Cache-Control": "no-store" } });

// one line, or several, without control characters or marks that turn the writing around
const plain = (s, n, lines) => typeof s === "string"
  ? s.replace(/\r\n?/g, "\n").replace(lines ? /[\u0000-\u0009\u000b-\u001f\u007f-\u009f\u200b-\u200f\u202a-\u202e\u2066-\u2069\ufeff]/g : /[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u202a-\u202e\u2066-\u2069\ufeff]/g, " ").trim().slice(0, n) : "";

async function hash(what) {
  const e = new TextEncoder();
  const k = await crypto.subtle.importKey("raw", e.encode(KEY), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return [...new Uint8Array(await crypto.subtle.sign("HMAC", k, e.encode(what)))].slice(0, 12).map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function more(store, key, most, ttl) {
  const n = +(await store.get(key)) || 0;
  if (n >= most) return false;
  await store.put(key, String(n + 1), { expirationTtl: ttl });
  return true;
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (url.pathname !== "/api/report") return env.ASSETS.fetch(req);
    if (req.method !== "POST") return answer(405);
    if (req.headers.get("Origin") !== url.origin) return answer(403);
    if (!env.REPORTS) return answer(503);
    const body = await req.arrayBuffer();
    if (body.byteLength > 12000) return answer(413);
    let d;
    try { d = JSON.parse(new TextDecoder().decode(body)); } catch (e) { return answer(400); }
    if (!d || typeof d !== "object") return answer(400);
    // a field that people do not see and programs fill in: they are told that all went well
    if (d.site) return answer(200);
    const text = plain(d.text, 2000, true);
    if (text.length < 4 || !WHERE.includes(d.where)) return answer(400);
    const now = new Date().toISOString();
    if (!await more(env.REPORTS, "ip:" + await hash(req.headers.get("CF-Connecting-IP") || ""), PER_HOUR, 3600)) return answer(429);
    if (!await more(env.REPORTS, "day:" + now.slice(0, 10), PER_DAY, 172800)) return answer(429);
    const report = { at: now, where: d.where, build: /^\d{1,6}$/.test(d.build) ? d.build : "", device: plain(d.device, 120), lang: plain(d.lang, 8), text };
    await env.REPORTS.put("report:" + now + ":" + crypto.randomUUID().slice(0, 8), JSON.stringify(report), { expirationTtl: 180 * 86400 });
    return answer(200);
  },
};

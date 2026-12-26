// The door of the game in the browser (Cloudflare Pages runs this; tools/web_site.py fills in the
// marked words). The pages hand every visitor a pass, and the game's files (g/, lite/g/) are given out
// only to a page of this site that holds one: not to another site that links to them, not to an
// address typed in, not to a program that just fetches. It keeps the game from being lifted with
// one command; what a browser is given to play, a patient person can still take apart.
const KEY = "%KEY%";
const HOURS = 6;
const HEAD = %HEAD%;
const PAGE = %PAGE%;

const text = new TextEncoder();
let hmac;

async function sign(what) {
  hmac = hmac || await crypto.subtle.importKey("raw", text.encode(KEY), { name: "HMAC", hash: "SHA-256" }, false, ["sign", "verify"]);
  const s = new Uint8Array(await crypto.subtle.sign("HMAC", hmac, text.encode(what)));
  return btoa(String.fromCharCode(...s)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function same(a, b) {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

const who = (req) => req.headers.get("User-Agent") || "";

async function hasPass(req) {
  const m = /(?:^|;\s*)__Host-wj=(\d{10})\.([\w-]{43})(?:;|$)/.exec(req.headers.get("Cookie") || "");
  if (!m || +m[1] < Date.now() / 1000) return false;
  return same(m[2], await sign(m[1] + "|" + who(req)));
}

function fromHere(req, url) {
  const site = req.headers.get("Sec-Fetch-Site");
  if (site) return site === "same-origin" && req.headers.get("Sec-Fetch-Mode") !== "navigate";
  // a browser too old to say so: then the page it came from
  try { return new URL(req.headers.get("Referer")).origin === url.origin; } catch (e) { return false; }
}

function no(status) {
  return new Response("盜用者小心受到懲罰\n", { status, headers: { ...HEAD, "Content-Type": "text/plain; charset=utf-8", "Cache-Control": "no-store" } });
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (req.method !== "GET" && req.method !== "HEAD") return no(405);
    const file = /^\/(lite\/)?g\//.test(url.pathname);
    if (file && !(fromHere(req, url) && await hasPass(req))) return no(403);
    const got = await env.ASSETS.fetch(req);
    const out = new Response(got.body, got);
    for (const k in HEAD) out.headers.set(k, HEAD[k]);
    out.headers.delete("Access-Control-Allow-Origin");      // Pages lets every site read its files unless told
    if (file) {
      if (got.ok) out.headers.set("Cache-Control", "private, max-age=31536000, immutable");
      return out;
    }
    if ((got.headers.get("Content-Type") || "").startsWith("text/html")) {
      for (const k in PAGE) out.headers.set(k, PAGE[k]);
      out.headers.set("Cache-Control", "no-store");
      const until = String(Math.floor(Date.now() / 1000) + HOURS * 3600);
      out.headers.append("Set-Cookie", `__Host-wj=${until}.${await sign(until + "|" + who(req))}; Path=/; Max-Age=${HOURS * 3600}; Secure; HttpOnly; SameSite=Strict`);
    }
    return out;
  },
};

// Key System backend · Cloudflare Workers + KV (binding name: KEYS)
// Endpoints
//   POST /check            {key, hwid, nonce}  -> checks the key, binds it to the HWID on first use
//   GET  /getkey?hwid=...  -> page with a countdown, then issues a free key bound to that HWID
//   GET  /claim?t=...      -> (used by the page above)
//   GET  /admin            -> admin panel (needs ADMIN_TOKEN)
//   POST /admin/*          -> generate | info | reset-hwid | revoke | delete | ban | unban | list

const now = () => Math.floor(Date.now() / 1000);
const J = (o, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { "content-type": "application/json", "access-control-allow-origin": "*" } });
const HTML = (h, s = 200) => new Response(h, { status: s, headers: { "content-type": "text/html;charset=utf-8", "cache-control": "no-store" } });

function genKey() {
  const a = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // 32 chars, no 0/O/1/I
  const r = crypto.getRandomValues(new Uint8Array(16));
  let s = "";
  for (let i = 0; i < 16; i++) { s += a[r[i] % 32]; if (i % 4 === 3 && i < 15) s += "-"; }
  return s;
}
function token() { return [...crypto.getRandomValues(new Uint8Array(16))].map(b => b.toString(16).padStart(2, "0")).join(""); }
function safeEq(a, b) { if (a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0; }
const HWID_RE = /^[A-Za-z0-9._-]{6,128}$/;
const KEY_RE = /^[A-Z0-9-]{8,40}$/;

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    const p = url.pathname;
    try {
      if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: { "access-control-allow-origin": "*", "access-control-allow-headers": "content-type,authorization" } });
      if (p === "/check" && req.method === "POST") return J(await check(req, env));
      if (p === "/getkey") return getKey(url, env);
      if (p === "/claim") return claim(url, env);
      if (p === "/admin" && req.method === "GET") return HTML(ADMIN_HTML);
      if (p.startsWith("/admin/")) return admin(req, env, p);
      if (p === "/") return new Response("Key system online");
    } catch (e) {
      return J({ ok: false, code: "ERROR", message: "Server error." }, 500);
    }
    return J({ ok: false, code: "NOT_FOUND" }, 404);
  },
};

// ---------- key check (called by the Roblox client) ----------
async function check(req, env) {
  const b = await req.json().catch(() => null);
  const nonce = String(b && b.nonce || "").slice(0, 64);
  const fail = (code, message) => ({ ok: false, code, message, nonce });
  if (!b || !b.key || !b.hwid || !nonce) return fail("BAD_REQUEST", "Bad request.");
  const key = String(b.key).toUpperCase().trim();
  const hwid = String(b.hwid).trim();
  if (!KEY_RE.test(key)) return fail("INVALID", "Invalid key.");
  if (!HWID_RE.test(hwid)) return fail("BAD_REQUEST", "Bad HWID.");

  // light rate limit: 30 checks / minute / IP
  const ip = req.headers.get("CF-Connecting-IP") || "x";
  const rk = "rl:" + ip;
  const n = parseInt((await env.KEYS.get(rk)) || "0", 10);
  if (n >= 30) return fail("RATE_LIMIT", "Too many requests. Slow down.");
  await env.KEYS.put(rk, String(n + 1), { expirationTtl: 60 });

  if (await env.KEYS.get("ban:" + hwid)) return fail("BANNED", "This device is blacklisted.");
  const raw = await env.KEYS.get("key:" + key);
  if (!raw) return fail("INVALID", "Key not found.");
  const rec = JSON.parse(raw);
  const t = now();
  if (rec.revoked) return fail("REVOKED", "This key was revoked.");
  if (rec.hwid && rec.hwid !== hwid) return fail("HWID_MISMATCH", "This key is bound to another device.");
  if (rec.expiresAt && t > rec.expiresAt) return fail("EXPIRED", "This key has expired.");
  if (!rec.hwid) { // first use: bind the device, start the timer
    rec.hwid = hwid;
    rec.activatedAt = t;
    if (rec.durationSec > 0 && !rec.expiresAt) rec.expiresAt = t + rec.durationSec;
    await env.KEYS.put("key:" + key, JSON.stringify(rec));
  }
  return { ok: true, code: "OK", message: "Key valid.", nonce, expires: rec.expiresAt || null, left: rec.expiresAt ? rec.expiresAt - t : null };
}

// ---------- free key page (wait, then claim) ----------
const CSS = "body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:#101012;color:#f4f4f5;font-family:Montserrat,Segoe UI,sans-serif}" +
  ".c{width:min(420px,90vw);padding:28px;border-radius:18px;background:linear-gradient(180deg,#26262b,#17171a);border:1px solid #ffffff1f;box-shadow:0 20px 60px #0008}" +
  "h1{margin:0 0 4px;font-size:20px}p{color:#a1a1aa;font-size:13px;margin:6px 0 16px}.k{font-size:22px;font-weight:700;letter-spacing:1px;text-align:center;padding:14px;border-radius:12px;background:#ffffff14;border:1px solid #ffffff22;user-select:all}" +
  "button,a.b{display:block;width:100%;box-sizing:border-box;text-align:center;margin-top:14px;padding:12px;border:0;border-radius:99px;font-weight:600;font-size:14px;color:#fff;background:linear-gradient(90deg,#71717a,#5f5f68);cursor:pointer;text-decoration:none}" +
  "button:disabled{opacity:.45;cursor:not-allowed}small{color:#a1a1aa}";
const page = (title, body) => HTML("<!doctype html><meta name=viewport content='width=device-width,initial-scale=1'><title>" + title + "</title><style>" + CSS + "</style><div class=c>" + body + "</div>");

async function getKey(url, env) {
  const hwid = (url.searchParams.get("hwid") || "").trim();
  if (!HWID_RE.test(hwid)) return page("Get key", "<h1>Invalid HWID</h1><p>Open this link from the in-game Get Key button.</p>");
  if (await env.KEYS.get("ban:" + hwid)) return page("Blocked", "<h1>Blocked</h1><p>This device is blacklisted.</p>");
  const tk = token();
  const wait = parseInt(env.WAIT_SEC || "15", 10);
  await env.KEYS.put("claim:" + tk, JSON.stringify({ hwid, t: now() }), { expirationTtl: 3600 });
  return page("Get key",
    "<h1>" + (env.HUB_NAME || "Key System") + "</h1><p>Your free key is bound to your device and lasts " + (env.FREE_HOURS || "24") + " hours.</p>" +
    "<button id=b disabled>Please wait " + wait + "s</button>" +
    "<script>var s=" + wait + ",b=document.getElementById('b');var i=setInterval(function(){s--;if(s<=0){clearInterval(i);b.disabled=false;b.textContent='Get my key';b.onclick=function(){location.href='/claim?t=" + tk + "'}}else b.textContent='Please wait '+s+'s'},1000)</script>");
}

async function claim(url, env) {
  const tk = (url.searchParams.get("t") || "").replace(/[^a-f0-9]/g, "");
  const raw = tk && await env.KEYS.get("claim:" + tk);
  if (!raw) return page("Expired", "<h1>Link expired</h1><p>Go back to the game and press Get Key again.</p>");
  const c = JSON.parse(raw);
  const wait = parseInt(env.WAIT_SEC || "15", 10);
  const left = c.t + wait - now();
  if (left > 0) return page("Wait", "<h1>Not yet</h1><p>Wait " + left + " more seconds, then reload this page.</p>");
  await env.KEYS.delete("claim:" + tk); // one use only
  const hours = parseInt(env.FREE_HOURS || "24", 10);
  let key = await env.KEYS.get("free:" + c.hwid);
  let rec = key && JSON.parse((await env.KEYS.get("key:" + key)) || "null");
  if (!rec || rec.revoked || rec.expiresAt < now()) { // no active free key for this device: make one
    key = genKey();
    const t = now();
    rec = { key, hwid: c.hwid, durationSec: hours * 3600, createdAt: t, activatedAt: t, expiresAt: t + hours * 3600, free: true };
    const ttl = hours * 3600 + 600;
    await env.KEYS.put("key:" + key, JSON.stringify(rec), { expirationTtl: ttl });
    await env.KEYS.put("free:" + c.hwid, key, { expirationTtl: ttl });
  }
  const leftH = Math.max(1, Math.round((rec.expiresAt - now()) / 3600));
  return page("Your key", "<h1>Your key</h1><p>Paste it in the game. Valid for about " + leftH + "h, only on your device.</p><div class=k id=k>" + key + "</div>" +
    "<button onclick=\"navigator.clipboard.writeText(document.getElementById('k').textContent);this.textContent='Copied!'\">Copy key</button>");
}

// ---------- admin ----------
async function admin(req, env, p) {
  const a = req.headers.get("authorization") || "";
  if (!env.ADMIN_TOKEN || !safeEq(a, "Bearer " + env.ADMIN_TOKEN)) return J({ ok: false, message: "Unauthorized" }, 401);
  const b = req.method === "POST" ? await req.json().catch(() => ({})) : {};
  const norm = k => String(k || "").toUpperCase().trim();
  const load = async k => { const r = await env.KEYS.get("key:" + k); return r ? JSON.parse(r) : null; };
  const save = (k, r) => env.KEYS.put("key:" + k, JSON.stringify(r));

  if (p === "/admin/generate") {
    const count = Math.min(Math.max(parseInt(b.count || 1, 10), 1), 100);
    const days = Math.max(parseFloat(b.days || 0), 0); // 0 = lifetime; the timer starts at first use
    const keys = [];
    for (let i = 0; i < count; i++) {
      const k = genKey();
      await save(k, { key: k, hwid: null, durationSec: Math.round(days * 86400), createdAt: now(), note: String(b.note || "").slice(0, 80) });
      keys.push(k);
    }
    return J({ ok: true, keys });
  }
  if (p === "/admin/list") {
    const l = await env.KEYS.list({ prefix: "key:", limit: 100 });
    const out = [];
    for (const it of l.keys) { const r = await load(it.name.slice(4)); if (r) out.push(r); }
    return J({ ok: true, keys: out, more: !l.list_complete });
  }
  if (p === "/admin/ban") { if (!HWID_RE.test(b.hwid || "")) return J({ ok: false, message: "Bad HWID" }, 400); await env.KEYS.put("ban:" + b.hwid, String(b.reason || "banned")); return J({ ok: true }); }
  if (p === "/admin/unban") { await env.KEYS.delete("ban:" + String(b.hwid || "")); return J({ ok: true }); }

  const k = norm(b.key);
  const rec = KEY_RE.test(k) ? await load(k) : null;
  if (!rec) return J({ ok: false, message: "Key not found" }, 404);
  if (p === "/admin/info") return J({ ok: true, key: rec });
  if (p === "/admin/reset-hwid") { rec.hwid = null; await save(k, rec); return J({ ok: true, message: "HWID reset" }); }
  if (p === "/admin/revoke") { rec.revoked = true; await save(k, rec); return J({ ok: true, message: "Revoked" }); }
  if (p === "/admin/delete") { await env.KEYS.delete("key:" + k); return J({ ok: true, message: "Deleted" }); }
  return J({ ok: false, message: "Unknown action" }, 404);
}

const ADMIN_HTML = "<!doctype html><meta name=viewport content='width=device-width,initial-scale=1'><title>Key admin</title><style>" + CSS +
  ".c{width:min(560px,94vw)}input,textarea{width:100%;box-sizing:border-box;margin:4px 0;padding:10px;border-radius:10px;border:1px solid #ffffff22;background:#ffffff10;color:#fff;font-family:inherit}" +
  ".r{display:flex;gap:8px}.r>*{flex:1}button{margin-top:8px;padding:10px}pre{white-space:pre-wrap;word-break:break-all;background:#0006;padding:12px;border-radius:10px;font-size:12px;max-height:260px;overflow:auto}h2{font-size:14px;margin:18px 0 4px;color:#a1a1aa}</style>" +
  "<div class=c><h1>Key admin</h1><input id=t type=password placeholder='ADMIN_TOKEN'>" +
  "<h2>Generate</h2><div class=r><input id=n type=number value=1 min=1 max=100 placeholder=count><input id=d type=number value=1 placeholder='days (0 = lifetime)'></div><input id=note placeholder=note><button onclick=\"go('generate',{count:+n.value,days:+d.value,note:note.value})\">Generate keys</button>" +
  "<h2>One key</h2><input id=k placeholder=XXXX-XXXX-XXXX-XXXX><div class=r><button onclick=\"go('info',{key:k.value})\">Info</button><button onclick=\"go('reset-hwid',{key:k.value})\">Reset HWID</button></div><div class=r><button onclick=\"go('revoke',{key:k.value})\">Revoke</button><button onclick=\"go('delete',{key:k.value})\">Delete</button></div>" +
  "<h2>Device</h2><input id=h placeholder=HWID><div class=r><button onclick=\"go('ban',{hwid:h.value})\">Ban</button><button onclick=\"go('unban',{hwid:h.value})\">Unban</button></div>" +
  "<button onclick=\"go('list',{})\">List keys (first 100)</button><pre id=o></pre></div>" +
  "<script>var T=document.getElementById('t');T.value=sessionStorage.getItem('t')||'';function go(a,b){sessionStorage.setItem('t',T.value);fetch('/admin/'+a,{method:'POST',headers:{'Authorization':'Bearer '+T.value,'Content-Type':'application/json'},body:JSON.stringify(b)}).then(function(r){return r.json()}).then(function(j){document.getElementById('o').textContent=JSON.stringify(j,null,2)})}</script>";

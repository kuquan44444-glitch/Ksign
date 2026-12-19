const PREFIX = "pilot/";
const TTL = 60 * 60;
const TOKEN = /^[0-9a-f]{48}$/;
const headers = {
  "Cache-Control": "private, no-store",
  "Referrer-Policy": "no-referrer",
  "X-Content-Type-Options": "nosniff",
  "X-Robots-Tag": "noindex, nofollow",
};
const send = (status, body = null, extra = {}) => new Response(body, {
  status, headers: { ...headers, ...extra },
});
const json = (obj, status) => send(status, JSON.stringify(obj), {"Content-Type":"application/json"});
const escape = s => s.replace(/[&<>"']/g, c => ({
  "&":"&amp;", "<":"&lt;", ">":"&gt;", '"':"&quot;", "'":"&apos;",
})[c]);
const isValid = ({bundle, version, title}) =>
  typeof bundle === "string" && /^[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+$/.test(bundle) &&
  bundle.length <= 150 && typeof version === "string" && /^[0-9]+(?:\.[0-9]+){0,2}$/.test(version) &&
  version.length <= 30 && typeof title === "string" && title.length > 0 && title.length <= 120 &&
  !/[\u0000-\u001f\u007f]/.test(title) && !/[\uD800-\uDFFF]/u.test(title);
const install = manifest => `itms-services://?action=download-manifest&url=${encodeURIComponent(manifest)}`;
const xml = (metadata, ipa) => `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>items</key><array><dict>
<key>assets</key><array><dict><key>kind</key><string>software-package</string><key>url</key><string>${escape(ipa)}</string></dict></array>
<key>metadata</key><dict><key>bundle-identifier</key><string>${escape(metadata.bundle)}</string>
<key>bundle-version</key><string>${escape(metadata.version)}</string><key>kind</key><string>software</string>
<key>title</key><string>${escape(metadata.title)}</string></dict></dict></array></dict></plist>`;
function originFor(env) {
  try {
    const u = new URL(env.PUBLIC_ORIGIN);
    return u.protocol === "https:" && u.port === "" && u.origin === env.PUBLIC_ORIGIN &&
      !u.hostname.endsWith(".backloop.dev") && u.hostname !== "backloop.dev" ? u.origin : null;
  } catch { return null; }
}
async function authorized(request, env) {
  if (typeof env.PILOT_UPLOAD_SECRET !== "string" || !/^[0-9a-f]{64}$/.test(env.PILOT_UPLOAD_SECRET)) return false;
  const val = request.headers.get("Authorization") ?? "";
  if (!/^Bearer [0-9a-f]{64}$/.test(val)) return false;
  const encode = new TextEncoder();
  const a = encode.encode(val.slice(7)), b = encode.encode(env.PILOT_UPLOAD_SECRET);
  const key = await crypto.subtle.importKey("raw", b, {name:"HMAC",hash:"SHA-256"}, false, ["sign","verify"]);
  const proof = await crypto.subtle.sign("HMAC", key, a);
  return crypto.subtle.verify("HMAC", key, proof, b);
}
function decodeTitle(value) {
  try { return decodeURIComponent(value ?? ""); } catch { return ""; }
}
async function route(req, env, now) {
  const url = new URL(req.url);
  const origin = originFor(env);
  if (!origin || !env.IPA_PILOT || url.origin !== origin || url.search) return send(404);
  const method = req.method;
  if (url.pathname === "/pilot/upload" && method === "POST") {
    if (!await authorized(req, env)) return send(404);
    const size = Number(req.headers.get("Content-Length"));
    if (!Number.isSafeInteger(size) || size < 4 || size > 64 * 1024 * 1024) return send(413);
    if (req.headers.get("Content-Type") !== "application/octet-stream" || !req.body) return send(415);
    const meta = {
      bundle: req.headers.get("X-Bundle-ID"), version: req.headers.get("X-Bundle-Version"),
      title: decodeTitle(req.headers.get("X-App-Title")), expires: String(now + TTL),
    };
    if (!isValid(meta)) return send(422);
    const token = Array.from(crypto.getRandomValues(new Uint8Array(24)), b => b.toString(16).padStart(2,"0")).join("");
    const key = PREFIX + token;
    const result = await env.IPA_PILOT.put(key, req.body, {
      onlyIf: {etagDoesNotMatch: "*"}, customMetadata: meta,
      httpMetadata: {contentType:"application/octet-stream"},
    });
    if (!result) return send(503);
    if (result.size !== size) { await env.IPA_PILOT.delete(key); return send(422); }
    const landing = `${origin}/pilot/${token}/install`;
    const manifest = `${origin}/pilot/${token}/manifest.plist`;
    return json({landing, manifest, installURL:install(manifest), expiresAt:Number(meta.expires)}, 201);
  }
  const match = /^\/pilot\/([^/]+)\/(install|manifest\.plist|app\.ipa)$/.exec(url.pathname);
  if (!match || !TOKEN.test(match[1]) || !["GET","HEAD","DELETE"].includes(method)) return send(404);
  const [, token, page] = match, key = PREFIX + token;
  if (method === "DELETE") {
    if (page !== "install" || !await authorized(req, env)) return send(404);
    await env.IPA_PILOT.delete(key);
    return send(204);
  }
  const head = await env.IPA_PILOT.head(key);
  const meta = head?.customMetadata;
  if (!meta || !isValid(meta) || !Number.isSafeInteger(Number(meta.expires)) || Number(meta.expires) <= now) return send(404);
  if (page === "install") {
    const href = escape(install(`${origin}/pilot/${token}/manifest.plist`));
    return send(200, method === "HEAD" ? null : `<!doctype html><html lang="vi"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Cài ứng dụng</title><h1>${escape(meta.title)}</h1><p>Bản thử trên thiết bị đã đăng ký.</p><p><a href="${href}">Cài đặt</a></p></html>`, {
      "Content-Type":"text/html; charset=utf-8", "Content-Security-Policy":"default-src 'none'; frame-ancestors 'none'; base-uri 'none'",
    });
  }
  if (page === "manifest.plist") return send(200,
    method === "HEAD" ? null : xml(meta, `${origin}/pilot/${token}/app.ipa`),
    {"Content-Type":"text/xml; charset=utf-8"});
  const out = {"Content-Type":"application/octet-stream", "Accept-Ranges":"bytes"};
  if (method === "HEAD") return send(200, null, {...out,"Content-Length":String(head.size)});
  const rangeHeader = req.headers.get("Range");
  let offset = 0, length = head.size;
  if (rangeHeader) {
    const m = /^bytes=(\d*)-(\d*)$/.exec(rangeHeader);
    if (!m || (!m[1] && !m[2])) return send(416, null, {"Content-Range":`bytes */${head.size}`});
    if (m[1]) {
      offset = Number(m[1]);
      length = (m[2] ? Math.min(Number(m[2]), head.size - 1) : head.size - 1) - offset + 1;
    } else {
      length = Math.min(Number(m[2]), head.size);
      offset = head.size - length;
    }
    if (!Number.isSafeInteger(offset) || offset < 0 || offset >= head.size ||
        !Number.isSafeInteger(length) || length <= 0)
      return send(416, null, {"Content-Range":`bytes */${head.size}`});
  }
  const result = await env.IPA_PILOT.get(key, rangeHeader ? {range:{offset,length}} : undefined);
  if (!result?.body) return send(404);
  return send(rangeHeader ? 206 : 200, result.body, {
    ...out,"Content-Length":String(length),
    ...(rangeHeader ? {"Content-Range":`bytes ${offset}-${offset+length-1}/${head.size}`} : {}),
  });
}
export const handler = async (req, env, now = Math.floor(Date.now() / 1000)) => {
  try { return await route(req, env, now); }
  catch { return send(503); }
};
export default {fetch: (req, env) => handler(req, env)};

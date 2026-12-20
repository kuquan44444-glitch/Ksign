import {handler} from "./worker.mjs";

export const MAX_KV_IPA = 20 * 1024 * 1024;
const safe = {
  "Cache-Control":"private, no-store",
  "X-Content-Type-Options":"nosniff",
};
const fail = status => new Response(null,{status,headers:safe});
export function kvAdapter(kv) {
  return {
    async put(key, body, {customMetadata}) {
      // The worker entry point checks Content-Length first; the reader also enforces it
      // before any bytes are written to KV, regardless of the transport's header.
      const reader = body.getReader();
      const chunks = [];
      let size = 0;
      while (true) {
        const {done,value} = await reader.read();
        if (done) break;
        size += value.byteLength;
        if (size > MAX_KV_IPA) {await reader.cancel();return null;}
        chunks.push(value);
      }
      const data = new Uint8Array(size);
      let offset = 0;
      for (const item of chunks) {data.set(item,offset);offset += item.byteLength;}
      await kv.put(key,data.buffer,{expiration:Number(customMetadata.expires),metadata:{size,customMetadata}});
      return {size};
    },
    async head(key) {
      const {value,metadata} = await kv.getWithMetadata(key,"stream");
      if (!metadata || !value) return null;
      await value.cancel();
      return metadata;
    },
    async get(key, opts) {
      if (!opts?.range) return {body:await kv.get(key,"stream")};
      const data = await kv.get(key,"arrayBuffer");
      const {offset,length}=opts.range;
      if (!data || data.byteLength < offset + length) return null;
      return {body:new Uint8Array(data,offset,length)};
    },
    async delete(key) {await kv.delete(key);},
  };
}
export async function freeHandler(req, env, now = Math.floor(Date.now()/1000)) {
  const url = new URL(req.url);
  if (!env.IPA_TEMP_KV || url.origin !== env.PUBLIC_ORIGIN || url.protocol!=="https:" || url.search) return fail(404);
  if (req.method === "POST" && url.pathname === "/pilot/upload") {
    // Keep this a private, time-bounded pilot, not an anonymous upload or general file host.
    const until = Number(env.UPLOAD_ENABLED_UNTIL);
    if (!Number.isSafeInteger(until) || until <= now) return fail(404);
    const size = Number(req.headers.get("Content-Length"));
    if (!Number.isSafeInteger(size) || size < 4 || size > MAX_KV_IPA) return fail(413);
  }
  return handler(req,{...env,IPA_PILOT:kvAdapter(env.IPA_TEMP_KV)},now);
}
export default {fetch: (req,env) => freeHandler(req,env)};

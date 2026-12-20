import {createServer} from "node:http";
import {createReadStream, createWriteStream} from "node:fs";
import {mkdtemp, rename, rm, stat} from "node:fs/promises";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {pipeline} from "node:stream/promises";
import {Readable, Transform} from "node:stream";
import {randomBytes} from "node:crypto";
import {fileURLToPath} from "node:url";
import {handler} from "./worker.mjs";

const MAX = 64 * 1024 * 1024;
export async function makeCompanion(origin) {
  if (!/^https:\/\/[a-z0-9-]+\.trycloudflare\.com$/.test(origin))
    throw Error("Expected the exact https://…trycloudflare.com URL.");
  const hostname = new URL(origin).host;
  const secret = randomBytes(32).toString("hex");
  const objects = new Map();
  let writing = false;
  const dir = await mkdtemp(join(tmpdir(), "khoipa-ota-"));
  const live = key => {
    const object = objects.get(key);
    return object && Number(object.customMetadata.expires) * 1000 > Date.now() ? object : undefined;
  };
  const bucket = {
    async put(key, body, {customMetadata}) {
      if (!/^pilot\/[0-9a-f]{48}$/.test(key) || writing || objects.size >= 2 || objects.has(key)) return null;
      writing = true;
      const path = join(dir, key.slice(6));
      let size = 0;
      try {
        const limiter = new Transform({transform(chunk, _, cb) {
          size += chunk.length;
          if (size > MAX) return cb(Error("File too large"));
          cb(null, chunk);
        }});
        await pipeline(Readable.fromWeb(body), limiter, createWriteStream(path + ".part", {flags:"wx", mode:0o600}));
        await rename(path + ".part", path);
        const object = {path, size:(await stat(path)).size, customMetadata};
        objects.set(key, object);
        return object;
      } finally {
        writing = false;
        await rm(path + ".part", {force:true});
      }
    },
    async head(key) {return live(key);},
    async get(key, opts) {
      const object = live(key);
      if (!object) return undefined;
      const range = opts?.range;
      const file = createReadStream(object.path, range ?
        {start:range.offset,end:range.offset+range.length-1} : undefined);
      return {body:Readable.toWeb(file)};
    },
    async delete(key) {
      const object = objects.get(key);
      if (!object) return;
      objects.delete(key);
      await rm(object.path, {force:true});
    },
  };
  const server = createServer({requestTimeout:180000, headersTimeout:15000}, async (request, reply) => {
    if (request.headers.host !== hostname || typeof request.url !== "string" || !request.url.startsWith("/")) {
      reply.writeHead(404).end(); return;
    }
    try {
      const body = ["POST","PUT"].includes(request.method) ? Readable.toWeb(request) : undefined;
      const req = new Request(origin + request.url,{method:request.method,headers:request.headers,body,
        ...(body ? {duplex:"half"} : {})});
      const response = await handler(req,{PUBLIC_ORIGIN:origin,PILOT_UPLOAD_SECRET:secret,IPA_PILOT:bucket});
      reply.writeHead(response.status,Object.fromEntries(response.headers));
      if (response.body) await pipeline(Readable.fromWeb(response.body),reply);
      else reply.end();
    } catch {
      if (!reply.headersSent) reply.writeHead(503).end();
      else reply.destroy();
    }
  });
  const cleaner = setInterval(() => {
    for (const [key] of objects) if (!live(key)) void bucket.delete(key).catch(() => {});
  }, 10000).unref();
  const close = async () => {
    clearInterval(cleaner);
    await new Promise(resolve => {server.close(resolve);server.closeAllConnections();});
    await rm(dir,{recursive:true,force:true});
  };
  return {server, secret, close};
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  const port = Number(process.env.PILOT_PORT ?? 8788);
  if (!Number.isInteger(port) || port < 1024 || port > 65535) throw Error("Invalid PILOT_PORT");
  const companion = await makeCompanion(process.argv[2]);
  companion.server.listen(port,"127.0.0.1", () => {
    console.log("Private pilot ready. Paste this upload code only into your own Ksign:");
    console.log(companion.secret);
  });
  for (const signal of ["SIGINT","SIGTERM"])
    process.once(signal,async () => {await companion.close();process.exit(0);});
}

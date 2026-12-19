import { test } from "node:test";
import assert from "node:assert/strict";
import {handler} from "./worker.mjs";

const origin = "https://pilot.example.test";
const auth = "Bearer " + "ab".repeat(32);
const ts = 1800000000;
const bytes = Uint8Array.from([80,75,3,4,42,19,6,9]);
const factory = () => {
  const objects = new Map();
  const env = {
    PUBLIC_ORIGIN: origin, PILOT_UPLOAD_SECRET: auth.slice(7),
    IPA_PILOT: {
      async put(key, body, {customMetadata}) {
        const data = new Uint8Array(await new Response(body).arrayBuffer());
        objects.set(key, {data, size:data.length, customMetadata});
        return objects.get(key);
      },
      async head(key) {return objects.get(key);},
      async get(key, opts) {
        const object = objects.get(key), range = opts?.range;
        if (!object) return undefined;
        const data = range ? object.data.slice(range.offset, range.offset+range.length) : object.data;
        return {body:new Response(data).body};
      },
      async delete(key) {objects.delete(key);},
    },
  };
  const request = (path, init, now = ts) => handler(new Request(new URL(path, origin), init),env,now);
  const upload = (h = {}) => request("/pilot/upload", {method:"POST",body:bytes, headers:{
    Authorization:auth, "Content-Type":"application/octet-stream", "Content-Length":bytes.length,
    "X-Bundle-ID":"ua.pp.khoipa.test", "X-App-Title": encodeURIComponent("Kho IPA & test"),
    "X-Bundle-Version":"1.2.3", ...h,
  }});
  return {request, upload, env, objects};
};
test("issued landing opens the native handoff, with same-origin HTTPS manifest and exact metadata", async ()=>{
  const f=factory();
  const uploaded=await f.upload();
  assert.equal(uploaded.status,201);
  const j=await uploaded.json();
  assert.equal(j.expiresAt,ts+3600);
  const u=new URL(j.installURL);
  assert.equal(u.protocol,"itms-services:");
  assert.equal(u.searchParams.get("url"),j.manifest);
  assert.equal(u.searchParams.get("action"),"download-manifest");
  assert.equal(new URL(j.manifest).origin,origin);
  const landing=await f.request(j.landing);
  assert.match(await landing.text(),/Cài đặt.*<\/a>/);
  const manifest=await f.request(j.manifest);
  assert.match(manifest.headers.get("cache-control"),/no-store/);
  const xml=await manifest.text();
  assert.match(xml,/ua\.pp\.khoipa\.test/);
  assert.match(xml,/Kho IPA &amp; test/);
  assert.match(xml,/https:\/\/pilot\.example\.test\/pilot\/[a-f0-9]{48}\/app\.ipa/);
});
test("unsigned request credentials and missing or alternative origin are rejected", async ()=>{
  const f=factory();
  assert.equal((await f.upload({Authorization:""})).status,404);
  assert.equal((await f.upload({Authorization:"Bearer " + "ca".repeat(32)})).status,404);
  assert.equal((await f.request("https://elsewhere.test/pilot/upload",{method:"POST"})).status,404);
  delete f.env.PILOT_UPLOAD_SECRET;
  assert.equal((await f.upload()).status,404);
  assert.equal(f.objects.size,0);
});
test("size/type/metadata required; truncated artifact is removed", async ()=>{
  const f=factory();
  assert.equal((await f.upload({"Content-Length":"0"})).status,413);
  assert.equal((await f.upload({"Content-Length":64*1024*1024+1})).status,413);
  assert.equal((await f.upload({"Content-Type":"text/plain"})).status,415);
  assert.equal((await f.upload({"X-Bundle-ID":"<root>"})).status,422);
  assert.equal((await f.upload({"Content-Length":"9"})).status,422);
  assert.equal(f.objects.size,0);
});
test("range resume, suffix range, bounds and HEAD", async ()=>{
  const f=factory(), j=await (await f.upload()).json(), url=j.manifest.replace("manifest.plist","app.ipa");
  assert.equal((await f.request(url,{method:"HEAD"})).headers.get("content-length"),"8");
  assert.deepEqual(new Uint8Array(await (await f.request(url)).arrayBuffer()),bytes);
  const r=await f.request(url,{headers:{Range:"bytes=1-3"}});
  assert.equal(r.status,206);
  assert.equal(r.headers.get("content-range"),"bytes 1-3/8");
  assert.deepEqual(new Uint8Array(await r.arrayBuffer()),bytes.slice(1,4));
  const suffix=await f.request(url,{headers:{Range:"bytes=-2"}});
  assert.deepEqual(new Uint8Array(await suffix.arrayBuffer()),bytes.slice(-2));
  assert.equal((await f.request(url,{headers:{Range:"bytes=4-2"}})).status,416);
  assert.equal((await f.request(url,{headers:{Range:"bytes=0-1,4-5"}})).status,416);
});
test("expired token, unknown path, query strings and revocation fail closed", async ()=>{
  const f=factory(), j=await (await f.upload()).json(), url=j.manifest.replace("manifest.plist","app.ipa");
  for(const u of [j.landing,j.manifest,url])
    assert.equal((await f.request(u, {},ts+3600)).status,404);
  assert.equal((await f.request(j.landing+"?external=1")).status,404);
  assert.equal((await f.request(j.landing,{method:"DELETE"})).status,404);
  assert.equal((await f.request(j.landing,{method:"DELETE",headers:{Authorization:auth}})).status,204);
  assert.equal((await f.request(url)).status,404);
});

import test from "node:test";
import assert from "node:assert/strict";
import {freeHandler,MAX_KV_IPA} from "./free-kv.mjs";
const origin="https://demo.workers.dev", now=1800000000;
const code="11".repeat(32), bytes=new Uint8Array([80,75,3,4,5,6,9,10]);
function suite() {
  const kv=new Map();
  const env={PUBLIC_ORIGIN:origin,PILOT_UPLOAD_SECRET:code,UPLOAD_ENABLED_UNTIL:String(now+120),
    IPA_TEMP_KV:{
      put:async(key,data,opts)=>kv.set(key,{data,...opts}),
      get:async(key,type)=>type==="stream"?new Response(kv.get(key)?.data).body:kv.get(key)?.data??null,
      getWithMetadata:async(key)=>({value:new Response(kv.get(key)?.data).body,metadata:kv.get(key)?.metadata}),
      delete:async(key)=>kv.delete(key),
    }};
  const send=(path,init,clock=now)=>freeHandler(new Request(new URL(path,origin),init),env,clock);
  const up=(headers={},clock=now)=>send("/pilot/upload",{method:"POST",body:bytes,headers:{
    "Authorization":"Bearer "+code,"Content-Type":"application/octet-stream","Content-Length":bytes.length,
    "X-Bundle-ID":"ua.pp.khoipa.fixture","X-Bundle-Version":"1","X-App-Title":"Fixture",...headers,
  }},clock);
  return {up,send,kv,env};
}
test("free KV receives, expires, and serves requested bytes",async()=>{
  const t=suite(), r=await t.up();
  assert.equal(r.status,201);
  const {manifest,expiresAt}=await r.json();
  assert.equal(expiresAt,now+3600);
  assert.equal([...t.kv.values()][0].expiration,expiresAt);
  assert.match(await (await t.send(manifest)).text(),/ua\.pp\.khoipa\.fixture/);
  const ipa=manifest.replace("manifest.plist","app.ipa");
  const data=await t.send(ipa,{headers:{Range:"bytes=2-4"}});
  assert.equal(data.status,206);
  assert.deepEqual(new Uint8Array(await data.arrayBuffer()),bytes.slice(2,5));
  assert.equal((await t.send(ipa,{},expiresAt)).status,404);
});
test("free pilot cannot accept an expired code or a file over 20 MiB",async()=>{
  const t=suite();
  assert.equal((await t.up({},now+120)).status,404);
  assert.equal((await t.up({Authorization:""})).status,404);
  assert.equal((await t.up({"Content-Length":MAX_KV_IPA+1})).status,413);
  assert.equal((await t.up({"Content-Length":9})).status,422);
  assert.equal(t.kv.size,0);
});

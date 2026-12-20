import assert from "node:assert/strict";
import {test} from "node:test";
import {makeB2Worker, MAX_B2_IPA} from "./b2-direct.mjs";
const base="https://fixture.example";
const key="ab".repeat(32);
const meta={
  Authorization:"Bearer "+key, "X-IPA-Size":String(32*1024*1024),
  "X-Bundle-ID":"ua.pp.khoipa.fixture","X-Bundle-Version":"32",
  "X-App-Title":"Example%20%26%20Demo",
};
function world(){
  const jobs=new Map(), signs=[];
  let verified=false;
  const env={
    PUBLIC_ORIGIN:base,B2_ENDPOINT:"https://s3.us-east-005.backblazeb2.com",B2_BUCKET:"khoipa",B2_PREFIX:"pilot/",
    PILOT_UPLOAD_SECRET:key,UPLOAD_ENABLED_UNTIL:String(Math.floor(Date.now()/1000)+3600),
    B2_JOBS:{get:async k=>JSON.parse(jobs.get(k)??"null"),put:async(k,v)=>{jobs.set(k,v)}},
  };
  const w=makeB2Worker({sign:async(e,u,o)=>{signs.push({url:u.href,...o});return u.href},request:async()=>new Response(null,{status:verified?200:404,headers:{"content-length":meta["X-IPA-Size"],"x-amz-version-id":"version-01"}})});
  return {env,signs,fetch:(p,init)=>w.fetch(new Request(base+p,init),env),upload:()=>{verified=true}};
}
test("issues a length-bound 32 MiB upload, verifies B2, and serves version-bound escaped manifest",async()=>{
  const w=world();
  const start=await w.fetch("/pilot/prepare",{method:"POST",headers:meta});
  assert.equal(start.status,201);
  const t=await start.json();
  assert.match(t.uploadURL,/^https:\/\/s3\.us-east-005\.backblazeb2\.com\/khoipa\/pilot\/[a-f0-9]{48}\.ipa/);
  assert.equal(w.signs[0].headers["Content-Length"],meta["X-IPA-Size"]);
  const final=new URL(t.completeURL).pathname;
  assert.equal((await w.fetch(final,{method:"POST",headers:meta})).status,409);
  w.upload();
  const finish=await w.fetch(final,{method:"POST",headers:meta});
  assert.equal(finish.status,201);
  const manifest=await w.fetch(new URL((await finish.json()).manifest).pathname);
  assert.equal(manifest.status,200);
  assert.match(await manifest.text(),/Example &amp; Demo/);
  assert.match(w.signs.at(-1).url,/versionId=version-01/);
  assert.equal(w.signs.at(-1).method,"GET");
});
test("rejects anonymous, expired and oversized uploads",async()=>{
  const w=world();
  assert.equal((await w.fetch("/pilot/prepare",{method:"POST",headers:{...meta,Authorization:""}})).status,404);
  assert.equal((await w.fetch("/pilot/prepare",{method:"POST",headers:{...meta,"X-IPA-Size":String(MAX_B2_IPA+1)}})).status,413);
  w.env.UPLOAD_ENABLED_UNTIL="1";
  assert.equal((await w.fetch("/pilot/prepare",{method:"POST",headers:meta})).status,404);
  assert.equal(w.signs.length,0);
});

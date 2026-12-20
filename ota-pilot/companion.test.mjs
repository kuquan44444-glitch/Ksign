import {test} from "node:test";
import assert from "node:assert/strict";
import http from "node:http";
import {makeCompanion} from "./companion.mjs";

test("rejects arbitrary public origin", async () => {
  await assert.rejects(makeCompanion("https://not-my-host.example"), /exact/);
});
test("round trip with a real loopback HTTP server and temporary disk", async t => {
  const hostname = "khoipa-pilot-test.trycloudflare.com";
  const p = await makeCompanion("https://" + hostname);
  await new Promise((resolve,reject) => {
    p.server.once("error",reject);
    p.server.listen(0,"127.0.0.1",resolve);
  });
  t.after(() => p.close());
  const port = p.server.address().port;
  const req = (path, method = "GET", headers = {}, body) => new Promise((resolve,reject) => {
    const request = http.request({hostname:"127.0.0.1",port,path,method,headers:{host:hostname,...headers}}, response => {
      const chunks = [];
      response.on("data",x=>chunks.push(x)).on("end",()=>resolve({
        status:response.statusCode, body:Buffer.concat(chunks), headers:response.headers,
      }));
    });
    request.on("error",reject);
    request.end(body);
  });
  assert.equal((await req("/pilot/upload","POST",{host:"attacker.example"})).status,404);
  assert.equal((await req("/pilot/upload","POST")).status,404);
  const fixture=Buffer.from([80,75,3,4,15,16,42,10]);
  const auth={authorization:"Bearer "+p.secret};
  const sent=await req("/pilot/upload","POST",{
    ...auth,"content-type":"application/octet-stream","content-length":fixture.length,
    "x-bundle-id":"ua.pp.khoipa.fixture","x-bundle-version":"7","x-app-title":"Fixture",
  },fixture);
  assert.equal(sent.status,201);
  const {manifest,installURL,landing} = JSON.parse(sent.body.toString());
  const toPath = u => new URL(u).pathname;
  assert.equal(new URL(installURL).searchParams.get("url"),manifest);
  const plist = await req(toPath(manifest));
  assert.equal(plist.status,200);
  assert.match(plist.body.toString(),/ua\.pp\.khoipa\.fixture/);
  const ipa=toPath(manifest).replace("manifest.plist","app.ipa");
  const part=await req(ipa,"GET",{range:"bytes=1-3"});
  assert.equal(part.status,206);
  assert.deepEqual(part.body,fixture.subarray(1,4));
  assert.equal((await req(toPath(landing),"DELETE",auth)).status,204);
  assert.equal((await req(ipa)).status,404);
});

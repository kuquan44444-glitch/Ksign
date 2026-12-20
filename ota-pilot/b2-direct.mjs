// Private pilot. The Worker signs requests; IPA bytes flow directly between iOS and B2.
export const MAX_B2_IPA = 64 * 1024 * 1024;
const head = {"Cache-Control":"private, no-store","Referrer-Policy":"no-referrer","X-Robots-Tag":"noindex"};
const json=(x,status=200)=>Response.json(x,{status,headers:head});
const end=status=>new Response(null,{status,headers:head});
const pathRE=/^\/pilot\/([a-f0-9]{48})\/(manifest\.plist|complete)$/;
const versionRE=/^[A-Za-z0-9_-]{1,250}$/;
const esc=s=>String(s).replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&apos;"})[c]);
const keyName=id=>"b2-install:"+id;
const obj=(env,id)=>new URL("/"+env.B2_BUCKET+"/"+env.B2_PREFIX+id+".ipa",env.B2_ENDPOINT);

async function allowed(req,env,now){
  const s=env.PILOT_UPLOAD_SECRET, v=req.headers.get("Authorization")??"";
  if(now>=Number(env.UPLOAD_ENABLED_UNTIL)||!Number.isSafeInteger(Number(env.UPLOAD_ENABLED_UNTIL))||
     !/^[a-f0-9]{64}$/.test(s??"")||!/^Bearer [a-f0-9]{64}$/.test(v)) return false;
  const enc=new TextEncoder(), key=await crypto.subtle.importKey("raw",enc.encode(s),{name:"HMAC",hash:"SHA-256"},false,["sign","verify"]);
  const proof=await crypto.subtle.sign("HMAC",key,enc.encode(v.slice(7)));
  return crypto.subtle.verify("HMAC",key,proof,enc.encode(s));
}

export function makeB2Worker({sign,request=fetch}){
  const presign=async(env,method,id,seconds,{headers,version}={})=>{
    const url=obj(env,id);
    url.searchParams.set("X-Amz-Expires",String(seconds));
    if(version)url.searchParams.set("versionId",version);
    return sign(env,url,{method,headers,aws:{signQuery:true,allHeaders:true}});
  };
  return {async fetch(req,env){
    try{
      const url=new URL(req.url), now=Math.floor(Date.now()/1000);
      if(url.origin!==env.PUBLIC_ORIGIN||url.search||env.B2_ENDPOINT!=="https://s3.us-east-005.backblazeb2.com"||
         env.B2_BUCKET!=="khoipa"||env.B2_PREFIX!=="pilot/"||!env.B2_JOBS) return end(404);
      if(req.method==="POST"&&url.pathname==="/pilot/prepare"){
        if(!await allowed(req,env,now))return end(404);
        const size=Number(req.headers.get("X-IPA-Size"));
        if(!Number.isSafeInteger(size)||size<4||size>MAX_B2_IPA)return end(413);
        const bundle=req.headers.get("X-Bundle-ID")??"", version=req.headers.get("X-Bundle-Version")??"";
        let title;try{title=decodeURIComponent(req.headers.get("X-App-Title")??"")}catch{return end(422)}
        if(bundle.length>150||!/^[-A-Za-z0-9]+(?:\.[-A-Za-z0-9]+)+$/.test(bundle)||
           !/^[0-9]+(?:\.[0-9]+){0,2}$/.test(version)||version.length>30||
           !title||title.length>120||/[\u0000-\u001f\u007f]/.test(title))return end(422);
        const id=Array.from(crypto.getRandomValues(new Uint8Array(24)),x=>x.toString(16).padStart(2,"0")).join("");
        const uploadURL=await presign(env,"PUT",id,600,{headers:{"Content-Type":"application/octet-stream","Content-Length":String(size)}});
        await env.B2_JOBS.put(keyName(id),JSON.stringify({size,bundle,version,title,created:now}),{expirationTtl:86400});
        return json({uploadURL,completeURL:`${url.origin}/pilot/${id}/complete`},201);
      }
      const match=pathRE.exec(url.pathname);
      if(!match)return end(404);
      const [,id,action]=match;
      if((action==="complete"&&(req.method!=="POST"||!await allowed(req,env,now)))||
        (action==="manifest.plist"&&req.method!=="GET"))return end(404);
      const record=await env.B2_JOBS.get(keyName(id),"json");
      if(!record)return end(404);
      if(action==="complete"){
        if(now>record.created+900)return end(410);
        const upstream=await request(await presign(env,"HEAD",id,45),{method:"HEAD",redirect:"manual"});
        const objectVersion=upstream.headers.get("x-amz-version-id")??"";
        if(!upstream.ok||Number(upstream.headers.get("content-length"))!==record.size||!versionRE.test(objectVersion))return end(409);
        record.objectVersion=objectVersion;record.expires=now+3600;
        await env.B2_JOBS.put(keyName(id),JSON.stringify(record),{expirationTtl:86400});
        return json({manifest:`${url.origin}/pilot/${id}/manifest.plist`},201);
      }
      if(!record.objectVersion||record.expires<=now)return end(404);
      const ipa=await presign(env,"GET",id,Math.min(3600,record.expires-now),{version:record.objectVersion});
      return new Response(`<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>items</key><array><dict>
<key>assets</key><array><dict><key>kind</key><string>software-package</string><key>url</key><string>${esc(ipa)}</string></dict></array>
<key>metadata</key><dict><key>bundle-identifier</key><string>${esc(record.bundle)}</string>
<key>bundle-version</key><string>${esc(record.version)}</string><key>kind</key><string>software</string>
<key>title</key><string>${esc(record.title)}</string></dict></dict></array></dict></plist>`,
        {headers:{...head,"Content-Type":"text/xml; charset=utf-8"}});
    }catch{return end(503)}
  }};
}

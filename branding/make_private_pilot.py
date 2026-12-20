"""Prepare an unsigned private IPA. Never use for a release or public artifact."""
import json
from pathlib import Path
import re
import shutil
import sys
import time
import zipfile
from os import environ

RESOURCE="KhoIPAPrivatePilot.json"
ORIGIN="https://khoipa-ota-free-pilot.brindle-flight.workers.dev"
B2_ORIGIN="https://khoipa-ota-b2-pilot.brindle-flight.workers.dev"
MAX_SIZE=4096

def validate(raw, now=None):
    now=int(time.time()) if now is None else now
    if len(raw)>MAX_SIZE:
        raise ValueError("Invalid private pilot activation")
    try:
        cfg=json.loads(raw)
        code=cfg["uploadCode"]
        until=cfg["expiresAt"]
        if (type(cfg["version"]) is not int or cfg["version"]!=1 or cfg["origin"] not in (ORIGIN,B2_ORIGIN)
            or type(until) is not int or not now<until<=now+48*3600
            or not isinstance(code,str) or not re.fullmatch(r"[0-9a-f]{64}",code)):
            raise ValueError()
    except (UnicodeError,ValueError,TypeError,KeyError):
        raise ValueError("Invalid or expired private pilot activation") from None
    return json.dumps({"version":1,"origin":cfg["origin"],"expiresAt":until,"uploadCode":code},
                      separators=(",",":")).encode()

def add_activation(base, output, raw):
    activation=validate(raw)
    if base.resolve()==output.resolve() or output.exists():
        raise ValueError("Choose a new output IPA")
    with zipfile.ZipFile(base) as source:
        roots=[n.removesuffix("Info.plist") for n in source.namelist()
               if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist",n)]
        if roots!=["Payload/Ksign.app/"]:
            raise ValueError("Expected a Ksign app archive")
        root=roots[0]
        if any(n.startswith(root+"_CodeSignature/") or n==root+"embedded.mobileprovision"
               or n.endswith("/"+RESOURCE) for n in source.namelist()):
            raise ValueError("Only an unsigned neutral Ksign IPA is allowed")
        made=False
        try:
            with zipfile.ZipFile(output,"x",compression=zipfile.ZIP_DEFLATED) as dest:
                made=True
                output.chmod(0o600)
                for entry in source.infolist():
                    with source.open(entry) as reader,dest.open(entry,"w") as writer:
                        shutil.copyfileobj(reader,writer,1 << 20)
                dest.writestr(root+RESOURCE,activation)
        except Exception:
            if made:
                output.unlink(missing_ok=True)
            raise

if __name__=="__main__":
    if len(sys.argv)!=3:
        sys.exit("Use: make_private_pilot.py <unsigned IPA> <new private IPA>")
    try:
        add_activation(Path(sys.argv[1]),Path(sys.argv[2]),environ.get("KHOIPA_PRIVATE_PILOT_JSON",""))
    except (OSError,ValueError,zipfile.BadZipFile) as e:
        sys.exit("Private IPA not produced: "+str(e))
    print("Private unsigned pilot IPA produced. Do not share publicly.")

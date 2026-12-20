"""Generate Settings acknowledgements from pinned checkout license text without a build plug-in."""
from argparse import ArgumentParser
import json
from pathlib import Path
import plistlib
import re
from urllib.parse import urlsplit


def pane(title, footer=None):
    p = {"Type": "PSGroupSpecifier", "Title": title}
    if footer:
        p["FooterText"] = footer
    return p


def components(repo, baseline, resolved, checkouts):
    original = {p["identity"]: p for p in json.loads(baseline.read_text(encoding="utf-8"))["pins"]}
    pins = json.loads(resolved.read_text(encoding="utf-8"))["pins"]
    if not pins:
        raise ValueError("No resolved Swift packages")
    dirs = {p.name.casefold(): p for p in checkouts.iterdir() if p.is_dir() and not p.is_symlink()}
    yield "KSign / Kho IPA Sign", repo, "Upstream KSign — Nyasami; based on Feather"
    for name in ("AltSourceKit", "NimbleKit", "Zsign", "IDeviceKit"):
        directory = repo / name
        if not directory.is_dir() or not any(directory.iterdir()):
            raise ValueError(f"Vendored dependency missing: {name}")
        yield name, directory, "Vendored dependency"
    for pin in sorted(pins, key=lambda p:p["identity"]):
        identity = pin["identity"]
        previous = original.get(identity)
        if not previous or previous["location"] != pin["location"] or previous["state"] != pin["state"]:
            raise ValueError(f"Unexpected Swift dependency change: {identity}")
        slug = urlsplit(pin["location"]).path.rstrip("/").rsplit("/",1)[-1].removesuffix(".git")
        directory = dirs.get(identity.casefold()) or dirs.get(slug.casefold())
        if not directory:
            raise ValueError(f"Swift package checkout missing: {identity}")
        version = pin["state"].get("version") or pin["state"].get("revision","")
        yield slug, directory, f"{pin['location']} — {version}"


def write_notices(repo, baseline, resolved, checkouts, output):
    records = list(components(repo, baseline, resolved, checkouts))
    index = [pane("Kho IPA Sign acknowledgements")]
    output.mkdir(parents=True, exist_ok=True)
    generated = set()
    for n, (name, directory, provenance) in enumerate(records, 1):
        entries = [pane(name, provenance)]
        seen = set()
        for folder in (directory,directory/"licenses",directory/"LICENSES"):
            if not folder.is_dir() or folder.is_symlink():
                continue
            for file in sorted(folder.iterdir(),key=lambda p:p.name.casefold()):
                if not file.is_file() or file.is_symlink() or not re.fullmatch(r"(licen[cs]e|copying|copyright|notice)([._ -].+)?",file.name,re.I):
                    continue
                data = file.read_text(encoding="utf-8",errors="replace").strip()
                if data and data not in seen:
                    entries.append(pane(file.name,data)); seen.add(data)
        if not seen:
            entries.append(pane("License information","See the pinned project source for its license notices."))
            print(f"NOTICE: no top-level license text found for {name}")
        key = f"KhoIPALicense-{n:03d}"
        generated.add(key+".plist")
        (output/(key+".plist")).write_bytes(plistlib.dumps({"PreferenceSpecifiers":entries}))
        index.append({"Type":"PSChildPaneSpecifier","Title":name,"File":key})
    for old in output.glob("KhoIPALicense-*.plist"):
        if re.fullmatch(r"KhoIPALicense-\d{3}\.plist",old.name) and old.name not in generated:
            old.unlink()
    (output/"KhoIPAAcknowledgements.plist").write_bytes(plistlib.dumps({"PreferenceSpecifiers":index}))
    print(f"Generated acknowledgements for {len(records)} components")


if __name__ == "__main__":
    p = ArgumentParser()
    for name in ("repo","baseline","resolved","checkouts","output"):
        p.add_argument("--"+name,required=True,type=Path)
    a = p.parse_args()
    write_notices(a.repo,a.baseline,a.resolved,a.checkouts,a.output)

"""Check branding and packaging in the built device IPA. Do not attempt installation."""
from pathlib import Path
import argparse
import plistlib
import subprocess
import tempfile
import zipfile
from make_private_pilot import RESOURCE, validate

parser = argparse.ArgumentParser()
parser.add_argument("--signed", action="store_true")
parser.add_argument("--private-pilot", action="store_true")
parser.add_argument("ipa", type=Path)
args = parser.parse_args()

with zipfile.ZipFile(args.ipa) as archive:
    entries = set(archive.namelist())
    plists = sorted(p for p in entries if p.startswith("Payload/") and p.endswith(".app/Info.plist") and p.count("/") == 2)
    assert len(plists) == 1, f"Expected one top-level app, got {plists}"
    p = plists[0]
    app = p.removesuffix("Info.plist")
    info = plistlib.loads(archive.read(p))
    assert info["CFBundleDisplayName"] == "Ksign"
    assert info["CFBundleIdentifier"] == "ua.pp.khoipa.sign"
    assert "iPhoneOS" in info["CFBundleSupportedPlatforms"], "This is not an iPhoneOS build"
    assert app + info["CFBundleExecutable"] in entries
    assert app + "Assets.car" in entries
    icon = info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon", {})
    assert icon.get("CFBundleIconName") == "AppIcon" or any(
        name.startswith("AppIcon") for name in icon.get("CFBundleIconFiles", [])
    ), f"Primary Home Screen icon not configured: {icon}"
    # Confirm that at least one physical icon asset was emitted for installed devices.
    assert any(p.startswith(app + "AppIcon") and p.endswith(".png") and p.count("/") == 2 for p in entries), "No generated AppIcon PNG"
    settings = app + "Settings.bundle/"
    index = plistlib.loads(archive.read(settings + "KhoIPAAcknowledgements.plist"))["PreferenceSpecifiers"]
    notices = [x["File"] for x in index if x.get("Type") == "PSChildPaneSpecifier"]
    assert len(notices) > 5, "Missing generated dependency acknowledgements"
    assert all(settings + name + ".plist" in entries for name in notices), "Missing acknowledgement child pane"
    private_resources = [name for name in entries if name.endswith("/" + RESOURCE)]
    if args.private_pilot:
        assert not args.signed, "Expect an unsigned private pilot for local signing"
        assert private_resources == [app + RESOURCE], "Missing private pilot activation"
        validate(archive.read(app + RESOURCE))
    else:
        assert not private_resources, "A normal build must never include private activation"
    profile = app + "embedded.mobileprovision"
    signature = app + "_CodeSignature/CodeResources"
    if args.signed:
        assert profile in entries, "QA build must contain its Ad Hoc provisioning profile"
        assert signature in entries, "QA build must be signed"
        with tempfile.TemporaryDirectory() as tmp:
            # ditto preserves Apple bundle metadata and symlinks while extracting.
            subprocess.run(["ditto", "-x", "-k", str(args.ipa.resolve()), tmp], check=True)
            subprocess.run(["codesign", "--verify", "--deep", "--strict", str(Path(tmp) / app)], check=True)
    else:
        assert profile not in entries, "A neutral signing template must not embed a customer/device profile"
        assert signature not in entries, "A neutral signing template must not include a distribution signature"
    assert not any(p.startswith(app) and p.rsplit("/", 1)[-1] in {"server.pem","tls.key","server.key","server.key1","server.key2"} for p in entries), "A shared TLS key must never be packaged"
print("PASS: iPhoneOS IPA, Kho IPA Sign name / identifier, Home Screen AppIcon, signature mode")

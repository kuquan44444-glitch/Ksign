#!/usr/bin/env bash
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
ROOT="$PWD/build/khoipa-sign"
mkdir -p "$ROOT/stage/Payload"
if [[ -e "$ROOT/stage/Payload/Ksign.app" || -e "$ROOT/KhoIPA-Sign-template.ipa" ]]; then
  echo "Build output already exists; use a clean checkout."
  exit 1
fi

xcodebuild build \
  -project Ksign.xcodeproj -scheme Ksign \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -clonedSourcePackagesDirPath "$ROOT/SourcePackages" -disableAutomaticPackageResolution \
  -derivedDataPath "$ROOT/DerivedData" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  ONLY_ACTIVE_ARCH=NO

APP="$ROOT/DerivedData/Build/Products/Release-iphoneos/Ksign.app"
test -d "$APP"
ditto "$APP" "$ROOT/stage/Payload/Ksign.app"
(
  cd "$ROOT/stage"
  zip -qry "$ROOT/KhoIPA-Sign-template.ipa" Payload
)
python3 branding/verify_ipa.py "$ROOT/KhoIPA-Sign-template.ipa"
(cd "$ROOT"; shasum -a 256 KhoIPA-Sign-template.ipa > KhoIPA-Sign-template.ipa.sha256)

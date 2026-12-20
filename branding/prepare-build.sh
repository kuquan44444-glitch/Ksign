#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
git submodule sync --recursive
git submodule update --init --recursive --depth 1
python3 branding/verify_brand.py
python3 branding/test_build_pipeline.py

LOCK="Ksign.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
mkdir -p build/khoipa-sign
cp "$LOCK" build/khoipa-sign/Package.baseline.resolved
PACKAGES="$PWD/build/khoipa-sign/SourcePackages"
xcodebuild -resolvePackageDependencies -project Ksign.xcodeproj -scheme Ksign \
  -clonedSourcePackagesDirPath "$PACKAGES"
python3 branding/generate_acknowledgements.py \
  --repo "$PWD" --baseline build/khoipa-sign/Package.baseline.resolved \
  --resolved "$LOCK" --checkouts "$PACKAGES/checkouts" \
  --output Ksign/Resources/Settings.bundle

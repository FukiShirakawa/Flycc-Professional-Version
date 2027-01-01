#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

echo "==> [1/3] Fetching Flutter packages..."
flutter pub get

echo "==> [2/3] Compiling iOS Release Runner.app (No Codesign for TrollStore / Sideloadly / AltStore / 爱思助手)..."
flutter build ios --release --no-codesign

echo "==> [3/3] Packaging Payload into TigerPods-Studio-1563E-iOS.ipa..."
rm -rf build/ipa_stage
mkdir -p build/ipa_stage/Payload dist
cp -R build/ios/iphoneos/Runner.app build/ipa_stage/Payload/Runner.app
(
  cd build/ipa_stage
  zip -qry ../../dist/TigerPods-Studio-1563E-iOS.ipa Payload
)

echo "Done! iOS IPA generated at: $(pwd)/dist/TigerPods-Studio-1563E-iOS.ipa"

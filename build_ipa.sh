#!/bin/bash
# Builds an UNSIGNED MilPay.ipa for SideStore / LiveContainer / Feather to sign.
# Run on the Mac mini from this folder:  ./build_ipa.sh
set -euo pipefail
cd "$(dirname "$0")"
rm -rf build MilPay.ipa
VERSION="${VERSION:-1.0.0}"
BUILD="${VERSION##*.}"
xcodebuild -quiet -project MilPay.xcodeproj -target MilPay -configuration Release \
  -sdk iphoneos SYMROOT="$PWD/build" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" build
mkdir -p build/Payload
cp -R build/Release-iphoneos/MilPay.app build/Payload/
(cd build && zip -qry ../MilPay.ipa Payload)
echo "✅ Built $(pwd)/MilPay.ipa"

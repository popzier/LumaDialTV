#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
case "${1:-mac}" in
  mac) scheme=LumaDialMac; dest='platform=macOS,arch=arm64'; sign='CODE_SIGN_IDENTITY=-' ;;
  tv) scheme=LumaDialTV; dest='generic/platform=tvOS'; sign='CODE_SIGNING_ALLOWED=NO' ;;
  sim) scheme=LumaDialTV; dest='generic/platform=tvOS Simulator'; sign='CODE_SIGN_IDENTITY=-' ;;
  *) echo "Usage: $0 [mac|tv|sim]" >&2; exit 1 ;;
esac
xcodebuild -project LumaDialTV.xcodeproj -scheme "$scheme" -configuration Release \
   -derivedDataPath .build/Xcode -destination "$dest" "$sign" build

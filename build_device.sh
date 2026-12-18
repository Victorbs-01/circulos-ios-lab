#!/usr/bin/env bash
# Lab-only: builds an UNSIGNED iPhoneOS arm64 Circulos.app (iOS 15.4). Never signs, packages or installs.
# Usage: build_device.sh NEW_OUTPUT   (authorized Mac with Xcode; SDK from xcrun --sdk iphoneos only)
set -euo pipefail
umask 077
[[ $# == 1 ]] || { echo 'Uso: bash build_device.sh SALIDA_NUEVA' >&2; exit 2; }
out=$1
here=$(cd "$(dirname "$0")" && pwd)
command -v xcrun >/dev/null || { echo "FAIL: xcrun not available (macOS + Xcode required)" >&2; exit 2; }
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
ver=$(xcrun --sdk iphoneos --show-sdk-version)
awk -F. '$1 > 15 || ($1 == 15 && $2 >= 4) {ok=1} END {exit !ok}' <<<"$ver" ||
    { echo 'Se requiere un SDK iPhoneOS 15.4 o posterior.' >&2; exit 2; }
app=$out/Circulos.app
mkdir -- "$out"
mkdir -- "$app"
xcrun --sdk iphoneos clang -target arm64-apple-ios15.4 -isysroot "$sdk" -fobjc-arc -fblocks -Os \
    -framework UIKit -framework Foundation -framework CoreGraphics -Wl,-no_adhoc_codesign \
    "$here/Circulos.m" -o "$app/Circulos"
plist=$app/Info.plist
cp "$here/Info.plist" "$plist"
plutil -insert DTPlatformName -string iphoneos "$plist"
plutil -insert DTPlatformVersion -string "$ver" "$plist"
plutil -insert DTSDKName -string "iphoneos$ver" "$plist"
plutil -lint "$plist" >/dev/null
echo "UNSIGNED (not deployable, not installed): $app sdk=iphoneos$ver build=1"

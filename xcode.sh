#!/usr/bin/env bash
# Lab-only: Circulos.xcodeproj on an authorized Mac with Xcode 26.4.1.
# 1) Rust + UIKit for iphoneos arm64 WITHOUT signing; 2) standalone UIKit control without Rust;
# 3) XCUITest on a throwaway iOS 26.4 simulator -> Circulos.xcresult + PNG per state. No network,
# account, team or device. Everything lands in SALIDA_NUEVA; the simulator is always deleted.
# Usage: [CIRCULOS_MODE=picker] bash xcode.sh SALIDA_NUEVA
set -euo pipefail
umask 077
[[ $# == 1 && $1 ]] || { echo 'Uso: bash xcode.sh SALIDA_NUEVA' >&2; exit 2; }
out=$1
here=$(cd -- "$(dirname -- "$0")" && pwd)
[[ ! -e $out ]] || { echo "FAIL: $out ya existe" >&2; exit 2; }
[[ $(uname -s) == Darwin ]] || { echo 'FAIL: requiere macOS' >&2; exit 2; }
echo "Host: $(uname -m), macOS $(sw_vers -productVersion)"
command -v xcodebuild >/dev/null || { echo 'FAIL: xcodebuild no disponible' >&2; exit 2; }
xv=$(xcodebuild -version)
printf '%s\n' "$xv"
[[ $xv == $'Xcode 26.4.1\nBuild version 17E202' ]] || { echo 'FAIL: se requiere Xcode 26.4.1 (17E202)' >&2; exit 2; }

mkdir -- "$out"
out=$(cd -- "$out" && pwd)
mkdir "$out/src"
udid=
cleanup() {
    local status=$?
    if [[ -n $udid ]]; then xcrun simctl delete "$udid" || status=1; fi
    rm -rf "$out/dd" "$out/src" || status=1
    if (( status == 0 )); then echo "PASS: iphoneos arm64 sin firma + XCUITest iOS 26.4 ($runtime) -> $out"; fi
    exit "$status"
}
trap cleanup EXIT
cp -R "$here/Circulos.xcodeproj" "$here/Circulos.m" "$here/Info.plist" "$here/CirculosUITests.m" \
    "$here/CirclePDF.h" "$here/PhotoLab.h" "$here/SheetPDF.h" "$here/LabPicker.h" "$here/LabFiles.h" "$out/src/"

export IPHONEOS_DEPLOYMENT_TARGET=15.4
sim_arch=$(uname -m)
sim=x86_64-apple-ios
if [[ $sim_arch == arm64 ]]; then sim=aarch64-apple-ios-sim; fi
rustc -V
rustc --edition 2021 --test "$here/circle.rs" -o "$out/geometry"
"$out/geometry"
for target in aarch64-apple-ios "$sim"; do
    lib="$out/$target.a"
    rustc --edition 2021 --crate-type staticlib -C panic=abort -O --target "$target" \
        "$here/circle.rs" -o "$lib"
    echo "Rust: $target ($(lipo -archs "$lib"))"
    shasum -a 256 "$lib"
done
# Standalone clang needs iPhoneOS in the source plist; let Xcode fill it per destination.
plutil -remove CFBundleSupportedPlatforms "$out/src/Info.plist"
common=(-project "$out/src/Circulos.xcodeproj" -scheme Circulos -configuration Release
    -derivedDataPath "$out/dd" -disableAutomaticPackageResolution -skipPackageUpdates
    "GCC_PREPROCESSOR_DEFINITIONS=\$(inherited) CIRCLE_PDF=1")

xcodebuild "${common[@]}" -sdk iphoneos -destination 'generic/platform=iOS' \
    ARCHS=arm64 "OTHER_LDFLAGS=-Wl,-no_adhoc_codesign \"$out/aarch64-apple-ios.a\"" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= build > "$out/device-build.log" 2>&1 ||
    { tail -30 "$out/device-build.log" >&2; exit 1; }
app=$out/dd/Build/Products/Release-iphoneos/Circulos.app
lipo -archs "$app/Circulos" | tee "$out/device-archs.txt" | grep -qx arm64
xcrun vtool -show-build "$app/Circulos" | tee "$out/device-build.txt"
grep -Eq 'platform IOS$' "$out/device-build.txt"
grep -Eq 'minos 15\.4$' "$out/device-build.txt"
xcrun otool -l "$app/Circulos" > "$out/device-commands.txt"
if grep -q 'LC_CODE_SIGNATURE' "$out/device-commands.txt"; then echo 'FAIL: app firmada inesperadamente' >&2; exit 1; fi
cp -R "$app" "$out/Circulos-iphoneos-unsigned.app"
echo "PASS: iphoneos arm64, minimum 15.4, unsigned"
bash "$here/build_device.sh" "$out/clang" | tee "$out/clang.log"

# The picker variant has no Photos usage key or library-wide grant.
python3 "$here/photos.py" "$out"
plist=$out/src/Info.plist
if [[ ${CIRCULOS_MODE:-pilot} == picker ]]; then
    method=testPicker
    xcrun swift "$here/Formats.swift" "$out" | tee "$out/formats.txt"
    images=("$out/LabJ.jpg" "$out/LabH.heic")
else
    method=testActions
    plutil -insert NSPhotoLibraryUsageDescription -string 'Leer las dos fotos de prueba del simulador.' "$plist"
    images=("$out/LabA.png" "$out/LabB.png")
fi
for image in "${images[@]}"; do
    name=${image##*/}
    hash=$(openssl dgst -sha256 -binary "$image" | base64)
    plutil -insert "${name%.*}" -string "$hash" "$plist"
done
runtime=$(xcrun simctl list runtimes | awk '/^iOS 26\.4(\.[0-9]+)? .*com\.apple\.CoreSimulator/ && !/unavailable/ {print $NF}')
[[ $runtime ]] || { echo 'FAIL: runtime de simulador iOS 26.4 no instalado' >&2; exit 2; }
echo "Simulator: iPhone 17 · $runtime"
udid=$(xcrun simctl create circulos-ip14 com.apple.CoreSimulator.SimDeviceType.iPhone-17 "$runtime")
xcrun simctl bootstatus "$udid" -b > "$out/boot.log"
xcrun simctl addmedia "$udid" "${images[@]}"
shasum -a 256 "${images[@]}"
# Simulator-only "Sign to Run Locally" (ad hoc); no identity, team or profile.
echo "XCUITest: starting ($sim_arch)"
xcodebuild "${common[@]}" -destination "id=$udid" -parallel-testing-enabled NO -resultBundlePath "$out/Circulos.xcresult" \
    -only-testing:"CirculosUITests/CirculosUITests/$method" \
    ARCHS="$sim_arch" "OTHER_LDFLAGS=\$(inherited) \"$out/$sim.a\"" CODE_SIGN_IDENTITY=- test 2>&1 |
    tee "$out/test.log" | awk '/Test Case|Testing started|error:|TEST (SUCCEEDED|FAILED)|^ +t = / {print; fflush()}' || {
        tail -25 "$out/test.log" >&2
        exit 1
    }
xcrun xcresulttool get test-results summary --path "$out/Circulos.xcresult" > "$out/summary.json"
result=$(plutil -extract result raw "$out/summary.json")
passed=$(plutil -extract passedTests raw "$out/summary.json")
echo "XCUITest: $result ($passed passed)"
[[ $result == Passed && $passed == 1 ]]
xcrun xcresulttool export attachments --path "$out/Circulos.xcresult" --output-path "$out/shots"
shopt -s nullglob
shots=("$out/shots"/*.png)
if [[ $method == testPicker ]]; then
    (( ${#shots[@]} >= 8 )) || { echo 'FAIL: faltan capturas de los selectores' >&2; exit 1; }
    LC_ALL=C grep -ahEo 'EXPORT PASS file=CirculosLab\.pdf sha256=[a-zA-Z0-9+/]{43}=' "$out/shots/"* |
        tee "$out/files.txt"
    LC_ALL=C grep -ahEo 'FILES PASS SHEET PASS pages=2 count=9 min=[0-9.]+mm max=[0-9.]+mm seq=ABABABABA' "$out/shots/"* |
        tee -a "$out/files.txt"
else
    (( ${#shots[@]} >= 10 )) || { echo 'FAIL: faltan capturas' >&2; exit 1; }
    LC_ALL=C grep -ahEo 'PDF PASS A4=[0-9.]+x[0-9.]+ mm H=[0-9.]+ mm V=[0-9.]+ mm' "$out/shots/"* |
        tee "$out/pdf.txt"
    LC_ALL=C grep -ahEo 'SHEET PASS pages=2 count=9 min=[0-9.]+mm max=[0-9.]+mm seq=ABABABABA' "$out/shots/"* |
        tee "$out/sheet.txt"
fi

#!/usr/bin/env bash
# Lab-only: compiles circle.metal for iphoneos (minimum iOS 15.4) into circle.metallib and records
# evidence (tool versions, commands, AIR target triple, metallib magic, SHA-256). Installs nothing.
# Needs macOS + Xcode 26.4.1 with the Metal Toolchain component; if missing, a separate step must run
# `xcodebuild -downloadComponent MetalToolchain` beforehand. Usage: bash metal.sh SALIDA_NUEVA
set -euo pipefail
umask 077
fail() { echo "FAIL: $*" >&2; exit 2; }
[[ $# == 1 && $1 ]] || { echo 'Uso: bash metal.sh SALIDA_NUEVA' >&2; exit 2; }
out=$1
here=$(cd -- "$(dirname -- "$0")" && pwd)
[[ ! -e $out ]] || fail "$out ya existe"
[[ $(uname -s) == Darwin ]] || fail 'requiere macOS'
command -v xcodebuild >/dev/null || fail 'xcodebuild no disponible'
xv=$(xcodebuild -version)
[[ $xv == $'Xcode 26.4.1\nBuild version 17E202' ]] || fail 'se requiere Xcode 26.4.1 (17E202)'
mver=$(xcrun --sdk iphoneos metal --version 2>&1) ||
    fail "Metal Toolchain ausente; paso aparte: xcodebuild -downloadComponent MetalToolchain ($mver)"
sdk=$(xcrun --sdk iphoneos --show-sdk-version)
mkdir -- "$out"
log=$out/evidence.txt
run() { printf '$ %s\n' "$*" >>"$log"; "$@"; }
printf '%s\nDEVELOPER_DIR=%s\niphoneos SDK %s\n%s\n' "$xv" "${DEVELOPER_DIR:-$(xcode-select -p)}" "$sdk" "$mver" >"$log"
cc=(xcrun --sdk iphoneos metal -std=ios-metal2.4 -mios-version-min=15.4)
run "${cc[@]}" -c "$here/circle.metal" -o "$out/circle.air"
run xcrun --sdk iphoneos metallib "$out/circle.air" -o "$out/circle.metallib"
# The binary AIR bitstream is not text. Ask the same compiler for the target in textual IR.
run "${cc[@]}" -S -emit-llvm "$here/circle.metal" -o "$out/circle.ll"
triple=$(awk -F '"' '/^target triple = /{print $2}' "$out/circle.ll")
# Xcode can version the AIR architecture, e.g. air64_v24. Keep the OS and minimum exact.
[[ $triple =~ ^air64(_v[0-9]+)?-apple-ios15\.4(\.0)?$ ]] || fail "triple inesperado: $triple"
[[ $(head -c 4 "$out/circle.metallib") == MTLB ]] || fail 'circle.metallib sin cabecera MTLB'
xcrun --sdk iphoneos metal-nm "$out/circle.metallib" | tee "$out/symbols.txt"
grep -wq disc_mask "$out/symbols.txt" || fail 'disc_mask ausente en circle.metallib'
{ echo "$triple"; echo "magic MTLB, kernel disc_mask"; shasum -a 256 "$here/circle.metal" "$out/circle.air" "$out/circle.metallib"; } >>"$log"
cat -- "$log"

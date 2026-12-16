#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
engine="${PF_ENGINE_DIR:-../PositiveFinger-engine}"
out="$(mktemp -d "${TMPDIR:-/tmp}/pf-ios.XXXXXX")"
trap 'rm -rf "$out"' EXIT
export IPHONEOS_DEPLOYMENT_TARGET=17.0
export MACOSX_DEPLOYMENT_TARGET=12.0
compile() {
    mkdir -p "$out/$1"
    rustc --edition 2024 --crate-type staticlib --crate-name pf_mobile --target "$1" \
        -C panic=abort -C opt-level=s -C lto "$engine/src/lib.rs" -o "$out/$1/libPFRust.a"
    xcrun strip -S -x "$out/$1/libPFRust.a"
}
compile aarch64-apple-ios
compile aarch64-apple-ios-sim
compile x86_64-apple-ios
compile aarch64-apple-darwin
compile x86_64-apple-darwin
mkdir "$out/simulator" "$out/mac"
xcrun lipo -create "$out/"{aarch64-apple-ios-sim,x86_64-apple-ios}/libPFRust.a -output "$out/simulator/libPFRust.a"
xcrun lipo -create "$out/"{aarch64,x86_64}-apple-darwin/libPFRust.a -output "$out/mac/libPFRust.a"
xcodebuild -create-xcframework \
    -library "$out/aarch64-apple-ios/libPFRust.a" -headers Headers \
    -library "$out/simulator/libPFRust.a" -headers Headers \
    -library "$out/mac/libPFRust.a" -headers Headers \
    -output "$out/PFRust.xcframework"
mkdir -p Vendor
ditto "$out/PFRust.xcframework" Vendor/PFRust.xcframework

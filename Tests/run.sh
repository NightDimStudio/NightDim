#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
xcrun clang -fobjc-arc -c NightDim/KeyboardBrightnessShim.m -o "$tmp/shim.o"
xcrun swiftc -g -parse-as-library -import-objc-header NightDim/NightDim-Bridging-Header.h \
  NightDim/{BrightnessController,KeyboardBacklightController,InputMonitor,Fader,Permissions,PersistedState,NightModeCoordinator}.swift \
  Tests/RestoreTests.swift "$tmp/shim.o" -o "$tmp/tests"
"$tmp/tests" "$@"

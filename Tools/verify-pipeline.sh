#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MAIN="$ROOT/Tools/PeloraHarness/main.swift"
if [[ "${1:-}" == "--tooltips" ]]; then
  MAIN="$ROOT/Tools/TooltipChecks.swift"
  shift
fi
OUT="${1:-/tmp/pelora-harness}"
BUILD="$ROOT/.build/harness"
mkdir -p "$BUILD" "$OUT"

swiftc -emit-module -emit-library -module-name PeloraCore -parse-as-library \
  -target arm64-apple-macos14.0 \
  "$ROOT"/Sources/PeloraCore/*.swift \
  -o "$BUILD/libPeloraCore.dylib" \
  -emit-module-path "$BUILD/PeloraCore.swiftmodule"

APP_SOURCES=()
for file in ${(f)"$(find "$ROOT/App/Pelora" -name '*.swift' | sort)"}; do
  if [[ "$(basename "$file")" != "PeloraApp.swift" ]]; then
    APP_SOURCES+=("$file")
  fi
done

swiftc -parse-as-library -target arm64-apple-macos14.0 \
  -I "$BUILD" -L "$BUILD" -lPeloraCore \
  "${APP_SOURCES[@]}" \
  "$MAIN" \
  -framework AppKit -framework AVFoundation -framework CoreImage -framework CoreMedia -framework Metal \
  -framework CoreVideo -framework ScreenCaptureKit -framework SwiftUI -framework Vision \
  -framework Speech -framework ApplicationServices -framework Carbon -framework UniformTypeIdentifiers \
  -framework AVFAudio \
  -o "$BUILD/PeloraHarness"

DYLD_LIBRARY_PATH="$BUILD" "$BUILD/PeloraHarness" "$OUT"

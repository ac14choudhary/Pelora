#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MAIN=("$ROOT"/Tools/PeloraHarness/*.swift)
MODE=editor
if [[ "${1:-}" == "--tooltips" ]]; then
  MODE=tooltips
  MAIN=("$ROOT/Tools/TooltipChecks.swift" "$ROOT/Tools/PanelChecks.swift")
  shift
elif [[ "${1:-}" == "--recording" ]]; then
  MODE=recording
  shift
fi
OUT="${1:-/tmp/pelora-harness}"
BUILD="$ROOT/.build/harness-$MODE"
mkdir -p "$BUILD" "$OUT"

swiftc -emit-module -emit-library -module-name PeloraCore -parse-as-library \
  -target arm64-apple-macos14.0 \
  "$ROOT"/Sources/PeloraCore/*.swift \
  -o "$BUILD/libPeloraCore.dylib" \
  -emit-module-path "$BUILD/PeloraCore.swiftmodule"

if [[ "$MODE" == recording ]]; then
  for check in RecordingChecks RecorderLifecycleChecks; do
    swiftc -swift-version 6 -parse-as-library -target arm64-apple-macos14.0 \
      -I "$BUILD" -L "$BUILD" -lPeloraCore "$ROOT/Tools/$check.swift" \
      "$ROOT"/App/Pelora/{InterruptedTake,RecordingClock,MovieWriter,AssetWriterSupport}.swift \
      -o "$BUILD/$check"
    DYLD_LIBRARY_PATH="$BUILD" "$BUILD/$check" "$OUT"
  done
  exit 0
fi

APP_SOURCES=()
for file in ${(f)"$(find "$ROOT/App/Pelora" -name '*.swift' | sort)"}; do
  if [[ "$(basename "$file")" != "PeloraApp.swift" ]]; then
    APP_SOURCES+=("$file")
  fi
done

swiftc -D PELORA_HARNESS -parse-as-library -target arm64-apple-macos14.0 \
  -I "$BUILD" -L "$BUILD" -lPeloraCore \
  "${APP_SOURCES[@]}" \
  "${MAIN[@]}" \
  -framework AppKit -framework AVFoundation -framework CoreImage -framework CoreMedia -framework Metal \
  -framework CoreVideo -framework ScreenCaptureKit -framework SwiftUI -framework Vision \
  -framework Speech -framework ApplicationServices -framework Carbon -framework UniformTypeIdentifiers \
  -framework AVFAudio \
  -o "$BUILD/PeloraHarness"

DYLD_LIBRARY_PATH="$BUILD" "$BUILD/PeloraHarness" "$OUT"

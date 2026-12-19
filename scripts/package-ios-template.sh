#!/usr/bin/env bash
# Package custom arm64 iOS static libraries into a Godot 4.7+ `ios.zip` export
# template (Metal-only Forward Mobile for device `ios-arm64`, plus optional
# OpenGL ES 3 `ios-arm64-simulator` slices for Xcode / Xcode Cloud simulator
# XCUITest runs; no MoltenVK).
#
# Usage:
#   scripts/package-ios-template.sh <godot_src_dir> <release_lib> <debug_lib> <output_dir> <template_version> [sim_release_lib] [sim_debug_lib]
set -euo pipefail

if [[ $# -ne 5 && $# -ne 7 ]]; then
  echo "usage: $0 <godot_src_dir> <release_lib> <debug_lib> <output_dir> <template_version> [sim_release_lib] [sim_debug_lib]" >&2
  exit 2
fi

GODOT_SRC="$(cd "$1" && pwd)"
RELEASE_LIB="$2"
DEBUG_LIB="$3"
OUT_DIR="$4"
TEMPLATE_VERSION="$5"
SIM_RELEASE_LIB="${6:-}"
SIM_DEBUG_LIB="${7:-}"

if [[ ! -d "$GODOT_SRC/misc/dist/apple_embedded_xcode" ]]; then
  echo "error: $GODOT_SRC/misc/dist/apple_embedded_xcode not found" >&2
  exit 1
fi
for required in "$RELEASE_LIB" "$DEBUG_LIB"; do
  if [[ ! -e "$required" ]]; then
    echo "error: device library/xcframework not found: $required" >&2
    exit 1
  fi
done
if [[ -n "$SIM_RELEASE_LIB" ]]; then
  for required in "$SIM_RELEASE_LIB" "$SIM_DEBUG_LIB"; do
    if [[ ! -f "$required" ]]; then
      echo "error: simulator static library not found: $required" >&2
      exit 1
    fi
  done
fi

mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

STAGE="$WORK_DIR/ios_xcode"
cp -R "$GODOT_SRC/misc/dist/apple_embedded_xcode" "$STAGE"

# Drop unused visionOS, camera module, and multi-slice placeholder xcframeworks.
rm -rf \
  "$STAGE"/libgodot.visionos.* \
  "$STAGE"/libgodot_camera.* \
  "$STAGE"/libgodot.ios.release.xcframework \
  "$STAGE"/libgodot.ios.debug.xcframework

# Install clean xcframeworks named `libgodot.a` with `ios-arm64` device slice
# and optional `ios-arm64-simulator` slice.
install_xcframework() {
  local device_src="$1"
  local sim_src="$2"
  local dest="$3"
  local tmp_subdir="$4"
  if [[ -d "$device_src" ]]; then
    cp -R "$device_src" "$dest"
    return
  fi
  mkdir -p "$WORK_DIR/${tmp_subdir}_device"
  cp "$device_src" "$WORK_DIR/${tmp_subdir}_device/libgodot.a"
  local args=(-library "$WORK_DIR/${tmp_subdir}_device/libgodot.a")
  if [[ -n "$sim_src" ]]; then
    mkdir -p "$WORK_DIR/${tmp_subdir}_sim"
    cp "$sim_src" "$WORK_DIR/${tmp_subdir}_sim/libgodot.a"
    args+=(-library "$WORK_DIR/${tmp_subdir}_sim/libgodot.a")
  fi
  xcodebuild -create-xcframework "${args[@]}" -output "$dest"
}

install_xcframework "$RELEASE_LIB" "$SIM_RELEASE_LIB" "$STAGE/libgodot.ios.release.xcframework" rel
install_xcframework "$DEBUG_LIB" "$SIM_DEBUG_LIB" "$STAGE/libgodot.ios.debug.xcframework" dbg

# Strip the 4 unconditional $moltenvk_* placeholders from the template project
# because this template is compiled with vulkan=no and ships no MoltenVK.xcframework.
PBXPROJ="$STAGE/godot_apple_embedded.xcodeproj/project.pbxproj"
python3 - "$PBXPROJ" <<'PY'
import sys
from pathlib import Path

pbxproj = Path(sys.argv[1])
lines = pbxproj.read_text(encoding="utf-8").splitlines(keepends=True)
filtered = [line for line in lines if "$moltenvk_" not in line]
removed = len(lines) - len(filtered)
if removed != 4:
    sys.stderr.write(f"error: expected to remove 4 $moltenvk_* lines from {pbxproj}, removed {removed}\n")
    sys.exit(1)
pbxproj.write_text("".join(filtered), encoding="utf-8")
print(f"Removed {removed} $moltenvk_* placeholder lines from {pbxproj.name}")
PY

if grep -q '\$moltenvk_' "$PBXPROJ"; then
  echo "error: leftover \$moltenvk_ placeholder in $PBXPROJ" >&2
  exit 1
fi

# Note: zip `*` (not `.`) so archive paths have no leading `./`, matching
# Godot's EditorExportPlatformAppleEmbedded `files_to_parse` exact lookups.
OUT_ZIP="$OUT_DIR/ios.zip"
rm -f "$OUT_ZIP"
(cd "$STAGE" && zip -q -9 -r "$OUT_ZIP" *)

printf '%s\n' "$TEMPLATE_VERSION" > "$OUT_DIR/version.txt"

(
  cd "$OUT_DIR"
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 512 ios.zip version.txt > SHA512-SUMS.txt
  else
    sha512sum ios.zip version.txt > SHA512-SUMS.txt
  fi
)

ZIP_BYTES="$(wc -c < "$OUT_ZIP" | tr -d ' ')"
echo "Packaged $OUT_ZIP ($ZIP_BYTES bytes)"
cat "$OUT_DIR/SHA512-SUMS.txt"

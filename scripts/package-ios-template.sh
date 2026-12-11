#!/usr/bin/env bash
# Package custom arm64 iOS static libraries into a Godot 4.7+ `ios.zip` export
# template (Metal-only, no MoltenVK, single ios-arm64 xcframework slices).
#
# Usage:
#   scripts/package-ios-template.sh <godot_src_dir> <release_lib_or_xcframework> <debug_lib_or_xcframework> <output_dir> <template_version>
set -euo pipefail

if [[ $# -ne 5 ]]; then
  echo "usage: $0 <godot_src_dir> <release_lib_or_xcframework> <debug_lib_or_xcframework> <output_dir> <template_version>" >&2
  exit 2
fi

GODOT_SRC="$(cd "$1" && pwd)"
RELEASE_LIB="$2"
DEBUG_LIB="$3"
OUT_DIR="$4"
TEMPLATE_VERSION="$5"

if [[ ! -d "$GODOT_SRC/misc/dist/apple_embedded_xcode" ]]; then
  echo "error: $GODOT_SRC/misc/dist/apple_embedded_xcode not found" >&2
  exit 1
fi
if [[ ! -e "$RELEASE_LIB" ]]; then
  echo "error: release library/xcframework not found: $RELEASE_LIB" >&2
  exit 1
fi
if [[ ! -e "$DEBUG_LIB" ]]; then
  echo "error: debug library/xcframework not found: $DEBUG_LIB" >&2
  exit 1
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

# Install clean single-slice (ios-arm64) xcframeworks named `libgodot.a`.
install_xcframework() {
  local src="$1"
  local dest="$2"
  local tmp_subdir="$3"
  if [[ -d "$src" ]]; then
    cp -R "$src" "$dest"
  else
    mkdir -p "$WORK_DIR/$tmp_subdir"
    cp "$src" "$WORK_DIR/$tmp_subdir/libgodot.a"
    xcodebuild -create-xcframework \
      -library "$WORK_DIR/$tmp_subdir/libgodot.a" \
      -output "$dest"
  fi
}

install_xcframework "$RELEASE_LIB" "$STAGE/libgodot.ios.release.xcframework" rel
install_xcframework "$DEBUG_LIB" "$STAGE/libgodot.ios.debug.xcframework" dbg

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

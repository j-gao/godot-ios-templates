# Custom Stripped Godot iOS Export Templates

Automated, reproducible GitHub Actions builds of stripped **Godot `4.7.2-stable` iOS `arm64`** export templates (`ios.zip`) for native Metal 3D + 2D UI mobile apps.

## What's Customized

- **Dual-slice `ios-arm64` + `ios-arm64-simulator` packaging:**
  - **Device slice (`ios-arm64`):** Metal only (`metal=yes`, `vulkan=no`, `opengl3=no`), with `$moltenvk_*` placeholders removed from `godot_apple_embedded.xcodeproj/project.pbxproj` and no `MoltenVK.xcframework` bundled (zero impact on App Store `.ipa` size).
  - **Simulator slice (`ios-arm64-simulator`):** OpenGL ES 3 (`simulator=yes`, `metal=no`, `vulkan=no`, `opengl3=yes`) so Apple Silicon macOS and Xcode Cloud runners can compile and run iOS Simulator XCUITest suites without modifying the project's Mobile Metal renderer setting.
- **Aggressive static stripping (`custom.py` + `custom.build`):**
  - `optimize=custom` with `-Oz` + `SIZE_EXTRA`, `lto=none` (standard Mach-O objects for full cross-Xcode portability and fast Xcode linking)
  - Disabled subsystems: 2D/3D physics, 2D/3D navigation, XR, SDL3 gamepad driver, AccessKit, advanced desktop GUI controls, `minizip`, `brotli`, `override.cfg` (`deprecated=yes` is intentionally retained for full API/ABI parity with official Godot builds at negligible binary size cost)
  - Feature build profile (`custom.build`): disables unused `Node2D`, `Animation`/`Skeleton3D`, particle/GI/fog/decal/path 3D nodes, positional/DSP audio effects, and unused GUI/network/video classes for link-time dead stripping
  - Module whitelist (`modules_enabled_by_default=no`): `gdscript`, `glslang`, `webp`, `ogg`, `vorbis`, `freetype`, `text_server_fb`
- **Engine patches (`patches/`):**
  1. `0001-pr124630-ios-splash-scale.patch` — Backports [godotengine/godot#124630](https://github.com/godotengine/godot/pull/124630) (`ac86f62811d1b8e209e5b3fb3fc1679f4d226d9e`), fixing the 1× upscaled iOS boot splash bug (`#124578`).
  2. `0002-ios-loading-overlay-order.patch` — Inserts `GDTMetalLayer` at z-index `0` beneath `godotLoadingOverlay` and defers overlay removal until after the first native-scale frame presents (~34 ms after `drawView`), eliminating `@2x` storyboard-to-splash scale jumps without ObjC runtime swizzles.
  3. `0003-text-server-fb-cjk-line-breaks.patch` — Inserts zero-width virtual soft-break glyphs (`GRAPHEME_IS_BREAK_SOFT | GRAPHEME_IS_VIRTUAL | GRAPHEME_IS_SPACE`) with basic kinsoku rules in `TextServerFallback::_shaped_text_update_breaks()`, enabling proper CJK wrapping in mixed-script lines without bundling ICU.
  4. `0004-ios-mobile-renderer-only.patch` — Strips the Forward+ Clustered renderer, AMD FSR2, FSR1, SMAA, BokehDOF, SSEffects, TAA, and Forward+-only GI/VolumetricFog RD shaders so only the Forward Mobile Metal pipeline is linked.
  5. `0005-ios-simulator-gles3-fallback.patch` — Automatically switches `DisplayServerAppleEmbedded` to `opengl3` / `gl_compatibility` when compiled with `GLES3_ENABLED` and no `RD_ENABLED` (the iOS Simulator slice), and checks `OS::get_singleton()->get_current_rendering_method()` in `GDTOpenGLLayer` so the EAGL 3.0 context initializes cleanly even when `project.godot` targets `mobile`.
- **Lightweight line-table DWARF symbols:** Built with `-gdwarf-4 -gline-tables-only -ffile-prefix-map=...` so Xcode Archive emits symbolicated C++ engine frames (function name, relative path, line number) into `.xcarchive/dSYMs/*.dSYM` without bloating `.ipa` or `ios.zip`.
- **Clean dual-slice xcframeworks:** Ships both `libgodot.ios.release.xcframework` and `libgodot.ios.debug.xcframework` (`ios-arm64` + `ios-arm64-simulator`, assembled with `xcodebuild -create-xcframework`), omitting unused `x86_64`/visionOS/camera slices.

## Triggering a Build

Push a release tag (e.g. `v4.7.2-3`) or run the **Build iOS Export Template** workflow manually via GitHub Actions (`workflow_dispatch`) with:
- `godot_tag`: upstream Godot Git tag (default `4.7.2-stable`)
- `release_tag`: GitHub Release tag to publish (e.g. `v4.7.2-3`)

Each release publishes:
- `ios.zip` — drop-in replacement for `export_templates/<version>.stable/ios.zip`
- `version.txt` — Godot template version marker (e.g. `4.7.2.stable`)
- `SHA512-SUMS.txt` — SHA-512 checksums for reproducible pinned downloads

## License

Build scripts and configuration in this repository are MIT-licensed. Built binaries derive from [Godot Engine](https://github.com/godotengine/godot) (MIT License).

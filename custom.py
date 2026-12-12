# Custom stripped Godot 4.7.2-stable iOS export template profile.
# Target: Metal-only Forward Mobile 3D + 2D UI mobile app (no Forward+/FSR2,
# physics, navigation, XR, networking, SDL3 gamepads, advanced desktop GUI,
# Node2D/Animation/Skeleton3D subtrees, or mbedTLS).

# Use optimize="custom" so workflow ccflags="-Oz ..." is not overridden by
# SConstruct's trailing -Os, while keeping SIZE_EXTRA for lean String/inlining.
optimize = "custom"
cppdefines = "SIZE_EXTRA"
lto = "none"
build_profile = "custom.build"

metal = "yes"
vulkan = "no"
opengl3 = "no"

# Keep deprecated APIs enabled so GDScript and GDExtension APIs match the
# official macOS Godot editor used in development/testing (~0.1 MB cost).
deprecated = "yes"
minizip = "no"
brotli = "no"
sdl = "no"
accesskit = "no"

disable_physics_2d = "yes"
disable_physics_3d = "yes"
disable_navigation_2d = "yes"
disable_navigation_3d = "yes"
disable_xr = "yes"
disable_advanced_gui = "yes"
disable_overrides = "yes"
disable_path_overrides = "yes"

# Whitelist only the runtime modules needed by the app.
modules_enabled_by_default = "no"
module_gdscript_enabled = "yes"
module_glslang_enabled = "yes"
module_webp_enabled = "yes"
module_ogg_enabled = "yes"
module_vorbis_enabled = "yes"
module_freetype_enabled = "yes"
module_text_server_fb_enabled = "yes"

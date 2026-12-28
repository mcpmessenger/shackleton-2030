# Shackleton 2030 — Round 2 Report (`0.16.0` / `versionCode 42`)

## Summary of Changes
1. **Removed all three `MirrorPanel`s & SubViewport mirror renders (`game/scripts/surface_scene.gd`):**
   - Removed `cabin`, `airlock`, and `surface` `MirrorPanel` instances and `_build_mirror_panels()` / mirror update loop (while preserving hatch pivot animations and `_log_part5_geometry_audit()`).
   - `RobotUnit` (`game/scripts/robot_unit.gd`) was not modified.
2. **Added screen-space `VisorSheen` (`game/scripts/visor_sheen.gd`):**
   - Attached a single `QuadMesh` (`0.82 x 0.82 m` at `z = -0.35 m`, `render_priority = -10`, `depth_test_disabled`, `depth_draw_never`) to the player's first-person camera rig in Cabin (`game/scripts/zero_g_rig.gd`), Descent (`game/scripts/main.gd` `menu_cam`), and Surface (`game/scripts/surface_scene.gd` `_head_rig`).
   - Samples `hint_screen_texture` (`filter_linear_mipmap`) from the already-rendered opaque frame — zero extra scene renders, zero `SubViewport`s, zero second cameras.
   - Edge-weighted curvature mask (`smoothstep(0.22, 0.92, length(UV * 2.0 - 1.0))`) keeps the center clear, tints with warm gold (`vec3(1.0, 0.76, 0.28)`), strengthens on bright luma (`smoothstep(0.05, 0.72, luma)`), and fades in shadow.
   - Renders at `render_priority = -10` so HUD panels (`UnitHudPanel`, `DescentHudLeft/Right`, `FloatCabinConsole`, boot/caption text) render cleanly above the sheen.
3. **Version Bump:**
   - `game/export_presets.cfg`: `version/name="0.16.0"`, `version/code=42`.
   - `pipeline/manifest.json`: `"wave": "0.16.0"`, `"version": "0.16.0"`, `"version_code": 42`.

## Verification Evidence (`PICO Emulator - 6.3.0`, `xr=stereo`)
- **Headless check:** `Godot_v4.8-stable_win64_console.exe --headless --path game --quit` exited `0` (`0` parse/script errors).
- **Single APK export & install:** `--export-debug "PICO OpenXR arm64" game/build/shackleton-wave1.apk` succeeded; `adb -s emulator-5554 install -r` succeeded.
- **No `[MIRROR]` lines:** `adb logcat -d -s godot:I | Select-String "MIRROR"` returned `0` lines across Cabin, Descent, and Surface.
- **No script errors:** `0` `SCRIPT ERROR`, `Parse Error`, or `Invalid access` lines in `logcat`.
- **FPS Comparison (before vs after at the same spots, `xr=stereo`):**
  - **Cabin:** `55.1–60.0 fps` (baseline `58–60 fps`; draw calls `281–390`).
  - **Powered Descent:** `56.0–60.3 fps` (baseline `56.4–60.0 fps`; draw calls `180–283`).
  - **Surface / EVA (`beat=surface`):** `57.3–59.8 fps`, `draws=152–211` (baseline with `cabin` mirror active: `54.8–60.7 fps`, `draws=195–349`). Frame-rate cost of `VisorSheen` is within `<= 2 fps` (and Surface draw calls dropped by ~40–130 draws/frame with the mirror SubViewports removed).
- **Visual checks:**
  - `r2_bright_cabin.png`: bright sunlit floor/cabin view with `VisorSheen` active (`0.15.0` wake-up sweep unchanged).
  - `r2_descent_hud.png`: `DescentHudRight` (`OPT-SHK-01 · GUIDANCE`) and cabin interior rendered with `VisorSheen` behind the HUD panel.
  - `r2_surface_hud.png`: dark/shadowed airlock deck with sheen faded and `0` `[MIRROR]` lines.

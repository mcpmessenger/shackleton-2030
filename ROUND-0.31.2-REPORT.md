# ROUND 0.31.2 (vc93) — HOTFIX: LOAD THE ACTION MAP + PROVE THE STICK CHANNEL

- **Base:** `0.31.1 / vc92` (`3cf8514`)
- **Shipped:** `0.31.2 / vc93` (`abf8f88`, APK installed & verified on `emulator-5554`)

## Step 1 — `project.godot` Action Map Setting
Why it was missing on `vc92`: Godot 4's `ProjectSettings.save()` (triggered during headless `--export-debug` plugin enable/disable) strips any setting whose value equals its built-in default (`"res://openxr_action_map.tres"`). Restored explicitly in `game/project.godot` after export and verified on `main`:
```ini
316: openxr/default_action_map="res://openxr_action_map.tres"
```

## Step 2 — Temporary `DEBUG-XR` Instrumentation
- **Code markers:** All instrumentation is marked `# DEBUG-XR` in `game/scripts/visorkit/visor_hud_panel.gd` (`debug_xr_lbl`, `set_debug_xr`) and `game/scripts/surface_scene.gd` (`get_debug_xr_text`, `_tick_debug_xr`).
- **HUD Readout:** Rendered below `StatusStrip` (`DebugXrReadout` at `(460, 864)`):
  `XR L (x, y) · R (x, y) · PRIMARY: OK / MISSING`
- **Desktop run observation (`evidence/0.30.1/01_crewmate_visor_surface.png`):** No OpenXR HMD/runtime is active on desktop, so the HUD displays `XR L (0.00, 0.00) · R (0.00, 0.00) · PRIMARY: MISSING`.
- **Emulator build:** Installed `0.31.2 / vc93` on `emulator-5554`; live emulator readout and WASD/controller verification await Will's hands-on playtest in the PICO emulator (with `Controller Setting` if `PRIMARY: OK` still shows `(0.00, 0.00)`).

## Test Results
- **GdUnit4 (`tests/`):** `8/8` suites, `14/14` test cases passed, `0` errors, `0` failures.
- **S23 (`game/tests/scenarios/s23_input_paths.py`):** `6/6` passed (`S23.5 xr_stick_merges_into_move_vector`: `xr_stick=(0,1) -> merged=[0, -1]`, unchanged).
- **S6 (`s6_mining_loop.py`):** DEFERRED (per hotfix test scope).

## Android & Remote Verification
- **APK:** `0.31.2 / versionCode=93` installed on `emulator-5554` (`dumpsys package`: `versionCode=93`, `versionName=0.31.2`).
- **`git ls-remote`:**
```text
abf8f88f2b95efc2d469e63396f627d34e56ec0d	refs/heads/main
```

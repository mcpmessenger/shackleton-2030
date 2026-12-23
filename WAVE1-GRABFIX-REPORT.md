# Shackleton 2030 — Wave 1 Grab Bug-Fix Report

**Directive:** `C:\Users\senti\shackleton-handoff\shackleton-grab-fix-antigravity-directive.md` (plus live playtest follow-up at 15:43 CT)  
**Build History:** `0.1.3-wave1-polish` (`cfb060f`) → `0.1.4-wave1-grabfix` (`cf80a3c`) → **`0.1.5-wave1-grabfix2`** (`version/code=7`)  
**APK:** `game/build/shackleton-wave1.apk` (`79,716,933` bytes, SHA-256 `f9e5a1542c67ca63f1d8520900654b43c07b75f8b47b1d211f92484d5e4ac5f9`)  
**Target:** Live PICO Emulator (`emulator-5554`, OpenXR `1.1.63`, stereo, `Pico XRRuntime 29141.0.65537`, display `2160×2158`)

---

## Root Cause Confirmed (Both Stages)

### Stage 1 (`0.1.4-wave1-grabfix`, `cf80a3c`)
1. **Proximity-only grab (`0.58 m`):** Clicking a visible handrail across the cabin (`1–4 m`) could never catch the old `0.65 m`-ahead virtual hand check.
2. **Android mouse/touch events do not arrive in Godot's `_input()` under PICO OpenXR:** Live `adb shell input mouse` and `input touchscreen` injections produced zero `[INPUT] mouse_lmb` / `[INPUT] screen_touch` callbacks.
3. **Uncaptured mouse hover spun the camera:** Removed free-hover look rotation so hovering aims the raycast without turning the rail away.

### Stage 2 — The PICO Emulator VR-Clicker Mapping (`0.1.5-wave1-grabfix2`)
Will's live 15:41 CT playtest logcat revealed the final missing link:
```text
12-23 15:41:32.076 [FLOAT] right_hand pressed by_button
12-23 15:41:34.242 [FLOAT] right_hand pressed by_button
12-23 15:41:35.608 [FLOAT] right_hand pressed by_button
12-23 15:41:36.023 [FLOAT] right_hand pressed by_button
12-23 15:41:36.258 [FLOAT] right_hand pressed by_button
```
In the PICO Emulator, physical keyboard **`F`** and physical **mouse clicks** drive the **OpenXR VR clicker** (`by_button` and `trigger_click` on `right_hand`), NOT Android mouse/key callbacks — and `zero_g_rig.gd` was only binding `grip`/`grip_click`, NOT `trigger`/`trigger_click` and NOT `by_button` (`by_button` was previously mapped to OpenXR brake!).

---

## Code Changes (Controls Only — OpenXR `grip` & Ballistic Physics Untouched)

- **`game/scripts/handrail_registry.gd` (`cf80a3c`, unchanged in `grabfix2`):**
  - `query_nearest_rail(world_pos, max_reach = 2.2)` — registered rails only (no surface fallback).
  - `raycast_rail(ray_origin, ray_dir, max_dist = 4.0, base_radius = 0.18)` — exact 3D ray-to-segment intersection (`pick_r = clampf(0.18 + t * 0.02, 0.18, 0.25)`).
- **`game/scripts/zero_g_rig.gd` (`0.1.5-wave1-grabfix2`):**
  - **OpenXR VR clicker `trigger` / `trigger_click` (`via=xr_trigger`):** Raycasts `4.0 m` along `-ctrl.global_basis.z` (with `0.55 m` close-range fallback so clicking right against a rail always catches). Uses a `1.15 m` virtual lever arm (`XR_RAY_LEVER`) so rotating or translating the clicker pulls/pushes the body and launches ballistically on release.
  - **OpenXR `by_button` (`via=xr_by`, PICO Emulator `F` key):** Removed `by_button` from OpenXR brake (keeping `ax_button` = brake). Pressing `by_button` grabs whichever rail the clicker ray hits within `4.0 m`, or falls back to the nearest rail within `2.2 m` (`query_nearest_rail`).
  - **Slim unshaded aim laser (`_update_aim_laser()`):** Added an opaque unshaded hairline beam (`0.004 × 0.004 m`) on active OpenXR controllers — subtle muted blue when free (`2.6 m`), bright cyan-blue clipped to the hit rail when aimed/held — paired with the existing blue emissive handrail highlight.
  - **Retained paths:** OpenXR `grip`/`grip_click` (`0.34 m` proximity) untouched; desktop/emulator `LMB`/`RMB` `4.0 m` pointer raycast, `KEY_F` (`2.2 m`), Xbox gamepad, `R`/`Start` reset, and pure ballistic float untouched.
- **`game/export_presets.cfg`:** Bumped `version/code=7`, `version/name="0.1.5-wave1-grabfix2"`.

---

## Verification Evidence

### VR Clicker Trigger & `by_button` (`0.1.5-wave1-grabfix2`)
- **`xr_trigger` 4 m aim-ray grab + drag pull + ballistic release** (`evidence/wave1-grabfix2-verify-logcat.txt`, driven synthetically via `wave1-grabfix2-verify.json` with `right_hand_world: [1.95, 1.80, 1.85]`):
  ```text
  [FLOAT] GRAB hand=right kind=rail id=rail_corridor_stbd via=xr_trigger arrested_speed=0.00 vel=0.00
  [W1] Controls hint cleared permanently after first grab
  [FLOAT] RELEASE id=rail_corridor_stbd push_speed=2.40 v=(2.256,0.000,-0.820) drift=true
  [FLOAT] MIRROR_BOUNCE hit=wall n=(-0.982,0.000,-0.191) v_in=(2.256,0.000,-0.820) v_out=(-1.428,0.000,-1.284) retain=0.80 head=(3.28,1.80,0.64)
  ```
  - **Plain disclosure:** Driven via synthetic `verify_input.json` (not physical mouse), so Will's hands in the live PICO Emulator clicking bars (`trigger_click`) and pressing `F` (`by_button`) are the final human check.
- **`xr_by` grab & arrest (`evidence/wave1-grabfix2-verify.json` initial run):** Logged `[FLOAT] GRAB hand=right kind=rail id=rail_hatch_right via=xr_by arrested_speed=0.53 vel=0.00` → `[FLOAT] RELEASE id=rail_hatch_right push_speed=0.00 v=(0.000,0.000,0.000) drift=false`.
- **Prior Stage 1 checks (`0.1.4-wave1-grabfix`):** Live Android `KEYCODE_F` (`34`) verified in `evidence/wave1-grabfix-live-logcat.txt` (`via=key_f arrested_speed=0.22 vel=0.00`); hover/held blue highlight verified visually in `evidence/wave1-grabfix-hover.png` & `evidence/wave1-grabfix-held.png`.

### Regressions (`0.1.5-wave1-grabfix2`)
- **Reg A (`evidence/wave1-grabfix2-regA-logcat.txt`, 66 s zero-input):**
  - `AMBIENT_DRIFT kick=1 speed=0.22 dir=(-0.000,-0.000,-1.000)`
  - `MIRROR_BOUNCE`: `wall retain=0.80 ang_err=0.000°`, `wall retain=0.80 ang_err=0.104°`
  - `vel < 0.05` after `t=4 s`: **`0`**
  - **FPS:** **`55.86 FPS`** all-sample avg (`n=66`), **`56.56 FPS`** steady avg (`n=61`, `t >= 6 s`, `med=57.00`, `min=45.50`, `max=58.60`, `17.69 ms` avg).
  - **Godot `ERROR:` lines:** **`0`**.
- **Reg B (`evidence/wave1-grabfix2-regB-logcat.txt`, AC 1c suite):**
  - `GRAB ... via=mouse_ray arrested_speed=2.25 vel=0.00` → `RELEASE push_speed=0.00 drift=false` → `RELEASE push_speed=1.62 v=(1.290,0.000,-0.987) drift=true` → `MIRROR_BOUNCE wall retain=0.80 ang_err=0.047°` → `RESET_TO_SPAWN head=(0.00,1.80,1.85)`.
  - **Godot `ERROR:` lines:** **`0`**.

---

## Fences & Cleanup
- Changed only `zero_g_rig.gd`, `export_presets.cfg`, Android build outputs, report, and evidence.
- Fenced files untouched: `handrail_registry.gd` (since `cf80a3c`), `exterior_view.gd`, `cabin_builder.gd`, `callouts_wave1.json`, `ship_state.gd`, `crew_display.gd`, `main.gd`, `pipeline/manifest.json`.
- Muse's untracked files untouched and unstaged: `evidence/muse-w1-up.png`, `evidence/muse-w1-verify.png`.
- `files/verify_input.json` verified deleted from device (`run-as ... ls files/` shows only `profileInstalled`, `sdkapi_base`, `shader_cache`); clean `0.1.5-wave1-grabfix2` app running on `emulator-5554`. Local commit only (no push).

---

## Addendum — `0.1.6-wave1-grabstop` (version/code=8)

**Request:** After grabbing a rail (or braking to a stop), releasing at rest must stay stopped (`0.00 m/s`) so the player can stand still or choose a new direction, instead of ambient drift restarting 2 seconds later. Spawn ambient drift stays active for zero-input sessions (AC 1b).

**APK:** `game/build/shackleton-wave1.apk` (`79,717,333` bytes, SHA-256 `045cdc071c9c2b3551c0afc23f3e07343a2d6ea0afc65c9aa9c3fc1b389bf863`, `versionCode=8`, `versionName=0.1.6-wave1-grabstop`).

**Changes (`game/scripts/zero_g_rig.gd`, `game/export_presets.cfg`):**
- Added `_ambient_drift_suppressed := false` (reset back to `false` in `reset_to_spawn()`).
- Set `_ambient_drift_suppressed = true` on rail/surface grab and on brake input.
- In the free-float standstill branch, ambient drift only fires when `not _ambient_drift_suppressed`; otherwise `_ambient_stall_timer = 0.0` and `frictionless_drift = false`.

**Verified on `emulator-5554`:**
- **Test 1 — grab-stop + 5 s rest + new direction (`evidence/wave1-grabstop-verify-logcat.txt`, synthetic `evidence/wave1-grabstop-verify.json`):**
  ```text
  [VERIFY] MARK=GRAB_HOLD_STOP t=2.02 pos=(1.19,1.80,1.05) vel=(1.58,0.00,-1.05) speed=1.89 drift=false
  [FLOAT] GRAB hand=right kind=rail id=rail_corridor_stbd via=xr_trigger arrested_speed=1.89 vel=0.00
  [FLOAT] RELEASE id=rail_corridor_stbd push_speed=0.00 v=(0.000,0.000,0.000) drift=false
  [VERIFY] MARK=AFTER_RELEASE t=3.22 pos=(1.19,1.80,1.05) vel=(0.00,0.00,0.00) speed=0.00 drift=false
  [VERIFY] MARK=STILL_5S_LATER t=7.80 pos=(1.19,1.80,1.05) vel=(0.00,0.00,0.00) speed=0.00 drift=false
  [VERIFY] MARK=NEW_DIRECTION_COAST t=10.50 pos=(-1.95,1.80,1.05) vel=(-1.66,0.00,0.00) speed=1.66 drift=true
  ```
  Zero `AMBIENT_DRIFT` lines during the 5 s post-release window (`0.00 m` drift); zero Godot `ERROR:` lines.
- **Test 2 — clean spawn ambient drift (`evidence/wave1-grabstop-spawn-logcat.txt`, `verify_input.json` deleted):**
  ```text
  [FLOAT] AMBIENT_DRIFT kick=1 speed=0.22 dir=(-0.000,-0.000,-1.000)
  [W1] t=3.0 fps=54.1 eng_fps=53 ft=18.5ms draws=236 prims=35108 pos=(0.00,1.80,1.63) vel=0.22 drift=true idle=2.9s xr=stereo
  [W1] t=4.0 fps=56.1 eng_fps=56 ft=17.8ms draws=220 prims=33636 pos=(0.00,1.80,1.40) vel=0.22 drift=true idle=3.9s xr=stereo
  [W1] t=5.1 fps=55.1 eng_fps=55 ft=18.1ms draws=216 prims=33312 pos=(0.00,1.80,1.18) vel=0.22 drift=true idle=4.9s xr=stereo
  ```
  Zero Godot `ERROR:` lines; steady FPS `54.1–56.1`. Clean `0.1.6-wave1-grabstop` left running on `emulator-5554`.

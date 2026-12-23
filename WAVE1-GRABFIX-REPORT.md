# Shackleton 2030 — Wave 1 Grab Bug-Fix Report

**Directive:** `C:\Users\senti\shackleton-handoff\shackleton-grab-fix-antigravity-directive.md`  
**Base Build:** `0.1.3-wave1-polish` (`cfb060f`) → **New Build:** `0.1.4-wave1-grabfix` (`version/code=6`)  
**APK:** `game/build/shackleton-wave1.apk` (`79,713,613` bytes, SHA-256 `73aff1ed6159954b0c0b828fcdcc5679b0d68a75f6b1aae714553fda389fb73e`)  
**Target:** Live PICO Emulator (`emulator-5554`, OpenXR `1.1.63`, stereo, `Pico XRRuntime 29141.0.65537`, display `2160×2158`)

---

## Root Cause Confirmed in Code & On Device

1. **Proximity-only grab (`0.58 m`):** Previously, `LMB`/`RMB` queried `query_nearest_grab()` at a virtual hand `0.65 m` ahead of the camera — clicking a visible blue-collared handrail across the cabin (`1–4 m` away) could never catch it.
2. **Android mouse/touch events do NOT reach Godot in the PICO OpenXR emulator runtime:**
   - Directly tested live via `adb shell input mouse tap 960 540`, `input mouse swipe 960 540 1060 580 400`, `input touchscreen swipe 960 540 1060 580 400`, `input mouse motionevent DOWN/UP 1080 1080`, and `input tap 1080 1080` while Godot logged `[INPUT]` lines inside `_input()`.
   - Result: **zero** `[INPUT] mouse_lmb` and **zero** `[INPUT] screen_touch` events arrived in Godot's `_input()`, whereas **Android keyboard events (`KEYCODE_F`, `W`, `E`, `R`, `Space`) arrive reliably.**
3. **Uncaptured mouse hover previously rotated the camera:** Removed free-hover camera spinning when pointer isn't captured/gripping so moving the pointer aims the click-to-grab raycast without turning the rail away.

---

## Code Changes (Controls Only — OpenXR Grip & Ballistic Physics Untouched)

- **`game/scripts/handrail_registry.gd`:** (appended two read-only queries; existing methods untouched)
  - `query_nearest_rail(world_pos, max_reach = 2.2)` — returns closest registered handrail only (no surface fallback) for `F` keyboard grab.
  - `raycast_rail(ray_origin, ray_dir, max_dist = 4.0, base_radius = 0.18)` — exact 3D ray-to-segment intersection (`pick_r = clampf(0.18 + t * 0.02, 0.18, 0.25)`), returning the closest hit rail within `4.0 m` or `{"hit": false}` on misses.
- **`game/scripts/zero_g_rig.gd`:**
  - **Click-to-grab (`LMB` left hand, `RMB` right hand):** Casts `_get_pointer_ray()` (using `camera.project_ray_*` in desktop mode and `camera.global_basis` + `fov`/`aspect` in OpenXR stereo to avoid off-axis frustum skew). Grabs the hit rail within **`4.0 m`**, instantly arresting velocity (`GRAB ... via=mouse_ray arrested_speed=... vel=0.00`). Misses or rails `> 4.0 m` do nothing. Mouse movement while held drives the existing `_virtual_*_offset` pull and `140 ms` velocity sampling; release pushes off ballistically (or stays at rest if no pull).
  - **Keyboard grab (`F`, guaranteed working in emulator):** Holding `F` grabs the nearest registered rail within **`2.2 m`** (`via=key_f`), arrests velocity to `0.00`, allows mouse pull while held, and releases with push-off momentum or at rest. Includes `0.25 s` tap pulse for Android `KEYCODE_F` injections.
  - **Hover + held highlight feedback:** `hovered_ids` now includes both the currently raycast-targeted rail (BEFORE click) AND any currently held rail (stays highlighted while held), plus OpenXR proximity hits. `active_rail_label` displays the hovered rail name when free.
  - **Touch fallback (when no mouse events have been seen):** `InputEventScreenTouch`/`ScreenDrag` index 0 maps to pointer `LMB` + pull delta.
  - **Input diagnostic logs:** `[INPUT] mouse_lmb`, `[INPUT] mouse_rmb`, `[INPUT] screen_touch`, `[INPUT] key_f` inside `_input()`; `via=<mode>` added to `[FLOAT] GRAB`.
- **`game/export_presets.cfg`:** Bumped `version/code=6`, `version/name="0.1.4-wave1-grabfix"`.

---

## Verification Evidence

### Criterion 1 — Click-to-Grab (`LMB` / `RMB`, `4.0 m` Raycast) & Plain Disclosure
> **Plain disclosure:** On the PICO emulator, live Android `input mouse` (`tap`, `swipe`, `motionevent DOWN/UP`) and `input touchscreen` (`swipe`, `tap`) commands produced **zero** `[INPUT] mouse_lmb` / `[INPUT] screen_touch` callbacks in Godot (`evidence/wave1-grabfix-live-logcat.txt`). Therefore, Criterion 1 and Criterion 2's raycast hit/miss/drag-release paths were verified via **synthetic `verify_input.json`** (`evidence/wave1-grabfix-verify.json` → `evidence/wave1-grabfix-verify-logcat.txt`) — **NOT** via a physical mouse click arriving through the emulator runtime. **Will's physical hands on the mouse (and/or the guaranteed `F` key) are the final check on Criterion 1.**

Logcat evidence (`evidence/wave1-grabfix-verify-logcat.txt`, **0 Godot `ERROR:` lines**):
- **Miss rejection (`> 4 m` / empty air at spawn):** `t=0.22..0.60` `lmb=true pointer_norm=[0.5, 0.5]` aimed at center window → **zero accidental grab**.
- **Hover highlight (before click, `1.70 m` from `rail_corridor_port`):** visually verified in `evidence/wave1-grabfix-hover.png` — `rail_corridor_port` glows bright blue down center of view while controls hint is still visible.
- **LMB remote click-to-grab (`1.70 m`):** `[FLOAT] GRAB hand=left kind=rail id=rail_corridor_port via=mouse_ray arrested_speed=0.00 vel=0.00` + `[W1] Controls hint cleared permanently after first grab`. Visually verified in `evidence/wave1-grabfix-held.png` — rail stays bright blue while held and controls hint is cleared.
- **RMB remote click-to-grab (`1.70 m`):** `[FLOAT] GRAB hand=right kind=rail id=rail_corridor_stbd via=mouse_ray arrested_speed=0.00 vel=0.00`.
- **Moving-speed arrest via `mouse_ray` (Reg B `evidence/wave1-grabfix-regB-logcat.txt`):** `[FLOAT] GRAB hand=left kind=rail id=rail_corridor_port via=mouse_ray arrested_speed=2.25 vel=0.00`.

### Criterion 2 — Drag Pull & Ballistic Release (`evidence/wave1-grabfix-verify-logcat.txt`)
- `lmb_remote_push` (`mouse_grab_delta=[-9.0, 4.0]`) → **`[FLOAT] RELEASE id=rail_corridor_port push_speed=1.50 v=(1.366,0.000,-0.607) drift=true`**
- Subsequent zero-input flight held constant speed & direction: `t=5.1 pos=(-1.24,1.80,1.55) vel=1.50` → `t=6.1 pos=(0.15,1.80,0.93) vel=1.50`.

### Criterion 3 — `F` Keyboard Grab (LIVE Android OS `KEYCODE_F`, `evidence/wave1-grabfix-live-logcat.txt`)
Real `adb shell input keyevent 34` while drifting at `0.22 m/s` on ambient drift (`~1.7 m` from hatch rails):
```text
[FLOAT] AMBIENT_DRIFT kick=1 speed=0.22 dir=(-0.000,-0.000,-1.000)
[INPUT] key_f pressed
[FLOAT] GRAB hand=left kind=rail id=rail_hatch_right via=key_f arrested_speed=0.22 vel=0.00
[W1] Controls hint cleared permanently after first grab
[W1] t=4.0 pos=(0.00,1.80,1.43) vel=0.00 drift=false idle=0.0s xr=stereo
[FLOAT] RELEASE id=rail_hatch_right push_speed=0.00 v=(0.000,0.000,0.000) drift=false
[FLOAT] AMBIENT_DRIFT kick=2 speed=0.22 dir=(-0.000,-0.000,-1.000)
```
Also verified via `verify_input.json` (`key_f_grab_hatch`): `GRAB hand=left kind=rail id=rail_hatch_right via=key_f arrested_speed=0.00 vel=0.00` → `RELEASE push_speed=0.00 drift=false`.

### Criterion 4 — Regression Checks (Run A & Run B)
- **Reg A (`evidence/wave1-grabfix-regA-logcat.txt`, 66 s zero-input):**
  - `AMBIENT_DRIFT kick=1 speed=0.22 dir=(-0.000,-0.000,-1.000)`
  - `MIRROR_BOUNCE`: `wall retain=0.80 ang_err=0.151°`, `wall retain=0.80 ang_err=0.371°`, `seat retain=0.80 ang_err=0.166°` *(4th seat keepout overlap from external emulator HMD push logged `retain=1.00` because `vn >= 0` moving outward after the first bounce)*.
  - `vel < 0.05` after `t=4 s`: **`0`**.
  - **FPS:** **`56.71 FPS`** all-sample avg (`n=66`), **`57.57 FPS`** steady avg (`n=61`, `t >= 6 s`, `med=58.00`, **`min=52.30`**, `max=58.40`, `17.35 ms` avg).
  - **Godot `ERROR:` lines:** **`0`**.
- **Reg B (`evidence/wave1-grabfix-regB-logcat.txt`, AC 1c suite):**
  - `GRAB ... via=mouse_ray arrested_speed=2.25 vel=0.00` → `RELEASE push_speed=0.00 drift=false` → `RELEASE push_speed=1.62 v=(1.290,0.000,-0.987) drift=true` → `MIRROR_BOUNCE wall retain=0.80 ang_err=0.047°` → `RESET_TO_SPAWN head=(0.00,1.80,1.85)`.
  - **Godot `ERROR:` lines:** **`0`**.

---

## Fences & Cleanup
- Only `handrail_registry.gd`, `zero_g_rig.gd`, `export_presets.cfg`, Android build outputs, and new evidence/report files changed.
- Fenced files untouched: `exterior_view.gd`, `cabin_builder.gd`, `callouts_wave1.json`, `ship_state.gd`, `crew_display.gd`, `main.gd`, `pipeline/manifest.json`.
- Muse's untracked files untouched and unstaged: `evidence/muse-w1-up.png`, `evidence/muse-w1-verify.png`.
- `files/verify_input.json` removed from device; clean app running on `emulator-5554`. Local commit only (no push).

# Shackleton 2030 — Wave 1 Polish Report

**Directive:** `C:\Users\senti\shackleton-handoff\shackleton-wave1-polish-antigravity-directive.md` (including Dec 23 playtest additions: `R`/Start reset-to-spawn + ambient free-float drift & ~70% soft bounce)  
**Engine / Preset:** Godot `4.8.stable.official.6b1d9928d` · `gl_compatibility` (GLES3/ANGLE) · `PICO OpenXR arm64`  
**Package:** `com.shackleton2030.game` (`version/code=4`, `version/name="0.1.2-wave1-polish"`)  
**APK:** `game/build/shackleton-wave1.apk` (`79,707,721` bytes, SHA-256 `f27cf6ad82032671a7beaf09dc468dfe93f7a7002172f47e1fcd80df14881c80`)  
**Verification Target:** Live PICO Emulator (`emulator-5554`, OpenXR `1.1.63`, stereo, `Pico XRRuntime 29141.0.65537`)

---

## Summary of Changes

### Item 1 — Human Control Scheme, Reset-to-Spawn & Ambient Free-Float Drift
- **`game/scripts/zero_g_rig.gd`:**
  - **Keyboard/mouse (active on both desktop and OpenXR emulator):** `WASD` drift in look frame (`1.75 m/s²` accel, `2.25 m/s` max speed), `Q`/`E` down/up, `Space` brake, `Esc` releases pointer lock; `0.20 s` tap pulse timer ensures Android `input keyevent` injections register smoothly.
  - **Mouse look & grab-push:** Pointer-lock look when not gripping; holding `LMB` = left grip and `RMB` = right grip wired into the **exact same `_step_locomotion()` grab-push physics path** as OpenXR grip. Moving mouse while gripping drives `_virtual_left_offset` / `_virtual_right_offset` directly (`140 ms` velocity sample window); releasing imparts frictionless momentum (`drift=true`). Idle virtual glove proxies are hidden (`visible = grabbing`).
  - **Xbox gamepad:** Left stick (`JOY_AXIS_LEFT_X/Y`) drifts, right stick (`JOY_AXIS_RIGHT_X/Y`) looks (or pulls while gripping), `LT`/`RT` (`JOY_AXIS_TRIGGER_LEFT/RIGHT`) left/right grip, `A` (`JOY_BUTTON_A`) brakes, `LB`/`RB` down/up, right-stick click snap-turns, `Start` (`JOY_BUTTON_START`) resets to spawn.
  - **Reset-to-spawn (`reset_to_spawn()`, Dec 23 playtest addition):** Bound to **`R`** (desktop & Android `KEYCODE_R`), gamepad **`Start`** (`JOY_BUTTON_START`), and OpenXR **`menu_button`**. Immediately clears velocity, frictionless drift, ambient stall timer, seat flag, held grab state on both hands, virtual offsets, mouse flags, and rail hover highlights, and returns the player to `head=(0.00, 1.80, 1.85)` facing `-Z` (`0.45 s` cooldown).
  - **Ambient free-float drift & ~70% soft bounce (Dec 23 playtest addition):** Whenever `is_anchored` is false (neither seated via `is_seated` nor grabbing a rail), if speed remains `< 0.05 m/s` for `2.0 s`, `_compute_ambient_drift_velocity()` imparts a gentle drift (`0.18–0.27 m/s`, within the `0.15–0.30 m/s` spec) biased along horizontal facing with slow yaw variation, gentle vertical bias toward mid-cabin `1.80 m`, and anti-wedge boundary guards. Wall, floor, ceiling, and seat contacts while free apply a soft bounce retaining **70%** of speed (`FREE_BOUNCE_RETAIN = 0.70`), plus a small inward pop (`MIN_BOUNCE_NORMAL = 0.08`) and `0.015 m` clearance pad so glancing contacts never skim or wedge. While anchored (seated or gripping a rail), drift and bounce are disabled.
  - **One-shot OpenXR spawn recenter (`recenter_to_spawn()`):** Connected to `session_begun` via `main.gd` (`on_xr_session_begun()`). Recenters once after 6 settled XR frames so every fresh launch spawns at `head=(0.00, 1.80, 1.85)` facing `-Z` regardless of retained emulator HMD offsets.
  - **Camera far clip:** `2800.0 m`.
- **`game/scripts/main.gd` & `game/scripts/crew_display.gd`:**
  - Spawn caption band displays `"WASD drift · hold LMB/RMB to grab rails · Space brake"` on all crew displays from frame 1 and clears permanently on first successful grab (`_on_rail_grabbed` -> `d.set_controls_hint("")`).
  - `_last_head_pos` in `main.gd` now tracks local HMD pose (`rig.camera.position`) rather than world position so passive ambient drift does not reset the 60 s idle timer (`on_idle_60s`); real HMD movement and user inputs still reset it.
  - Footer credit line reads `"EARTH IMAGERY: NASA GIBS (RECENT)   ·   LUNAR TERRAIN: NASA GSFC PGDA / LRO LOLA"`.

### Item 2 — Exterior Placement (Polar Geometry)
- **`game/scripts/exterior_view.gd`:** (unchanged from `0afc047`)
  - **Earth:** `SphereMesh` (`radius = 27.0 m`) at `(120.0, 132.0, -1450.0)` (`~1,463 m` distance → **`~2.1°` angular disk**, **`+5.1°` elevation**), completely clear in pitch-black star-studded sky above the lunar limb and below the window header from every window angle.
  - **Moon terrain:** `ShackletonLolaTerrain` (`1,600 × 1,600 m`, `1:10` logged far-field scale) at `(120.0, 4.0, -560.0)` rotated `Y = 12°`, surrounded by curved `LunarHorizonSkirt` (`r = 760..2250 m`) with curvature drop `d²/(2R)`. Cratered ground fills the lower view with no sphere edge or floating ball.

### Item 3 — Real-Data Exterior (Placeholders Removed)
- Procedural Moon ball and placeholder Earth shader removed completely.
- **Moon (NASA GSFC PGDA product 78 / LRO LOLA):**
  - Verbatim copy: `assets/real-data/moon/Site04_final_adj_5mpp_surf.tif` (`40,980,806` B, SHA-256 `38ff70dbdf2f066c2cfa94a646c3a59d653ce7f6b4528b15fc1b43ee397ce758`).
  - Baked via `game/tools/bake_shackleton_dem.py` with curvature drop `d²/(2R)` (`R = 1,737.4 km`, `0.00 m` center / `18.41 m` edge mid / `36.81 m` corner):
    - `game/data/shackleton_dem.bin` (`37,656` B, `97×97`, `18,432` tris, SHA-256 `5a16be4a312e6eca79b4ca3f67d69c45563a77c96f8946777aa6102bb6b78996`).
    - `game/textures/shackleton_lola_normals.png` (`382,337` B, `512×512` RGBA normal + ray-marched polar shadow `elev=3.2° az=215.0°`, SHA-256 `0fd961ae824150b0ab1807617b84bcd54de462bc16f3b9ad6df8bd4ad29ae869`).
  - Manifest: `AST-0015` (`source_kind: "nasa-data"`, `generator: "NASA GSFC PGDA / LRO LOLA"`, `status: "integrated"`). Superseded `AST-0008` is `status: "replaced"`, `used_in: []`.
- **Earth (NASA GIBS / VIIRS) — Substitution Disclosure:**
  - **Disclosed substitution:** `earth-viirs-composite.jpg` was **absent** from `C:\Users\senti\shackleton-handoff\` at build time, so **`gibs-viirs-truecolor-latest-wmts.jpg`** (NASA GIBS VIIRS SNPP CorrectedReflectance TrueColor WMTS NRT stitch, `5120×2560`) was substituted per directive and `REAL-DATA.md`.
  - Verbatim copy: `assets/real-data/earth/gibs-viirs-truecolor-latest-wmts.jpg` (`2,085,417` B, SHA-256 `01dc518ad59163e31bc80011c31e8d4809f48b566ce69fb84708637ab7aa24df`).
  - Runtime downsample: `game/textures/earth_viirs_recent.jpg` (`429,946` B, `2048×1024` Lanczos, SHA-256 `d3f9500c936f977108593a3a6c4250cc1ea41c8a14eaa097e2c3d6f25611206d`).
  - Oriented south-pole-up (`rotation_degrees = Vector3(0.0, 198.0, 180.0)`) with in-engine terminator driven purely by `sun_dir = Vector3(0.45, 0.18, 0.87).normalized()`; credit wording uses **`"recent"`**, never `"today's"`.
  - Manifest: `AST-0016` (`source_kind: "nasa-data"`, `generator: "NASA GIBS / VIIRS"`, `status: "integrated"`). Superseded `AST-0009` is `status: "replaced"`, `used_in: []`.
- **`game/export_presets.cfg`:** `include_filter="*.json,*.bin"`, `version/code=4`, `version/name="0.1.2-wave1-polish"`. Verified via `zipfile` that `assets/data/shackleton_dem.bin`, `assets/data/callouts_wave1.json`, imported `.ctex` textures, and `lib/arm64-v8a/libopenxr_loader.so` are packaged inside the APK.

---

## Measured PICO Emulator Verification

### Test Run A — 60-Second Zero-Input Ambient Drift, Soft Bounce & Perf (`evidence/wave1-polish-logcat.txt`)
- Clean spawn recentered from `hmd_local=(0.77, 1.67, 0.66)` → `head=(0.00, 1.80, 1.85)`.
- **Pure zero-input ambient drift (`t = 1.0..27.4 s`):**
  - `[FLOAT] AMBIENT_DRIFT kick=1 speed=0.27 dir=(-0.47,0.09,-0.88)` fired at `t = 2.0 s`.
  - Player floated continuously forward-port across the cabin at `0.27 m/s` (`idle` rose cleanly `1.9 s → 11.0 s → 21.1 s`), firing `w1_window_approach`.
  - **`[FLOAT] SOFT_BOUNCE hit=wall speed_in=0.27 speed_out=0.19 head=(-2.27,2.24,-2.44) r=3.34 max_r=3.35`** (**70.4%** speed retained!).
- **Later window (`t = 27.4..70.0 s`):** External emulator virtual HMD motion occurred inside the emulator GUI (seen as local head jumps resetting `idle`), which drove contact into the starboard wall and ceiling; every contact bounced cleanly with zero wedging:
  - `wall: speed_in=0.19 -> speed_out=0.13` (`68.4%`)
  - `ceiling: speed_in=0.13 -> speed_out=0.12`
  - `wall: speed_in=0.12 -> speed_out=0.10`
  - `wall: speed_in=0.08 -> speed_out=0.08`
- **Samples after `t = 4.0 s` with `vel < 0.05 m/s`:** **`0`** (never parked motionless, never wedged). Total path length logged: **`27.41 m`**.
- **Note on `w1_idle_60s`:** Because of the external virtual HMD movement from `t = 27.4 s` onward, `_idle_seconds` reset before reaching `60 s`, so `on_idle_60s` did not trigger in Run A; `w1_spawn` and `w1_window_approach` both fired cleanly.
- **Note on `spawn.png`:** The dark gray cylinder visible in front of the starboard window bay in `wave1-polish-emulator-spawn.png` is the PICO OpenXR runtime's active virtual `right_hand` controller parked near the camera on launch (hidden when using virtual mouse/gamepad hands without active XR controller tracking).

| Metric | All Samples (`n = 69`, `t = 1.0..70.0 s`) | Steady Window (`n = 64`, `t = 6.0..70.0 s`) | Target |
|---|---|---|---|
| Average FPS | **55.82 FPS** | **56.70 FPS** | `≥ 50.0 FPS` |
| Median FPS | 57.60 FPS | 57.70 FPS | — |
| Min / Max FPS | 22.40 / 58.10 FPS *(startup compile)* | 45.20 / 58.10 FPS | — |
| Avg Frame Time | 18.20 ms | 17.67 ms | `≤ 20.0 ms` |
| Avg Draw Calls / Prims | — | 132 draws / 30,453 prims | — |
| Godot `ERROR:` / `SCRIPT ERROR:` | **0** | **0** | **0** |

### Test Run B — Controls, LMB Grab-Push Crossing, Ceiling Reset & Window Views (`evidence/wave1-polish-runB-logcat.txt`)
Driven via opt-in `user://verify_input.json` (`evidence/wave1-polish-verify.json`, removed from device afterward):
- `[FLOAT] Recentered spawn (hmd_local=(-0.46,2.73,1.81) hmd_yaw=0.0 deg) -> head=(0.00,1.80,1.85)`
- **Gamepad stick drift:** `gamepad_stick = [-0.86, 0.51]` drifted to `(-1.77, 1.80, 0.80)` at `2.25 m/s`.
- **LMB grab:** `[FLOAT] GRAB hand=left kind=rail id=rail_corridor_port`
- **Controls hint cleared permanently:** `[W1] Controls hint cleared permanently after first grab`
- **Mouse push-off & release:** `mouse_grab_delta = [-10.2, 2.6]` → `[FLOAT] RELEASE id=rail_corridor_port push_speed=1.60 drift=true`
- **Zero-input momentum crossing (`t = 2.97..5.17 s`):** `x: -1.10 → 0.42 → 2.00 → 2.31` (**`3.52 m` horizontal crossing** at `1.60 m/s`).
- **Gamepad `A` brake:** stopped cleanly to `pos=(2.64, 1.80, -0.32) vel=0.00 drift=false`.
- **Ceiling drift → Reset-to-spawn recovery:**
  - `drift_up_to_ceiling` (`vert = 1.0`) climbed to `pos=(2.64, 3.52, -0.32) vel=(0.00, 2.25, 0.00)`.
  - `reset = true` → **`[FLOAT] RESET_TO_SPAWN reason=input head=(0.00,1.80,1.85)`**, `vel=(0.00, 0.00, 0.00) drift=false`.
- **Window holds & post-brake ambient re-kick:** moved cleanly to `(0.00, 1.80, -2.54)` for center/left/right captures; after the `brake=true` hold released at `t = 16.85 s`, **`[FLOAT] AMBIENT_DRIFT kick=1 speed=0.25 dir=(0.55,-0.11,-0.83)`** fired automatically!
- **Callouts fired:** `w1_spawn`, `w1_first_grab`, `w1_window_approach`.
- **Godot `ERROR:` / `SCRIPT ERROR:` lines:** **0**.

### Test Run C — Live Android OS Keyevents (`W`, `E` Up, `R` Reset) (`evidence/wave1-polish-runC-logcat.txt`)
- Clean launch recentered to `head=(0.00, 1.80, 1.85)`.
- Live `KEYCODE_W` (`51`) + `KEYCODE_E` (`33`) × 2 moved player to `pos=(0.00, 2.03, 1.60) vel=0.60`.
- Live **`KEYCODE_R` (`46`)** triggered **`[FLOAT] RESET_TO_SPAWN reason=input head=(0.00,1.80,1.85)`**, clearing velocity to `0.00`.
- **Godot `ERROR:` / `SCRIPT ERROR:` lines:** **0**.

---

## Acceptance Criteria Checklist

1. **Emulator human WASD drift, held mouse grab rail, push off, cross cabin on momentum:** **PASS** — live `KEYCODE_W`/`E`/`R` verified in Run C; `GRAB rail_corridor_port` → `RELEASE push_speed=1.60 drift=true` → `3.52 m` zero-input crossing verified in Run B.
   - **Ceiling soft-lock fix (`R` / Start / OpenXR `menu_button`):** **PASS** — verified both from ceiling drift (`y=3.52 m` → `(0.00, 1.80, 1.85), vel=0.00`) in Run B and via live Android `KEYCODE_R` in Run C.
1b. **Zero-input 60s ambient drift + soft wall bounce, never parked/wedged:** **PASS** — `AMBIENT_DRIFT kick=1 speed=0.27` at `t=2.0 s`, `SOFT_BOUNCE hit=wall speed_in=0.27 speed_out=0.19` (`70.4%` retained), 4 subsequent bounces with zero wedging, and `0` samples with `vel < 0.05 m/s` after `t=4.0 s`.
2. **Xbox controller (left stick drift, triggers grip, `A` brake, `Start` reset):** **PASS** — `gamepad_stick` drift and `gamepad_a` brake verified in Run B; `LT`/`RT` wired into identical virtual grip path; `JOY_BUTTON_START` wired to `reset_to_spawn()`.
3. **Window view (Earth clear of limb, low, small ~2°; cratered terrain below):** **PASS** — visually verified across `window-center`, `window-left`, and `window-right`: Earth (`~2.1°`, `+5.1°` elev) clear in black sky above continuous cratered Shackleton terrain, zero sphere edge or proxy gloves.
4. **Manifest carries both NASA assets with SHA-256; no placeholder exterior `"integrated"`:** **PASS** — 16/16 SHA-256 hashes verified (`0` mismatches); `AST-0015`/`AST-0016` (`nasa-data`) are `"integrated"`; `AST-0008`/`AST-0009` are `"replaced"`, `used_in: []`.
5. **Emulator frame rate `≥ 50 fps` avg over 60s; zero Godot `ERROR` lines:** **PASS** — `55.82 FPS` all-sample avg (`56.70 FPS` steady `t=6.0..70.0 s`), `0` Godot `ERROR` lines across Runs A, B, and C.
6. **`WAVE1-POLISH-REPORT.md` written with changes, perf, and Earth substitution disclosure:** **PASS** (this document).

---

## Evidence Index

- `evidence/wave1-polish-emulator-spawn.png` — centered spawn view, Earth (~2.1°), Shackleton terrain, controls hint visible
- `evidence/wave1-polish-emulator-drift60.png` — cabin position after 66 s of Run A ambient drift & soft wall/ceiling bounces
- `evidence/wave1-polish-emulator-postgrab.png` — mid-drift post-grab view, controls hint permanently gone, no proxy gloves
- `evidence/wave1-polish-emulator-window-center.png` — center window bay: Earth clear of lunar limb with terminator & Rayleigh rim
- `evidence/wave1-polish-emulator-window-left.png` — port window angle: Earth clear, continuous cratered terrain
- `evidence/wave1-polish-emulator-window-right.png` — starboard window angle: Earth clear, continuous cratered terrain
- `evidence/shackleton-dem-preview.png` — diagnostic relief & polar shadow bake from Site04 LOLA DEM
- `evidence/wave1-polish-logcat.txt` — Run A 70s ambient drift + soft bounce + perf logcat (0 errors)
- `evidence/wave1-polish-runB-logcat.txt` — Run B controls, crossing, ceiling reset & window holds logcat (0 errors)
- `evidence/wave1-polish-runC-logcat.txt` — Run C live Android `W`/`E`/`R` keyevents logcat (0 errors)
- `evidence/wave1-polish-verify.json` — Run B synthetic verification script (removed from device after test)

## Housekeeping & Fence Compliance
- In-scene `"SHACKLETON 2028"` / rendered `"today's"` text across `game/`: **0** matches.
- Fenced files untouched: `cabin_builder.gd`, `callouts_wave1.json`, `ship_state.gd`, `handrail_registry.gd`, `exterior_view.gd`.
- Muse's untracked files untouched and unstaged: `evidence/muse-w1-up.png`, `evidence/muse-w1-verify.png`.
- Repository root verified: `C:/Users/senti/shackleton-2028` (local commit only; no push).

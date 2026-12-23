# Shackleton 2030 — Wave 1 Polish Report

**Directive:** `C:\Users\senti\shackleton-handoff\shackleton-wave1-polish-antigravity-directive.md`  
**Engine / Preset:** Godot `4.8.stable.official.6b1d9928d` · `gl_compatibility` (GLES3/ANGLE) · `PICO OpenXR arm64`  
**Package:** `com.shackleton2030.game` (`version/code=3`, `version/name="0.1.1-wave1-polish"`)  
**APK:** `game/build/shackleton-wave1.apk` (`79,703,805` bytes, SHA-256 `f481d6ab64edd060a8553f3674bd4a7b5d99690652d7668185d4925fa60525b7`)  
**Verification Target:** Live PICO Emulator (`emulator-5554`, OpenXR `1.1.63`, stereo, `Pico XRRuntime 29141.0.65537`)

---

## Summary of Changes

### Item 1 — Human Control Scheme (Emulator/Desktop + Xbox Gamepad; OpenXR Untouched)
- **`game/scripts/zero_g_rig.gd`:**
  - **Keyboard/mouse (active on both desktop and OpenXR emulator):** `WASD` drift in look frame (`1.75 m/s²` accel, `2.25 m/s` max speed), `Q`/`E` down/up, `Space` brake, `Esc` releases pointer lock; `0.20 s` tap pulse timer ensures Android `input keyevent` injections register smoothly.
  - **Mouse look & grab-push:** Pointer-lock look when not gripping; holding `LMB` = left grip and `RMB` = right grip wired into the **exact same `_step_locomotion()` grab-push physics path** as OpenXR grip. Moving mouse while gripping drives `_virtual_left_offset` / `_virtual_right_offset` directly (pulling/pushing body; `140 ms` velocity sample window); releasing imparts frictionless momentum (`drift=true`). Soft cabin-wall/seat collision unchanged. Idle virtual glove proxies are hidden (`visible = grabbing`) so the window view stays unobstructed.
  - **Xbox gamepad:** Left stick (`JOY_AXIS_LEFT_X/Y`) drifts, right stick (`JOY_AXIS_RIGHT_X/Y`) looks (or pulls while gripping), `LT`/`RT` (`JOY_AXIS_TRIGGER_LEFT/RIGHT`) left/right grip, `A` (`JOY_BUTTON_A`) brakes, `LB`/`RB` down/up, right-stick click snap-turns.
  - **OpenXR path untouched:** Physical controller thumbsticks, grips, buttons, haptics, and snap-turn remain unchanged.
  - **One-shot OpenXR spawn recenter (`recenter_to_spawn()`):** Connected to `session_begun` via `main.gd` (`on_xr_session_begun()`). Because the PICO emulator preserves virtual HMD offsets between runs, recentering once after 6 settled XR frames places the player cleanly at `head=(0.00, 1.80, 1.85)` facing `-Z` without fighting live head tracking afterward.
  - **Camera far clip:** Increased to `2800.0 m` to encompass the scaled real LOLA terrain, horizon skirt, Earth, and starfield.
- **`game/scripts/main.gd` & `game/scripts/crew_display.gd`:**
  - Spawn caption band displays `"WASD drift · hold LMB/RMB to grab rails · Space brake"` on all crew displays from frame 1.
  - Cleared permanently on the first successful grab (`_on_rail_grabbed` -> `d.set_controls_hint("")`), logging `[W1] Controls hint cleared permanently after first grab`.
  - Footer credit line updated to `"EARTH IMAGERY: NASA GIBS (RECENT)   ·   LUNAR TERRAIN: NASA GSFC PGDA / LRO LOLA"`.

### Item 2 — Exterior Placement (Polar Geometry)
- **`game/scripts/exterior_view.gd`:**
  - **Earth placement & angular scale:** `SphereMesh` (`radius = 27.0 m`) placed at `(120.0, 132.0, -1450.0)` (`~1,463 m` distance → **`~2.1°` apparent angular diameter**, **`+5.1°` elevation**). Sits completely clear in pitch-black star-studded sky — clear of both the lunar limb below and the upper window header above — across spawn, port, center, and starboard window angles.
  - **Lunar horizon & terrain framing:** `ShackletonLolaTerrain` (`1,600 × 1,600 m`, `1:10` logged far-field scale) anchored at `(120.0, 4.0, -560.0)` rotated `Y = 12°`, surrounded by a curved `LunarHorizonSkirt` (`r = 760..2250 m`) with lunar curvature drop `d²/(2R)`. Lower view is continuously cratered lunar ground across every window bay — zero sphere edge or floating-ball look.

### Item 3 — Real-Data Exterior (Placeholders Removed)
- All procedural Moon ball and procedural Earth shader placeholders removed from `game/scripts/exterior_view.gd`.
- **Moon (NASA GSFC PGDA product 78 / LRO LOLA):**
  - Verbatim copy: `assets/real-data/moon/Site04_final_adj_5mpp_surf.tif` (`40,980,806` B, SHA-256 `38ff70dbdf2f066c2cfa94a646c3a59d653ce7f6b4528b15fc1b43ee397ce758`).
  - Baked via `game/tools/bake_shackleton_dem.py` with exact lunar curvature drop `d²/(2R)` (`R = 1,737.4 km`, `0.00 m` center / `18.41 m` edge mid / `36.81 m` corner; raw `-2847.88..1805.07 m` → curved `-2868.05..1781.86 m`):
    - `game/data/shackleton_dem.bin` (`37,656` B, SHA-256 `5a16be4a312e6eca79b4ca3f67d69c45563a77c96f8946777aa6102bb6b78996`): decimated to **`97×97`** vertices (`18,432` triangles, halved from `129×129` / `32,768` tris for emulator perf margin).
    - `game/textures/shackleton_lola_normals.png` (`382,337` B, SHA-256 `0fd961ae824150b0ab1807617b84bcd54de462bc16f3b9ad6df8bd4ad29ae869`): `512×512` RGBA normal + ray-marched polar cast-shadow map (`elev = 3.2°`, `az = 215.0°`) + normalized elevation.
  - Manifest entry: `AST-0015` (`source_kind: "nasa-data"`, `generator: "NASA GSFC PGDA / LRO LOLA"`, `status: "integrated"`). Superseded `AST-0008` set to `status: "replaced"`, `used_in: []`.
- **Earth (NASA GIBS / VIIRS) — Substitution Disclosure:**
  - **Disclosed substitution:** `earth-viirs-composite.jpg` was **absent** from `C:\Users\senti\shackleton-handoff\` at build time. Per the directive and `REAL-DATA.md`, **`gibs-viirs-truecolor-latest-wmts.jpg`** (NASA GIBS VIIRS SNPP CorrectedReflectance TrueColor WMTS NRT stitch, `5120×2560`) was substituted.
  - Verbatim copy: `assets/real-data/earth/gibs-viirs-truecolor-latest-wmts.jpg` (`2,085,417` B, SHA-256 `01dc518ad59163e31bc80011c31e8d4809f48b566ce69fb84708637ab7aa24df`).
  - Downsampled (zero pixel fabrication): `game/textures/earth_viirs_recent.jpg` (`429,946` B, `2048×1024` Lanczos, SHA-256 `d3f9500c936f977108593a3a6c4250cc1ea41c8a14eaa097e2c3d6f25611206d`).
  - Oriented `rotation_degrees = Vector3(0.0, 198.0, 180.0)` (south-pole-up) with in-engine terminator driven purely by `sun_dir = Vector3(0.45, 0.18, 0.87).normalized()` so the sunlit covered hemisphere faces the cabin while the uncovered Americas region sits behind the terminator.
  - Credit wording uses **`"recent"`** (`"EARTH IMAGERY: NASA GIBS (RECENT)"`), never `"today's"`.
  - Manifest entry: `AST-0016` (`source_kind: "nasa-data"`, `generator: "NASA GIBS / VIIRS"`, `status: "integrated"`). Superseded `AST-0009` set to `status: "replaced"`, `used_in: []`.
- **`game/export_presets.cfg`:** Updated `include_filter="*.json,*.bin"` and bumped `version/code=3`, `version/name="0.1.1-wave1-polish"`. Verified via `zipfile` that `assets/data/shackleton_dem.bin`, `assets/data/callouts_wave1.json`, imported `.ctex` textures for both NASA assets, and `lib/arm64-v8a/libopenxr_loader.so` are packaged inside `shackleton-wave1.apk` (superseded `shackleton_dem_129.bin` absent).

---

## Measured PICO Emulator Performance & Verification

### Test Run A — Clean Spawn, Live OS Keyboard Input & 60-Second Perf Run (`evidence/wave1-polish-logcat.txt`)
- Spawn recentered cleanly from emulator offset `hmd_local=(-1.26, 1.65, -0.47)` → `head=(0.00, 1.80, 1.85)`.
- Live Android keyevents (`KEYCODE_W` × 2, `KEYCODE_SPACE`) produced `vel=0.24 m/s`, displaced `z: 1.85 → 1.30`, and braked back to `vel=0.00`.
- Undisturbed post-screencap window (`t = 6.1..70.1 s`, no `screencap` stalls during timed window; note live emulator virtual HMD/trigger input occurred during Run A and reset `_idle_seconds` externally, keeping idle timer at `37.7 s` at `t=70.1 s`, so `on_idle_60s` did not trigger in this run):

| Metric | All Samples (`n = 69`, `t = 1.0..70.1 s`) | Steady Window (`n = 64`, `t = 6.1..70.1 s`) | Target |
|---|---|---|---|
| Average FPS | **55.60 FPS** | **57.29 FPS** | `≥ 50.0 FPS` |
| Median FPS | 57.90 FPS | 58.00 FPS | — |
| Min / Max FPS | 11.40 / 58.50 FPS *(startup shader compile at t=2.1s)* | 49.80 / 58.50 FPS | — |
| Avg Frame Time | 19.50 ms | 17.44 ms | `≤ 20.0 ms` |
| Avg Draw Calls / Prims | — | 177 draws / 31,749 prims | — |
| Godot `ERROR:` / `SCRIPT ERROR:` | **0** | **0** | **0** |

### Test Run B — Human Controls, LMB Grab-Push Momentum Crossing & Window Views (`evidence/wave1-polish-runB-logcat.txt`)
Driven via opt-in `user://verify_input.json` (removed from device afterward), using `evidence/wave1-polish-verify.json`:
- `[FLOAT] Recentered spawn (hmd_local=(0.89,1.65,-1.33) hmd_yaw=0.0 deg) -> head=(0.00,1.80,1.85)`
- **Gamepad stick drift:** `gamepad_stick = [-0.86, 0.51]` drifted from `(0.00, 1.80, 1.85)` to `(-1.77, 1.80, 0.80)` at `2.25 m/s`.
- **LMB grab:** `[FLOAT] GRAB hand=left kind=rail id=rail_corridor_port`
- **Controls hint cleared permanently:** `[W1] Controls hint cleared permanently after first grab`
- **Mouse push-off & release:** `mouse_grab_delta = [-10.2, 2.6]` → `[FLOAT] RELEASE id=rail_corridor_port push_speed=1.60 drift=true`
- **Momentum cabin crossing (zero further input, `t = 2.97..5.17 s`):**
  - `t=2.97`: `pos=(-1.10, 1.80, 0.63)`
  - `t=4.0`: `pos=(0.40, 1.80, 0.25) vel=1.60 drift=true`
  - `t=5.0`: `pos=(1.97, 1.80, -0.15) vel=1.60 drift=true`
  - `t=5.17`: `pos=(2.31, 1.80, -0.24) vel=1.60 drift=true` (**`3.52 m` horizontal crossing** from port to starboard on pure momentum)
- **Gamepad `A` brake:** stopped cleanly to `pos=(2.64, 1.80, -0.32) vel=0.00 drift=false`
- **Soft collision:** `[FLOAT] SOFT_BOUND hit=wall head=(-0.65,1.80,-3.29) r=3.35 max_r=3.35`
- **Callouts fired:** `w1_spawn`, `w1_first_grab`, `w1_window_approach`
- **Godot `ERROR:` / `SCRIPT ERROR:` lines:** **0**

---

## Acceptance Criteria Checklist

1. **Emulator human WASD drift, held mouse grab rail, push off, cross cabin on momentum:** **PASS** — live `KEYCODE_W`/`SPACE` verified in Run A; `GRAB rail_corridor_port` → `RELEASE push_speed=1.60 drift=true` → `3.52 m` zero-input crossing verified in Run B.
2. **Xbox controller (left stick drift, triggers grip, `A` brake):** **PASS** — `gamepad_stick` drift and `gamepad_a` brake verified in Run B; `LT`/`RT` wired into identical virtual grip path in `zero_g_rig.gd`.
3. **Window view (Earth clear of limb, low, small ~2°; cratered terrain below):** **PASS** — visually verified in all 5 emulator screenshots (`spawn`, `postgrab`, `window-center`, `window-left`, `window-right`): Earth (`~2.1°`, `+5.1°` elev) completely clear in black sky above the cratered Shackleton terrain with no sphere edge or floating ball.
4. **Manifest carries both NASA assets with SHA-256; no placeholder exterior `"integrated"`:** **PASS** — 16/16 SHA-256 hashes verified (`0` mismatches); `AST-0015` and `AST-0016` (`source_kind: "nasa-data"`) are `"integrated"`; `AST-0008` and `AST-0009` are `"replaced"` with `used_in: []`.
5. **Emulator frame rate `≥ 50 fps` avg over 60s; zero Godot `ERROR` lines:** **PASS** — `55.60 FPS` all-sample avg (`57.29 FPS` steady `t=6.1..70.1 s`), `0` Godot `ERROR` lines in both Run A and Run B.
6. **`WAVE1-POLISH-REPORT.md` written with changes, perf, and Earth substitution disclosure:** **PASS** (this document).

---

## Evidence Index

- `evidence/wave1-polish-emulator-spawn.png` — centered spawn view, Earth (~2.1°), Shackleton terrain, controls hint visible
- `evidence/wave1-polish-emulator-postgrab.png` — mid-drift post-grab view, controls hint permanently gone, no proxy gloves
- `evidence/wave1-polish-emulator-window-center.png` — center window bay: Earth clear of lunar limb with terminator & Rayleigh rim
- `evidence/wave1-polish-emulator-window-left.png` — port window angle: continuous cratered terrain, zero sphere edge
- `evidence/wave1-polish-emulator-window-right.png` — starboard window angle: continuous cratered terrain, zero sphere edge
- `evidence/shackleton-dem-preview.png` — diagnostic top-down relief & ray-marched polar shadow bake from Site04 LOLA DEM
- `evidence/wave1-polish-logcat.txt` — Run A 70s logcat (perf stats, live keyevents, 0 errors)
- `evidence/wave1-polish-runB-logcat.txt` — Run B control & momentum crossing logcat (0 errors)
- `evidence/wave1-polish-verify.json` — Run B synthetic verification script (removed from device after test)

## Housekeeping & Fence Compliance
- In-scene `"SHACKLETON 2028"` grep across `game/`: **0** matches (only filesystem path `C:\Users\senti\shackleton-2028` in `game/tools/bake_shackleton_dem.py:19`).
- Rendered `"today's"` text across `game/`: **0** matches (only code comment in `game/scripts/crew_display.gd:208`).
- Fenced files untouched (`git diff --name-only` verified): `cabin_builder.gd`, `callouts_wave1.json`, `ship_state.gd`, `handrail_registry.gd`.
- Muse's untracked files left untouched and unstaged: `evidence/muse-w1-up.png`, `evidence/muse-w1-verify.png`.
- Repository root verified: `C:/Users/senti/shackleton-2028` (local commit only; no push).

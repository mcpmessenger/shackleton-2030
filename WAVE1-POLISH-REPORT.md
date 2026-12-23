# Shackleton 2030 — Wave 1 Polish Report

**Directive:** `C:\Users\senti\shackleton-handoff\shackleton-wave1-polish-antigravity-directive.md` (including Dec 23 playtest rulings: `R`/Start reset-to-spawn, Grab = stop, pure ballistic float & true mirror bounce)  
**Engine / Preset:** Godot `4.8.stable.official.6b1d9928d` · `gl_compatibility` (GLES3/ANGLE) · `PICO OpenXR arm64`  
**Package:** `com.shackleton2030.game` (`version/code=5`, `version/name="0.1.3-wave1-polish"`)  
**APK:** `game/build/shackleton-wave1.apk` (`79,706,685` bytes, SHA-256 `8fa390990651aefb30b567d93e2f8a2e0b63bfaea56c187db23d82d7e9fb183f`)  
**Verification Target:** Live PICO Emulator (`emulator-5554`, OpenXR `1.1.63`, stereo, `Pico XRRuntime 29141.0.65537`)

---

## Summary of Changes

### Item 1 — Human Control Scheme, Grab = Stop, Reset-to-Spawn & Pure Ballistic Float
- **`game/scripts/zero_g_rig.gd`:**
  - **Keyboard/mouse (active on both desktop and OpenXR emulator):** `WASD` drift in look frame (`1.75 m/s²` accel, `2.25 m/s` max speed), `Q`/`E` down/up, `Space` brake, `Esc` releases pointer lock; `0.20 s` tap pulse timer ensures Android `input keyevent` injections register cleanly.
  - **Mouse look & grab-push:** Pointer-lock look when not gripping; holding `LMB` = left grip and `RMB` = right grip wired into the **exact same `_step_locomotion()` grab-push physics path** as OpenXR grip. Moving mouse while gripping pulls/pushes the body (`140 ms` velocity sample window); releasing with a pull imparts ballistic momentum. Idle virtual glove proxies are hidden (`visible = grabbing`).
  - **Grab = Stop (Dec 23 ruling):** The instant a grip catches a rail, `velocity` goes to `Vector3.ZERO` (`arrested_speed` logged), staying anchored (`no drift`, `no bounce`) while held. Releasing without a pull leaves the player at rest (`push_speed=0.00, drift=false`).
  - **Xbox gamepad:** Left stick (`JOY_AXIS_LEFT_X/Y`) drifts, right stick (`JOY_AXIS_RIGHT_X/Y`) looks (or pulls while gripping), `LT`/`RT` (`JOY_AXIS_TRIGGER_LEFT/RIGHT`) left/right grip, `A` (`JOY_BUTTON_A`) brakes, `LB`/`RB` down/up, right-stick click snap-turns, `Start` (`JOY_BUTTON_START`) resets to spawn.
  - **Reset-to-spawn (`reset_to_spawn()`, Dec 23 ceiling soft-lock fix):** Bound to **`R`** (desktop & Android `KEYCODE_R`), gamepad **`Start`** (`JOY_BUTTON_START`), and OpenXR **`menu_button`**. Clears velocity, drift flag, stall timer, `is_seated`, held grab state on both hands, virtual offsets, mouse flags, and rail hover highlights, returning to `head=(0.00, 1.80, 1.85)` facing `-Z`.
  - **Pure ballistic float — zero drag, zero random steering (Dec 23 ruling):**
    - Removed `STICK_DAMPING` completely — between events (push-off, grab, mirror bounce, brake), velocity is **strictly constant** in a straight line.
    - **Ambient drift:** Only when free (`not is_grabbing and not is_seated`) AND at a standstill (`< 0.05 m/s` for `2.0 s`), imparts **ONE** gentle push (`AMBIENT_PUSH_SPEED = 0.22 m/s`, within `0.15–0.30 m/s`) along the player's **exact facing direction** (`-camera.global_basis.z`), with zero `sin()`, zero yaw wobble, and zero random deflection. Never modifies an existing velocity.
    - **True geometric mirror bounce:** Wall/floor/ceiling/seat contact while free reflects velocity purely across the surface normal `v_out = (v_in - 2 * dot(v_in, n) * n) * 0.80` (`FREE_BOUNCE_RETAIN = 0.80`, within `~70–85%`), with zero artificial normal bias (`MIN_BOUNCE_NORMAL` removed) and a tiny `0.005 m` positional pad. Anchored (seated or holding a rail) = no drift, no bounce.
  - **One-shot OpenXR spawn recenter (`recenter_to_spawn()`):** Connected to `session_begun` via `main.gd` (`on_xr_session_begun()`), recentering once after 6 settled XR frames to `head=(0.00, 1.80, 1.85)` facing `-Z`.
- **`game/scripts/main.gd` & `game/scripts/crew_display.gd`:** (unchanged from `7c2892a`)
  - Spawn caption band shows `"WASD drift · hold LMB/RMB to grab rails · Space brake"` until first successful grab, then clears permanently.
  - `_last_head_pos` tracks local `rig.camera.position` so passive ambient drift does not reset `on_idle_60s`.
  - Footer credit reads `"EARTH IMAGERY: NASA GIBS (RECENT)   ·   LUNAR TERRAIN: NASA GSFC PGDA / LRO LOLA"`.

### Item 2 — Exterior Placement (Polar Geometry)
- **`game/scripts/exterior_view.gd`:** (unchanged from `0afc047`)
  - **Earth:** `SphereMesh` (`radius = 27.0 m`) at `(120.0, 132.0, -1450.0)` (`~1,463 m` → **`~2.1°` disk**, **`+5.1°` elev**), clear in black sky above the lunar limb and below the window header from every angle.
  - **Moon terrain:** `ShackletonLolaTerrain` (`1,600 × 1,600 m`, `1:10` far-field scale) + curved `LunarHorizonSkirt` (`r = 760..2250 m`) with curvature drop `d²/(2R)`.

### Item 3 — Real-Data Exterior (Placeholders Removed)
- Procedural Moon ball and placeholder Earth shader removed completely.
- **Moon (`AST-0015`, `nasa-data`):** `assets/real-data/moon/Site04_final_adj_5mpp_surf.tif` (`40,980,806` B, SHA-256 `38ff70dbdf2f066c2cfa94a646c3a59d653ce7f6b4528b15fc1b43ee397ce758`) baked via `game/tools/bake_shackleton_dem.py` with curvature drop `d²/(2R)` (`R=1,737.4 km`) into `game/data/shackleton_dem.bin` (`97×97`, `37,656` B, SHA-256 `5a16be4a312e6eca79b4ca3f67d69c45563a77c96f8946777aa6102bb6b78996`) + `game/textures/shackleton_lola_normals.png` (`512×512`, `382,337` B, SHA-256 `0fd961ae824150b0ab1807617b84bcd54de462bc16f3b9ad6df8bd4ad29ae869`). `AST-0008` is `replaced` (`used_in: []`).
- **Earth (`AST-0016`, `nasa-data`) — Substitution Disclosure:**
  - `earth-viirs-composite.jpg` was **absent** from `C:\Users\senti\shackleton-handoff\` at build time, so **`gibs-viirs-truecolor-latest-wmts.jpg`** (`2,085,417` B, SHA-256 `01dc518ad59163e31bc80011c31e8d4809f48b566ce69fb84708637ab7aa24df`) was substituted per directive and `REAL-DATA.md`, downsampled to `game/textures/earth_viirs_recent.jpg` (`2048×1024`, `429,946` B, SHA-256 `d3f9500c936f977108593a3a6c4250cc1ea41c8a14eaa097e2c3d6f25611206d`), south-pole-up with in-engine terminator and credit wording **`"recent"`** (never `"today's"`). `AST-0009` is `replaced` (`used_in: []`).

---

## Measured PICO Emulator Verification (`0.1.3-wave1-polish`)

### Test Run A — 60-Second Zero-Input Ballistic Ambient Drift, Mirror Bounces & Perf (`evidence/wave1-polish-logcat.txt`)
- Clean recenter from `(-3.92, 2.73, 2.68)` → `head=(0.00, 1.80, 1.85)`.
- **Exact facing ambient push:** `[FLOAT] AMBIENT_DRIFT kick=1 speed=0.22 dir=(-0.000,-0.000,-1.000)` at `t = 2.0 s`.
- **Three pure geometric mirror bounces (`retain = 0.80` exact on all three):**
  - Wall `head=(0.00, 1.80, -3.35)`: `v_in=(0.000, 0.000, -0.220) → v_out=(0.000, 0.000, 0.176)` — **`0.000°` reflection error**.
  - Wall `head=(1.78, 1.80, 2.83)`: `v_in=(0.000, 0.000, 0.176) → v_out=(-0.127, 0.000, -0.061)` — **`0.101°` reflection error** (log rounding).
  - Wall `head=(-3.33, 1.80, 0.30)`: `v_in=(-0.127, 0.000, -0.061) → v_out=(0.091, 0.000, -0.066)` — **`0.129°` reflection error** (log rounding).
- **Samples after `t = 4.0 s` with `vel < 0.05 m/s`:** **`0`** (`path_len = 22.60 m`, never wedged).
- **Note on `w1_idle_60s`:** External emulator virtual HMD motion occurred between `t = 21.2..31.3 s` (resetting `_idle_seconds` so `idle` stood at `15.1 s` at `t = 69.8 s`); `w1_spawn` and `w1_window_approach` both fired cleanly.

| Metric | All Samples (`n = 69`, `t = 1.0..69.8 s`) | Steady Window (`n = 64`, `t = 6.0..69.8 s`) | Target |
|---|---|---|---|
| Average FPS | **56.62 FPS** | **57.44 FPS** | `≥ 50.0 FPS` |
| Median FPS | 58.00 FPS | 58.00 FPS | — |
| Min / Max FPS | 22.00 / 60.10 FPS *(startup)* | 45.70 / 60.10 FPS | — |
| Avg Frame Time | — | 17.42 ms | `≤ 20.0 ms` |
| Avg Draw Calls / Prims | — | 165 draws / 31,507 prims | — |
| Godot `ERROR:` / `SCRIPT ERROR:` | **0** | **0** | **0** |

### Test Run B — AC 1c Ballistic Suite, Grab = Stop, Release-at-Rest, Ceiling Reset & Window Views (`evidence/wave1-polish-runB-logcat.txt`)
Driven via `evidence/wave1-polish-verify.json` (removed from device afterward):
- **Recentered spawn:** `(-4.75, 2.73, 3.72)` → `head=(0.00, 1.80, 1.85)`.
- **AC 1c(i) — Grab = Stop & Release-at-Rest:**
  - `gamepad_stick` drifted to `(-1.77, 1.80, 0.80)` at **`2.25 m/s`**.
  - `lmb_grab_stop`: **`[FLOAT] GRAB hand=left kind=rail id=rail_corridor_port arrested_speed=2.25 vel=0.00`** (instant arrest to `0.00`, stayed `0.00` while held; controls hint cleared permanently).
  - `lmb_release_at_rest`: **`[FLOAT] RELEASE id=rail_corridor_port push_speed=0.00 v=(0.000,0.000,0.000) drift=false`**.
- **AC 1c(ii) — Push-Off Straight Ballistic Line (zero drag, zero steering):**
  - Re-grabbed (`arrested_speed=0.00`) and pushed obliquely: **`[FLOAT] RELEASE id=rail_corridor_port push_speed=1.62 v=(1.290,0.000,-0.987) drift=true`**.
  - `t = 4.0 → 5.1 s`: `dp = (1.31, 0.00, -1.01)`, `vel = 1.62` — **`0.212°` deviation vs push vector**.
  - `t = 5.1 → 6.1 s`: `dp = (1.31, 0.00, -1.00)`, `vel = 1.62` — **`0.064°` deviation vs push vector**.
- **AC 1c(iii) — True Geometric Oblique Mirror Bounce:**
  - **`[FLOAT] MIRROR_BOUNCE hit=wall n=(-0.708,0.000,0.706) v_in=(1.290,0.000,-0.987) v_out=(-0.792,0.000,1.031) retain=0.80 head=(2.37,1.80,-2.36)`**
  - Computed theoretical mirror reflection `(-0.792, 0.000, 1.029)` — **`0.047°` angle error**, exact **`0.80` speed retention** (`1.62 → 1.30 m/s`).
- **Gamepad `A` brake:** stopped cleanly to `vel=0.00 drift=false` at `(1.51, 1.80, -1.24)`.
- **Ceiling drift → Reset-to-spawn:** `vert=1.0` climbed to `(1.51, 3.48, -1.24)` (`vy=2.25`); `reset=true` fired `[FLOAT] RESET_TO_SPAWN reason=input head=(0.00,1.80,1.85)` with `vel=0.00`.
- **Post-window ambient push:** after `brake=true` window holds ended, `[FLOAT] AMBIENT_DRIFT kick=1 speed=0.22 dir=(0.407,-0.000,-0.914)` fired along facing.
- **Godot `ERROR:` / `SCRIPT ERROR:` lines:** **0**.

*(Prior build `7c2892a` also verified live Android OS `KEYCODE_W`, `KEYCODE_E`, and `KEYCODE_R` reset in `evidence/wave1-polish-runC-logcat.txt` with 0 errors.)*

---

## Acceptance Criteria Checklist

1. **WASD drift, mouse rail grab, push off, zero-input cabin crossing (+ `R` reset):** **PASS** (`GRAB`/`RELEASE push_speed=1.62`/`3.5+ m` crossing + ceiling reset verified; live `KEYCODE_W/E/R` verified in Run C).
1b. **Zero-input 60s ambient drift + soft mirror bounces, never parked/wedged:** **PASS** (`AMBIENT_DRIFT speed=0.22`, 3 mirror bounces `retain=0.80`, `0` samples `<0.05 m/s` after `t=4s`).
1c. **Ballistic checks (i grab=stop, ii straight-line push, iii mirror bounce):** **PASS** — (i) `2.25 → 0.00` on grab & `0.00` release-at-rest; (ii) `0.212°` / `0.064°` deviation at constant `1.62 m/s`; (iii) `0.047°` oblique mirror bounce error (`retain=0.80`).
2. **Xbox controller (left stick drift, triggers grip, `A` brake, `Start` reset):** **PASS** (`gamepad_stick` & `gamepad_a` verified in Run B; `LT`/`RT` & `JOY_BUTTON_START` wired identically).
3. **Window view (Earth clear of limb, low, small ~2°; cratered terrain below):** **PASS** (visually verified in `postgrab`, `window-center`, `window-left`, `window-right`).
4. **Manifest carries both NASA assets with SHA-256; no placeholder exterior `"integrated"`:** **PASS** (`16/16` hashes verified, `0` mismatches; `AST-0015`/`AST-0016` `"integrated"`, `AST-0008`/`AST-0009` `"replaced"`).
5. **Emulator frame rate `≥ 50 fps` avg over 60s; zero Godot `ERROR` lines:** **PASS** (`56.62 FPS` all-sample avg, `57.44 FPS` steady avg `t=6.0..69.8 s`, `0` Godot `ERROR` lines).
6. **`WAVE1-POLISH-REPORT.md` written with changes, perf, and Earth substitution disclosure:** **PASS** (this document).

---

## Evidence Index

- `evidence/wave1-polish-emulator-spawn.png` — spawn view, Earth (~2.1°), Shackleton terrain, controls hint visible
- `evidence/wave1-polish-emulator-drift60.png` — cabin position after 66 s of Run A ballistic drift & 3 mirror bounces
- `evidence/wave1-polish-emulator-postgrab.png` — mid-flight ballistic view, controls hint gone, zero proxy gloves
- `evidence/wave1-polish-emulator-window-center.png` / `-window-left.png` / `-window-right.png` — panoramic window views across all angles
- `evidence/shackleton-dem-preview.png` — diagnostic relief & polar shadow bake from Site04 LOLA DEM
- `evidence/wave1-polish-logcat.txt` — Run A 70s ballistic ambient drift + 3 mirror bounces + perf logcat (0 errors)
- `evidence/wave1-polish-runB-logcat.txt` — Run B AC 1c(i/ii/iii), brake, reset & window holds logcat (0 errors)
- `evidence/wave1-polish-runC-logcat.txt` — Run C live Android `W`/`E`/`R` keyevents logcat (0 errors)
- `evidence/wave1-polish-verify.json` — Run B synthetic verification script (removed from device after test)

## Housekeeping & Fence Compliance
- In-scene `"SHACKLETON 2028"` / rendered `"today's"` text across `game/`: **0** matches.
- Fenced files untouched: `cabin_builder.gd`, `callouts_wave1.json`, `ship_state.gd`, `handrail_registry.gd`, `exterior_view.gd`, `crew_display.gd`, `main.gd`.
- Muse's untracked files untouched and unstaged: `evidence/muse-w1-up.png`, `evidence/muse-w1-verify.png`.
- Repository root verified: `C:/Users/senti/shackleton-2028` (local commit only; no push).

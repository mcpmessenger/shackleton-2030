# Shackleton 2030 — Wave 1 Batch 2 Report

**Directive:** `C:\Users\senti\shackleton-handoff\shackleton-wave1-batch2-combined-directive.md` (supersedes solo slow-float and fixture-collision directives)  
**Base Commit:** `553c13f` (`0.1.6-wave1-grabstop`)  
**Version:** **`0.1.7-wave1-batch2`** (`version/code=9`)  
**APK:** `game/build/shackleton-wave1.apk` (`79,737,009` bytes, SHA-256 `5db851358f28c0cec1f6272f19d66978d56cd621ff1bac5e3a934e6741c14859`, gitignored under `game/build/`)  
**Target:** Live PICO Emulator (`emulator-5554`, OpenXR `1.1.63`, stereo, `2160×2158`)

---

## Item 1 — Slow Float Tuning (`game/scripts/zero_g_rig.gd`)

Updated ISS-pace locomotion constants (brake, grab = stop, post-grab drift suppression, ambient drift `0.22 m/s`, and `R`/`Start` reset untouched):

| Constant | Before (`0.1.6`) | After (`0.1.7`) |
|---|---|---|
| `STICK_ACCEL` | `1.75 m/s²` | **`0.60 m/s²`** |
| `STICK_MAX_SPEED` | `2.25 m/s` | **`0.90 m/s`** |
| `PUSH_GAIN` | `1.15` | **`0.35`** |
| `PUSH_MAX_SPEED` | `2.40 m/s` | **`0.80 m/s`** |
| `AMBIENT_PUSH_SPEED` | `0.22 m/s` | **`0.22 m/s`** (unchanged) |
| `FREE_BOUNCE_RETAIN` | `0.80` | **`0.70`** |

**Verified (`evidence/wave1-batch2-slowfloat-logcat.txt`, `wave1-batch2-verify1-slowfloat.json`):**
- Full-throttle thrust: `t=1.0 vel=0.25` → `t=2.0 vel=0.85` → `t=3.0 vel=0.90` (capped at `0.90 m/s`, never above).
- Max-effort flick release off `rail_hatch_right` (`right_hand_local_vel: [0, 0, 3.0]`):
  ```text
  [FLOAT] RELEASE id=rail_hatch_right push_speed=0.80 v=(0.000,0.000,-0.800) drift=true
  [FLOAT] MIRROR_BOUNCE hit=wall n=(-0.000,0.000,1.000) v_in=(0.000,0.000,-0.800) v_out=(0.000,0.000,0.560) retain=0.70 head=(0.00,1.80,-3.53)
  ```
- Unobstructed wall-to-wall crossing: `z = 3.10 m` (`16:29:26.178`) → `z = -3.53 m` (`16:29:34.480`) = `6.63 m` in **`8.30 s`** (`≥ 8 s`).
- Steady FPS (`t >= 3.0`, `n=12`): **`57.23 FPS`**; Godot `ERROR:` lines: **`0`**.

---

## Item 2 — Solid Interior Fixtures (`cabin_builder.gd`, `crew_display.gd`, `zero_g_rig.gd`, `main.gd`)

Replaced seat-only keepouts with a unified `fixture_colliders` list resolved in 2 passes (fixtures first, then cabin shell) using exact sphere-vs-OBB (with minimum-penetration-axis inside-box pushout) and sphere-vs-vertical-cylinder collision (`PLAYER_FIXTURE_RADIUS = 0.32 m`, `WALL_CLEARANCE = 0.36 m` → `max_r = 3.54 m`), bouncing at `FREE_BOUNCE_RETAIN = 0.70` and logging each fixture ID:

- **3 crew displays (OBB via `CrewDisplay.get_wall_collider_dict()`):** `disp_mid_port`, `disp_win_stbd`, `disp_aft_hatch` (`half_extents = (screen_size.x*0.5+0.03, screen_size.y*0.5+0.03, 0.095)`, centered at local `(0, 0, -0.025)`).
- **2 crew seats (OBB):** `seat_port`, `seat_stbd` (`half_extents = (0.35, 0.72, 0.39)`).
- **12 stowage lockers (OBB):** `locker_{port|stbd}_{0..2}_{low|high}` (`half_extents = (0.53, 0.48, 0.25)`).
- **2 corridor poles (vertical cylinder):** `pole_corridor_port`, `pole_corridor_stbd` (`radius = 0.032 m`, `y = 0.0..4.20 m`).

**Verified (`evidence/wave1-batch2-fixtures-logcat.txt`, `wave1-batch2-verify2-fixtures.json`):**
```text
[FLOAT] MIRROR_BOUNCE hit=disp_mid_port n=(0.423,0.000,0.906) v_in=(-0.300,0.000,-0.630) v_out=(0.203,0.000,0.444) retain=0.70 head=(-0.94,1.82,-0.20)
[FLOAT] MIRROR_BOUNCE hit=disp_win_stbd n=(-0.771,0.000,0.637) v_in=(0.540,0.000,-0.440) v_out=(-0.374,0.000,0.313) retain=0.70 head=(1.82,1.82,-2.50)
[FLOAT] MIRROR_BOUNCE hit=disp_aft_hatch n=(-0.748,0.000,-0.663) v_in=(0.520,0.000,0.460) v_out=(-0.363,0.000,-0.323) retain=0.70 head=(2.35,1.85,2.59)
[FLOAT] MIRROR_BOUNCE hit=seat_port n=(0.985,0.000,0.174) v_in=(-0.700,0.000,0.000) v_out=(0.460,0.000,0.168) retain=0.70 head=(-1.13,0.85,1.05)
[FLOAT] MIRROR_BOUNCE hit=pole_corridor_stbd n=(-1.000,0.000,-0.000) v_in=(0.700,0.000,0.000) v_out=(-0.490,0.000,-0.000) retain=0.70 head=(1.59,1.80,0.15)
[FLOAT] MIRROR_BOUNCE hit=locker_stbd_1_high n=(-0.995,0.000,-0.105) v_in=(0.700,0.000,0.000) v_out=(-0.479,0.000,-0.102) retain=0.70 head=(3.00,1.98,0.35)
```
Every tested fixture bounced off its front face (`disp_aft_hatch` bounced before the hull shell), never passed through, and ping-ponged cleanly between `locker_stbd_1_high` and `pole_corridor_stbd`. Steady FPS (`t >= 3.0`, `n=15`): **`54.90 FPS`**; Godot `ERROR:` lines: **`0`**.

---

## Item 3 — Interactive Touchscreen Displays & Tap-to-Fullscreen (`crew_display.gd`, `zero_g_rig.gd`)

Each wall display (`disp_mid_port`, `disp_win_stbd`, `disp_aft_hatch`) is now a live 4-tab touchscreen in the SpaceX UI language (near-black `#06090f`, thin lines, muted blue accent `#4e89c4`, zero logos, `"SHACKLETON 2030"`, NASA `"RECENT"` credit line, read-only `ShipState` telemetry stream):
- **Header:** `[ EXPAND ]` / `[ X CLOSE ]` toggle button (`fullscreen_toggle`).
- **Tabs:** `OVERVIEW`, `PROPULSION`, `ECLSS / CABIN`, `GUIDANCE`.
- **Interactive controls (local display state; `ShipState` semantics unchanged):**
  - `OVERVIEW`: `UNITS` (`KPA/C` ↔ `PSI/K`), `SYS CHECK` (`NOMINAL @ <MET>`).
  - `PROPULSION`: `RCS MODE` (`FINE` / `NOMINAL` / `HOLD`), `CRYO VENT` (`AUTO` / `STANDBY`), `UNITS` (live converts manifold pressure `KPA ↔ PSI` and bulk temp `°C ↔ K`).
  - `ECLSS / CABIN`: `CABIN LIGHTS` (`NOMINAL` / `LOW` / `NIGHT`), `O2 SCRUBBER` (`PRIMARY` / `BACKUP`), `RUN HATCH SEAL CHECK` (reads live `cabin_pressure_kpa` & `met`).
  - `GUIDANCE`: `NAV VECTOR` (`POLAR LLO` / `DESCENT` / `EARTH LINK`), `SITE DATA` (`TELEMETRY` ↔ `POLE COORDS` Shackleton `89.9°S 0.0°E`), `RUN GUIDANCE CHECK`.
- **Fullscreen overlay:** `FS_SIZE = (1.18, 0.7375) m` at `FS_DIST = 0.80 m` (`no_depth_test = true`, `render_priority = 10`, XR aim laser `no_depth_test` + `render_priority = 12` when open). Orientation-locked on open and glides with camera position so the player can keep floating while reading/operating controls. Close via `[ X CLOSE ]`, tapping outside the panel, `Esc`, or gamepad `B`.
- **Input paths:** Mouse raycast (`LMB`), gamepad (`aim + A`, `B` close), OpenXR controller ray (`trigger`/`trigger_click`). Display taps are consumed before grab/brake so opening/closing **never** changes `velocity`, `frictionless_drift`, grab state, or `_ambient_drift_suppressed`.

**Verified (`evidence/wave1-batch2-displays-logcat.txt`, `evidence/wave1-batch2-xrray-logcat.txt`):**
```text
[DISPLAY] OPEN_FULLSCREEN id=disp_mid_port via=mouse vel=0.00 drift=false
[DISPLAY] TAP id=disp_mid_port ctrl=tab_1 state=PROPULSION fs=true
[DISPLAY] TAP id=disp_mid_port ctrl=btn_units state=PSI/K fs=true
[DISPLAY] CLOSE_FULLSCREEN id=disp_mid_port reason=fullscreen_toggle vel=0.00 drift=false
[DISPLAY] OPEN_FULLSCREEN id=disp_mid_port via=gamepad_a vel=0.15 drift=true
[DISPLAY] CLOSE_FULLSCREEN id=disp_mid_port reason=esc vel=0.15 drift=true
[DISPLAY] OPEN_FULLSCREEN id=disp_mid_port via=xr_ray vel=0.18 drift=true
[DISPLAY] CLOSE_FULLSCREEN id=disp_mid_port reason=esc vel=0.18 drift=true
```
(Bonus check during `reg-grabstop` run 1: `xr_trigger` also opened `disp_win_stbd` cleanly at `2.9 m`!)

**Screencaps (visually inspected via `read_file`):**
- Wall before tap: `evidence/wave1-batch2-display-wall.png` (`disp_mid_port` normal size on `OVERVIEW`, Earth & cratered Shackleton rim outside).
- Fullscreen after tap: `evidence/wave1-batch2-display-fullscreen.png` (`PROPULSION` active, `UNITS` toggled to `ALT (PSI/K)`, live readout updated to `888 PSI` and `111.2 K`, `[ X CLOSE ]` top-right, hover reticle centered).
- Closed back to wall: `evidence/wave1-batch2-display-closed.png` (returned cleanly to wall size/position, preserving `PROPULSION` page + `888 PSI` / `111.2 K`).

---

## Regressions & Error Audit (AC 4)

- **Grab-stop 5 s hold (`evidence/wave1-batch2-reg-grabstop-logcat.txt`, `wave1-batch2-verify4-grabstop.json`):**
  - `GRAB hand=left kind=rail id=rail_corridor_stbd via=key_f arrested_speed=0.87 vel=0.00`
  - `RELEASE id=rail_corridor_stbd push_speed=0.00 v=(0.000,0.000,0.000) drift=false`
  - `AFTER_RELEASE t=3.52 pos=(0.73,1.80,1.37) speed=0.00` → `STILL_5S_LATER t=8.32 pos=(0.73,1.80,1.37) speed=0.00` (`0.00 m` drift, zero `AMBIENT_DRIFT` lines).
  - `NEW_DIRECTION_COAST t=10.50 pos=(-0.09,1.80,1.37) vel=(-0.67,0.00,-0.00) speed=0.67 drift=true`.
- **Clean spawn ambient drift (`evidence/wave1-batch2-reg-spawn-logcat.txt`, `verify_input.json` removed):**
  - `AMBIENT_DRIFT kick=1 speed=0.22 dir=(0.000,-0.005,-1.000)` fired ~2 s after spawn.
  - Steady FPS (`t >= 3.0`, `n=18`): **`53.11 FPS`**.
- **Error & FPS table across all 6 logs:**
  | Logcat file | `ERROR:` count | Steady FPS avg (`t >= 3.0`) |
  |---|---|---|
  | `wave1-batch2-slowfloat-logcat.txt` | `0` | `57.23` (`n=12`) |
  | `wave1-batch2-fixtures-logcat.txt` | `0` | `54.90` (`n=15`) |
  | `wave1-batch2-displays-logcat.txt` | `0` | `52.51` (`n=17`) |
  | `wave1-batch2-xrray-logcat.txt` | `0` | `38.00` (`n=1`, short 2 s run during boot warm-up) |
  | `wave1-batch2-reg-grabstop-logcat.txt` | `0` | `49.70` (`n=10`, includes `t=3.0` post-grab & `t=12.1` single-frame hitch; steady `t=4..11` avg `51.8`) |
  | `wave1-batch2-reg-spawn-logcat.txt` | `0` | `53.11` (`n=18`) |

- **Plain disclosure:** Verification tests used opt-in `user://verify_input.json` synthetic inputs; `files/verify_input.json` was deleted and verified absent afterwards, leaving clean `0.1.7-wave1-batch2` live on `emulator-5554` for Will's playtest.

---

## Fences & Cleanup
- Modified: `game/scripts/cabin_builder.gd` (colliders only, visual geometry untouched), `game/scripts/crew_display.gd`, `game/scripts/zero_g_rig.gd`, `game/scripts/main.gd` (wires colliders + display list), `game/export_presets.cfg`.
- Untouched: `exterior_view.gd`, `ship_state.gd`, `handrail_registry.gd`, `callouts_wave1.json`, `pipeline/manifest.json`, `evidence/muse-w1-up.png`, `evidence/muse-w1-verify.png`.
- Local commit only (no push).

# ROUND 0.26.0 REPORT (versionCode 79) — CREW V5 + HUD FIT + JETPACK

- **Version / Build:** `0.26.0` / `versionCode 79` (`game/export_presets.cfg`, installed & verified on `emulator-5554`)
- **Code Commit (`master` -> `main`):** `c86d05f486bf8550cd9938979b65bcfc75c1a44a` (includes `4c787ad` jetpack base + `c86d05f` Crew v5, locomotion wire, HUD fit-to-view, and S15/S16 scenarios)
- **`git ls-remote` (code commit on `origin/main`):**
  ```text
  c86d05f486bf8550cd9938979b65bcfc75c1a44a	refs/heads/main
  ```

---

## Part 1 — Crew v5 Swap (`game/crew/`)

Replaced `game/crew/` with the verified package from `C:\Users\senti\OneDrive\Desktop\crew_v5\crew` (scripts, `INTEGRATION.md`, `tests`, `demo`, `BUILD_REPORT.md`).

### Script & Scene SHA-256 Hashes (Desktop Package vs `game/crew/`)

| File | SHA-256 (identical src & dst) | Match |
| --- | --- | --- |
| `astronaut.tscn` | `E8A0A6B2B645C87B2D5FF53505BF3EC17128CE9A27AE6E1F91C1FBC4696102A4` | `True` |
| `scripts/astronaut.gd` | `27EFF4A7747B24AF64FF9C5CCC3B5A61D094F0D024234D5DFB72C6E5C8448127` | `True` |
| `scripts/suit_mesh.gd` | `0BBFF102314CCE894465B839AF0ED9B357856F46932B9BC6EC201E8E6E5E1CF4` | `True` |
| `scripts/visor.gdshader` | `7C700506DB87B4020CF0D958856B68905C5260AB199702A1AC47D708FB3C40F1` | `True` |

### Camera Layer Compatibility Fix (`game/scripts/main.gd` L149)
- `crew_v5` assigns suit meshes to visual layers `11..20` (`VISOR_LAYER_FIRST := 11`) for per-astronaut `ReflectionProbe` isolation.
- `menu_cam.cull_mask` in `game/scripts/main.gd` was `1 | 4 | 8`, which hid `crew_v5`. Updated L149 to:
  ```gdscript
  menu_cam.cull_mask = 0xFFFFF & ~((1 << 1) | (1 << 19))
  ```
  This includes layers `11..19` while keeping first-person head layers `2` and `20` masked out.

---

## Part 2 — Companion Locomotion Wire (`game/scripts/surface_scene.gd`)

- **Location:** `game/scripts/surface_scene.gd` — `_update_companion_locomotion(dt)` called every frame in `_process(delta)` (L4033), using `_comp_prev_pos` and `_comp_prev_valid`.
- **Behavior:** Computes `_companion.global_position` horizontal `(x, z)` speed per frame and calls `_companion.call("set_locomotion", spd)`. Forces `0.0` when `Mode.DRIVING`, `Mode.ELEVATOR`, deck `0`, or `_script_cam_override` is active so seated/elevator/carry poses remain owned by `set_pose`.

---

## Part 3 — HUD Fit-to-View (`game/scripts/surface_scene.gd` L5018–5029)

- **Location:** `game/scripts/surface_scene.gd` (`hud_fit_scale`, `set_viewport_size(w, h)`, and `_update_head_rig()`).
- **Formula (panel distance `d = 0.94`):**
  ```gdscript
  vis_h = 2.0 * d * tan(deg_to_rad(fit_cam.fov) * 0.5)
  vis_w = vis_h * aspect
  fit_s = minf(1.0, minf(0.94 * vis_w / panel_w, 0.94 * vis_h / panel_h))
  panel.global_transform = lamp_xform * Transform3D(Basis.IDENTITY.scaled(Vector3(fit_s, fit_s, 1.0)), Vector3(0.0, 0.0, -0.94))
  ```
- **Verified Scales (`s16_hud_fit.py`):**
  - At `1600x900`: `hud_fit_scale = 1.0000` (exact vc78 size).
  - At `900x900`: `hud_fit_scale = 0.6787`, projected corners `[(27.0, 687.9), (27.0, 212.1), (873.0, 687.9), (873.0, 212.1)]` — all four edges inside the square frustum, live-tracked on resize.

---

## Part 4 — EVA Jetpack (`game/scripts/surface_scene.gd`)

### Constants as Built (`game/scripts/surface_scene.gd` L2577–2586)
- `JETPACK_ACCEL := 4.9` (m/s^2, scaled by cargo scale `1.0 - 0.30 * cargo / 200`, floor `0.70`)
- `JETPACK_MAX_V := 7.0` (m/s vertical clamp)
- `JETPACK_CEIL_M := 40.0` (m AGL soft ceiling, fade begins at `34.0` m)
- `JETPACK_BURN_RATE := 3.0` (propellant/s, `jetpack_propellant` starts at `100.0`)
- `JETPACK_REFILL_RATE := 20.0` (propellant/s)
- `JETPACK_REFILL_RADIUS := 6.0` (m from airlock exterior or rover)
- `JETPACK_TILT_DEG := 20.0` (thrust tilt toward move/look direction)
- `JETPACK_SOFT_LAND_MAX := 2.5` (m/s)
- `JETPACK_HARD_LAND_MAX := 5.0` (m/s; `JETPACK_HARD_RECOVER_S := 0.8` s; `> 5.0` m/s triggers `respawn_at_airlock("jetpack_crash")` and resets `jetpack_propellant = 100.0`)
- **HUD / Controls:** Held registry action `jet_thrust` via `_hud_drive_held == "jetpack"`, chip `{id: "jetpack", icon: "hop", label: "JET"}` in surface EVA rail `[SCAN, JET, LAMP, HOP, MARK, MENU]`, `StatusStrip` slot 4 (`ctx4`) displays real `jetpack_propellant` on surface EVA, dust plume timer (`0.12` s), Conduction bus audio (`_audio.set_jetpack_active(thrust_held)`).

---

## Regression & Verification Results (All Run on Final Code)

| Suite / Check | Result | Key Metrics / Output |
| --- | --- | --- |
| Headless Editor Load | **PASS** | `exit code 0`, `0` script errors |
| GdUnit4 (`tests/`) | **PASS** (`8/8` suites, `14/14` cases) | `0 errors \| 0 failures \| 0 skipped` |
| `s6_mining_loop.py` | **PASS** (`7/7`) | `S6.1 enter_surface` (`reserves=4`), `S6.2 prospect_marker` (`conc=90.5`), `S6.3 extract_regolith` (`52.7kg`, `site1 256.8->204.1`), `S6.4 haul_surface` (`expected_speed_scale=0.921`), `S6.5 haul_up` (`stockpile=52.7`), `S6.6 process_batch` (`water=28.6, o2=17, h2=2.1, res=5`), `S6.7 bank_depot` (`shipments=1, water=25`) |
| `s9_rover_exit.py` | **PASS** (`7/7`) | `driven=5.46m`, `_rover_exit_latch=True`, 3 ground clicks stayed `mode=1`, body click reboarded `mode=2` |
| `s12_visorkit.py` | **PASS** (`4/4`) | Airlock tile panel, `o2=15.49%` red vs `ctx4=100.0%`, `exit_rover` primary |
| `s12b_hud_follow.py` | **PASS** (`3/3`) | `ang_pos60=0.000 deg, ang_neg60=0.000 deg`, `lamp_on=True` chip `active` |
| `s13_human_float.py` | **PASS** (`6/6`) | `y=41.350`, `dy_rise=0.767m`, `floor_3d=(dxz=1.474m, dy=-0.198m)`, `deck=1` |
| `s14_jetpack.py` | **PASS** (`6/6`) | `dy=+3.57m, prop 100.0->96.2`, `soft_landing`, `prop=29.27` amber, refill `29.3->100.0`, `agl_peak=22.03m` crash respawn `deck=2, prop=100.0` |
| `s15_crew_walk.py` | **PASS** (`3/3`) | `max_speed=2.50 m/s, cycle 0.75->1.86`, `end_speed=0.018 m/s` |
| `s16_hud_fit.py` | **PASS** (`3/3`) | `scale_1600x900=1.0000`, `scale_900x900=0.6787` |

---

## Screenshots (`evidence/0.26.0/`)
- `evidence/0.26.0/01_jetpack_midflight_plume.png`
- `evidence/0.26.0/02_prop_amber_strip.png`
- `evidence/0.26.0/03_crew_mid_stride.png`
- `evidence/0.26.0/04_hud_fit_900x900.png`

---

## APK Install & Device Verification (`emulator-5554`)
- Export: `Godot_v4.8-stable_win64_console.exe --headless --path C:\Users\senti\shackleton-2028\game --export-debug "PICO OpenXR arm64" build\shackleton-wave1.apk` -> `exit code 0`.
- Install: `adb -s emulator-5554 install -r game\build\shackleton-wave1.apk` -> `Performing Streamed Install` / `Success`.
- `dumpsys package com.shackleton2030.game`:
  ```text
  versionCode=79 minSdk=24 targetSdk=36
  versionName=0.26.0
  lastUpdateTime=2026-12-31 02:36:04
  ```

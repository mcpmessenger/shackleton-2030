# Shackleton 2030 — `0.17.0` Integration Report (ReactorYard, ViperRover, Signage Audit, Tour)

- **Version:** `0.17.0` / `versionCode 44` (`815d7b1`)
- **Packages Integrated Unmodified:**
  - `game/reactor_yard/` (copied from `C:\Users\senti\OneDrive\Desktop\reactor_yard\reactor_yard`, `ReactorYard`, 2,498 worst-case tris)
  - `game/viper_rover/` (copied from `C:\Users\senti\OneDrive\Desktop\viper_rover\viper_rover`, `ViperRover`, 3,250 tris)

## 1. Siting Coordinates
- **ReactorYard (`game/scripts/surface_scene.gd` `_build_reactor_and_viper()`):**
  - Position: `Vector3(-82.0, sample_terrain_y(-82.0, -195.0), -195.0)`
  - Orientation: `rotation_degrees = Vector3(0.0, 90.0, 0.0)` so local `+Z` (placard & junction box) faces `+X` toward the HLS Cargo Starship depot (`(-35.0, y, -195.0)`).
  - Clearance: `47.0 m` west of the depot (`40–60 m` requirement), on flat ground, clear of the rover haul corridor (`(-22, -28)` <-> `(268, 18)` <-> `(-35, -195)`) and outside the prospect field (`x = 252..305`).
- **ViperRover (`game/scripts/surface_scene.gd` `_build_reactor_and_viper()`):**
  - Position: `Vector3(258.0, sample_terrain_y(258.0, 22.0), 22.0)`
  - Orientation: `look_at(Vector3(268.0, sample_terrain_y(268.0, 18.0), 18.0), Vector3.UP)` (`-Z` forward faces teaching prospect hotspot 0 at `(268.0, 18.0)`).
  - Clearance: `10.77 m` from hotspot 0 (`8–12 m` requirement), clear of dig spots and player walking line.

## 2. Wiring Details
- **ReactorYard <-> Processor Batch (`surface_scene.gd` `_tick_processor()`):**
  - Driven directly from `_loop.processing` (existing `LoopState` batch flag):
    - When `_loop.processing == true`: calls `set_power_output_kw(20.0)` and `set_night_mode(true)`.
    - When `_loop.processing == false`: calls `set_power_output_kw(0.0)` and `set_night_mode(false)`.
- **Console `STATUS` (`SYS` page in `console_kit.gd`):**
  - `_build_console_state()` passes `"reactor_online": _loop.processing` (and `main.gd` passes `"reactor_online": false`).
  - `ConsoleKit` `"SYS"` page displays `"REACTOR 20.0 KW — ONLINE"` while a batch runs and `"REACTOR — OFFLINE"` otherwise.
- **ViperRover Ambient Life (`surface_scene.gd`):**
  - On build: `set_headlights(true)`.
  - In `_process(delta)`: `set_mast_pan(sin(_total_t * 0.65) * 60.0)` oscillates the mast continuously between `-60°` and `+60°`; drill stays inactive, wheels stay still, zero collision or interaction wiring.

## 3. Signage Audit (`Label3D` — `double_sided = false`)
Every `Label3D` in `game/scripts/` was audited and set `double_sided = false` so no sign ever renders mirrored text from behind:
1. `game/scripts/cabin_builder.gd:428` — `"HATCH — BEGIN DESCENT"` (`hatch_lbl`): set `double_sided = false`.
2. `game/scripts/surface_scene.gd:1044` — `"ELEVATOR"` (Deck 2 boarding point, `yaw=180°`): set `double_sided = false`.
3. `game/scripts/surface_scene.gd:1045` — `"DECK 2 — AIRLOCK"` (`yaw=90°`): set `double_sided = false`.
4. `game/scripts/surface_scene.gd:1046` — `"DECK 1 — CABIN ↑"` (`yaw=0°`): set `double_sided = false`.
5. `game/scripts/surface_scene.gd:1060-1072` — Added `"AIRLOCK"` signs (`double_sided = false`): `(0.0, 2.08, 4.38)` at `yaw=180°` (readable from inside airlock looking toward outer hatch), `(0.0, 2.08, 4.65)` at `yaw=0°` (exterior side), and `(0.0, 2.08, 2.78)` at `yaw=0°` (looking toward inner hatch).
6. `game/scripts/surface_scene.gd:1224` — `"DECK 1 — CABIN"` (`d1lbl`, `yaw=180°`): set `double_sided = false` (fixes the mirrored text seen from behind in `tour-20261227-192832/05`).
7. `game/scripts/surface_scene.gd:1285` — `"ELEVATOR"` (`bot_lbl` on bottom call pedestal): set `double_sided = false` and placed back-to-back (`yaw=0°` and `yaw=180°`).
8. `game/scripts/surface_scene.gd:1493` — `"HOPPER"` (`h_lbl`, `yaw=-90°`): set `double_sided = false`.
9. `game/scripts/surface_scene.gd:1539` — `"ISRU PROCESSOR\nH2O / O2 / H2"` (`p_lbl`, `yaw=-90°`): set `double_sided = false`.
10. `game/scripts/surface_scene.gd:1596` — `"DEPOSIT CRADLE"` (`c_lbl`): set `double_sided = false`.
11. `game/scripts/glass_monitor_overlay.gd:58` (`_close_pill`), `game/scripts/zero_g_rig.gd:323` (`_hud_banner_lbl`), `game/scripts/main.gd:170` (`_tour_fps_label`): set `double_sided = false`.

## 4. Tour Results (`evidence/tour-20261227-202136/`)
- **One export + one install** of `0.17.0` (`versionCode 44`) to `emulator-5554`.
- **14 shots captured (`0` script errors across all runs), 3 declared `UNREACHABLE`** (`04_wakeup_unbuckled`, `06_elevator_top`, `10_processor`).
- **New shots:** `15_reactor_yard` (`59.8 fps`, `ReactorYard` front-quarter view) and `16_viper_prospect` (`59.6 fps`, `ViperRover` at prospect site with headlights on).
- See `TOUR-REPORT.md` and `evidence/tour-20261227-202136/manifest.md` for full per-shot details.

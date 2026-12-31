# ROUND 0.25.0 — VISORKIT INTEGRATION REPORT

- **Version:** `0.25.0` (`versionCode=76`)
- **Base:** `0.24.2` / `vc75` (`0165ae2`)
- **Headless Editor Load:** `0` errors (`exit code 0`)
- **APK Installed & Verified (`emulator-5554`):**
  - `versionCode=76 minSdk=24 targetSdk=36`
  - `versionName=0.25.0`
- **Code Commit `git ls-remote` (`refs/heads/main`):**
  `374a034c6448a92f3979670f39f2ce9563e117d7	refs/heads/main`

---

## 1. VisorKit Wiring Map

All 11 VisorKit component scripts (`visor_theme`, `visor_icons`, `icon_draw`, `seg_bar`, `mission_card`, `status_strip`, `prompt_pill`, `chip_rail`, `tile_panel`, `world_tag`, `visor_state`) were copied into `game/scripts/visorkit/` and imported cleanly with zero `class_name` collisions.

| Old System | VisorKit Component / Host | Notes |
| --- | --- | --- |
| `UnitHudPanel` hand-built HUD | `VisorHudPanel` (`game/scripts/visorkit/visor_hud_panel.gd`) + `VisorState` | `1600×900` `SubViewport` quad on `_head_rig`; `raycast_uv` passes through empty transparent space to world taps |
| Objective header / current / next lines | `VisorMissionCard` (`40, 36`) | Driven via `VisorState.set_mission(header, current, next)` from `ObjectiveSystem` (`steps`, `current_idx`, `thread_complete`) and driving telemetry |
| Top-right clock & status badge | `_build_clock_chip()` (`1252, 36`) | Mission clock (`T+ mm:ss`) + semantic status dot (`NOMINAL` / `LOW O2` / `CAUTION`) |
| `O2` / `POWER` / `DUST` / `COOLANT LOOP` bars | `VisorStatusStrip` (`40, 756`) | `o2` (`low_bad`), `power` (`low_bad`), `dust` (`high_bad`), `ctx4` (`COOLANT` / `CARGO`) |
| Center contextual prompt | `VisorPromptPill` (`585, 664`) | `show_prompt(icon, verb)` / `clear_prompt()` from current interactable |
| Hand-placed per-mode HUD buttons | `VisorChipRail` (`996, 756`) | Built from action registry availability; primary action highlighted, active toggles marked, `MENU` chip retained |
| `ConsoleKit` & `BeatPanel` terminals (`airlock`, `elevator`, `processor`, `ship_status`, `depot`, `locked`) | Single `VisorTilePanel` (`330, 110`) | Opened via `open_visor_terminal(term_id)` / `VisorState.open_panel(cfg)`; hides HUD widgets while open to prevent overlap; `< BACK` closes |
| Floating 3D text labels on main interactables | `VisorWorldTag` | Attached to `inner_hatch`, `outer_hatch`, `elevator`, `processor`, `depot`, `rover` (hidden when `mode == Mode.DRIVING`) |

---

## 2. Coolant Rule Diagnosis

- **Case Found:** **Case 2 (no `coolant_pct` sim variable).**
  The simulation tracks `o2_pct`, `power_pct`, `dust_pct`, and `_loop.get_rover_cargo_kg()`, with no separate coolant percentage variable.
- **Fix Applied:** The 4th status slot (`ctx4`) now displays `CARGO` (`clampf(r_cargo / 200.0 * 100.0, 0.0, 100.0)`) while driving and `COOLANT` (`100.0`) on foot — never `o2_pct`.
- **Verified in `S12.3`:** Forcing `o2_pct = 15.0` turns the `o2` bar red (`15.46%`) while `ctx4` remains `100.0%` green/white.

---

## 3. Test & Scenario Results

| Suite / Scenario | Result | Key Output |
| --- | --- | --- |
| **GdUnit4 (`addons\gdUnit4\runtest.cmd -a tests -c`)** | **PASSED (`8/8` suites, `14/14` cases)** | `0 errors \| 0 failures \| 0 skipped` |
| **Headless Editor Load (`--editor --quit`)** | **PASSED (`exit code 0`)** | `0` script errors |
| **`s12_visorkit.py`** | **PASSED (`4/4`)** | `S12.1` launch, `S12.2` airlock `TilePanel` (`CYCLE AIRLOCK` primary), `S12.3` `o2=15.46%` red vs `ctx4=100.0%`, `S12.4` driving `EXIT ROVER` primary |
| **`s8b_float_landed.py`** | **PASSED (`3/3`)** | `S8b.1` `is_zero_g_drift=True`, `S8b.2` rise `dy=+0.84m`, `S8b.3` sink `dy=-0.64m` |
| **`s9_rover_exit.py`** | **PASSED (`7/7`)** | `S9.2` `driven=5.45m`, `S9.3` `_rover_exit_latch=True`, `S9.4–S9.6` ground clicks walk (`0.57m`/`1.79m`/`1.71m`), `S9.7` body click reboards |
| **`s11_interior_seal.py`** | **PASSED (`5/5`)** | `S11.2` window center `42.4500`, `S11.3` `TankDomeBulkhead=True`, `S11.4–S11.5` yaw diff `0.0` |
| **`s6_mining_loop.py`** | **PASSED (`7/7`)** | `S6.1`–`S6.7` full mining loop (`52.8kg` extracted, `water=28.7`, `o2=17`, `h2=2.1`, `shipments=1`, `depot_water_L=25`) |

---

## 4. Screenshots

- `evidence/0.25.0/01_eva_hud.png` — EVA surface HUD with `o2_pct=15.0` (red `O2`, independent `COOLANT` at `100%`, `LOW O2` clock badge, `MissionCard`, `ChipRail`)
- `evidence/0.25.0/02_airlock_tile_panel.png` — `AIRLOCK 1` `VisorTilePanel` with `CYCLE AIRLOCK` primary tile and `< BACK`
- `evidence/0.25.0/03_driving_hud.png` — Driving HUD with `EXIT ROVER` primary chip, `CARGO 0%` 4th slot, and `LTV ROVER` world tag hidden while driving

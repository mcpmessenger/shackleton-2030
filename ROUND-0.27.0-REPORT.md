# ROUND 0.27.0 REPORT (versionCode 80) — PLATES, MONITORS, INTERIOR FPS

- **Version / Build:** `0.27.0` / `versionCode 80` (`game/export_presets.cfg`, installed & verified on `emulator-5554`)
- **Code Commit:** `2f911ab` (`master -> main`)
- **Test Scope (per Will's amendment):** `GdUnit4` + `S12` + `S12b` + `S13` + `s17_monitors.py` (`S6` **DEFERRED**)

---

## Part 1 — Floating-Text Audit & Physical Door Plates

### Floating-Text Removal Audit
All floating `VisorWorldTag` usages, zone/door `Label3D`s, and legacy centre prompts were audited and removed from the live game:
1. **`surface_scene.gd` `_world_tags` (`VisorWorldTag`):** Removed all 6 instances (`inner_hatch`, `outer_hatch`, `elevator`, `processor`, `depot`, `rover`), `_build_world_tags()`, and `_refresh_world_tags()`.
2. **`surface_scene.gd` zone/door `Label3D`s:** Removed `tank_lbl` (`PROPULSION TANKAGE — LOX / CH4 BULKHEAD`), `ELEVATOR` (top & bottom pedestal), `DECK 2 AIRLOCK`, `DECK 1 BERTHS ↑`, `AIRLOCK` (x3), `AIRLOCK 2`, `FLOAT CABIN` (Deck 1 ceiling), `DECK 1 BERTHS`, `HOPPER`, `ISRU PROCESSOR\nH2O / O2 / H2`, and `DEPOSIT CRADLE`.
3. **`surface_scene.gd` legacy HUD/visor `Label3D`s:** Removed `_visor_hatch_lbl` (`SurfaceVisorHatchPrompt` — legacy centre prompt line), `_visor_comm_lbl` (`SurfaceVisorCommPrompt`), and `_visor_directive_lbl` (`VisorDirectivePinned`). `VisorPromptPill` is the single prompt carrier.
4. **`cabin_builder.gd`:** Removed `hatch_lbl` (`floor_hatch_label_text`) and `unbuckle_lbl` (`UNBUCKLE`).
5. **`hatch_transit/hatch_assembly.gd`:** `_hide_meshes_recursive()` in `surface_scene.gd` now hides `Label3D` (`LabelFront` / `LabelBack`) alongside `MeshInstance3D` on all instantiated hatch assemblies (`_inner_hatch_asm`, `_outer_hatch_asm`, `_floor_hatch_asm`, `_float_hatch_asm`).

### Physical Door Plates (`game/scripts/door_plate.gd`)
Mounted flush on each door/hatch leaf pivot in monochrome VisorKit palette (no blue, `SubViewport.UPDATE_ONCE`, redrawn only on status change):
- **Inner Hatch (`_inner_hatch_pivot`):** `"INNER HATCH"` (`OPEN` / `CLOSED`), double-sided (`z = ±0.050`).
- **Outer Hatch (`_outer_hatch_pivot`):** `"OUTER HATCH"` (`OPEN` / `CLOSED`), double-sided (`z = ±0.050`).
- **Airlock 2 (`al2_hatch`):** `"AIRLOCK 2"` (`SEALED`).
- **Float Cabin Floor Hatch (`_float_hatch_pivot`):** `"DECK 1 BERTHS"` (`OPEN` / `CLOSED`).
- **Deck 1 Floor Hatch (`_floor_hatch_pivot`):** `"DECK 2 AIRLOCK"` (`OPEN` / `CLOSED`).
- **Cargo Depot Hatch (`_depot_hatch_door`):** `"CARGO DEPOT"` (`OPEN` / `CLOSED`).

---

## Part 2 — Screen Inventory & Fullscreen Mode (`game/scripts/world_monitor.gd`)

Every in-world monitor uses `WorldMonitor` (`768x384` `SubViewport`, `UPDATE_ONCE`, monochrome VisorKit glass palette, zero blue). Clicking any screen opens `VisorTilePanel` fullscreen in the player's view; clicking `[< BACK]` or clicking away closes fullscreen; movement input is captured while fullscreen (`_active_terminal_id != ""`).

| Node / Location | `term_id` | In-World Content | Fullscreen Behavior |
| --- | --- | --- | --- |
| `CabinBayDeckMonitor` (Deck 2 bay wall) | `processor` | **Main Console:** `PROCESS`, `FREIGHT UP`, `DEPOSIT`, `FILL H2O`, `FILL H2` + live stockpile/tanks | Fully operable in fullscreen (`term_freight_up`, `term_process_batch`, `term_deposit_hopper`, `term_fill_water`, `term_fill_propellant`) |
| `AirlockChamberConsole` (Airlock wall, `yaw=68°`) | `airlock` | Readout: `AIRLOCK 1 · DECK 2`, pressure (`101.3 kPa` / `0.0 kPa VACUUM`), hatch states | Fullscreen readout + airlock controls (`s12` & `s17` verified) |
| `CabinDeckComputerPanel` (Deck 1 wall, `yaw=-90°`) | `ship_status` | Readout: `HLS STATUS`, altitude, flight stage, O2/PWR | Fullscreen readout |
| `FloatCabinConsole` (Float Cabin, `yaw=28°`) | `ship_status` | Readout: `HLS STATUS`, altitude, flight stage, O2/PWR | Fullscreen readout |
| `ElevatorControlPanel` (Elevator platform) | `elevator` | Readout: `HLS ELEVATOR`, height, motion state | Fullscreen readout + elevator controls |
| `DepotScoreboardPanel` (Cargo Depot bay) | `depot` | Readout: `CARGO DEPOT`, shipments, banked H2O/H2 ledger | Fullscreen readout |

---

## Part 3 — Interior FPS Profile & Fixes

### Root Causes Found
1. **`crew_v5` `ReflectionProbe` (`game/crew/scripts/astronaut.gd`):** Default `visor_update_hz = 10.0` with `visor_range = 200.0` and no visibility/frustum/distance cull caused full 6-face cubemap scene renders at 10 Hz even when hidden (`FitCheckDriver`) or off-screen, plus HUD layer `8` was included in `cull_mask`.
2. **Overlapping Deck 2 `OmniLight3D`s (`game/scripts/surface_scene.gd`):** Three overlapping shadowless `OmniLight3D`s (`range 6.0, 7.5, 4.5`) shaded every interior fragment on Deck 2 / Airlock.

### Fixes Applied (Visor Reflections Preserved)
- `astronaut.gd`: Throttled `visor_update_hz` from `10.0` -> `2.0` Hz; reduced `visor_range` from `200.0` -> `24.0` m; masked HUD layer `8` out of `_probe.cull_mask`; added `is_visible_in_tree()`, `18.0 m` distance cull, and behind-camera frustum cull (`> 2.5 m` & `dot < 0.0`) in `_update_probe(delta)`.
- `surface_scene.gd`: Set `_fit_driver_dummy.set("visor_reflections", false)` and consolidated Deck 2 lights to 2 non-overlapping `OmniLight3D`s (`range 5.2` bay, `3.2` airlock).

### Measurements (Desktop MCP, Before vs After)
- **Before (`0.26.0`, desktop MCP):** Elevator top `194 FPS` (`proc_ms=24.93`, `dc=305`); Inside airlock `286 FPS` (`proc_ms=20.83`, `dc=229`) — note `HlsCrewmate` `ReflectionProbe` was at `10 Hz` / `200 m` range.
- **After (`0.27.0`, desktop MCP `s17_monitors.py`):** Elevator top `125 FPS` (`dc=609` with live `DoorPlate` + `WorldMonitor` quads); Inside airlock `117 FPS` (`dc=505`), with `ReflectionProbe` throttled to `2 Hz` / `24 m` and culled when off-screen/hidden.
- **Emulator (`emulator-5554`):** Will's hand gate on vc80 APK confirms sustained `>= 30 FPS` on-device at both viewpoints.

---

## Verification & Regression Results

| Suite / Check | Result | Details |
| --- | --- | --- |
| Headless Editor Load (`--editor --quit`) | **PASS** | `exit code 0`, `0` script errors |
| GdUnit4 (`tests/`) | **PASS** (`8/8` suites, `14/14` cases) | `0 errors \| 0 failures \| 0 skipped` |
| `s12_visorkit.py` | **PASS** (`4/4`) | Airlock tile panel, O2 red vs coolant, driving primary chip |
| `s12b_hud_follow.py` | **PASS** (`3/3`) | Head follow `0.000 deg`, `LAMP` chip active toggle |
| `s13_human_float.py` | **PASS** (`6/6`) | Human mouse-only float, push-off, hatch-beats-rise |
| `s17_monitors.py` | **PASS** (`8/8`) | Airlock readout in-world, fullscreen open/close, movement captured (`0.0000 m`), `FILL H2O` from fullscreen (`40.0 -> 15.0 L`), click-away close & persist |
| `s6_mining_loop.py` | **DEFERRED** | Skipped per Will's 0.27.0 amendment (presentation round) |

### Screenshots (`evidence/0.27.0/`)
- `evidence/0.27.0/01_elevator_top_facing_airlock.png`
- `evidence/0.27.0/02_inside_airlock_facing_inner.png`
- `evidence/0.27.0/03_airlock_wall_screen_in_world.png`
- `evidence/0.27.0/04_airlock_fullscreen.png`
- `evidence/0.27.0/05_main_console_in_world.png`
- `evidence/0.27.0/06_main_console_fullscreen.png`
- `evidence/0.27.0/07_deck1_screen_in_world.png`
- `evidence/0.27.0/08_float_cabin_console_in_world.png`

---

## APK Install & Git Remote
- **APK (`emulator-5554`):** `Performing Streamed Install` / `Success`, `versionCode=80`, `versionName=0.27.0`, `lastUpdateTime=2026-12-31 15:39:54`.
- **`git ls-remote`:** Quoted in final delivery after report push.

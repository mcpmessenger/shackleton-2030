# Shackleton 2030 — The UX Pass Report (`0.8.0`, `versionCode=31`)

## Summary
Implemented `shackleton-ux-pass-directive.md` on top of `0.7.0` (`98d6e44`):
1. **Extensible Objective Thread (`game/scripts/objective_system.gd`):** Data-driven `ObjectiveSystem` (`DEFAULT_STEPS` + `register_step()`) driving a single `OBJECTIVE — ...` line on the HUD in every mode (float cabin `CrewDisplay` + `ShipComputerUI`, `DescentScene` HUD, `SurfaceScene` HUD across Deck 1, Deck 2, Elevator, EVA Walk, and LTV Drive). Never gates gameplay; advances strictly on named completion events.
2. **Diegetic Guide Light (`ObjectiveSystem.build_guide_light()`, `56` tris):** Soft pulsing cyan chevron + translucent work-light pillar moving across the active target anchor, obeying the cross-area rule (Deck 1 marks `deck1_floor_hatch`, not the airlock behind it; Step 6 has no world marker and relies on the live scanner HUD prompt).
3. **Map is the Home Page:** Both `ShipComputerUI` (float cabin) and `CabinDeckComputerPanel` (Deck 1) open on the `MAP` view (`[UX] MAP_OPEN loc=float_cabin|cabin_deck`), showing the vertical stack with `YOU ARE HERE` and the objective deck highlighted (`★`). Float cabin map includes `DESCEND (G)` in 1 interaction (`<= 2`) and `TELEMETRY / COMMS` one tab deeper.
4. **Every Door is a Door:** Float cabin floor hatch (`HATCH — BEGIN DESCENT`) is interactive (`F` / XR `A` within `2.4 m`) and starts descent (`[UX] DESCENT_VIA hatch`), alongside `ShipComputerUI` (`[UX] DESCENT_VIA computer`).

## Objective Registry (`game/scripts/objective_system.gd`)
| # | ID | HUD Objective Text | Guide Target Anchor | Completion Event |
|---|---|---|---|---|
| 1 | `descend_to_surface` | `Descend to the surface` | `float_descent_hatch` | `descent_started` |
| 2 | `take_floor_hatch` | `Take the floor hatch down to the airlock deck` | `deck1_floor_hatch` | `deck_transit_airlock` |
| 3 | `cycle_airlock_out` | `Enter the airlock and cycle out` | `airlock_inner_door` | `airlock_cycle_out_done` |
| 4 | `ride_elevator_down` | `Board the elevator and ride it down` | `elevator_platform` | `elevator_bottom_exit` |
| 5 | `scan_shadow_ice` | `Cross into the permanent shadow and scan for ice` | `shadow_entry_point` | `prospect_scan_shadow` |
| 6 | `mark_rich_ground` | `Drop a survey marker on rich ground (60%+)` | `live_scanner_prompt` (no world marker) | `prospect_marker_rich` |

After step 6: `[UX] THREAD_COMPLETE` fires and the HUD line becomes contextual (`Prospect the shadow — mark rich ground` on surface; `Return via the elevator and airlock` in ship).

## Thread Run & Guide Target Log Excerpt (`emulator-5554`)
- **Input Method Disclosure:** Steps 1→2 (`KEYCODE_0` → `NEW GAME`, `KEYCODE_F` → `DESCENT_VIA hatch`) were driven via `adb` keyevents; Steps 2→6 (`walk`, `interact`, `teleport_walk` to lit rim/shadow boundary/sample point, `toggle_scanner`, `drop_marker`) were driven via `verify_input.json` (`surface_script`), with negative check confirming skipping straight to rover keeps `[UX] OBJECTIVE 2` waiting.
- **Log Excerpt:**
  - `[GAME] START spine=hls_cabin`
  - `[UX] OBJECTIVE 1 "Descend to the surface"` · `[UX] GUIDE target=float_descent_hatch`
  - `[UX] MAP_OPEN loc=float_cabin`
  - `[UX] DESCENT_VIA hatch`
  - `[UX] OBJECTIVE 2 "Take the floor hatch down to the airlock deck"` · `[UX] GUIDE target=deck1_floor_hatch`
  - `[UX] MAP_OPEN loc=cabin_deck`
  - `[DECK] TRANSIT from=cabin to=airlock pos=(-0.00,35.00,2.04)` → `[UX] OBJECTIVE 3 "Enter the airlock and cycle out"` · `[UX] GUIDE target=airlock_inner_door`
  - `[AIRLOCK] CYCLE_DONE dir=out dur=2.01s` → `[UX] OBJECTIVE 4 "Board the elevator and ride it down"` · `[UX] GUIDE target=elevator_platform`
  - `[EVA] ELEVATOR_EXIT end=bottom pos=(-0.00,0.30,6.35)` → `[UX] OBJECTIVE 5 "Cross into the permanent shadow and scan for ice"` · `[UX] GUIDE target=shadow_entry_point`
  - `[PROSPECT] SCAN conc=10.7 trend=RISING pos=(220.7,14.0)` → `[UX] OBJECTIVE 6 "Drop a survey marker on rich ground (60%+)"` · `[UX] GUIDE target=live_scanner_prompt`
  - `[PROSPECT] MARKER conc=92.7 pos=(268.0,18.0) count=1` → `[UX] THREAD_COMPLETE` · `[UX] GUIDE target=none`
- **Screenshots:** [UX-DESCENT.png](UX-DESCENT.png), [UX-SURFACE.png](UX-SURFACE.png) (plus [DECKS-SPAWN.png](DECKS-SPAWN.png) for Deck 1).

## Fixture Audit & Dispositions
| Space | Fixture | Disposition |
|---|---|---|
| Float Cabin | Floor hatch (`0, 0, 1.10`) | **Made functional** (`HATCH — BEGIN DESCENT`, `F`/XR `A` starts descent) |
| Float Cabin | 2 Crew seats (`seat_port`, `seat_stbd`) | **Functional** (click-to-seat) |
| Float Cabin | 20 Handrails & 3 Displays | **Functional** (grab/push-off & interactive tabs/buttons) |
| Float Cabin | Overhead axial hatch ring & locker bays | **Fixed equipment** (structural docking collar & flat panel trim; no door handles) |
| Deck 1 | Floor hatch (`0, 38, 1.50`) & `CabinDeckComputerPanel` | **Functional** (shaft transit & MAP home display) |
| Deck 1 | 2 Crew bunks & Starboard desk console | **Fixed equipment** (open bunk frames & solid console; no handles/door seams) |
| Deck 2 & Airlock | Inner/outer sliding doors, top/bottom call buttons, `CabinBayDeckMonitor` | **Functional** (2.0 s cycles, elevator summons, live deck status) |
| Deck 2 & Airlock | Starboard stowage racks, `FreightHopper`, `FreightLoadSlot` | **Fixed equipment / Daily 4-5 freight structure** (open rack shelves & sealed canisters; no door seams) |

## Triangle Budget & FPS (`emulator-5554`, stereo OpenXR)
- **New Triangles:** `56` tris (`DiegeticGuideLight`: `32`-tri 8-sided beam + `24`-tri chevron; budget `<= 3,000`).
- **FPS:** Powered Descent `55.9–61.0 FPS`; Surface/Decks `58.8–60.7 FPS` (`0` `ERROR:` lines, above `42.5 FPS` floor).

## Fences
Zero edits inside `game/orion_capsule/`, `game/mission_control/`, `game/crew/`, or `game/ltv_rover/`. DEM, date lock, Earth texture, and descent/autoland mechanics untouched.

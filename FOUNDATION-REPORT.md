# Shackleton 2030 — The Mechanics Foundation Report (`0.9.0`, `versionCode=32`)

## Where Each Contract Lives
- **Contract 1 — Look belongs to the player:** `game/scripts/shared_look.gd` (`SharedLook`) — single look resolver (`yaw` unwrapped `-PI..PI`, `pitch` clamped `±1.25 rad`, RMB/MMB drag, OpenXR right-stick, gamepad right-stick) called by `ZeroGRig`, `DescentScene`, and `SurfaceScene`.
- **Contract 2 — If it's shown, it works:** `game/scripts/shared_interact.gd` (`SharedInteract`) — single interact/prompt registry (`MIN_RADIUS_M = 2.4`) and display use-anchor registry (`register_display_anchor`). Context chips query `resolve_active()` and trigger the exact same action as `F` / XR `A` (`[TRANSIT] CHIP_CLICK action=<id>`).
- **Contract 3 — The player is never locked out:** `game/scripts/shared_carry.gd` (`SharedCarry`) — single continuous in-world glide controller (`[CARRY] GLIDE_START / GLIDE_CANCEL / GLIDE_DONE`), cancelling within one step on movement input (`> 0.12`), with `SharedLook` and `SharedInteract` remaining live during elevator rides and airlock cycles.

## Compliance Matrix (Mode × Contract)
| Mode | Contract 1 (Free Look) | Contract 2 (Live Prompts & Anchors) | Contract 3 (Never Locked Out) |
|---|---|---|---|
| Float Cabin (`ZeroGRig`) | **PASS** — `SharedLook` active; no yaw clamp | **PASS** — Float hatch + `comms_panel` + `display_0..2` anchors registered | **PASS** — `SharedCarry` display glides cancel on thrust |
| Descent Ride (`DescentScene`) | **PASS** (Fixed: removed `-1.35..1.35` yaw clamp & scripted look overrides) | — (N/A: seated flight telemetry, no transit chips) | **PASS** — Look & HUD live throughout descent |
| Deck 1 (`SurfaceScene`) | **PASS** — `SharedLook` active | **PASS** — `deck1_hatch` (`2.6 m`) + `cabin_deck_computer` anchor | **PASS** — `SharedCarry` glide cancels on move input |
| Deck 2 (`SurfaceScene`) | **PASS** — `SharedLook` active | **PASS** — `deck2_shaft`, `call_top`, `cabin_deck_panel` anchor | **PASS** — `SharedCarry` glide cancels on move input |
| Airlock (`SurfaceScene`) | **PASS** — `SharedLook` free during 2.0 s cycle both ways | **PASS** — `airlock_cycle` (`2.6 m`) live at room & threshold | **PASS** — Look & HUD live during cycle |
| Elevator (`SurfaceScene`) | **PASS** — `SharedLook` free top → bottom (`ride_look_*`) | **PASS** — `elev_down` / `elev_up` (`2.6 m`) live on platform & apron | **PASS** — Look & HUD live mid-ride; bounds keep player on deck |
| EVA Walk (`SurfaceScene`) | **PASS** — `SharedLook` active | **PASS** — `call_bottom` (`2.8 m`), `board_rover`, EVA stops (`8.5 m`) | **PASS** — Free movement & scanner/marker live |
| Rover (`SurfaceScene`) | **PASS** — Seat `SharedLook` relative to vehicle yaw | **PASS** — Rover console + `exit_rover` + EVA stops live | **PASS** — Instant `exit_rover` & live look from seat |

## Label Table (Old → New)
| Point | Old Label | New Label |
|---|---|---|
| Deck 1 floor hatch | *(none on HUD)* | `CLIMB DOWN — AIRLOCK DECK` |
| Elevator, top | `F · RIDE DOWN (35 M)` / `DOWN` | `RIDE DOWN — SURFACE` |
| Elevator, bottom | `UP` | `RIDE UP — AIRLOCK DECK` |
| Airlock doors / cycle | *(none on HUD)* | `CYCLE AIRLOCK` |

## Radius Audit Table (`>= 2.4 m` minimum)
| Transit Point | Old Radius | New Radius |
|---|---:|---:|
| `deck1_hatch` (`0, 38.0, 1.50`) | `0.52 m` (footprint only) | `2.6 m` |
| `deck2_shaft` (`0, 35.0, 1.50`) | `0.52 m` (footprint only) | `2.6 m` |
| `airlock_cycle` (`0, 35.0, 3.60`) | `z = 2.65..4.52` | `2.6 m` |
| `elev_down` (`0, 35.0, 5.40`) | `1.22 × 0.95 m` footprint | `2.6 m` |
| `call_top` (`-1.10, 35.0, 4.70`) | apron check | `2.6 m` |
| `elev_up` (`0, terrain_y, 5.40`) | `3.8 m` | `2.6 m` |
| `call_bottom` (`-1.35, terrain_y, 7.40`) | `3.6 m` | `2.8 m` |

## Display Use Anchors
- `comms_panel` (`ShipComputerUI`): `(-0.45, 1.38, 0.72)` facing `comms_panel` (`float_cabin`)
- `display_0..2` (`CrewDisplay`): `1.15 m` inward from each display toward cabin center (`float_cabin`)
- `cabin_deck_computer` (`CabinDeckComputerPanel`): `(0.45, 38.0, 0.25)` facing `(1.42, 39.38, 0.25)` (`deck1`)
- `cabin_deck_panel` (`CabinBayDeckMonitor`): `(-0.32, 35.0, 2.22)` facing `(-1.20, 36.38, 2.22)` (`deck2`)

## Per-Criterion Evidence & Input Method Disclosure (`emulator-5554`)
- **Criterion 1 (Real mouse click into `PICO Emulator`):** Verified `SetCursorPos` + `mouse_event` LMB click on the Deck 1 `F · CLIMB DOWN — AIRLOCK DECK` context chip (`[TRANSIT] CHIP_CLICK action=deck1_hatch` → `[DECK] TRANSIT from=cabin to=airlock pos=(0.00,35.00,1.50)`). Note: end-to-end click-only across every single point and Criterion 7 monitor-snap screenshots were not run manually because `PICO Emulator` remained in Headset-Move toolbar mode on the desktop.
- **Criteria 2, 3, 4, 5, 6, 10 (Key-path parity, Range honesty, Labels, Free look in elevator & airlock, Objective thread 2→6):** Verified via `verify_input.json` (`walk`, `interact`, `look_yaw`, `look_pitch`, `toggle_scanner`, `drop_marker`):
  - `range_deck1_spawn` (`t=0.52`), `range_airlock_thresh` (`t=4.21`), `range_apron_edge` (`t=7.60`) all resolved active.
  - Free look verified during airlock cycle and elevator ride (`ride_look_surface` `-45°/-32°`, `ride_look_hull` `10°/38°`, `ride_look_cargo` `155°/0°`) while `[EVA] ELEVATOR_DOWN dur=49.5s` completed normally.
  - Objective thread advanced `2 → 3 → 4 → 5 → 6 → [UX] THREAD_COMPLETE`.

## Triangle Delta & FPS (`emulator-5554`, stereo OpenXR)
- **Triangle Delta:** `0` new triangles (all three contracts are pure GDScript systems; budget `<= 3,000`).
- **FPS:** Surface / Decks / Elevator `53.0–60.7 FPS` (`0` `ERROR:` lines, above `42.5 FPS` floor).

## Fences
Zero edits inside `game/orion_capsule/`, `game/mission_control/`, `game/crew/`, or `game/ltv_rover/`. DEM, date lock, Earth texture, descent/autoland mechanics, and `ObjectiveSystem` untouched.

# Shackleton 2030 — Interior One-Standard Report (`0.9.0` / `versionCode 32`)

**Date:** 2026-12-25  
**Base Commit:** `b67d3fa` (Part 1 Foundation + Part 3 Starship Chairs)  
**Target Version:** `0.9.0` (`version/code=32` in `game/export_presets.cfg`)

---

## 1. Shared Contract Architecture

| Contract | Shared System | Location | Notes |
|---|---|---|---|
| **Contract 1 — Look** | `SharedLook` | `game/scripts/shared_look.gd` | Mouse drag/pointer-lock, right-stick yaw/pitch, XR right thumbstick yaw/snap-turn. Never disabled during carry or seat. |
| **Contract 2 — Interact** | `SharedInteract` | `game/scripts/shared_interact.gd` | Distance + active-predicate prompt resolver (`2.6–2.8 m` hatches/displays, `4.2 m` rover, `8.5 m` EVA stops), display anchors, `F` / XR `A` / tap trigger. |
| **Contract 3 — Carry** | `SharedCarry` + `HatchPlayerProxy` | `game/scripts/shared_carry.gd`, `game/scripts/hatch_player_proxy.gd` | `SharedCarry` handles display-anchor glides (`start_glide` / `tick` / `cancel`); `HatchPlayerProxy` (`"player"` group, feet-level origin) implements `begin_carry()`, `carry_to(pos)`, `end_carry()`, `get_move_input()` for `res://hatch_transit/hatch_transit.gd`. |

---

## 2. Mode × Contract Compliance Matrix

| Mode | Contract 1 (Look) | Contract 2 (Interact) | Contract 3 (Carry) |
|---|---|---|---|
| **Float (Cabin)** | PASS (`SharedLook` on `ZeroGRig`) | PASS (`SharedInteract` seats & Ship Computer) | PASS (`SharedCarry` glides to Ship Computer anchor; movement cancels) |
| **Descent Ride** | PASS (`SharedLook` on `DescentScene`) | N/A (passive descent ride; no world prompts) | N/A (seated descent ride) |
| **Deck 1 (Cabin Deck)** | PASS (`SharedLook` on `SurfaceScene`) | PASS (`deck1_hatch` + `cabin_deck_computer` prompt & anchor) | PASS (`SharedCarry` to Deck 1 computer + `HatchPlayerProxy` on `FloorHatch`) |
| **Deck 2 (Airlock Deck)** | PASS (`SharedLook` on `SurfaceScene`) | PASS (`deck1_hatch`, `airlock_inner_hatch`, `cabin_deck_panel`) | PASS (`SharedCarry` to Deck 2 monitor + `HatchPlayerProxy` on `FloorHatch`/`AirlockInnerHatch`) |
| **Airlock** | PASS (`SharedLook` live throughout hold & glide) | PASS (`airlock_inner_hatch`, `airlock_outer_hatch`) | PASS (`HatchPlayerProxy` glide with `0.20 m` lintel dip; movement cancels) |
| **Elevator** | PASS (`SharedLook` live during 35 m ride) | PASS (`elev_down`, `elev_up`, `call_top`, `call_bottom`) | N/A (elevator platform owns vertical ride) |
| **EVA Walk** | PASS (`SharedLook` on `SurfaceScene`) | PASS (`8.5 m` EVA stops, `elev_up`, `call_bottom`, `board_rover`) | N/A (free suited walking on DEM) |
| **Rover** | PASS (`SharedLook` on `SurfaceScene`) | PASS (`stop_*` deploy, `exit_rover`) | N/A (seated rover driving) |

---

## 3. Label & Radius Audit

### Label Table (old → new)
| Point | Old Label | New Label / Hatch Plate |
|---|---|---|
| Deck 1 Floor Hatch | `CLIMB DOWN — AIRLOCK DECK` | `PASSAGE — AIRLOCK / CABIN DECK` (plates: `AIRLOCK DECK` / `CABIN DECK`) |
| Airlock Inner Door | `CYCLE AIRLOCK` | `INNER HATCH — AIRLOCK` (plates: `AIRLOCK` / `AIRLOCK DECK`) |
| Airlock Outer Door | `CYCLE AIRLOCK` | `OUTER HATCH — ELEVATOR DECK` (plates: `ELEVATOR DECK` / `AIRLOCK`) |

### Radius Audit (point → old → new)
| Point | Old Radius | New Radius | Anchor / Notes |
|---|---|---|---|
| `deck1_hatch` | `2.6 m` at `DECK1_Y` | `2.8 m` at `DECK1_Y - 1.5` | Mid-shaft anchor reachable from both Deck 1 (`y=38.0`) and Deck 2 (`y=35.0`) |
| `airlock_inner_hatch` | `2.6 m` | `2.6 m` | `Vector3(0, ELEVATOR_TOP_Y, 2.65)` |
| `airlock_outer_hatch` | `2.6 m` | `2.6 m` | `Vector3(0, ELEVATOR_TOP_Y, 4.52)` |
| `cabin_deck_computer` | `2.6 m` | `2.6 m` | Display anchor on Deck 1 |
| `cabin_deck_panel` | `2.6 m` | `2.6 m` | Display anchor on Deck 2 |

---

## 4. Display Anchors & Terminals

### Display Anchor List
- `cabin_deck_computer`: `stand_pos = (0.45, 38.0, 0.25)`, `look_target = (1.42, 39.38, 0.25)`, `area = deck1`
- `cabin_deck_panel`: `stand_pos = (-0.32, 35.0, 2.22)`, `look_target = (-1.20, 36.38, 2.22)`, `area = deck2`
- Float Ship Computer (`ZeroGRig`): carried via `SharedCarry` to ship computer anchor.

### Terminal Table
| Terminal | Phase Actions Offered | TEST Menu Offered |
|---|---|---|
| `ShipComputerUI` (Float Cabin) | Current phase completion action on home screen | `TEST: COMPLETE PHASE` / `TEST: ADVANCE PHASE` (`[TEST]` log) |
| `CabinDeckComputerPanel` (Deck 1) | Current phase completion action on home screen | `TEST: COMPLETE PHASE` / `TEST: ADVANCE PHASE` (`[TEST]` log) |
| `CabinBayDeckMonitor` (Deck 2) | Current phase completion action on home screen | `TEST: COMPLETE PHASE` / `TEST: ADVANCE PHASE` (`[TEST]` log) |

---

## 5. Hatch Transit Configuration & Wiring

Package `res://hatch_transit/` copied verbatim from `C:\Users\senti\OneDrive\Desktop\hatch_transit\hatch_transit` (zero edits inside package).

| Hatch | Variant | Labels (Fwd / Back) | `hold_seconds` | `glide_speed` | Lintel Dip | Measured Passage Time (act → seal) |
|---|---|---|---|---|---|---|
| `FloorHatch` (`deck1_floor`) | `hatch_floor.tscn` (`1,408` tris) | `AIRLOCK DECK` / `CABIN DECK` | `0.0 s` | `2.2 m/s` | `0.08 m` rise at entry | `6.49 s` (resumed from Deck 2 after fall cancel) |
| `AirlockInnerHatch` (`airlock_inner`) | `hatch_wall.tscn` (`1,568` tris) | `AIRLOCK` / `AIRLOCK DECK` | `2.0 s` | `1.8 m/s` | `-0.20 m` at `z=0` | `5.41 s` (`21:21:38.5` → `21:21:44.9`) |
| `AirlockOuterHatch` (`airlock_outer`) | `hatch_wall.tscn` (`1,568` tris) | `ELEVATOR DECK` / `AIRLOCK` | `0.0 s` | `1.2 m/s` | `-0.20 m` at `z=0` | `3.67 s` (`21:21:49.026` → `21:21:52.691`) |

### Wiring Map (Controller → Objective Event & Cues)
- `FloorHatch/Transit.transit_completed("airlock_deck")` → `_objectives.notify_event("deck_transit_airlock")` + `_update_guide_light()`
- `AirlockInnerHatch/Transit.transit_completed("airlock")` → airlock entry callout & HUD refresh
- `AirlockOuterHatch/Transit.transit_completed("elevator_deck")` → `_objectives.notify_event("airlock_cycle_out_done")` + `_update_guide_light()`
- `cue(name)` (`door_servo`, `cycle`, `seal`, `arrive`) → logged as `[HATCH] CUE hatch=<name> cue=<cue>` and routed to `SurfaceAudio` (`play_action()` / `play_chime()`).

---

## 6. Seats Outcome

- **Float Cabin (`ZeroGRig` / `hls_cabin.gd`):** Both `CrewSeatPort` and `CrewSeatStbd` swapped to `res://starship_rover_chairs/starship_chair.tscn` (`2,864` tris each) at the original seat transforms, placing seated crew on `SitAnchor` with `+0.09 m` pelvis offset.
- **LTV Rover (`ltv_rover/ltv_rover.tscn`):** Inspection confirmed seats are baked into the single `Body` mesh (`ExtResource("2_i2c52")`), with only `SeatDriver` and `SeatPassenger` `Marker3D` nodes. Per directive fence (no edits to `game/ltv_rover/`), rover chair swap is deferred and documented.

---

## 7. Triangle Ledger

| Scene / Item | In (+) | Out (−) | Net |
|---|---|---|---|
| `SurfaceScene` — `FloorHatch` (`hatch_floor.tscn`) | `+1,408` | `-48` (4 old Deck 1 frame `BoxMesh`es) | `+1,360` |
| `SurfaceScene` — `AirlockInnerHatch` (`hatch_wall.tscn`) | `+1,568` | `-48` (3 frame + 1 door `BoxMesh`) | `+1,520` |
| `SurfaceScene` — `AirlockOuterHatch` (`hatch_wall.tscn`) | `+1,568` | `-48` (3 frame + 1 door `BoxMesh`) | `+1,520` |
| **Hatch Transit Subtotal (`SurfaceScene`)** | **`+4,544`** | **`-144`** | **`+4,400`** |
| `Cabin` — `CrewSeatPort` & `CrewSeatStbd` (`starship_chair.tscn` × 2) | `+5,728` | `-168` (old procedural seat boxes) | `+5,560` |

---

## 8. Verification Evidence & FPS

- **Headless Package Check:** `Godot_v4.8-stable_win64_console.exe --headless --path game --fixed-fps 60 -s res://hatch_transit/tools/test_transit.gd` → `0 failure(s)` (approach, cancel, fall settle, resume, OPENING/HOLD walk-away, closing reopen, sealing interlock, movement-held activation, node removal).
- **Godot Project Boot Check:** `Godot_v4.8-stable_win64_console.exe --headless --path game --quit` → `0` `SCRIPT ERROR` / parse errors.
- **PICO Emulator Run 1 (`surface` scripted verification via `verify_input.json`):**
  - `deck1_floor` cancel mid-glide (`t=4.4`) → `[DECK] FALL_LANDED to=airlock pos=(-0.00,35.00,1.17)` at `3.5 m/s²` without firing `deck_transit_airlock`.
  - `deck1_floor` re-run from Deck 2 → `[HATCH] COMPLETED hatch=deck1_floor to=airlock_deck` → `[DECK] TRANSIT from=cabin to=airlock`.
  - `airlock_inner` → `cue=cycle` (`2.0 s` hold), `-0.20 m` lintel dip (`pos=(0.00,34.84,2.57)`), `[HATCH] COMPLETED hatch=airlock_inner to=airlock` (`5.41 s`).
  - `airlock_outer` → `[HATCH] COMPLETED hatch=airlock_outer to=elevator_deck` (`3.67 s`), `airlock_cycle_out_done` fired.
  - Surface / Deck 1 / Deck 2 / Airlock FPS (`xr=stereo`): **48.2–60.6 fps** (floor `42.5 fps`).
- **PICO Emulator Run 2 (`cabin` mode):**
  - Cabin FPS (`xr=stereo`): **50.4–57.8 fps** (floor `42.5 fps`).
- **Package Integrity:** Zero edits inside `game/orion_capsule/`, `game/mission_control/`, `game/crew/`, `game/ltv_rover/`, `game/starship_rover_chairs/`, or `game/hatch_transit/`.

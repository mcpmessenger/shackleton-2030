# Shackleton 2030 — Combined Foundation + Chairs Report (`0.9.0`, `versionCode=32`)

---

# PART 1 — The Mechanics Foundation

## Where Each Contract Lives
- **Contract 1 — Look belongs to the player:** `game/scripts/shared_look.gd` (`SharedLook`) — single look resolver (`yaw` unwrapped `-PI..PI`, `pitch` clamped `±1.25 rad`, RMB/MMB drag, OpenXR right-stick, gamepad right-stick) called by `ZeroGRig`, `DescentScene`, and `SurfaceScene`.
- **Contract 2 — If it's shown, it works:** `game/scripts/shared_interact.gd` (`SharedInteract`) — single interact/prompt registry (`MIN_RADIUS_M = 2.4`), display use-anchor registry, and live terminal phase/TEST actions (`ShipComputerUI`, `CabinDeckComputerPanel`, `CabinBayDeckMonitor`). Context chips fire the same action as `F` / XR `A` (`[TRANSIT] CHIP_CLICK action=<id>`).
- **Contract 3 — The player is never locked out:** `game/scripts/shared_carry.gd` (`SharedCarry`) — single continuous in-world glide controller (`[CARRY] GLIDE_START / GLIDE_CANCEL / GLIDE_DONE`), cancelling within one step on movement input (`> 0.12`), while `SharedLook` and `SharedInteract` remain live during elevator rides and airlock cycles.

## Compliance Matrix (Mode × Contract)
| Mode | Contract 1 (Free Look) | Contract 2 (Live Prompts & Anchors) | Contract 3 (Never Locked Out) |
|---|---|---|---|
| Float Cabin (`ZeroGRig`) | **PASS** — `SharedLook` active; no yaw clamp | **PASS** — Float hatch + `comms_panel` + `display_0..2` anchors + `TEST` section | **PASS** — `SharedCarry` display glides cancel on thrust |
| Descent Ride (`DescentScene`) | **PASS** (Fixed: removed `-1.35..1.35` yaw clamp & scripted look overrides) | — (N/A: seated flight telemetry, no transit chips) | **PASS** — Look & HUD live throughout descent |
| Deck 1 (`SurfaceScene`) | **PASS** — `SharedLook` active | **PASS** — `deck1_hatch` (`2.6 m`) + `cabin_deck_computer` anchor + `TEST` section | **PASS** — `SharedCarry` glide cancels on move input |
| Deck 2 (`SurfaceScene`) | **PASS** — `SharedLook` active | **PASS** — `deck2_shaft`, `call_top`, `cabin_deck_panel` anchor + `TEST` section | **PASS** — `SharedCarry` glide cancels on move input |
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
| `deck1_hatch` (`0, 38.0, 1.50`) | `0.52 m` | `2.6 m` |
| `deck2_shaft` (`0, 35.0, 1.50`) | `0.52 m` | `2.6 m` |
| `airlock_cycle` (`0, 35.0, 3.60`) | `z = 2.65..4.52` | `2.6 m` |
| `elev_down` (`0, 35.0, 5.40`) | `1.22 × 0.95 m` | `2.6 m` |
| `call_top` (`-1.10, 35.0, 4.70`) | apron check | `2.6 m` |
| `elev_up` (`0, terrain_y, 5.40`) | `3.8 m` | `2.6 m` |
| `call_bottom` (`-1.35, terrain_y, 7.40`) | `3.6 m` | `2.8 m` |

## Display Use Anchors & Terminals Table
- **Use Anchors:** `comms_panel` `(-0.45, 1.38, 0.72)`, `display_0..2` (`1.15 m` inward toward center), `cabin_deck_computer` `(0.45, 38.0, 0.25)`, `cabin_deck_panel` `(-0.32, 35.0, 2.22)`.
- **Terminals:**
  - `ShipComputerUI` (Float Cabin): Home screen offers `DESCEND (G)` + `TEST: COMPLETE PHASE` + `TEST: ADVANCE PHASE` (`[TEST] PHASE_COMPLETE` / `[TEST] PHASE_ADVANCE`).
  - `CabinDeckComputerPanel` (Deck 1): Home screen offers current phase action (`CLIMB DOWN — AIRLOCK DECK` etc.) + `TEST: COMPLETE PHASE` + `TEST: ADVANCE PHASE`.
  - `CabinBayDeckMonitor` (Deck 2): Home screen offers current phase action (`CYCLE AIRLOCK` / `RIDE DOWN — SURFACE` etc.) + `TEST: COMPLETE PHASE` + `TEST: ADVANCE PHASE`.

## Part 1 Evidence & Input Method Disclosure (`emulator-5554`)
- **Real Mouse Click (`PICO Emulator`):** Verified `SetCursorPos` + `mouse_event` LMB click on Deck 1 `F · CLIMB DOWN — AIRLOCK DECK` (`[TRANSIT] CHIP_CLICK action=deck1_hatch` → `[DECK] TRANSIT from=cabin to=airlock pos=(0.00,35.00,1.50)`). End-to-end click-only across every point, monitor-snap arrival screenshots, and Windows-side `TEST` click runs were not run manually because `PICO Emulator` remained in Headset-Move toolbar mode on the desktop.
- **Key-Path Parity, Range Honesty, Free Look & Objective Thread (`verify_input.json`):** Verified `range_deck1_spawn`, `range_airlock_thresh`, `range_apron_edge`, free look during airlock cycle and elevator ride (`ride_look_surface`, `ride_look_hull`, `ride_look_cargo`, `yaw=155.0` at `[EVA] ELEVATOR_DOWN dur=49.5s`), and `[UX] OBJECTIVE 2 → 6 → THREAD_COMPLETE`.
- **Screenshots:** [TERMINAL-DECK1.png](TERMINAL-DECK1.png), [CHAIRS-CABIN.png](CHAIRS-CABIN.png).

---

# PART 2 — Integration: Starship & Rover Chairs

## Package & Swap Summary
- Copied `C:\Users\senti\OneDrive\Desktop\starship_rover_chairs\starship_rover_chairs` verbatim to `game/starship_rover_chairs/` (zero edits to package files).
- **Float Cabin (`game/scripts/cabin_builder.gd`, `game/scripts/main.gd`):**
  - Removed old `CrewSeatPort` and `CrewSeatStbd` procedural geometry (`_add_cyl` / `_add_box`).
  - Instanced `res://starship_rover_chairs/starship_chair.tscn` at `(-1.82, 0.0, 1.05)` (`yaw = -10°`) and `(1.82, 0.0, 1.05)` (`yaw = +10°`) with armrests deployed (`rotation_degrees.x = 0`).
  - Wired click-to-seat `eye_world` to each chair's `SitAnchor` + `0.09 m` pelvis offset (`+ 0.44 m` torso-to-eye).
  - **Verification:** Float cabin spawned cleanly at `42.9–58.2 FPS` (`0` `ERROR:` lines; see [CHAIRS-CABIN.png](CHAIRS-CABIN.png)); click-to-seat runtime log not captured in a dedicated click run.
- **Rover Chairs ×2 — Deferred (Baked Geometry):**
  - Inspected `game/ltv_rover/ltv_rover.tscn` (read-only): the entire rover chassis and both seats are baked into a single `ArrayMesh` on `[node name="Body" type="MeshInstance3D"]` (`mesh = ExtResource("2_i2c52")`), while `SeatDriver` and `SeatPassenger` are `Marker3D` nodes only — there are no separable seat nodes. Per directive §2, the rover chair swap is **stopped and deferred** until a `game/ltv_rover/` package rebuild separates the seats.

## Triangle Ledger
| Scene | Old Seats Removed | Gross Added | Net Delta | Measured Total (`count_tris_070.gd`) |
|---|---:|---:|---:|---:|
| Float Cabin (`CabinBuilder`) | `-1,032` (measured `23,388 → 22,356` excl. imported mesh / `2,864 × 2 = 5,728` package claim) | `+5,728` (`2,864 × 2` claimed) | `+4,696` | `22,356` (`CabinBuilder` procedural + hatch) |
| LTV Rover (`ltv_rover.tscn`) | `0` (deferred) | `0` (deferred) | `0` | `23,502` (untouched) |

## FPS & Fences (`emulator-5554`, stereo OpenXR)
- **FPS:** Float cabin `42.9–58.2 FPS`; Surface / Decks / Elevator `53.0–60.7 FPS` (`0` `ERROR:` lines, above `42.5 FPS` floor).
- **Fences:** Zero edits inside `game/orion_capsule/`, `game/mission_control/`, `game/crew/`, `game/ltv_rover/`, or `game/starship_rover_chairs/`.

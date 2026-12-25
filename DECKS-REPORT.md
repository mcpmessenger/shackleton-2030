# Shackleton 2030 — The Decks Report (`0.7.0`, `versionCode=30`)

## Summary
Implemented `shackleton-decks-build-directive.md` on top of `0.6.3` (`7b9ed2a`):
- **Deck 2 — Airlock Deck (`y = 35.0 m`, existing):** Preserved the entire airlock room (`z = 2.70..4.52`), animated doors, `2.0 s` cycles, outer deck apron, `FreightHopper`, `FreightLoadSlot`, call buttons at both ends, and elevator platform (`z = 5.4`) untouched. Split the overhead brow around the shaft opening (`x = ±0.56`, `z = 0.85..2.15`), added starboard stowage racks in the staging area, and added `DECK 2 — AIRLOCK`, `DECK 1 — CABIN ↑`, and `ELEVATOR →` signage.
- **Deck 1 — Cabin Deck (`y = 38.0 m`, new):** Built inside the existing `r = 4.5 m` HLS cylindrical hull (`x = -1.60..+1.60`, `z = -1.20..+2.60`, max corner radius `3.05 m < 4.5 m`; hull exterior untouched) with CabinBuilder-matched materials: 2 crew bunks, starboard desk/console + `CabinDeckComputerPanel`, overhead hatch light bar, `DECK 1 — CABIN` sign, and an emissive cyan floor hatch frame signed `AIRLOCK DECK ↓`. Surface mode spawns at `CABIN_DECK_SPAWN (0.0, 38.0, -0.45)` facing the lit hatch.
- **Physical Both-Ways Shaft (`y = 35.0..38.0 m`):** Added shaft collar walls and 7 ladder rungs (`HlsShaftLadder`). Walking into the shaft on Deck 1 descends smoothly to Deck 2 (`[DECK] TRANSIT from=cabin to=airlock`); entering the shaft and moving on Deck 2 climbs smoothly back to Deck 1 (`[DECK] TRANSIT from=airlock to=cabin`).
- **Float Cabin Continuity (`game/scripts/cabin_builder.gd`):** Added a visual floor hatch fixture (`+60` tris) signed `AIRLOCK — ACCESS AFTER LANDING` at `(0.0, 0.011, 1.10)`.

## Spawn Frame & Roundtrip Evidence (`emulator-5554`)
- **Spawn Frame:** [DECKS-SPAWN.png](DECKS-SPAWN.png) — captured untouched at spawn (`38.0 M`, `DECK 1 · CABIN`), showing the lit cyan floor hatch, ladder rails, `AIRLOCK DECK ↓` sign, `DECK 1 — CABIN` bulkhead sign, bunks, and desk.
- **Roundtrip Log Excerpt:**
  - `[EVA] CALLOUT key=cabin_deck_wake text="Unit OPT-SHK-01 awake on Deck 1 — Cabin Deck. Follow the lit floor hatch down to the airlock deck."`
  - `[DECK] TRANSIT from=cabin to=airlock pos=(-0.00,35.00,2.04)`
  - `[AIRLOCK] CYCLE_START dir=out dur=2.0s` → `[AIRLOCK] CYCLE_DONE dir=out dur=2.01s`
  - `[EVA] ELEVATOR_BOARD end=top pos=(-0.00,35.00,4.45)` → `[EVA] ELEVATOR_DOWN dur=49.5s`
  - `[EVA] ELEVATOR_CALL end=top elev_y=0.3` → `[EVA] ELEVATOR_ARRIVED end=top`
  - `[EVA] ELEVATOR_CALL end=bottom elev_y=35.0` → `[EVA] ELEVATOR_ARRIVED end=bottom`
  - `[EVA] ELEVATOR_BOARD end=bottom pos=(-0.00,0.35,6.35)` → `[EVA] ELEVATOR_UP dur=49.5s`
  - `[AIRLOCK] CYCLE_START dir=in dur=2.0s` → `[AIRLOCK] CYCLE_DONE dir=in dur=2.00s`
  - `[DECK] TRANSIT from=airlock to=cabin pos=(0.00,38.00,0.96)`
  - `[EVA] RESPAWN anchor=airlock reason=script pos=(0.00,35.00,1.75)`
- **Note on input:** Because `PICO Emulator` on the desktop remained in Headset-Move toolbar mode, the roundtrip above was driven via `verify_input.json` (`walk`/`interact`/`call_elevator`), with zero teleports.

## Per-Part Triangle Table & FPS (`emulator-5554`, stereo OpenXR)
| Part | Tris (Before) | Tris (After) | Net New Tris |
|---|---:|---:|---:|
| `HlsCabinDeck` (Deck 1 room, bunks, desk, hatch frame, collar, display) | 0 | 338 | +338 |
| `HlsShaftLadder` (2 rails + 7 rungs) | 0 | 324 | +324 |
| `HlsAirlockDeck` (Deck 2 stowage racks + split brow) | 386 | 482 | +96 |
| `CabinBuilder` (visual floor hatch fixture) | 23,328 | 23,388 | +60 |
| **Total New Triangles** | — | — | **+818** (`<= 12,000`) |

- **Steady-State FPS:** Deck 1 / Deck 2 / Surface `59.3–60.4 FPS` (`0` `ERROR:` lines, well above `42.5 FPS` floor and matching `0.6.3`'s `58.1–60.5 FPS`).

## Fences
Zero edits inside `game/orion_capsule/`, `game/mission_control/`, `game/crew/`, or `game/ltv_rover/`. Hull exterior, DEM, date lock, Earth texture, and descent/autoland untouched.

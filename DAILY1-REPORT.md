# Shackleton 2030 — Daily 1 Report (`0.6.1`, `versionCode=27`)

## Summary
Implemented `shackleton-daily1-start-in-the-starship-directive.md` on top of Daily 0 (`0.6.0`, `d419e6f`):
- **Part A — Mission Select Re-Point:** `NEW GAME` (button `0` / `KEY_0`) now launches the active **HLS Cabin → Descent → Surface** spine directly (`[GAME] START spine=hls_cabin`) without loading Orion or Mission Control. Mission Control (`1`), Beat 4 Orion Ride (`4`), and Beat 5 TLI/Coast/Transfer (`5`) remain clearly labelled `(PROLOGUE / PARKED)` entries and log `[GAME] START parked=<id>`. Added `[BEGIN DESCENT (G)]` on `ShipComputerUI` for seamless `cabin → descent → surface` progression.
- **Part B — Walkable Airlock & Call Buttons at Both Ends:** Replaced the dead-end airlock hatch with a continuous walkable upper-deck chain (`HLS Cabin Bay z=0.85..2.65` → `AirlockInnerDoor z=2.65` → `Airlock Room z=2.70..4.52` → `AirlockOuterDoor z=4.52` → `Outer Deck Apron & Elevator Platform z=5.4`) supporting both outbound and inbound traversal with a `2.0 s` pressure-equalizing cycle, animated doors, and cycle beacon. Added call buttons at both ends (upper deck port stanchion & bottom surface pedestal) that summon the platform visibly from the opposite end, plus freight path structure only (`FreightLoadSlot` on the elevator platform and `FreightHopper` on the airlock deck).

## Mission Select Map (`game/scripts/mission_select.gd`, `game/scripts/main.gd`)
| Button / Key | Label | Target | Log Line |
|---|---|---|---|
| `0` (`new_game`) | `0  ·  NEW GAME  ·  HLS SHACKLETON  (CABIN → DESCENT → SURFACE)` | `cabin` (`full_run=true`) | `[GAME] START spine=hls_cabin` |
| `1` (`mission_control`) | `1  ·  MISSION CONTROL  (PROLOGUE / PARKED)` | `mission_control` | `[GAME] START parked=mission_control` |
| `4` (`beat4`) | `4  ·  ORION RIDE  (PROLOGUE / PARKED)` | `beat4` | `[GAME] START parked=beat4` |
| `5` (`beat5`) | `5  ·  TLI, COAST & TRANSFER  (PROLOGUE / PARKED)` | `beat5` | `[GAME] START parked=beat5` |
| `6` (`cabin`) | `6  ·  HLS CABIN  (DIRECT)` | `cabin` | `[W2] ENTER_MODE mode=cabin` |
| `7` (`descent`) | `7  ·  POWERED DESCENT  (1,000 M → SHACKLETON RIM)` | `descent` | `[W2] ENTER_MODE mode=descent` |
| `8` (`surface`) | `8  ·  SURFACE / EVA  (AIRLOCK → ROVER)` | `surface` | `[W2] ENTER_MODE mode=surface` |

## Airlock Cycle & Call-Button Verification (`emulator-5554`)
- **Outbound:** Spawn at `CABIN_BAY_POS (0.00, 35.00, 1.75)` → walked into airlock (`[EVA] AIRLOCK_ENTERED pos=(-0.00,35.00,2.66)`) → `[AIRLOCK] CYCLE_START dir=out dur=2.0s` → `[AIRLOCK] CYCLE_DONE dir=out dur=2.01s` → `[EVA] ELEVATOR_BOARD end=top` → `[EVA] ELEVATOR_DOWN dur=49.5s` → `[EVA] ELEVATOR_EXIT end=bottom` → `[EVA] SURFACE_START`.
- **Call Buttons (Both Ends):**
  - `[EVA] ELEVATOR_CALL end=top elev_y=0.3` → `[EVA] ELEVATOR_ARRIVED end=top`
  - `[EVA] ELEVATOR_CALL end=bottom elev_y=35.0` → `[EVA] ELEVATOR_ARRIVED end=bottom`
- **Inbound:** `[EVA] ELEVATOR_BOARD end=bottom` → `[EVA] ELEVATOR_UP dur=49.7s` → `[EVA] ELEVATOR_EXIT end=top` → `[AIRLOCK] CYCLE_START dir=in dur=2.0s` → `[AIRLOCK] CYCLE_DONE dir=in dur=2.00s` → `[EVA] CABIN_ENTERED pos=(0.00,35.00,2.64)` → `[EVA] PROBE tag=roundtrip_complete`.

## Triangle Counts & Performance (`emulator-5554`, stereo OpenXR)
- **HLS Cabin (`CabinBuilder`):** `23,328` tris before & after (unchanged).
- **Daily 1 Additions:** `HlsAirlockDeck` (`288` tris total incl. `96`-tri `FreightHopper`, vs. `72` tris prior = `+216` net new) + `ElevatorBottomCallPedestal` (`36` tris) + `FreightLoadSlot` (`36` tris) = **`+288` net new tris** (budget: `<= 8,000`).
- **Crew (`astronaut.tscn`):** `24,626` tris untouched; **LTV Rover:** `23,502` tris untouched.
- **Steady-State FPS:**
  - HLS Cabin (`t=4..10 s`): `46.8 FPS` avg (`>= 42.5 FPS` floor, within `5 FPS` of Daily 0's `50.97`).
  - Powered Descent (`t=2..4 s`): `59.9 FPS` avg.
  - Surface / Airlock (`t=3..44 s`): `58.2 FPS` avg (`51.5–60.5 FPS`, within `1.4 FPS` of Daily 0's `59.61`).
  - Parked entries (`mission_control`, `beat4`, `beat5`): all loaded with `0` `ERROR:` lines.

## Fences
Zero edits inside `game/orion_capsule/`, `game/mission_control/`, `game/crew/`, or `game/ltv_rover/`.

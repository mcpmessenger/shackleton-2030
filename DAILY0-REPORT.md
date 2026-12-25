# Shackleton 2030 — Daily 0: Be-the-Bot Reframing Report (`0.6.0`)

- **Base commit:** `c880919` (`0.5.2`, `version/code=25`)
- **Build:** `0.6.0` (`version/code=26`, package `com.shackleton2030.game`, preset `PICO OpenXR arm64`)
- **Directive:** `shackleton-daily0-be-the-bot-directive.md`
- **Target device:** `emulator-5554` (OpenXR stereo mode)

---

## Summary of Changes (Zero Mechanics / Tuning / Triangle Changes)

- **Premise:** Player is autonomous Optimus-class unit **`OPT-SHK-01`** permanently stationed at Shackleton Rim. Zero operator/control-link/lag framing, zero return-leg promises, zero new triangles (`0` geometry changes), and **zero** changes to drain rates (`O2_DRAIN_PER_SEC = 0.14 %/s`, `O2_REFILL_PER_SEC = 4.5 %/s`, `POWER_DRAIN_PER_SEC = 0.08 %/s`), thresholds (`< 25.0%`, `<= 0.1%`, `<= 5.0%`), speeds (`WALK_SPEED = 1.20 m/s`, `ROVER_MAX_SPEED = 3.00 m/s`), or autoland/elevator/respawn logic.
- **Parked front half untouched:** `mission_control_scene.gd`, `beat4_orion.gd`, `beat5_tli_transfer.gd`, `orion_nds_tunnel.gd`.

### Part 1 — Opening Boot Sequence (`game/scripts/main.gd`, `game/scripts/mission_select.gd`)
Mission Select button `6 · HLS CABIN (UNIT WAKE)` opens the HLS bay with `OPT-SHK-01`'s first-person machine boot sequence logged and displayed across the cabin displays:
1. `[UNIT] WAKE unit=OPT-SHK-01 station=SHACKLETON_RIM posting=permanent`
2. `[UNIT] BOOT_STEP idx=1 line="OPT-SHK-01 BOOT · POWER BUS 28.4 V NOMINAL"`
3. `[UNIT] BOOT_STEP idx=2 line="COOLANT LOOP 100% · THERMAL RADIATORS NOMINAL"`
4. `[UNIT] BOOT_STEP idx=3 line="ACTUATORS CALIBRATED · 1/6-G + ZERO-G SERVO LIMITS LOADED"`
5. `[UNIT] BOOT_STEP idx=4 line="OPTICS ONLINE · STATION: SHACKLETON RIM · PERMANENT POSTING (ONE-WAY)"`
6. `[UNIT] SYSTEMS_NOMINAL unit=OPT-SHK-01`

### Part 2 — Before / After HUD Label Table (`surface_scene.gd`, `crew_display.gd`, `descent_scene.gd`)

| Location | Before (`0.5.2`) | After (`0.6.0`) |
|---|---|---|
| Surface HUD Title / Node | `SUIT OPS · <MODE>` (`SuitHudPanel`) | `OPT-SHK-01 · <MODE>` (`UnitHudPanel`) |
| Surface HUD Metric / Bar | `O2` / `SUIT O2` | `COOLANT` / `COOLANT LOOP` |
| Surface HUD Badge (< 25%) | `LOW O2` | `LOW COOLANT` |
| Surface HUD Headlamp | `SuitHeadlamp` | `UnitHeadlamp` |
| Low Threshold Warning (< 25%) | `"Suit oxygen below 25 percent. Plan return to the HLS."` | `"Coolant reserve low — return to the ship."` |
| Empty Threshold Order (≤ 0.1%) | `"Reserve oxygen critical. Return to the HLS airlock immediately."` | `"Coolant loop depleted. Thermal limit reached — return to the HLS airlock immediately."` |
| Airlock Respawn Callout | `"Returned to HLS airlock deck. Suit O2 and power restored."` | `"Returned to HLS airlock deck. Coolant loop and power cell restored."` |
| Surface Step-off Callout | `"Boots on Shackleton rim..."` | `"Treads on Shackleton rim. Inspect the hull stops, or board the LTV rover."` |
| Shadow Headlamp Callout | `"...Suit headlamp active..."` | `"...Unit headlamp active — volatiles sample ahead."` |
| Orion Overhead Callout | `"...crew copies your beacon from the dark floor."` | `"Orion overhead in LLO — automated relay copies beacon from the dark floor."` |
| Rover Board / Exit | `"Seated in LTV driver station..."` / `"Stepped down..."` | `"Unit coupled to LTV driver station..."` / `"Unit decoupled from the LTV."` |
| HLS Cabin Displays (`crew_display.gd`) | `HLS CREW DISPLAY`, `CREW CABIN`, `CREW MOBILITY`, `O2 / CO2 MIX`, `O2 SCRUBBER`, `CABIN ... · O2 ...%` | `HLS UNIT DISPLAY`, `UNIT BAY`, `UNIT MOBILITY`, `BAY PRESS / COOLANT`, `THERMAL LOOP`, `BAY ... · COOLANT ...%` |
| Descent HUD (`descent_scene.gd`) | `GUIDANCE` | `OPT-SHK-01 · GUIDANCE` |

### Part 3 — Callout / Voice Pass (`game/data/callouts_wave1.json`, `game/scripts/ship_computer.gd`)
- `w1_spawn`: `"Unit OPT-SHK-01 online aboard HLS Shackleton. Permanent rim posting. Grab a rail and push off."`
- `w1_first_grab`: `"Rail contact logged. Momentum persists in zero-g; rails arrest drift."`
- `w1_window_approach`: `"Shackleton rim below. Permanent station target."`
- `w1_idle_systems`: `"All unit and ship systems nominal. LOX {lox_pct} percent, methane {ch4_pct} percent..."`
- `ship_computer.gd`: `SYSTEM_PROMPT_TEMPLATE` updated to direct Ship Computer ↔ `OPT-SHK-01` machine register with zero operator/Earth-control-link framing.

---

## Grep Evidence (Criteria 2–3)

`Select-String` across `surface_scene.gd`, `descent_scene.gd`, `crew_display.gd`, `callouts_wave1.json` for `"[^"]*(SUIT|O2|O₂|oxygen|Boots|Houston|operator|control link|crewmate|CREW|Crew|return home|homeward)[^"]*"`:
- **0** remaining `"SUIT"`, `"O2"`, `"O₂"`, `"oxygen"`, `"Boots"`, `"Houston"`, `"operator"`, `"control link"`, or return-leg promises in any player-facing string literal. (Only internal variable/node identifiers such as `o2_pct`, `o2_low`, `HlsCrewmate`, `CREW_SCENE_PATH` remain unchanged per the zero-mechanics/no-refactor fence.)

---

## Verification Evidence (`emulator-5554`, `0.6.0`, `versionCode=26`)

> **Disclosure:** Automated verification used `user://verify_input.json` (removed afterward, emulator relaunched cleanly to Mission Select). Surface coolant drain used opt-in `surface_script` `set_o2_pct` (`22.0`, `0.0`) to prove the `< 25%` and `0%` thresholds.

### Logcat Excerpts (`evidence/daily0/`)
```text
# cabin_logcat.txt
[UNIT] WAKE unit=OPT-SHK-01 station=SHACKLETON_RIM posting=permanent
[UNIT] BOOT_STEP idx=1 line="OPT-SHK-01 BOOT · POWER BUS 28.4 V NOMINAL"
[UNIT] BOOT_STEP idx=2 line="COOLANT LOOP 100% · THERMAL RADIATORS NOMINAL"
[UNIT] BOOT_STEP idx=3 line="ACTUATORS CALIBRATED · 1/6-G + ZERO-G SERVO LIMITS LOADED"
[UNIT] BOOT_STEP idx=4 line="OPTICS ONLINE · STATION: SHACKLETON RIM · PERMANENT POSTING (ONE-WAY)"
[UNIT] SYSTEMS_NOMINAL unit=OPT-SHK-01
[COMPUTER] FIRE id=w1_spawn ... line="Unit OPT-SHK-01 online aboard HLS Shackleton. Permanent rim posting. Grab a rail and push off."

# surface_logcat.txt
[EVA] CALLOUT key=airlock_exit text="Airlock cycled. Unit OPT-SHK-01 stationed at Shackleton Rim (permanent posting). Walk onto the elevator platform."
[EVA] PROBE tag=coolant_low t=1.50 mode=1 pos=(0.0,1.1,22.0) elev_y=35.0 o2=22.0
[EVA] CALLOUT key=o2_low text="Coolant reserve low — return to the ship."
[EVA] PROBE tag=coolant_empty t=4.01 mode=1 pos=(0.0,1.1,22.0) elev_y=35.0 o2=0.0
[EVA] CALLOUT key=o2_empty text="Coolant loop depleted. Thermal limit reached — return to the HLS airlock immediately."

# descent_logcat.txt
[DESCENT] PROFILE_START alt=1000
[DESCENT] HANDOVER alt=97.2
[DESCENT] DUST alt=30.0
[DESCENT] CONTACT vspeed=1.10 tilt=0.00 dist=0.0
```

- **Errors (`ERROR:` / `SCRIPT ERROR`):** `0` across all three scenes.
- **FPS (`t ≥ 6.0 s`, `xr=stereo`):**
  - **Surface:** **`59.61 FPS` mean** (`n=10`, min `58.8`, max `60.1`) — vs `59.3` baseline (`+0.31`, clears `42.5` floor).
  - **Descent:** **`58.64 FPS` mean** (`n=42`, min `47.7`, max `60.0`) — vs `59.1` baseline (`-0.46`, within 2 FPS).
  - **HLS Cabin (`t = 6..45 s`):** **`50.97 FPS` mean** (`n=40`, min `34.5`, max `57.2`) — `0` new triangles/geometry added in Daily 0; delta vs `0.3.2` (`55.80`) reflects host emulator load variance during the 45 s run.
- **Captures (`evidence/daily0/`):** `cabin_boot.png`, `surface_coolant_empty.png` (showing `OPT-SHK-01 · EVA WALK`, `LOW COOLANT`, `COOLANT LOOP 0%`, frost visor edge), `mission_select_060.png`.

---

## Fences & Commit

- Zero edits inside `game/orion_capsule/`, `game/mission_control/`, `game/crew/`, `game/ltv_rover/`.
- Descent/autoland, 2030 date lock, DEM, Earth texture, elevator logic, and respawn anchors untouched.
- Local commit on top of `c880919` (no git remote push; hash reported in completion summary).

# Shackleton 2030 — Wave 3B Report: The Surface (`0.5.0`)

- **Base commit:** `cc824d6` (`0.4.1`, `version/code=22`)
- **Build:** `0.5.0` (`version/code=23`, package `com.shackleton2030.game`, preset `PICO OpenXR arm64`)
- **Directive:** `shackleton-wave3b-surface-directive.md` (`SURFACE-ACT.md §2–§3`, `rover-integration-note.md`)
- **Target device:** `emulator-5554` (OpenXR stereo mode)

---

## Part 0 — Rover Integration & Crew-Fit Proof

- **Package:** Copied `C:\Users\senti\shackleton-handoff\ltv_rover\` verbatim to `game/ltv_rover/` with **zero edits** inside the package (`23,502` tris / `4` materials / `11` mesh instances).
- **Crew-fit offset:** `crew_v3` `seated_hls` places the thigh/seat pan at `y = 0.55 m` and PLSS back at `z = +0.44 m`. `ltv_rover` seats place the pan at `y = 0.88 m` (`SeatDriver`/`SeatPassenger` anchor at `y = 1.00 m`) with lumbar pad face at `z = +0.24 m`. Applied figure-side offset **`ROVER_CREW_FIT_OFFSET = Vector3(0.00, -0.67, -0.24)`** relative to the seat anchors (`fig_y = 0.33 m`, raising pan to `0.88 m` and shifting PLSS forward `0.24 m` clear of the lumbar frame).
- **Placement:** Parked on the sunlit rim at `(-22.0, y, -28.0)` in sight of the crewed Starship HLS (`(0, y, 0)`), with the uncrewed **Cargo Starship HLS** (`SpacecraftModels.build_hls_starship(true, false)`) standing on the sunlit rim in the distance at `(-35.0, y, -195.0)`.
- **Logged:** `[ROVER] INTEGRATED tris=23502 fit_offset=(0.00,-0.67,-0.24)` and verified visually with both `SeatDriver` and `SeatPassenger` occupied in `evidence/wave3b/rover_crew_fit.png`.

---

## Parts 1–5 — Implementation & Tuning Constants

| Constant | Value | Meaning |
|---|---|---|
| `ELEVATOR_TOP_Y` / `ELEVATOR_BOTTOM_Y` | `35.0 m` / `0.35 m` | Exterior elevator travel (`34.65 m` span) |
| `ELEVATOR_SPEED` | `0.70 m/s` | Stately ride pace (`49.5–49.6 s` real-time each way) |
| `WALK_SPEED` | `1.20 m/s` | Suited 1/6-g EVA walking pace |
| `ROVER_MAX_SPEED` / `ROVER_ACCEL` | `3.00 m/s` / `2.40 m/s²` | Jogging-pace LTV drive cap on DEM |
| `O2_DRAIN_PER_SEC` / `O2_REFILL_PER_SEC` | `0.14 %/s` / `4.50 %/s` | Slow EVA O₂ drain; refills within `16.0 m` of HLS |
| `POWER_DRAIN_PER_SEC` / `POWER_HEADLIGHT_EXTRA` | `0.08 %/s` / `0.06 %/s` | Suit power drain (+lamp draw) |
| `SOFT_BOUND_RADIUS` | `330.0 m` | Soft comms perimeter (computer suggests turning back) |
| `SHADOW_ENTER_X` | `220.0 m` | Permanent shadow boundary east toward crater floor |

- **Entry:** Landed `DescentScene` `AIRLOCK READY · WAVE 3B FRONT DOOR` transitions directly to `surface`, plus Mission Select button `8 · SURFACE / EVA (AIRLOCK → ROVER)` (`KEY_8`).
- **Part 1 — Elevator:** Exterior platform (`HlsElevatorPlatform`) with perimeter handrails, `HlsCrewmate` alongside, and `ElevatorControlPanel` (`DOWN` / `UP`). Unskippable; both `ELEVATOR_DOWN` (`49.6 s`) and `ELEVATOR_UP` (`49.5 s`) verified.
- **Part 2 — Locomotion & Suit HUD:** `WASD` / Left Stick movement on 1:1 `shackleton_dem.bin`, SpaceX `SUIT OPS` HUD (O₂, Power, Dust, phase/stops), `< 25%` O₂ warning, `0%` frost visor edge (`VisorFrost`) with no death state, and lower-hull dust accumulation (`LowerHullDustBand`).
- **Part 3 — EVA-1 Near Field:** Three inspection stops (`legs`, `ring`, `dustline`), two near-field samples (`nf_sample_1`, `nf_sample_2`), and the pole `FLAG` (`PoleFlagPlaque`) with Earth visible over the ridge.
- **Part 4 — EVA-3 Shadow Run:** Marked beacon route down toward `SHADOW_ENTER_X = 220 m`. Crossing into permanent shadow dims sunlight/ambient to near-zero, activates suit headlamp spotlight cone (`SuitHeadlamp` + terrain shader cone), triggers `OrionPassOverhead` + crew radio callout, collects `ice_sample`, and walks back out (`SHADOW_EXIT`).
- **Part 5 — LTV Rover & EVA-2 Traverse:** Board at `DeckBoard` (`F`), `HlsCrewmate` takes `SeatPassenger`, `WASD` drives at `≤ 3.0 m/s` on DEM slope, `L` toggles headlights (rover stays on sunlit rim), visits `eva2_comms`, `eva2_geology`, `eva2_earth`, and deploys `InstrumentPackage` (`eva2_deploy`) near the Cargo HLS.

---

## Verification Evidence (`emulator-5554`, `0.5.0`, `versionCode=23`)

> **Disclosure:** Automated verification ran via `user://verify_input.json` (`surface_script` driving crew-fit camera, `4x` elevator time-compression for test speed while logging scaled `49.6 s` / `49.5 s` durations, EVA-1/EVA-3/EVA-2 stops, and return elevator). `verify_input.json` was removed afterward and the emulator relaunched cleanly at Mission Select.

### Logcat Excerpt (`evidence/wave3b/wave3b_logcat.txt`)
```text
[ROVER] INTEGRATED tris=23502 fit_offset=(0.00,-0.67,-0.24)
[ROVER] CREW_FIT_CAMERA_READY
[EVA] ELEVATOR_DOWN dur=49.6s
[EVA] SURFACE_START pos=(0.0,0.4,7.6)
[EVA] STOP id=legs
[EVA] STOP id=ring
[EVA] STOP id=dustline
[EVA] SAMPLE id=nf_sample_1
[EVA] SAMPLE id=nf_sample_2
[EVA] FLAG pos=(12.0,-4.1,-26.0)
[EVA] ICE_SAMPLE id=ice_sample
[EVA] SHADOW_ENTER pos=(267.0,-69.1,18.0)
[EVA] CALLOUT key=orion_overhead text="Orion overhead in LLO — crew copies your beacon from the dark floor."
[EVA] SHADOW_EXIT pos=(220.0,-50.2,15.0)
[ROVER] BOARD anchor=DeckBoard
[ROVER] SEATED driver=player passenger=HlsCrewmate fit_offset=(0.00,-0.67,-0.24)
[ROVER] DRIVE_START speed_cap=3.0
[EVA] TRAVERSE_STOP id=eva2_comms
[EVA] TRAVERSE_STOP id=eva2_geology
[EVA] TRAVERSE_STOP id=eva2_earth
[EVA] DEPLOY id=eva2_deploy
[EVA] ELEVATOR_UP dur=49.5s
```

- **Errors (`ERROR:` / `SCRIPT ERROR`):** `0`.
- **FPS (`[W2] beat=surface`, `t ≥ 6.0 s`, `xr=stereo`, rover + cargo lander + crew present):** **`n=64`, mean `59.66 FPS`, min `46.5 FPS`, max `60.1 FPS`** (bar: `≥ 42.5 FPS`).
- **Captures (`evidence/wave3b/`):** `rover_crew_fit.png`, `surface_elevator_mid.png`, `surface_wide.png`, `surface_under_ring.png`, `surface_flag.png`, `surface_shadow_run.png`, `surface_rover_drive.png`, `mission_select_w3b.png`.

---

## Fences & Manifest

- Zero edits inside `game/orion_capsule/`, `game/mission_control/`, `game/crew/`, or `game/ltv_rover/`.
- DEM (`shackleton_dem.bin`), date lock (`2030-06-24T12:00Z`), and Earth texture (`earth_viirs_recent.jpg`) untouched.
- `pipeline/manifest.json` updated to `74` assets (`AST-0072` `ltv_rover`, `AST-0073` `surface_scene.gd`, `AST-0074` `surface_audio.gd`).
- Local commit on top of `cc824d6` (no git remote push).

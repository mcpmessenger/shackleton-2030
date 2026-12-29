# Shackleton 2030 — Round 0.21.0 Report: Stick Locomotion + Wake Text + Belt Symmetry

**Version:** `0.21.0` (`versionCode 55`)  
**Base Commit:** `a3bc6e2`  
**Date:** Dec 28, 2026  

---

## Summary of Changes

### Item 1 — XR Thumbstick Locomotion (`game/scripts/surface_scene.gd`, `game/scripts/shared_look.gd`)
- Removed the `get_is_active()` pose gate on `_xr_left.get_vector2(&"primary")` (`surface_scene.gd`) and `xr_right.get_vector2(&"primary")` (`shared_look.gd`) so thumbstick axes are read directly from OpenXR controllers even when hand aim poses are not yet active.
- Left stick (`XR_STICK_DEADZONE = 0.15`) moves analog up to `WALK_SPEED` (`1.20` m/s) in the player's facing direction (head yaw); right stick X turns yaw (`XR_TURN_RATE`).
- Stick input cancels any active click-to-move (`_cancel_click_move("manual_input")`); click-to-move cancels on manual stick input (last input wins).
- Mode discipline: sticks do nothing during `_wake_active` or when `menu_overlay.is_open()`, and left-stick locomotion is locked while `_is_belted` in the Float Cabin (`SEATBELT FASTENED — UNBUCKLE TO MOVE`).
- Added `[STICK]` diagnostic log (throttled to `<= 2x/sec` via `_stick_log_timer >= 0.5`) printing raw left/right axes, `player_pos`, and `_player_deck` whenever either stick exceeds `XR_STICK_DEADZONE`.

### Item 2 — Wake Text Re-Anchor (`game/scripts/surface_scene.gd`)
- Re-anchored `WakeBootText` (`position = Vector3(-0.21, 0.22, -0.78)`, `pixel_size = 0.00050`) and `VisorDirectivePinned` (`position = Vector3(-0.25, 0.26, -0.78)`, `pixel_size = 0.00050`, `autowrap_mode = AUTOWRAP_WORD_SMART`, `width = 520.0`) so every line renders whole inside the stereo XR eye view without touching or clipping at the left edge.

### Item 3 — Belt Sit Symmetry (`game/scripts/surface_scene.gd`)
- Widened the `sit_seat_port` world-tap offer in `handle_world_tap()` from `FlightStage.ORBIT_HOLD` to `[FlightStage.ORBIT_HOLD, FlightStage.LANDED]` when `not _is_belted`.
- Added an explicit `UNBUCKLE` button to `UnitHudPanel` (`_refresh_hud()`) whenever `_player_deck == 0 and _is_belted and _registry.is_available("unbuckle_seatbelt")` so no seated state can exist without a visible `UNBUCKLE`.

---

## Proof & Artifacts

### 1. Wake Screenshots (`emulator-5554`, `evidence/round-0.21.0/`)
- `evidence/round-0.21.0/emu_02_wake_nominal.png`: Captured on `emulator-5554` at `ALL SYSTEMS NOMINAL / ▸ CLICK TO TAKE CONTROL`. Every line (`OPT-SHK-01 // OPT-CLASS HUMANOID — COLD BOOT`, `[POST] VISOR ARRAY CALIBRATING`, `[POST] GYRO DRIFT 0.03° — COMPENSATED`, `MISSION DIRECTIVE — SHACKLETON 2030`, `ALL SYSTEMS NOMINAL`, `▸ CLICK TO TAKE CONTROL`) renders whole with safe left/right margins.
- `evidence/round-0.21.0/emu_01_wake_midboot.png`: Captured during early startup on `emulator-5554` (note: the headless OpenXR compositor presents the loading spinner during the first ~4 s before `ALL SYSTEMS NOMINAL`).

### 2. Belt Sit Symmetry (`emulator-5554`, `evidence/round-0.21.0/emulator_seat_logcat.txt`)
Post-landing `unbuckle -> sit -> unbuckle -> sit -> unbuckle`:
```
[DESCENT] LANDED_IN_CABIN pos=(-1.72,40.80,1.29) unbuckle_available=true
[SEAT] UNBUCKLED deck=float_cabin pos=(-1.15,40.80,1.10)
[EVA] PROBE tag=unbuckle_1 t=39.02 mode=1 pos=(-1.1,40.8,1.1) elev_y=35.0 o2=100.0 conc=0.0
[SEAT] BELTED seat=seat_port
[EVA] PROBE tag=sit_1 t=40.51 mode=1 pos=(-1.7,40.8,1.3) elev_y=35.0 o2=100.0 conc=0.0
[SEAT] UNBUCKLED deck=float_cabin pos=(-1.15,40.80,1.10)
[EVA] PROBE tag=unbuckle_2 t=42.00 mode=1 pos=(-1.1,40.8,1.1) elev_y=35.0 o2=100.0 conc=0.0
[SEAT] BELTED seat=seat_port
[EVA] PROBE tag=sit_2 t=43.51 mode=1 pos=(-1.7,40.8,1.3) elev_y=35.0 o2=100.0 conc=0.0
[SEAT] UNBUCKLED deck=float_cabin pos=(-1.15,40.80,1.10)
[EVA] PROBE tag=unbuckle_3 t=45.00 mode=1 pos=(-1.1,40.8,1.1) elev_y=35.0 o2=100.0 conc=0.0
```

### 3. Stick Locomotion (`game/tools/verify_stick_0210.gd`)
```
[TEST_STICK] belted_pos_delta=0.0000
[TEST_STICK] cabin_analog_delta=0.158 pos=(-1.085661, 40.8, 0.955493)
[STICK] left=(0.00,0.85) right=(0.00,0.00) pos=(-1.09,40.80,0.96) deck=0
```
*(Note: `emulator-5554` in this non-interactive session has no visible GUI window for Windows `W`-key injection; live PICO emulator `W`-hold / hardware stick verification is ready for Will/Muse's pass.)*

### 4. Build & Install
- Exported `game/build/shackleton-wave1.apk` (`0.21.0`, `versionCode 55`) and installed on `emulator-5554` (`Success`).

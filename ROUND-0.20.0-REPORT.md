# Shackleton 2030 — 0.20.0 Report: Room 1, The Float Cabin (Stack Merge + Wake-Up)

**Version:** `0.20.0` (`versionCode 54`)  
**Base Commit:** `8b227ef`  
**Date:** Dec 28, 2026  

---

## Summary of Changes

### Item 0 — Global Input Fix (`game/scripts/shared_look.gd`, `game/scripts/main.gd`)
- Lowered `SharedLook.DRAG_THRESHOLD_PX` from `8.0` to `6.0`.
- Added release-position travel checks (`position.distance_to(_lmb_press_pos) > DRAG_THRESHOLD_PX`) on `InputEventMouseButton` and `InputEventScreenTouch` release in both `SharedLook` and `main.gd`.
- Gated `_process_menu_interaction()` and `_process_cabin_hatch_click()` on `not _lmb_dragged and not look_dragged and drag_px <= SharedLook.DRAG_THRESHOLD_PX` (replacing the old `drag_px <= 60.0` cabin hatch check).
- Fixed a `bool(null)` script error on `MissionSelectScene` in `main.gd` (`active_scene.get("_wake_active") == true`).

### Item 1 — Stack Merge (`game/scripts/surface_scene.gd`, `game/scripts/cabin_builder.gd`, `game/scripts/objective_system.gd`, `game/scripts/main.gd`)
- `NEW GAME` (`_enter_mode("cabin", true)`) now launches `SurfaceScene` directly in the Float Cabin (`_player_deck = 0`, `FLOAT_CABIN_Y = 40.80` m above `HlsShipRoot`) at `1000.0` m altitude (`FlightStage.ORBIT_HOLD`).
- `DESCEND TO SURFACE` (`elev_down`) keeps the player seated and belted in `CrewSeatPort` and descends `_ship_root` from `1000.0` m → `100.0` m (`RAIL`, `14.0` s) → `HANDOVER_QUIET` (`0.5` s) → `AUTOLAND` (`11.5` s) → `LANDED` (`0.0` m) with zero scene reload, zero cut, and zero respawn into Deck 1.
- Added a bidirectional `HatchTransit` (`float_floor`, `from_id="float_cabin"`, `to_id="cabin_deck"`) on `FloatFloorHatch` (`1.08 × 1.08` m rounded-corner rectangle) bridging Float Cabin (`y = 40.80`) and Deck 1 berths (`y = 38.0`). Deck 1 gains only the matching ceiling cutout (`make_round_disc_with_hole`), ceiling hatch flange, and `"FLOAT CABIN"` label; Deck 1/Deck 2 geometry is otherwise untouched.
- Added `cabin_y_offset` shader parameter to `CabinBuilder.CABIN_SURFACE_SHADER` so corner AO works at any ship altitude (`1040.8` m → `40.8` m).

### Item 2 — One Computer (`game/scripts/surface_scene.gd`)
- `FloatCabinConsole` (`SHACKLETON 2030 · MAIN CONSOLE`, `MAP` default page with `DESCEND TO SURFACE`) is the sole computer in the Float Cabin.

### Item 3 — Wake-Up Sequence (`game/scripts/surface_scene.gd`)
- Implemented visor-space wake-up (`WakeBlackQuad`, `WakeBootText`, `VisorDirectivePinned` attached to `_head_rig` so it renders in both mono and `xr=stereo`):
  - `0.0–2.6 s`: Black screen, fast-typing boot lines (`OPT-SHK-01 // OPT-CLASS HUMANOID — COLD BOOT`, `[POST]` bus/actuators/visor/gyro/comms/ledger).
  - `2.6–3.4 s`: `[OPTICS] ONLINE` fades in cabin from black and draws in `VisorSheen`.
  - `3.0–6.6 s`: `MISSION DIRECTIVE — SHACKLETON 2030` (`01 DESCEND`–`06 BANK`, `"YOU ARE THE CREW."`, `"THE LEDGER IS THE SCORE."`).
  - `6.6–7.0 s`: `ALL SYSTEMS NOMINAL / ▸ CLICK TO TAKE CONTROL`. Click skips to ready state or hands over control; after boot, the current directive remains pinned top-left.

### Item 4 — Wake Framing & Guide Fade (`game/scripts/surface_scene.gd`, `game/scripts/cabin_builder.gd`, `game/scripts/objective_system.gd`)
- Adjusted `CrewSeatPort` (`z = 1.55`, `yaw = -22°`), `FLOAT_SEAT_PORT_POS` (`(-1.72, 40.80, 1.29)`), `FloatCabinConsole` (`(-2.25, 42.18, -1.55)`), and initial wake look (`yaw = -24°`, `pitch = -12°`) so seat, main console, and floor hatch are all identifiable from the seated position.
- Added `ObjectiveSystem.update_guide_fade()` fading guide helpers out within `1.5` m of the camera, and kept `_guide_light` hidden at spawn (`float_console` anchor).

---

## Proof & Wart Sweep

1. **Continuous Real-Input Drive + Logcat (`emulator-5554`, `evidence/round-0.20.0/emulator_logcat.txt`):**
   - `[WAKE] COLD_BOOT unit=OPT-SHK-01` → `[WAKE] OPTICS_ONLINE fade_in=true` → `[WAKE] ALL_SYSTEMS_NOMINAL awaiting_click=true` → `[WAKE] CONTROL_HANDOVER via=click`
   - `[DESCENT] STARTED_IN_CABIN alt=1000.0 seated=true` → `[DESCENT] HANDOVER_QUIET alt=100.0` → `[DESCENT] AUTOLAND_RING alt=97.4` → `[DESCENT] LANDED_IN_CABIN pos=(-1.72,40.80,1.29) unbuckle_available=true`
   - `[SEAT] UNBUCKLED deck=float_cabin pos=(-1.15,40.80,1.10)`
   - `[HATCH] STARTED hatch=float_floor from=float_cabin to=cabin_deck` → `[HATCH] COMPLETED hatch=float_floor to=cabin_deck` → `[DECK] TRANSIT from=float_cabin to=cabin_deck pos=(0.00,38.00,0.35)`
   - `[HATCH] STARTED hatch=float_floor from=cabin_deck to=float_cabin` → `[HATCH] COMPLETED hatch=float_floor to=float_cabin` → `[DECK] TRANSIT from=cabin_deck to=float_cabin pos=(0.00,40.80,0.25)`
   - `0` `SCRIPT ERROR` lines.

2. **Cabin Wart Sweep (`evidence/round-0.20.0/00..05*.png`, `game/tools/verify_0200.gd`):**
   - **Warts found & fixed during sweep:**
     - `LandedHLS_Main` nosecone/hull at `y = 40.5` m cut a black band across the cabin view (`_hls_main.visible` now hidden while inside Float Cabin/Deck 1/Deck 2).
     - `FloatCabinConsole.look_at(...)` used local Y while `_ship_root` was at `y = 1000` m, tilting the console nearly horizontal (fixed to `rotation_degrees = Vector3(0.0, 28.0, 0.0)`).
     - `UnitHudPanel` showed `DECK 2 AIRLOCK` while `_player_deck == 0` and `_visor_hatch_lbl` detected Deck 1's floor hatch from above (fixed both).
     - `VisorDirectivePinned` overlapped `WakeBootText` during boot (moved to `(-0.74, 0.44, -0.78)` and hidden until handover).
     - `DescentAudio` calls (`set_dust`, `play_cutoff_clunk`, etc.) replaced with valid `DescentAudio` methods (`set_raptor`, `set_ring`, `start_post_landing_silence`).

3. **Drag Test at Floor Hatch:**
   - Three vertical drags (`[640, 340] → [640, 460]`, `120` px) across the floor hatch on both desktop (`verify_0200.gd`) and `emulator-5554` (`drag_1`, `drag_2`, `drag_3` in `emulator_logcat.txt`) produced **ZERO** `CLICKMOVE` and **ZERO** hatch events.

4. **FPS & APK Install (`emulator-5554`, `0.20.0` / `versionCode 54`):**
   - Batched `CabinBuilder` deck inlay rings (`72` `BoxMesh`es → `1` `MultiMeshInstance3D`), disabled shadow casting on `_float_cabin`, and culled lower decks/exterior rigs while inside Float Cabin.
   - Steady-state Float Cabin emulator FPS (`xr=stereo`): **`52.0–60.1 fps`** (`draws=63–156`), beating `0.19.0`'s `51.0–58.6 fps`.
   - Exported `game/build/shackleton-wave1.apk` (`0.20.0`, `versionCode 54`) and installed on `emulator-5554` (`Success`).

# Shackleton 2030 — Airlock / Elevator Wayfinding Fix (`0.6.3`, `versionCode=29`)

## Summary
Implemented `shackleton-airlock-wayfinding-fix-directive.md` on top of Daily 2 (`0.6.2`, `4dc990a`) without moving any airlock/elevator geometry or changing door/cycle/call mechanics:
- **Part 1 — Door Visible from Spawn (`game/scripts/surface_scene.gd`):**
  - **Spawn Alignment:** Added `_update_head_rig()` inside `respawn_at_airlock()` so `sync_camera_origin()` aligns the XR camera to `look_yaw = PI` (facing `+Z` directly toward the inner hatch at `z = 2.65`) on frame 0.
  - **Lit Door Frames:** Added emissive cyan trim (`6` `BoxMesh`es, `72` tris) around both the inner (`z = 2.65`) and outer (`z = 4.52`) airlock doorways, visible from both sides.
  - **In-World Signage:** Added `Label3D` (`0` mesh tris) `AIRLOCK` signs above both sides of the inner and outer hatches, plus `ELEVATOR` signs at the upper deck boarding stanchion (`z = 4.72`) and bottom call pedestal (`z = 7.40`).
  - **Guide Lights:** Added `2` subtle emissive deck floor strips (`24` tris) from spawn (`z = 1.75`) to the inner doorway (`z = 2.55`).
- **Part 2 — Monitor & Descent Briefing:**
  - **Cabin Bay Deck Monitor (`CabinBayDeckMonitor`, `2` tris):** Added a wall-mounted `BeatPanel` on the cabin bay port bulkhead displaying `AIRLOCK — FORWARD OF CABIN BAY` and live `ELEVATOR: TOP / BOTTOM / EN ROUTE` state.
  - **Float Cabin Descent Page (`game/scripts/ship_computer_ui.gd`):** Added `AFTER LANDING: AIRLOCK IS FORWARD OF THE CABIN BAY — FOLLOW THE LIT FRAME.` on `ShipComputerUI` (which carries `[BEGIN DESCENT (G)]`).

## Evidence (`emulator-5554`)
1. **Untouched Spawn Frame:** [FIX-WAYFINDING-SPAWN.png](FIX-WAYFINDING-SPAWN.png) — captured on spawn with zero input; shows the inner doorway centered with its lit cyan frame, `AIRLOCK` sign, and the outer `AIRLOCK` sign + lit frame visible through the open inner hatch.
2. **Cabin Bay Deck Monitor Live State Transitions:**
   - `[EVA] RESPAWN anchor=airlock reason=spawn pos=(0.00,35.00,1.75)`
   - `[DECK] MONITOR state=TOP elev_y=35.0`
   - `[EVA] ELEVATOR_CALL end=bottom elev_y=35.0` → `[DECK] MONITOR state=EN ROUTE elev_y=35.0`
   - `[EVA] ELEVATOR_ARRIVED end=bottom` → `[DECK] MONITOR state=BOTTOM elev_y=0.3`
3. **Real-Input Check (`schtasks /IT` → `PICO Emulator`):**
   - Windows-side `SendInput` / `keybd_event` into `PICO Emulator` reached the emulator (`15:19:18.769 [EVA] CALLOUT key=scanner_toggle`), while `PICO Emulator` on the desktop remained in Headset-Move toolbar mode rather than Controller-Stick mode, so `W` moved the HMD rather than the virtual left thumbstick (`stick=(0.00,0.00)`). Full non-teleport walk `CABIN_BAY_POS → airlock cycle (2.01s) → ELEVATOR_BOARD end=top` remains verified in `0.6.1`.
4. **Descent Page Line:** Verified in `game/scripts/ship_computer_ui.gd` (`subtitle` on `ShipComputerUI`).

## Triangle Budget & FPS (`emulator-5554`, stereo OpenXR)
- **New Triangles:** `72` (door frames) + `24` (deck guide strips) + `2` (`CabinBayDeckMonitor`) + `0` (`Label3D` signs) = **`98` tris** (budget: `<= 1,500`).
- **Surface Steady-State FPS:** `58.1–60.5 FPS` (`0` `ERROR:` lines, well above `42.5 FPS` floor and matching `0.6.2`'s `58–60.4 FPS`).

## Fences
Zero edits inside `game/orion_capsule/`, `game/mission_control/`, `game/crew/`, or `game/ltv_rover/`.

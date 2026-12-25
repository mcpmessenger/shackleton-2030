# Shackleton 2030 — XR Thumbstick Locomotion & Look Fix Report (`0.5.2`)

- **Base commit (`0.5.1`):** `166160d` (`version/code=24`)
- **Fix build (`0.5.2`):** `version/code=25`, package `com.shackleton2030.game`, preset `PICO OpenXR arm64`
- **Directive:** `shackleton-xr-input-fix-directive.md`
- **Target device:** `emulator-5554` (`PICO Emulator - 6.3.0`, OpenXR stereo mode)

---

## Before / After — Why the Owner Couldn't Move

- **Before (`0.5.1`):** `SurfaceScene._gather_move_input()` only polled `Input.is_key_pressed(KEY_W/A/S/D)` and `Input.get_connected_joypads()`. In the PICO emulator (and on real PICO hardware), physical keyboard `WASD`/`IJKL`/`Space` never produce Android key events; the emulator maps them onto the **OpenXR virtual VR controllers** (`left_hand`/`right_hand` `primary` thumbstick, `ax_button`). Automated `adb input keyevent` and `verify_input.json` bypassed this layer, so instrumented runs passed while human play produced zero movement.
- **After (`0.5.2`):**
  1. Added `menu_left` (`XRController3D`, `tracker = &"left_hand"`, `pose = &"aim"`) alongside `menu_right` in `game/scripts/main.gd`, wired to `SurfaceScene.set_xr_controllers(menu_left, menu_right)`.
  2. **Locomotion (`_gather_move_input()`):** Reads `_xr_left.get_vector2(&"primary")` (deadzone `0.15`, Y-inverted to match screen-forward `-Z`) and merges with keyboard/gamepad via max-magnitude (`key_v if key_v.length() >= stick_v.length() else stick_v`). Shared by both `Mode.WALKING` and `Mode.DRIVING`.
  3. **Look (`_process()`):** Reads `_xr_right.get_vector2(&"primary")` (deadzone `0.15`): X yaws smoothly at `XR_TURN_RATE = 90°/s`, Y pitches at `XR_PITCH_RATE = 65°/s` within `[-1.15, +1.05]` rad, merged cleanly with RMB/MMB mouse drag.
  4. **Interact / Rescue:** Right controller `ax_button` (`A` / emulator `Space`), `trigger_click`, or `trigger > 0.45` fires `_interact_nearest()` (edge-triggered); `menu_button` on either controller fires `respawn_at_airlock("xr_menu")`.
  5. **Source proof logging:** Logs `[EVA] INPUT stick=(x.xx,y.yy) key=(x.xx,y.yy) pos=(...) yaw=...` every `2.0 s` in `Mode.WALKING` and `Mode.DRIVING`.

---

## Verification Evidence (Real Emulator Input Path ONLY)

> **Method:** Ran in the owner's interactive desktop session (`schtasks /IT`) focusing `PICO Emulator - 6.3.0` (`hwnd=1837286`) and sending real Windows `keybd_event` holds (`W` for left thumbstick, `Space` for right `A` button, `L` for right thumbstick right). **Zero** `adb input keyevent` and **zero** `surface_script` movement/input overrides were used. `verify_input.json` (used solely for `start_mode: "surface"`) was removed afterward and the emulator relaunched cleanly at Mission Select.

### Logcat Excerpt (`evidence/xr_input/xr_input_logcat.txt`)
```text
[EVA] RESPAWN anchor=airlock reason=spawn pos=(0.00,35.00,3.85)
[EVA] INPUT stick=(0.00,0.00) key=(0.00,0.00) pos=(0.00,35.00,3.85) yaw=180.0
[EVA] ELEVATOR_BOARD end=top pos=(-0.00,35.00,4.45)
[EVA] INPUT stick=(0.00,1.00) key=(0.00,0.00) pos=(-0.00,35.00,6.18) yaw=180.0
[EVA] ELEVATOR_DOWN dur=49.5s
[EVA] INPUT stick=(0.00,0.00) key=(0.00,0.00) pos=(0.00,0.35,5.40) yaw=180.0
[EVA] ELEVATOR_EXIT end=bottom pos=(-0.00,0.30,6.36)
[EVA] SURFACE_START pos=(-0.0,0.3,6.4)
[EVA] INPUT stick=(0.00,1.00) key=(0.00,0.00) pos=(-0.00,0.32,6.78) yaw=180.0
[EVA] INPUT stick=(0.00,1.00) key=(0.00,0.00) pos=(-0.00,0.44,9.19) yaw=180.0
[EVA] INPUT stick=(0.00,1.00) key=(0.00,0.00) pos=(-0.00,0.56,11.61) yaw=180.0
[EVA] INPUT stick=(0.00,1.00) key=(0.00,0.00) pos=(-0.00,0.67,14.03) yaw=180.0
[EVA] INPUT stick=(0.00,0.00) key=(0.00,0.00) pos=(-0.00,0.69,14.43) yaw=71.3
[EVA] INPUT stick=(0.00,0.00) key=(0.00,0.00) pos=(-0.00,0.69,14.43) yaw=-8.5
```

- **Left thumbstick locomotion:** `stick=(0.00,1.00)` with `key=(0.00,0.00)` walked onto the top platform (`z = 3.85 → 6.18`), then off the bottom platform across the Shackleton rim (`z = 5.40 → 14.43`).
- **Right controller A button (`Space`):** triggered `ELEVATOR_DOWN` (`49.5 s`).
- **Right thumbstick yaw (`L`):** rotated view cleanly from `180.0° → 71.3° → -8.5°` facing the HLS landing legs.
- **Errors (`ERROR:` / `SCRIPT ERROR`):** `0`.
- **Capture (`evidence/xr_input/xr_stick_legs.png`):** Shows the HLS landing legs, open elevator platform behind, and `legs` stop marker after walking off the platform and yawing back via XR thumbsticks.
- **Keyboard regression:** Desktop `WASD` / `Arrow` / `Space` / `F` / `R` paths in `_gather_move_input()` and `_input()` are preserved intact (merged via max-magnitude with stick input).

---

## Fences & Commit

- Zero edits to descent/autoland, date lock, DEM, elevator logic, respawn anchors, or any package (`game/orion_capsule/`, `game/mission_control/`, `game/crew/`, `game/ltv_rover/`).
- Local commit on top of `166160d` (no git remote push; hash reported in completion summary).

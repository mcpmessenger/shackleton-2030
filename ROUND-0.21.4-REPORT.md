# Shackleton 2030 — Round 0.21.4 Report: OptimusPlayer v2 Swap

**Version:** `0.21.4` (`versionCode 59`)  
**Base Commit:** `334d804`  
**Date:** Dec 28, 2026  

---

## Swap Summary

Replaced `game/optimus_player/` v1 (8,068 tris) with OptimusPlayer v2 (11,972 tris) from `C:\Users\senti\OneDrive\Desktop\optimus_player (2)\optimus_player\` (`optimus_player.gd`, `test_optimus.gd`, `test_optimus.tscn`, `PACKAGE.md`). All game logic and call sites were left untouched.

---

## Layer-20 Usage Audit

Grepped `game/` (excluding `addons/` and `optimus_player/`) for `layer.*20|cull_mask|524288|set_layer_mask_value`:
- `game/scripts/main.gd:149` — `menu_cam.cull_mask = 1 | 4 | 8` (layers 1, 3, 4; layer 20 excluded).
- `game/scripts/mirror_panel.gd:6,26,48` — `cam_cull_mask` on mirror camera.
- `game/scripts/zero_g_rig.gd:205` — `camera.cull_mask = 1048575 # OptimusPlayer moves head/neck to layer 20 and culls it from...`.
- **Result:** No other node in the project uses visual layer 20 (`524288`). Zero conflicts.

---

## Editor Load & In-Project Package Test

- **Editor load (`Godot_v4.8-stable_win64_console.exe --headless --editor --path game --quit`):** `Editor layout ready.` with **0 script errors**.
- **In-project test (`Godot_v4.8-stable_win64_console.exe --headless --path game res://optimus_player/test_optimus.tscn`):** **48 passed, 0 failed**, exit code `0`:

```text
-- geometry
PASS  triangle count 11972 (budget 12000)
PASS  feet on the floor (lowest point -0.0000 m)
PASS  height 1.730 m (target 1.73)
PASS  4 shared materials, 30 surfaces (draw calls)
PASS  all vertices finite, all normals unit length
PASS  standing eye height 1.620 m
-- first person
PASS  head and faceplate hidden from the player camera
PASS  neck hidden from the player camera
PASS  a mirror camera still sees the head
PASS  torso, arms, legs and feet visible to the player camera
PASS  looking down 60 deg: both knees and both toes clear of the chest (4/4)
PASS  third person restores the head and the camera cull mask
-- idle
PASS  weight shift sways the hips 24.0 mm
PASS  feet stay planted while idle
-- walk
PASS  0.5 m/s: legs stride 0.38 m
PASS  0.5 m/s: planted foot slides 0.0 mm
PASS  0.5 m/s: soles stay above the floor (min -0.8 mm)
PASS  0.5 m/s: arms counter-swing against the legs
PASS  1.4 m/s: legs stride 0.55 m
PASS  1.4 m/s: planted foot slides 0.3 mm
PASS  1.4 m/s: soles stay above the floor (min -0.8 mm)
PASS  1.4 m/s: arms counter-swing against the legs
PASS  2.2 m/s: legs stride 0.64 m
PASS  2.2 m/s: planted foot slides 0.8 mm
PASS  2.2 m/s: soles stay above the floor (min -0.8 mm)
PASS  2.2 m/s: arms counter-swing against the legs
PASS  -0.8 m/s: legs stride 0.44 m
PASS  -0.8 m/s: planted foot slides 0.2 mm
PASS  -0.8 m/s: soles stay above the floor (min -0.8 mm)
PASS  -0.8 m/s: arms counter-swing against the legs
PASS  eases to idle without popping (largest frame step 33.5 mm)
-- look pitch
PASS  head follows +0.40 rad (got 0.40)
PASS  head follows -0.50 rad (got -0.50)
PASS  neck limit holds looking down (-0.75 rad)
PASS  neck limit holds looking up (0.55 rad)
-- seated
PASS  sit transition completes
PASS  feet never sink while sitting down
PASS  seated eye height 1.248 m (head top 1.362 m)
PASS  thighs rest on the 0.46 m seat (underside 0.450 m)
PASS  L knee bent to 98 deg
PASS  L foot flat on the floor
PASS  L forearm rests forward (hand underside 0.586 m, thigh top 0.612 m)
PASS  R knee bent to 98 deg
PASS  R foot flat on the floor
PASS  R forearm rests forward (hand underside 0.586 m, thigh top 0.612 m)
PASS  seated first person still hides the head
PASS  stands back up to 1.62 m
PASS  standing height restored
RESULT: 48 passed, 0 failed
```

---

## MCP Spot-Check Proof Table (`evidence/optimus-v2/`)

| Check | Asserted Value | Screenshot |
|---|---|---|
| Seated in cabin seat (first-person) | `SurfaceOptimusPlayer.get_eye_height() == 1.248`, `MenuXRCamera.cull_mask == 13` (layer 20 bit 19 hidden) | `01_seated_fp.png` |
| Seated pose vs cabin seat geometry (side camera) | Feet flat on floor, thighs resting on seat cushion, forearms forward, no clipping through seat or backrest | `02_seated_side.png` |
| Standing in cabin (after HUD `UNBUCKLE` click) | `_is_belted == false`, `SurfaceOptimusPlayer.get_eye_height() == 1.620`, first-person look-down shows floor/rig with head/neck hidden | `03_standing_fp_lookdown.png` |
| Standing/body in cabin (side camera + `KEY_W` input) | Clean standing v2 silhouette on cabin floor; walk stride/slide (`<=0.8 mm`) verified by `test_optimus.tscn` | `04_walking_stride.png` |

---

## Build & Install

- Exported `game/build/shackleton-wave1.apk` (`0.21.4`, `versionCode 59`) and installed on `emulator-5554`.

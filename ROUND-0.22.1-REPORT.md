# ROUND 0.22.1 REPORT — ReactorYard v2 Swap (vc64)

**Build:** `0.22.1` (`versionCode=64`, `com.shackleton2030.game`)  
**Engine:** Godot `4.8.stable`  
**Package:** `game/reactor_yard/` (`reactor_yard.gd`, `reactor_yard.tscn`, `PACKAGE.md`) — swapped from v1 (`2,498` tris) to v2 (`2,790` worst-case tris).  
**Fences:** No placement, call-site (`surface_scene.gd` L939-945), or game-logic changes; source folder untouched.

---

## 1. Art-Direction Constants Applied

Per Will's standing ruling (NASA render match — white/light-grey panels and white cables) and `PACKAGE.md` art notes, only the palette constants at the top of `game/reactor_yard/reactor_yard.gd` were modified:

| Constant | Package v2 Default | Swapped Value | Note |
|---|---|---|---|
| `RADIATOR` | `Color(0.045, 0.05, 0.065)` | `Color(0.88, 0.89, 0.91)` | White/light-grey radiator panels |
| `RADIATOR_ALT` | `Color(0.075, 0.09, 0.12)` | `Color(0.72, 0.74, 0.78)` | Alternating panel contrast (v2 equivalent of v1 `SEAM`) |
| `CABLE` | `ORANGE` (`Color(0.95, 0.42, 0.06)`) | `Color(0.90, 0.91, 0.92)` | White power cables |
| `GOLD` | `Color(0.86, 0.60, 0.16)` | `Color(0.86, 0.60, 0.16)` | **Flagged:** Left as-is per NASA night-render foil spec (core & secondary unit) |

---

## 2. MCP Spot-Check Results (`evidence/0.22.1/`)

Captured at the live `ReactorYard` placement (`(-82, y, -195)`, rotated `90 deg` Y) from the standard reactor-yard viewpoint (`pos=(-68.0, -18.234, -181.0)`, `rot=(-0.1256, 0.7854, 0.0)`):

| Check | Call / Action | Asserted Live State | Result | Screenshot |
|---|---|---|---|---|
| 1. Editor load | `--headless --editor --quit` | `Editor layout ready.`, 0 script errors | PASS | — |
| 2. Online 40 kW | `set_power_output_kw(40.0)`, `set_night_mode(false)` | `is_online() == true`, `_readout_text == "40.0 KW"`, `StatusLight` green `(0.15, 0.95, 0.35)` | PASS | `evidence/0.22.1/01_yard_day_40kw.png` |
| 3. Offline 0 kW | `set_power_output_kw(0.0)` | `is_online() == false`, `_readout_text == "0.0 KW"`, `StatusLight` amber `(1.00, 0.62, 0.05)` | PASS | — |
| 4. Night mode ON | `set_night_mode(true)` | `WorkLightWest/Spot`, `WorkLightEast/Spot`, `GlowFront`, `GlowBack` all `visible == true` | PASS | `evidence/0.22.1/02_yard_night.png` |
| 5. Night mode OFF | `set_night_mode(false)` | All 4 lights `visible == false` | PASS | — |

*(Note: During live MCP inspection, `SurfaceScene` `process_mode` was temporarily set to `4` so `SurfaceScene._process()` would not overwrite the manual `set_power_output_kw(40.0)` call while `want_on` was false, then restored to `0`.)*

---

## 3. Full Regression Pack & APK Verification

- **Layer 1 (`GdUnit4 v6.2.3`, `addons\gdUnit4\runtest.cmd -a tests -c`):** **10/10 PASSED**, 0 errors, 0 failures, exit code `0`.
- **Layer 2 MCP Scenarios (`game/tests/scenarios/`):**
  - `s1_belt_chain.py`: **PASS** (`S1.1`–`S1.7`)
  - `s2_parked_gate.py`: **PASS** (`S2.1`–`S2.5`)
  - `s3_optimus_v2.py`: **PASS** (`S3.1`–`S3.3`: seated `eye_height=1.248`, `cull_mask=13`, standing `eye_height=1.617`)
  - `s4_descent_ride.py`: **PASS** (`53` samples, `max_abs_drift=0.0000m`, `stages=[0, 1, 2, 3, 4]`, `_is_belted=True`)
  - `s5_rover.py`: **PASS** (`S5.1`–`S5.6`: `rover_speed=2.94`, `dist=7.20m`, `rover_yaw 0.250->1.189`, `decel=0.000`, `mode=1`)
- **APK & Emulator (`emulator-5554`):**
  - Exported `game/build/shackleton-wave1.apk` (`--export-debug "PICO OpenXR arm64"`).
  - Installed via `adb -s emulator-5554 install -r` -> `Success`.
  - Verified via `adb shell dumpsys package com.shackleton2030.game`: `versionCode=64`, `versionName=0.22.1`.

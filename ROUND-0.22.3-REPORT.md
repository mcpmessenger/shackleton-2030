# ROUND 0.22.3 REPORT — Remove Rover Sunlit-Rim Fence + Full S6 Re-Run (vc66)

**Build:** `0.22.3` (`versionCode=66`, `com.shackleton2030.game`)  
**Engine:** Godot `4.8.stable`  
**Game Code Change (one fix):** Deleted the stale sunlit-rim throttle block in `game/scripts/surface_scene.gd` (`_tick_driving`, lines 4391–4395: `if rover_pos.x > 65.0 and throt > 0.0: ... throt = 0.0`). No other game-code changes.

---

## 1. S6 Re-Run Stage Table (`game/tests/scenarios/s6_mining_loop.py`)

| Stage | Description | Before State | After State | Verdict | Evidence |
|---|---|---|---|---|---|
| `S6.1` | Enter (`NEW GAME` -> wake -> descent -> HUD `UNBUCKLE` -> Deck 1 -> Deck 2 -> Airlock -> Elevator -> Surface) | `active_mode=mission_select` | `_player_deck=2`, `_on_airlock_deck=false`, `mode=1`, `player_pos=(0.0, 0.35, 5.40)`, 4 site reserves (`256.8`, `509.4`, `219.2`, `283.3` kg) | **PASS** | `evidence/s6/s6_1_surface.png` |
| `S6.2` | Prospect (headlights ON, drive east past `x=65` into permanent shadow to `(268, 18)`, drop marker) | `rover_pos=(-22.0, -3.93, -28.0)`, `scanner_active=false` | `scanner_active=true`, `rover_pos=(254.71, -64.17, 17.26)`, `player_pos=(265.56, -68.57, 18.52)`, marker `conc=91.9` | **PASS** | `evidence/s6/s6_2_east_dark_leg.png`, `evidence/s6/s6_2_prospect_marker.png` |
| `S6.3` | Extract at marker + load onto rover | `site1=256.8 kg`, `rover_cargo=[]` | `site1=203.4 kg` (`-53.4 kg`), `rover_cargo=[{'kind':'regolith','kg':53.4,'ice_kg':49.1}]` | **PASS** | `evidence/s6/s6_3_extracted.png` |
| `S6.4` | Haul (surface) back to lander elevator | `rover_pos=(254.71, -64.17, 17.26)` | `rover_pos=(8.47, -0.58, 12.37)`, `mode=2`, `get_rover_speed_scale()=0.920` (`1.0 - 0.30*(53.4/200)`) | **PASS** | `evidence/s6/s6_4_haul_surface.png` |
| `S6.5` | Haul (up) — move cargo from rover to elevator freight | `rover_cargo=[53.4 kg]`, `freight_cargo=[]`, `player_pos=(2.29, 0.06, 6.36)`, `elev_y=0.35` | `rover_cargo=[53.4 kg]`, `freight_cargo=[]` — **no `freight_up` prompt/button/trigger reachable on player input path** | **BLOCKED** | `evidence/s6/s6_blocked_S6.5.png` |
| `S6.6` | Process batch at Deck 2 hopper | — | — | **NOT RUN** (stopped at S6.5) | — |
| `S6.7` | Bank shipment at Cargo Depot | — | — | **NOT RUN** (stopped at S6.5) | — |

### East Dark-Leg Playability
With headlights ON, driving east across `x = 65..268` inside the permanent shadow (`s6_2_east_dark_leg.png`, `ELEV/ALT -27.0 M`) is **playable** — the 58 m headlight cone illuminates the crater terrain ahead clearly enough to navigate and arrive at the teaching hotspot (`s6_2_prospect_marker.png`, `conc=91.9%`).

---

## 2. Exact Blocker Receipt at `S6.5` (`freight_up` Missing Input Wire)

- `freight_up` is registered in `_registry.register_action("freight_up", ...)` (`surface_scene.gd:2879`) and implemented in `_run_freight_up()` (`surface_scene.gd:3022`).
- **Missing wire:** `freight_up` is **never** registered in `_register_interact_points()` (`_interact.register_point`), has **no** button in `UnitHudPanel` / `_refresh_hud()`, has **no** branch in `_on_hud_button()`, and has **no** world-tap collider.
- Consequently, with `rover_pos=(8.47, -0.58, 12.37)` (within `14.0 m` of elevator), `player_pos=(2.29, 0.06, 6.36)` (within `6.0 m` of elevator), and `elev_y=0.35`, the HUD (`evidence/s6/s6_blocked_S6.5.png`) shows only `C · SCAN`, `B · MARK`, `L · LAMP`, `TALK`, `M · MENU` — there is no player input path to load rover cargo onto the elevator (`freight_cargo`), and `deposit_hopper` (`surface_scene.gd:2887`) requires `_loop.get_freight_kg() > 0.05`.

---

## 3. New Warts Logged

1. **`freight_up` unwired (`surface_scene.gd:2879`):** Action exists in `_registry` only, missing from `_register_interact_points()` and `UnitHudPanel`.
2. **`board_rover` shadows `extract_marker_0` (`surface_scene.gd:3436, 3473`):** Dropping a marker from `Mode.DRIVING` places it at `rover_pos`; after `STEP DOWN`, `board_rover` (`radius 4.2 m`) takes `F` priority over `extract_marker_0` (`radius 4.5 m`), trapping players in `F · BOARD LTV ROVER` unless they step `> 4.2 m` clear of the rover before marking.
3. **Unlit prospect work-site mast (`s6_2_prospect_marker.png`):** `light_mast.glb` at the prospect site has no active light source, leaving `mining_rig.glb` dark outside the rover/helmet beam.

---

## 4. Regression Pack, APK & Git Verification

- **Headless Editor Load (`--headless --editor --quit`):** `Editor layout ready.`, 0 script errors.
- **Layer 1 (`GdUnit4 v6.2.3`, `addons\gdUnit4\runtest.cmd -a tests -c`):** **10/10 PASSED**, 0 errors, 0 failures, exit code `0`.
- **Layer 2 (`S1`–`S5`):** **ALL 5 PASSED** (`s1_belt_chain.py`, `s2_parked_gate.py`, `s3_optimus_v2.py`, `s4_descent_ride.py`, `s5_rover.py`).
- **APK & Emulator (`emulator-5554`):** Exported `game/build/shackleton-wave1.apk` (`--export-debug "PICO OpenXR arm64"`), installed (`Success`), verified via `dumpsys package com.shackleton2030.game`: `versionCode=66`, `versionName=0.22.3`.
- **Git Push (`origin/main`):** `git push origin master:main` moved `refs/heads/main` to `86ffc1b4c395e3778e0686e4a65d552b8a6a7e1e` (verified via `git ls-remote https://github.com/mcpmessenger/shackleton-2030.git refs/heads/main`).

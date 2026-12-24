# Shackleton 2030 — Airlock / Tunnel Fix Report (v0.2.5)

**Version:** `0.2.5` (`version/code=17`)  
**Base:** `0.2.4` (`00cfd06`)  
**Target:** `com.shackleton2030.game` on `emulator-5554` (PICO OpenXR arm64, stereo)  
**Directive:** `shackleton-airlock-fix-directive.md`

---

## 1. Part 0 — Crew Package Refresh
- Copied `C:\Users\senti\OneDrive\Desktop\crew (1)\crew\` verbatim over `game/crew/` (including `scripts/visor.gdshader` and `.uid` files), with zero edits to package files.
- Re-ran the Orion fit check (`evidence/wave26-beat4-logcat.txt`, `evidence/wave26-orion-fitcheck.png`):
  `[CREW] ORION_SEATED count=3 z_offset=-0.10 empty_seat=SeatPlayer` — zero PLSS clipping against Orion seatbacks.

---

## 2. Part 1 — Tunnel Fixes (`zero_g_rig.gd`, `orion_nds_tunnel.gd`)
1. **Continuous Pull Rail (`tunnel_center_rail`):** Single full-length centerline rail running `y = 4.05..6.25` at `z = -0.36`, grabbable at any point along its length (`tunnel_reach = 0.65 m`). Grabbing zeroes velocity; forward/back thrust slides strictly along tunnel Y at `0.35 m/s` with zero lateral drift; releasing leaves velocity at `0.00 m/s` and ambient drift disabled inside the tunnel.
2. **Speed Cap & Soft Centering:** Inside `4.20 <= y < 6.40`, total speed is capped at `0.45 m/s` (observed `[TUNNEL] MAX_SPEED v=0.450` on worst-case `[1.5, -1.5, 1.5]` entry), a radial spring centers toward `(0, 0)`, and radial wall bounce retention is `0.30`.
3. **Yaw-Only View:** Logged `[TUNNEL] POSE y=... roll=0.000 up=(0.000,1.000,0.000)` at 1 s intervals throughout the traverse.
4. **Anti-Stuck:**
   - Open `CeilingHatchDoor` swings `-95°` down into the cabin, clear of the `0.88 m` bore (`evidence/wave26-open-hatch.png`).
   - Hatchway close while occupied (`abs(y - HATCH_Y) < 0.42`) stays open with zero push force (`[TRANSFER] HATCH_BLOCKED target=hls reason=player_in_hatchway`).
   - Pressing `R` inside the tunnel resets to the nearest end (`y = 6.05` or `y = 4.45`): `[TUNNEL] RESET_NEAREST_END side=orion y=6.05`.

**Drill Log Excerpts (`evidence/wave26-tunnel-drills-logcat.txt`):**
```text
[TUNNEL] RAIL_GRAB hand=left y=4.45
[TUNNEL] RAIL_SLIDE dir=+1 y=4.45
[TUNNEL] RAIL_RELEASE y=5.50 vel=0.00
[TUNNEL] RESET_NEAREST_END side=orion y=6.05
[TUNNEL] MAX_SPEED v=0.450
```

---

## 3. Part 2 — Interactive Airlock Control Panel (`tunnel_airlock_panel`)
- Mounted one mid-tunnel `BeatPanel` at `(0.0, 5.20, 0.34)` facing `-Z`, reachable from both travel directions, updating only on state change (`_last_panel_sig`).
- Live status metrics: `MATE: MATED`, `ORION: OPEN|CLOSED|BLOCKED — CLEAR THE HATCHWAY`, `HLS: OPEN|CLOSED|BLOCKED — CLEAR THE HATCHWAY`, `PRESSURE: UNEQUALIZED|EQUALIZING...|EQUALIZED`.
- Controls: `ORION HATCH`, `HLS HATCH`, `EQUALIZE PRESSURE` (~2 s cycle; hatch open requests while unequalized equalize first, then open).

**Panel Log Excerpts (`evidence/wave26-panel-disp-logcat.txt`):**
```text
[AIRLOCK] PANEL control=orion_hatch action=open result=ok
[TRANSFER] ORION_HATCH state=OPEN zone=tunnel
[TRANSFER] HLS_HATCH state=OPEN zone=tunnel
[AIRLOCK] PANEL control=hls_hatch action=open result=ok
[TRANSFER] HATCH_BLOCKED target=hls reason=player_in_hatchway
[AIRLOCK] PANEL control=hls_hatch action=close result=blocked
```

---

## 4. Part 3 — Displays Are Handles (`zero_g_rig.gd`, `main.gd`)
- Clicking any game-served display (`ZeroGRig._open_fullscreen_display` and `main.gd` menu/beat panels) zeroes velocity and suppresses ambient drift before opening `GlassMonitorOverlay`, leaving the player at rest (`vel=0.00`) on close until thrust/push-off.

**Display-Handle Log Excerpts (`evidence/wave26-disp-grab-logcat.txt` & `evidence/wave26-panel-disp-logcat.txt`):**
```text
[DISPLAY] GRAB_STOP display=disp_mid_port vel_before=0.62
[DISPLAY] OPEN_FULLSCREEN id=disp_mid_port via=mouse vel=0.00 drift=false
[DISPLAY] CLOSE_FULLSCREEN id=disp_mid_port reason=fullscreen_toggle vel=0.00 drift=false
... (at rest: vel=0.00 drift=false)
[DISPLAY] GRAB_STOP display=tunnel_airlock_panel vel_before=0.03
[DISPLAY] OPEN_FULLSCREEN id=tunnel_airlock_panel via=mouse vel=0.00 drift=false
```

---

## 5. Performance & Error Summary
- **HLS Cabin steady FPS (`t >= 6.0 s`, `n=52`):** **56.20 FPS** average (target `>= 42.5`), `0` `ERROR:` lines (`evidence/wave26-cabin-fps-logcat.txt`).

---

## 6. Input & Fence Disclosure
- Automated drills used `user://verify_input.json` (`force_offline: true`, synthetic `teleport_head_world`, `set_vel`, `aim_world`, `aim_fs_uv`, `key_f`, `vert`, `reset`, and `lmb` segments) on `emulator-5554`.
- `verify_input.json` was removed afterward and `0.2.5` was relaunched cleanly at Mission Select.
- `game/orion_capsule/`, `game/crew/` (copied verbatim from `crew (1)`), `ship_state.gd`, `ship_computer.gd`, `callouts_wave1.json`, and `exterior_view.gd` were not edited.

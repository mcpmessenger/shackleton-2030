# Shackleton 2030 — Transfer Escape + Navigation Fix Report (v0.3.1)

**Version:** `0.3.1` (`version/code=19`)  
**Base:** `0.3.0` (`03e0c28`)  
**Target:** `com.shackleton2030.game` on `emulator-5554` (PICO OpenXR arm64, stereo)  
**Directive:** `shackleton-transfer-escape-fix-directive.md`

---

## 1. Part 0 — Orion Capsule Grabbing & Click-Routing Audit

### Click Chain Order Found & Updated (`ZeroGRig._step_locomotion`)
- **Audit finding (0.3.0):** On a click edge (`lmb`, `r_trig`, `l_trig`, `pad_a`), `ZeroGRig` checked:
  1. Active fullscreen `GlassMonitorOverlay` (`_fs_overlay.is_open()`)
  2. Game-served in-world display (`d_hit`, already guarded by `not rail_blocking` where a closer rail segment blocked the display tap)
  3. **Capsule controls (`_capsule_ref.raycast_control`)** — evaluated *without* checking whether `r_hit` (`ray_query` / `ctrl_ray` on a registered rail) hit a rail! If a click ray hit both a forward capsule rail and a nearby Orion panel switch/MDU button, `_capsule_ref.press_control` set `consumed = true` (`_display_consumed_lmb = true`), preventing the rail grab from starting.
  4. Cabin crew seats (`_raycast_seats`)
  5. Dual-hand rail grab (`eff_left_grip` / `eff_right_grip`).
- **Fix:** Guarded `_capsule_ref.raycast_control` with `if not bool(r_hit.get("hit", false)):` so any click hitting a registered handrail wins over a capsule control press, while controls continue to receive clicks whenever no rail is hit.
- **Fixture collider audit:** `fixture_colliders` only run when `h0.y < 4.20` (HLS cabin); zero cabin fixture colliders run inside the tunnel or Orion capsule volume.

### Capsule Containment Fix (`ZeroGRig._get_orion_station` + `_enforce_cabin_bounds`)
- Replaced the legacy `1.25 m` circle around `(0, ·, 0.15)` (which clipped the far ends of `RailForwardPort` and `RailForwardStbd` at `x = ±1.31`) with the exact superellipse station profile from `orion_shell.gd` (`STATIONS`, `z_cap = y_world - 8.40`, `0.05 m` wall clearance).
- Every endpoint across all 5 registered capsule rails sits comfortably inside the allowed volume (`u <= 0.889 < 1.0`), so holding any rail never triggers an inward push, while outer hull containment remains active.

### 5-Rail Capsule Grab Drill (`evidence/wave31-capsule-rails-logcat.txt`)
All 5 capsule rails were approached at `0.62–0.65 m/s`, click-grabbed (`via=mouse_ray`), arrested to `vel=0.00`, held for `> 5.0 s` with `vel=0.00` throughout (including `x = ±1.33` on the forward pair), and released cleanly (`0` `ERROR:` lines):
```text
[FLOAT] GRAB hand=left kind=rail id=orion_railoverheadport via=mouse_ray arrested_speed=0.65 vel=0.00
... (held 5.35s at pos=(-0.65,8.50,-0.32) vel=0.00)
[FLOAT] RELEASE id=orion_railoverheadport push_speed=0.00 v=(0.000,0.000,0.000) drift=false
[FLOAT] GRAB hand=left kind=rail id=orion_railoverheadstbd via=mouse_ray arrested_speed=0.65 vel=0.00
... (held 5.30s at pos=(0.65,8.50,-0.33) vel=0.00)
[FLOAT] RELEASE id=orion_railoverheadstbd push_speed=0.00 v=(0.000,0.000,0.000) drift=false
[FLOAT] GRAB hand=left kind=rail id=orion_railforwardport via=mouse_ray arrested_speed=0.62 vel=0.00
... (held 5.30s at pos=(-1.33,7.25,0.08) vel=0.00)
[FLOAT] RELEASE id=orion_railforwardport push_speed=0.00 v=(0.000,0.000,0.000) drift=false
[FLOAT] GRAB hand=left kind=rail id=orion_railforwardstbd via=mouse_ray arrested_speed=0.62 vel=0.00
... (held 5.33s at pos=(1.33,7.25,0.08) vel=0.00)
[FLOAT] RELEASE id=orion_railforwardstbd push_speed=0.00 v=(0.000,0.000,0.000) drift=false
[FLOAT] GRAB hand=left kind=rail id=orion_railaft via=mouse_ray arrested_speed=0.63 vel=0.00
... (held 5.32s at pos=(0.00,9.53,0.04) vel=0.00)
[FLOAT] RELEASE id=orion_railaft push_speed=0.00 v=(0.000,0.000,0.000) drift=false
```

---

## 2. Part 1 — Sealed Traverse Path & Hatch-Sweep Open Guard
- **Sealed Mate-Plane Annuli:** Added `MatePlaneBlockerCollar` nodes at both mate planes (`y = 4.20` and `y = 6.25`) and tightened analytical mate-plane collars so:
  - At the Orion nose mate plane (`y = 6.40..6.48`), any off-axis motion (`r > 0.28 m`) hits the solid annular nose bulkhead (`y >= 6.48`), and traversal through the open hatch clamps `r <= 0.24 m`.
  - At the HLS ceiling mate plane (`y = 3.92..4.20`), only `r <= 0.28 m` under an open HLS hatch can rise above `max_y` (`3.92 m`), clamped to `r <= 0.24 m`; everywhere else hits the solid cabin ceiling.
- **Hatch-Sweep Occupation Guard (Open & Close):** Extended `OrionNdsTunnel.set_orion_hatch()`, `set_hls_hatch()`, and the capsule `hatch_fwd` button handler to block **opening** as well as closing whenever `abs(head.y - HATCH_Y) < 0.42 m`, keeping the panel in `BLOCKED — CLEAR THE HATCHWAY` with zero push force.

### Leak-Probe & Hatch-Sweep Log Excerpts (`evidence/wave31-leak-rescue-guide-logcat.txt`)
```text
[TRANSFER] HATCH_BLOCKED target=hls reason=player_in_hatchway action=open
[TRANSFER] HATCH_BLOCKED target=orion reason=player_in_hatchway action=open
[AIRLOCK] PANEL control=orion_hatch action=open result=blocked
[LEAK_PROBE] tag=orion_mate_annulus_pos_x phase=start pos=(0.42,6.55,0.00) vel=(0.35,-0.45,0.25) inside=true
[LEAK_PROBE] tag=orion_mate_annulus_pos_x phase=end pos=(0.78,6.87,0.26) vel=(0.24,0.31,0.17) inside=true
[LEAK_PROBE] tag=orion_mate_annulus_diag phase=start pos=(-0.30,6.52,-0.35) vel=(-0.30,-0.45,-0.35) inside=true
[LEAK_PROBE] tag=orion_mate_annulus_diag phase=end pos=(-0.37,6.83,-0.37) vel=(0.11,0.22,0.20) inside=true
[LEAK_PROBE] tag=orion_mate_from_bore phase=start pos=(0.18,6.15,0.18) vel=(0.45,0.35,0.45) inside=true
[LEAK_PROBE] tag=orion_mate_from_bore phase=end pos=(0.05,6.25,0.05) vel=(-0.06,0.07,-0.06) inside=true
[LEAK_PROBE] tag=hls_mate_annulus_from_cabin phase=start pos=(0.45,3.88,-0.35) vel=(0.30,0.45,-0.30) inside=true
[LEAK_PROBE] tag=hls_mate_annulus_from_cabin phase=end pos=(0.75,3.41,-0.65) vel=(0.21,-0.31,-0.21) inside=true
[LEAK_PROBE] tag=hls_mate_from_bore phase=start pos=(-0.18,4.30,0.18) vel=(-0.45,-0.35,0.45) inside=true
[LEAK_PROBE] tag=hls_mate_from_bore phase=end pos=(-0.05,4.20,0.05) vel=(0.06,-0.07,-0.06) inside=true
```

---

## 3. Part 2 — Outside-Vehicle Rescue (`ZeroGRig` + `OrionNdsTunnel`)
- Added radial bounds to `_in_tunnel_zone()` and `_is_inside_any_interior_zone()` (`cabin`, `tunnel`, `orion`) so positions outside the vehicle hull classify as `"outside"`.
- After `5.0 s` continuously outside all interior zones, `RigGlassHudPrompt` displays `"YOU ARE OUTSIDE THE VEHICLE — PRESS R TO RETURN INSIDE"` (`[RESCUE] PROMPT_SHOWN`).
- Pressing `R` (or gamepad Start) while outside returns the player directly to `SPAWN_HEAD_WORLD` `(0.00, 1.80, 1.85)` inside the cabin with velocity zeroed:
```text
[TRANSFER] ZONE_CHANGE from=tunnel to=outside y=5.00 vel=0.00
[RESCUE] PROMPT_SHOWN outside_sec=5.02
[RESCUE] RETURN_INSIDE from_zone=outside pos=(12.00,5.00,12.00)
[TRANSFER] ZONE_CHANGE from=outside to=cabin y=1.80 vel=0.00
```

---

## 4. Part 3 — Follow-the-Lights Tunnel Guidance (`orion_nds_tunnel.gd`)
- Added bidirectional emissive cyan chevron strips (`TunnelChevronL` / `TunnelChevronR`) flanking `tunnel_center_rail` along the bore, pointing outward from mid-tunnel (`y = 5.15`) toward each hatch.
- Added emissive pulsing goal rings (`OrionGoalRing` at `y = 6.06`, `HlsGoalRing` at `y = 4.24`) that pulse toward the far destination hatch while in the tunnel and turn off upon arrival.
- Added once-per-entry glass HUD guidance line `"FOLLOW THE LIGHTS — GRAB THE RAIL TO SLIDE."` (`[TUNNEL] ENTRY_HINT_SHOWN`).
- Captured settled rendered mid-tunnel frame (`evidence/wave31-tunnel-guidance.png`, `363,338` bytes — visually verified, zero transition spinner).

---

## 5. Regression & Fence Disclosure
- **0.2.5 Regression (`evidence/wave31-leak-rescue-guide-logcat.txt`):** `[TUNNEL] MAX_SPEED v=0.450`, `[TUNNEL] POSE ... roll=0.000 up=(0.000,1.000,0.000)`, `[TUNNEL] RAIL_GRAB` / `RAIL_SLIDE dir=-1` / `RAIL_RELEASE y=5.05 vel=0.00`, `[AIRLOCK] PANEL` controls, and `[DISPLAY] GRAB_STOP` all passed with **`0` `ERROR:` lines**.
- **Input & Fences:** Automated verification used `user://verify_input.json` (`force_offline: true`), removed afterward before relaunching `0.3.1` cleanly at Mission Select. `game/orion_capsule/`, `game/crew/`, `game/mission_control/`, cabin float constants, tunnel bore radius, and rail slide speed were not modified.

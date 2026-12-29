# ROUND S6 REPORT — End-to-End Mining Loop Proof Run (RED / BLOCKED AT S6.2)

**Repo:** `C:\Users\senti\shackleton-2028` (Godot `4.8.stable`)  
**Scenario:** `game/tests/scenarios/s6_mining_loop.py`  
**Game Code Changes:** **NONE** (proof-only round; stopped at the first real-player blocker without forcing state or patching code).

---

## 1. Stage Verdict Table

| Stage | Description | Before State | After State | Verdict | Evidence |
|---|---|---|---|---|---|
| `S6.1` | Enter (`NEW GAME` -> wake -> descent -> unbuckle -> Deck 1 -> Deck 2 -> Airlock -> Elevator -> Surface) | `active_mode=mission_select` | `_player_deck=2`, `_on_airlock_deck=false`, `mode=1 (WALKING)`, `player_pos=(0.0, 0.36, 7.60)`, `site_reserves` initialized for 4 sites (`256.8`, `509.4`, `219.2`, `283.3` kg) | **PASS** | `evidence/s6/s6_1_surface.png` |
| `S6.2` | Prospect (`scanner_active=true`, board rover, drive to `(268, 18)`, drop marker) | `scanner_active=false`, `rover_pos=(-22.0, -3.93, -28.0)`, `mode=1` | `scanner_active=true`, `mode=2 (DRIVING)`, `rover_pos=(66.33, -12.29, -19.88)` — **hard-stopped ~202 m short of `(268, 18)`** despite full `KEY_W` throttle (`key=(0.00,-1.00)`) | **BLOCKED** | `evidence/s6/s6_blocked_S6.2.png` |
| `S6.3` | Extract at marker | — | — | **NOT RUN** (stopped at S6.2) | — |
| `S6.4` | Haul (surface) | — | — | **NOT RUN** (stopped at S6.2) | — |
| `S6.5` | Haul (up to Deck 2 hopper) | — | — | **NOT RUN** (stopped at S6.2) | — |
| `S6.6` | Process batch at Deck 2 ISRU | — | — | **NOT RUN** (stopped at S6.2) | — |
| `S6.7` | Bank shipment at Cargo Depot | — | — | **NOT RUN** (stopped at S6.2) | — |

---

## 2. Exact Blocker Receipt (`S6.2`)

### Missing / Conflicting Wire
In `game/scripts/surface_scene.gd` lines **4391–4395** (`_tick_driving`):
```gdscript
	# Keep rover on the sunlit rim (never enters deep shadow route)
	if rover_pos.x > 65.0 and throt > 0.0:
		var fwd_test := Vector3(-sin(rover_yaw), 0.0, -cos(rover_yaw))
		if fwd_test.x > 0.2:
			throt = 0.0
```
Meanwhile, **every** prospecting/mining hotspot in `PROSPECT_HOTSPOTS` (`surface_scene.gd` lines **70–75**) lies deep east of `x = 65.0`:
- Site 1 (teaching hotspot): `(268.0, 18.0)` (`peak = 88.0`)
- Site 2: `(305.0, -34.0)` (`peak = 94.0`)
- Site 3: `(288.0, 58.0)` (`peak = 78.0`)
- Site 4: `(252.0, -68.0)` (`peak = 72.0`)

Because `_tick_driving()` zeroes forward throttle whenever `rover_pos.x > 65.0` and `fwd_test.x > 0.2`, the LTV rover hits an **invisible, silent wall at `x ≈ 66.3`** — `202 m` short of the teaching hotspot `(268, 18)` — with no HUD refusal message or warning. The player cannot drive the rover to any mining site.

### Full `LoopState` & `SurfaceScene` Dump at Stop (`BLOCKED_S6.2`)
```json
{
  "site_reserves": {
    "1": {"initial_kg": 256.8, "logged_reserve": true, "remaining_kg": 256.8},
    "2": {"initial_kg": 509.4, "logged_reserve": true, "remaining_kg": 509.4},
    "3": {"initial_kg": 219.2, "logged_reserve": true, "remaining_kg": 219.2},
    "4": {"initial_kg": 283.3, "logged_reserve": true, "remaining_kg": 283.3}
  },
  "rover_cargo": [],
  "freight_cargo": [],
  "stockpile_kg": 0,
  "stockpile_ice_kg": 0,
  "processing": false,
  "process_timer": 0,
  "tank_water_L": 0,
  "tank_o2_kg": 0,
  "tank_h2_kg": 0,
  "residue_kg": 0,
  "depot_shipments": 0,
  "depot_water_L": 0,
  "depot_h2_kg": 0,
  "mode": 2,
  "_on_airlock_deck": false,
  "_player_deck": 2,
  "_carrying_canister": false,
  "_carry_kind": "regolith",
  "player_pos": [66.6824188232422, -11.3273992538452, -20.3024253845215],
  "rover_pos": [66.3273468017578, -12.2926864624023, -19.8826084136963],
  "elev_y": 0.35
}
```

---

## 3. Wart List Observed During Run

1. **Silent invisible rover boundary (`surface_scene.gd:4391-4395`):** Rover stops dead at `x > 65.0` facing east with zero UI feedback, blocking all 4 mining hotspots (`x = 252..305`).
2. **HUD button label overflow (`evidence/s6/s6_1_surface.png`):** `F · INSPECT LANDING LEGS` overflows its `210 px` button rect and collides with `C · SCAN (OFF)`.
3. **HUD transcript overlap in `Mode.DRIVING` (`evidence/s6/s6_blocked_S6.2.png`):** The second button row (`C · SCAN`, `B · MARK`, `F · STOP`, `STEP DOWN`, `M · MENU`) overlaps the `MISSION AUDIO · TRANSCRIPT` header below it.
4. **Deck 1 floating prompt / HUD overlap (`evidence/s6/s6_blocked_S6.1.png`):** Floating 3D label `CLICK THE HATCH — DOWN TO DECK 2 AIRLOCK` overlaps the top-right edge of `UnitHudPanel` (`NOMINAL [EXPAND]`), and the Deck 1 hull wall blows out under the headlamp.
5. **Terrain seam line (`evidence/s6/s6_1_surface.png`):** A bright grid/seam line is visible on the regolith directly ahead of the elevator exit.
6. **Elevator ride duration (`S6.1`):** Riding down `35 m` takes ~50 seconds real time.

---

## 4. Git Push Verification

- `git push origin master:main` moved `refs/heads/main` to `d022bdb0ab520dad6f51a95c05376d66d3993f4e` (verified via `git ls-remote https://github.com/mcpmessenger/shackleton-2030.git refs/heads/main`).

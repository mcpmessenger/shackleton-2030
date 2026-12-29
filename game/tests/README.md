# Shackleton 2030 — Regression Pack

## Layer 1 — GdUnit4 Headless Suite (`v6.2.3`)

Run all unit/integration tests (`T1`–`T5`) headlessly from `game/` (exits nonzero on failure):

```powershell
$env:GODOT_BIN="C:\Users\senti\Godot\Godot_v4.8-stable_win64_console.exe"; cmd /c "addons\gdUnit4\runtest.cmd -a tests -c"
```

### Inventory
- `test_belt_rules.gd` (`T1`) — HUD unbuckle when landed + belted; non-silent belt refusal before touchdown; sit/unbuckle symmetry in `ORBIT_HOLD` and `LANDED`.
- `test_hud_dispatcher.gd` (`T2`) — Static completeness audit: every `UnitHudPanel` button ID in `_refresh_hud()` must have a handling branch in `SurfaceScene._on_hud_button()`.
- `test_parked_gate.gd` (`T3`) — `_enter_mode()` blocks `mission_control`, `beat4`, `beat5` (stays at `mission_select`) and admits `NEW GAME` + direct entries.
- `test_drag_click.gd` (`T4`) — `SharedLook` drag/click separation (`DRAG_THRESHOLD_PX`).
- `test_mining_math.gd` (`T5`) — Seed `20300624` deterministic reserves & `53.7 kg` yield; 100 kg ISRU split (`60.0 kg` water, `40.0 kg` at 8:1 O2:H2); `200.0 kg` rover cap; `>= 60.0%` prospect threshold.

---

## Layer 2 — Breakpoint MCP Live Scenarios (`game/tests/scenarios/`)

Requires `npx breakpoint-mcp` (Node 18+) and `GODOT_BIN` (defaults to `C:\Users\senti\Godot\Godot_v4.8-stable_win64.exe`). Each script prints per-step `PASS`/`FAIL` and exits nonzero on failure:

- **S1 — Belt Chain** (menu -> `NEW GAME` -> wake -> descent -> `SEATED_HELD` drag -> HUD `UNBUCKLE` -> floor hatch -> Deck 1):
  ```powershell
  python game/tests/scenarios/s1_belt_chain.py
  ```
- **S2 — Parked Gate** (expanded panel click + number keys on `1`/`4`/`5` blocked; `0` and `7` regressions):
  ```powershell
  python game/tests/scenarios/s2_parked_gate.py
  ```
- **S3 — OptimusPlayer v2** (seated eye `1.248`, layer-20 FP head cull, standing eye `1.620`):
  ```powershell
  python game/tests/scenarios/s3_optimus_v2.py
  ```
- **S4 — Descent Ride Pinning** (belted full descent, same-frame head-vs-seat offset `<= 0.05 m` at every phase):
  ```powershell
  python game/tests/scenarios/s4_descent_ride.py
  ```
- **S5 — Rover Seat & Clickable Drive** (board rover, side + FP screenshots, hold HUD `FWD` / `LEFT`, decel to 0, `exit_rover`):
  ```powershell
  python game/tests/scenarios/s5_rover.py
  ```

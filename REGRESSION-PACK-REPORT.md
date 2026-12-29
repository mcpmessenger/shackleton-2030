# Shackleton 2030 — Regression Pack Report

**Date:** Dec 28, 2026  
**Target Build:** `0.21.5` (`versionCode 60`, no version bump / no APK / zero game-code changes)  
**GdUnit4 Version:** `v6.2.3` (MIT, installed in `game/addons/gdUnit4/` and enabled in `game/project.godot`)  
**Editor Load Check:** `Godot_v4.8-stable_win64_console.exe --headless --editor --path game --quit` -> `Editor layout ready.` (**0 script errors**).

---

## Test Inventory

### Layer 1 — GdUnit4 Headless (`game/tests/`)
| ID | File | Cases | Coverage |
|---|---|---|---|
| T1 | `test_belt_rules.gd` | 3 | HUD unbuckle when landed+belted; non-silent refusal before touchdown; sit/unbuckle symmetry in `ORBIT_HOLD` & `LANDED` |
| T2 | `test_hud_dispatcher.gd` | 1 | Every `UnitHudPanel` button ID emitted in `_refresh_hud()` has a handling branch in `_on_hud_button()` |
| T3 | `test_parked_gate.gd` | 1 | `_enter_mode()` blocks `mission_control`, `beat4`, `beat5` (stays at `mission_select`) and admits `descent` + `NEW GAME` |
| T4 | `test_drag_click.gd` | 2 | `SharedLook` true click (`<= DRAG_THRESHOLD_PX`) vs drag rejection (`> DRAG_THRESHOLD_PX`) |
| T5 | `test_mining_math.gd` | 3 | Seed `20300624` `53.7 kg` yield; 100 kg batch (`60.0 kg` water, `35.6 kg` O2 + `4.4 kg` H2); `200.0 kg` cap; `>= 60.0%` prospect threshold |

### Layer 2 — Breakpoint MCP Scenarios (`game/tests/scenarios/`)
| ID | File | Steps | Coverage |
|---|---|---|---|
| S1 | `s1_belt_chain.py` | 7 | Full belt chain: menu -> `NEW GAME` -> wake -> descent -> `SEATED_HELD` drag -> HUD `UNBUCKLE` -> floor hatch -> Deck 1 |
| S2 | `s2_parked_gate.py` | 9 | Expanded panel click + number keys on `mission_control`, `beat4`, `beat5` blocked + log assertions + `KEY_0` / `KEY_7` regressions |
| S3 | `s3_optimus_v2.py` | 3 | OptimusPlayer v2 seated eye `1.248`, layer-20 FP head cull (`cull_mask=13`), standing eye `1.620` |

---

## Layer 1 Green Run Output

Command: `$env:GODOT_BIN="C:\Users\senti\Godot\Godot_v4.8-stable_win64_console.exe"; cmd /c "addons\gdUnit4\runtest.cmd -a tests -c"`

```text
Run Test Suite: res://tests/test_belt_rules.gd
  res://tests/test_belt_rules.gd > test_hud_unbuckle_when_landed_and_belted PASSED 2ms
  res://tests/test_belt_rules.gd > test_belt_refusal_before_touchdown_is_nonsilent PASSED 2ms
  res://tests/test_belt_rules.gd > test_sit_and_unbuckle_symmetry_in_orbit_hold_and_landed PASSED 2ms
Statistics: 3 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 22ms

Run Test Suite: res://tests/test_drag_click.gd
  res://tests/test_drag_click.gd > test_true_click_within_threshold_is_not_a_drag PASSED 1ms
  res://tests/test_drag_click.gd > test_pointer_drag_beyond_threshold_is_rejected_as_drag PASSED 3ms
Statistics: 2 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 18ms

Run Test Suite: res://tests/test_hud_dispatcher.gd
  res://tests/test_hud_dispatcher.gd > test_every_unit_hud_button_id_is_handled_in_on_hud_button PASSED 4ms
Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 19ms

Run Test Suite: res://tests/test_mining_math.gd
  res://tests/test_mining_math.gd > test_first_dig_yield_and_deterministic_reserves_seed_20300624 PASSED 3ms
  res://tests/test_mining_math.gd > test_processing_100kg_splits_60_water_and_40_at_8_to_1_o2_h2 PASSED 2ms
  res://tests/test_mining_math.gd > test_rover_cargo_capacity_and_prospect_threshold PASSED 3ms
Statistics: 3 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 22ms

Run Test Suite: res://tests/test_parked_gate.gd
  res://tests/test_parked_gate.gd > test_parked_beats_are_blocked_and_active_beats_admitted PASSED 1s 116ms
Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 1s 130ms

Overall Summary: 10 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |
Executed test suites: (5/5)
Executed test cases : (10/10)
Total execution time: 1s 211ms
Exit code: 0
```

---

## Mandatory Teeth Check Output

Temporarily removed `elif btn_id == "unbuckle_seatbelt": _registry.execute("unbuckle_seatbelt")` from `SurfaceScene._on_hud_button()`, ran `addons\gdUnit4\runtest.cmd -a tests -c`, then restored the branch and re-ran green:

```text
Run Test Suite: res://tests/test_belt_rules.gd
  res://tests/test_belt_rules.gd > test_hud_unbuckle_when_landed_and_belted FAILED 3ms
  Report:
  Expecting: 'false' but is 'true'	at 'test_hud_unbuckle_when_landed_and_belted' in res://tests/test_belt_rules.gd:21
Statistics: 3 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans | FAILED 24ms

Run Test Suite: res://tests/test_hud_dispatcher.gd
  res://tests/test_hud_dispatcher.gd > test_every_unit_hud_button_id_is_handled_in_on_hud_button FAILED 4ms
  Report:
  Unhandled UnitHudPanel button ID in SurfaceScene._on_hud_button(): 'unbuckle_seatbelt'	at 'test_every_unit_hud_button_id_is_handled_in_on_hud_button' in res://tests/test_hud_dispatcher.gd:41
Statistics: 1 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans | FAILED 19ms

Overall Summary: 10 test cases | 0 errors | 2 failures | 0 flaky | 0 skipped | 0 orphans |
Exit code: 100
Run tests ends with 100
```

---

## Layer 2 Scenario Results

### S1 (`s1_belt_chain.py`) — Exit Code `0`
```text
[PASS] S1.1 launch_game — bridge_ready=True
[PASS] S1.2 new_game_enter — active_mode=surface
[PASS] S1.3 wake_handover — _wake_active=False
[PASS] S1.4 touchdown_seated_held — _flight_stage=0, _is_belted=True
[PASS] S1.5 seated_held_drag — yaw -0.4189->0.2211, pitch -0.2094->0.1106
[PASS] S1.6 hud_unbuckle_click — [SEAT] UNBUCKLED logged, _is_belted=False
[PASS] S1.7 floor_hatch_deck1 — _player_deck=1
```

### S2 (`s2_parked_gate.py`) — Exit Code `0`
```text
[PASS] S2.1 launch_game — bridge_ready=True
[PASS] S2.2 gate_mission_control — click + key stayed at mission_select
[PASS] S2.2 gate_beat4 — click + key stayed at mission_select
[PASS] S2.2 gate_beat5 — click + key stayed at mission_select
[PASS] S2.3 log_mission_control — blocked=True, started=False
[PASS] S2.3 log_beat4 — blocked=True, started=False
[PASS] S2.3 log_beat5 — blocked=True, started=False
[PASS] S2.4 regression_new_game — active_mode=surface
[PASS] S2.5 regression_direct_descent — active_mode=descent
```

### S3 (`s3_optimus_v2.py`) — Exit Code `0`
```text
[PASS] S3.1 launch_game — bridge_ready=True
[PASS] S3.2 seated_eye_and_fp_layer20 — eye_height=1.248, cull_mask=13
[PASS] S3.3 standing_eye_height — eye_height=1.615
```

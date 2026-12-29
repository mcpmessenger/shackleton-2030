# Shackleton 2030 — Round 0.21.3 Report: HUD UNBUCKLE Dispatcher Fix

**Version:** `0.21.3` (`versionCode 58`)  
**Base Commit:** `38e98b6`  
**Date:** Dec 28, 2026  

---

## Diagnosis & Fix

- **Root Cause:** In `game/scripts/surface_scene.gd`, `UnitHudPanel` (`panel`) emits button `"id": "unbuckle_seatbelt"` in `_refresh_hud()` (lines 5102 and 5122) while belted, and `panel.button_pressed` is connected to `SurfaceScene._on_hud_button(btn_id: String)` (line 2022). `_on_hud_button()` (lines 2190–2216) had no `elif btn_id == "unbuckle_seatbelt":` branch, so display-route clicks logged `[DISPLAY] TAP id=unit_hud_panel ctrl=unbuckle_seatbelt state=PRESSED` and were silently dropped.
- **Fix (`game/scripts/surface_scene.gd`):** Added `elif btn_id == "unbuckle_seatbelt": _registry.execute("unbuckle_seatbelt")` in `_on_hud_button()`, matching the world-tap route (`L4901–4902`).
- **Version Bump (`game/export_presets.cfg`):** `version/name="0.21.3"`, `version/code=58`.

---

## Completeness Audit: `UnitHudPanel` Button IDs vs `_on_hud_button()`

All button IDs emitted by `SurfaceScene._refresh_hud()` (`game/scripts/surface_scene.gd:5100–5165`) across every state (`_is_belted`, `Mode.ELEVATOR`, `Mode.DRIVING`, `_on_airlock_deck`, EVA surface with/without context):

| Button ID | `_refresh_hud()` Lines | `_on_hud_button()` Handler | Status |
|---|---|---|---|
| `unbuckle_seatbelt` | 5102, 5122 | `_registry.execute("unbuckle_seatbelt")` | **FIXED** (was missing) |
| `voice_ptt` | 5103, 5109, 5123, 5143, 5146, 5163 | `_voice.begin_ptt()` / `_voice.end_ptt(_registry)` | Handled |
| `menu` | 5104, 5110, 5118, 5124, 5144, 5147, 5156, 5164 | `_registry.execute("menu")` | Handled |
| `reset_airlock` | 5108 | `_registry.execute("respawn_airlock")` | Handled |
| `toggle_scanner` | 5114, 5153, 5160 | `toggle_scanner()` | Handled |
| `drop_marker` | 5115, 5154, 5161 | `drop_survey_marker()` | Handled |
| `interact` | 5116 | `_interact.trigger_active(player_pos, "chip")` | Handled |
| `exit_rover` | 5117 | `exit_rover()` | Handled |
| `ctx_interact` | 5142, 5152 | `_interact.trigger_active(player_pos, "chip")` | Handled |
| `headlights` | 5155, 5162 | `toggle_headlights()` | Handled |

No other unhandled `UnitHudPanel` button IDs exist.

---

## End-to-End MCP Proof Chain

Driven from the Godot 4.8 desktop build via `breakpoint-mcp` (`godot_run_project`, `runtime_inject_input`, `runtime_get_property`, `runtime_call_method`, `runtime_get_log`, `runtime_screenshot`).

| Step | Assertion | Result | Screenshot |
|---|---|---|---|
| 1. Mission select (`mission_select`) | `active_mode == "mission_select"`, `bridge_ready == true` | **PASS** | `01_menu.png` |
| 2. NEW GAME (`KEY_0` via `runtime_inject_input`) | `active_mode == "surface"` (`ORBIT_HOLD`, `_player_deck == 0`, `_is_belted == true`) | **PASS** | — |
| 3. Wake -> take control (`runtime_inject_input` LMB `(640, 360)`) | `_wake_active == false` | **PASS** | `02_cabin_orbit.png` |
| 4. Descent -> touchdown (`begin_cabin_descent()` + poll) | `_flight_stage == 0` (`LANDED`), `_is_belted == true` (26.1s) | **PASS** | `03_landed_held.png` |
| 5. **(a) `SEATED_HELD` drag-look** (`runtime_inject_input` RMB `(640, 360)` -> `(440, 260)`) | `look_yaw`: `-0.4189` -> `0.2211`; `look_pitch`: `-0.2094` -> `0.1106` (both changed; `03` vs `04` visibly differ) | **PASS** | `04_after_drag.png` |
| 6. **(b) Click HUD `UNBUCKLE` button** (`runtime_inject_input` LMB `(285.2, 448.6)` on `UnitHudPanel`) | `[DISPLAY] TAP id=unit_hud_panel ctrl=unbuckle_seatbelt state=PRESSED fs=true`; `_is_belted == false`; `[SEAT] UNBUCKLED deck=float_cabin pos=(-1.15,40.80,1.10)` in log | **PASS** | `05_unbuckled.png` |
| 7. **(c) Click floor hatch** (`runtime_inject_input` LMB `(509.1, 290.1)` on `FloatFloorHatchTransit`) | `_player_deck == 1` (3.82s transit) | **PASS** | `06_deck1.png` |

---

## Build & Install

- Exported `game/build/shackleton-wave1.apk` (`0.21.3`, `versionCode 58`) and installed on `emulator-5554`.

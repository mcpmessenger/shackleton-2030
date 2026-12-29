# Shackleton 2030 — Round 0.21.5 Report: Gate Parked Beats (1, 4, 5)

**Version:** `0.21.5` (`versionCode 60`)  
**Base Commit:** `a1401db`  
**Date:** Dec 28, 2026  

---

## Changes

- **`game/scripts/main.gd` (`_enter_mode`):** Added a single-point gate at the top of `_enter_mode()` (before `_clear_active()`) for `"mission_control"`, `"beat4"`, and `"beat5"`. Because every input route (floating/expanded panel clicks, XR ray select, gamepad A, `KEY_1`/`KEY_4`/`KEY_5`, and `start_mode`) funnels through `_enter_mode()`, all routes are covered at one choke point. When triggered, it logs `[GAME] BLOCKED parked=<mode>`, calls `MissionSelectScene.show_parked_notice(mode)`, and returns without leaving `mission_select`.
- **`game/scripts/mission_select.gd` (`show_parked_notice`, `_refresh_panel`):** Keeps all `(PROLOGUE / PARKED)` rows visible and intact, preserves the two-stage expand-on-first-click panel behavior, highlights the tapped/pressed parked row with `"PARKED — NOT IN THIS BUILD"`, and updates the panel caption to `"PARKED — NOT IN THIS BUILD  ·  SELECT 0 NEW GAME OR 6–8 DIRECT"`.
- **`game/export_presets.cfg`:** Bumped to `version/name="0.21.5"`, `version/code=60`.
- **Editor Load:** `Godot_v4.8-stable_win64_console.exe --headless --editor --path game --quit` completed (`Editor layout ready.`) with **0 script errors**.

---

## Per-Beat Gate Table (`evidence/parked-gate/`)

Verified in a live editor run via `breakpoint-mcp` (`godot_run_project`, `runtime_inject_input`, `runtime_get_property`, `runtime_get_log`, `runtime_screenshot`):

| Beat | Route Tried | Started? | Feedback Shown |
|---|---|---|---|
| `1` (`mission_control`) | Expanded panel row click + `KEY_1` (49) | **No** (`active_mode == "mission_select"`, `[GAME] BLOCKED parked=mission_control`, 0 `[GAME] START parked=mission_control`) | Row highlighted + `"PARKED — NOT IN THIS BUILD"` |
| `4` (`beat4`) | Expanded panel row click + `KEY_4` (52) | **No** (`active_mode == "mission_select"`, `[GAME] BLOCKED parked=beat4`, 0 `[GAME] START parked=beat4`) | Row highlighted + `"PARKED — NOT IN THIS BUILD"` |
| `5` (`beat5`) | Expanded panel row click + `KEY_5` (53) | **No** (`active_mode == "mission_select"`, `[GAME] BLOCKED parked=beat5`, 0 `[GAME] START parked=beat5`) | Row highlighted + `"PARKED — NOT IN THIS BUILD"` (`01_parked_feedback.png`) |

---

## Regression Results

| Check | Driven How | Result | Screenshot |
|---|---|---|---|
| `0 · NEW GAME` (HLS spine) | `KEY_0` (48) via `runtime_inject_input` | **PASS** — left `mission_select` into `surface` (`SurfaceScene` HLS cabin spine) | `02_new_game_started.png` |
| `7 · POWERED DESCENT` (direct) | `KEY_7` (55) via `runtime_inject_input` after `KEY_M` return | **PASS** — entered `descent` (`DescentScene`) | `03_direct_descent.png` |
| Return to Mission Select | `KEY_M` (77) via `runtime_inject_input` | **PASS** — returned to `mission_select` | `04_returned_menu.png` |

---

## Build & Install

- Exported `game/build/shackleton-wave1.apk` (`0.21.5`, `versionCode 60`) and installed on `emulator-5554`.

# Shackleton 2030 — One Console Report (`0.11.0`, `versionCode 36`)

**Base commit:** `568118f` (`0.10.0`)
**Version:** `0.11.0` (`version/code=36` in `game/export_presets.cfg`)
**APK:** `game/build/shackleton-wave1.apk`

---

## 1. `ActionRegistry` (`game/scripts/action_registry.gd`)

All F chips, HUD buttons, `ConsoleKit` buttons, and `VoiceLayer` commands route through a single `ActionRegistry` (`{id, label, available() -> bool, refusal() -> String, run(), dev_only}`).

### Surface (`surface_scene.gd`) Registered Actions

| ID | Label | Availability Gate | Refusal Hint | `dev_only` |
|---|---|---|---|---|
| `climb_deck2` | `CLIMB DOWN` | `_on_airlock_deck and _player_deck == 1` | `ON DECK 2` | `false` |
| `climb_deck1` | `CLIMB UP` | `_on_airlock_deck and _player_deck == 2` | `ON DECK 1` | `false` |
| `enter_airlock` | `ENTER AIRLOCK` | `_on_airlock_deck and _player_deck == 2 and player_pos.z < 2.8` | `ALREADY IN AIRLOCK` | `false` |
| `exit_airlock_deck` | `TO AIRLOCK DECK` | `_on_airlock_deck and _player_deck == 2 and player_pos.z >= 2.8 and player_pos.z <= 4.7` | `NOT IN AIRLOCK` | `false` |
| `airlock_cycle` | `CYCLE AIRLOCK` | `_on_airlock_deck and _player_deck == 2 and not _airlock_cycling` | `AIRLOCK CYCLING` | `false` |
| `airlock_inner_door` | `INNER HATCH` | `_on_airlock_deck and _player_deck == 2 and not _airlock_cycling and not _outer_door_open` | `SEAL OUTER FIRST` | `false` |
| `airlock_outer_door` | `OUTER HATCH` | `_on_airlock_deck and _player_deck == 2 and not _airlock_cycling and not _inner_door_open` | `SEAL INNER FIRST` | `false` |
| `exit_to_elevator` | `TO ELEVATOR` | `_on_airlock_deck and _player_deck == 2 and player_pos.z >= 2.8 and _outer_door_open` | `CYCLE AIRLOCK FIRST` | `false` |
| `elev_down` | `ELEVATOR DOWN` | `elev_dir == 0 and elev_y > ELEVATOR_BOTTOM_Y + 0.5 and (mode == Mode.ELEVATOR or (_on_airlock_deck and player_pos.z >= 4.2))` | `NOT AT TOP / MOVING` | `false` |
| `elev_up` | `ELEVATOR UP` | `elev_dir == 0 and elev_y < ELEVATOR_TOP_Y - 0.5 and (mode == Mode.ELEVATOR or (not _on_airlock_deck and player_pos.distance_to(Vector3(0, sample_terrain_y(0, ELEVATOR_Z), ELEVATOR_Z)) <= 6.0))` | `NOT AT BOTTOM / MOVING` | `false` |
| `elev_step_off` | `STEP ONTO SURFACE` | `mode == Mode.ELEVATOR and elev_dir == 0 and elev_y <= ELEVATOR_BOTTOM_Y + 0.5` | `ELEVATOR NOT AT BOTTOM` | `false` |
| `elev_step_in` | `RETURN TO AIRLOCK` | `mode == Mode.ELEVATOR and elev_dir == 0 and elev_y >= ELEVATOR_TOP_Y - 0.5` | `ELEVATOR NOT AT TOP` | `false` |
| `board_rover` | `BOARD LTV ROVER` | `mode == Mode.WALKING and not _on_airlock_deck and player_pos.distance_to(rover_pos) <= 4.2` | `STEP CLOSER — LTV ROVER` | `false` |
| `exit_rover` | `STEP DOWN` | `mode == Mode.DRIVING` | `NOT IN ROVER` | `false` |
| `scanner_toggle` | `SCANNER` | `not _on_airlock_deck` | `SURFACE ONLY` | `false` |
| `drop_marker` | `DROP MARKER` | `not _on_airlock_deck and _survey_markers.size() < 4` | `MAX MARKERS / SURFACE ONLY` | `false` |
| `extract_sample` | `EXTRACT SAMPLE` | `not _on_airlock_deck` | `SURFACE ONLY` | `false` |
| `headlights` | `LIGHTS` | `not _on_airlock_deck` | `SURFACE ONLY` | `false` |
| `status_callout` | `STATUS` | `true` | `""` | `false` |
| `objectives_callout` | `OBJECTIVES` | `true` | `""` | `false` |
| `respawn_airlock` | `RESPAWN` | `true` | `""` | `false` |
| `menu` | `MENU` | `true` | `""` | `false` |
| `test_complete_phase` | `TEST: COMPLETE PHASE` | `OS.is_debug_build()` | `DEV ONLY` | `true` |
| `test_advance_phase` | `TEST: ADVANCE PHASE` | `OS.is_debug_build()` | `DEV ONLY` | `true` |

### Float Cabin (`main.gd`) Registered Actions

`status_callout`, `objectives_callout`, `elev_down`, `menu`, `test_complete_phase` (`dev_only=true`), `test_advance_phase` (`dev_only=true`).

---

## 2. `ConsoleKit` Placements (`game/scripts/console_kit.gd`)

All 6 placements render the unified `ConsoleKit` interface (`SYS`, `AIRLOCK`, `ELEVATOR`, `MAP`, `OPS`, `COMMS`, plus `DEV` when `OS.is_debug_build() == true`) with refresh capped at `<= 4 Hz` (throttled to active room/proximity at `0.35 s` in `surface_scene.gd` and `0.35 s` in `main.gd`).

| Placement | Node / Display ID | Location | Default Page | Exceptions / Notes |
|---|---|---|---|---|
| 1. Float Cabin | `float_cabin_console` | `cabin_root` (`(-0.62, 1.48, 0.55)`) | `COMMS` | Replaces `ShipComputerUI` |
| 2. Cabin Deck (Deck 1) | `cabin_deck_computer` | `cabin_deck` (`(0.95, 1.35, -1.65)`) | `SYS` | Interactive 3D + fullscreen expand |
| 3. Airlock Deck (Deck 2 Bay) | `cabin_deck_panel` | `airlock_deck` (`(-1.25, 1.35, 1.15)`) | `OPS` | Interactive 3D + fullscreen expand |
| 4. Airlock Chamber | `airlock_chamber_console` | `airlock_deck` (`(-1.12, 1.35, 4.15)`, `rot_y=125°`) | `AIRLOCK` | Angled toward airlock entry `(0, 1.45, 3.40)` |
| 5. Elevator Platform | `elevator_panel` | `_elevator_group` (`(0.0, 1.38, -0.78)`) | `ELEVATOR` | Interactive 3D + fullscreen expand |
| 6. LTV Rover | `rover_console` | `LTVRover.set_display_texture(...)` | `MAP` | `texture_only = true` mapped onto rover dashboard mesh |

---

## 3. Voice Spike Outcome (`game/scripts/voice_layer.gd`)

- **Device probe on `emulator-5554`:** `adb shell pm list packages` and `adb shell dumpsys package` for `RecognitionService` / speech packages returned **zero** Android ASR/SpeechRecognizer services, and `game/addons/` contains only `godotopenxrvendors`.
- **Outcome:** `VoiceLayer.probe_recognizer()` logs `[VOICE] UNAVAILABLE no_android_speech_recognizer_plugin_or_service` cleanly without crashing.
- **Fallback shipped:** Full **Command Palette** on the `COMMS` page of `ConsoleKit` and `TALK` PTT button on `UnitHudPanel`, routing through `VoiceLayer.dispatch_phrase(...)` -> `ActionRegistry`. Verified headlessly (`"status report"` -> `[VOICE] EXEC heard="status report" action=status_callout`).

---

## 4. Acceptance Criteria Verification

1. **S-01 — Rover re-boarding:** **PASSED** (automated `verify_input.json` `surface_script` disclosed).
   - `board_rover` uses live `rover_pos` (`<= 4.2 m`); `LTVRover` clickable via `handle_world_tap`; out-of-range refusal prints `STEP CLOSER — LTV ROVER`.
   - Drive 1: boarded at `(-21.00, -3.73, -26.50)`, drove to `(-20.70, -2.29, -21.05)` (`> 15 m` total path), exited (`[EVA] CALLOUT key=rover_exit`), and `interact` re-boarded at live `rover_pos` (`[EVA] CALLOUT key=rover_board`).
   - Drive 2: drove to `(-18.50, -1.50, -12.44)`, exited, and `interact` re-boarded at `(-18.20, -1.40, -11.27)`.
2. **S-05 — Menu on every HUD:** **PASSED**.
   - `M · MENU` visible in `UnitHudPanel` across `DECK 1`, `DECK 2`, `ELEVATOR`, `WALKING`, and `DRIVING` (`console_deck1.png`, `console_airlock.png`, `console_elevator.png`, `console_rover.png`).
   - Pressing `M` (`KEY_M`) / `xr_menu` executed `menu` -> `[W2] ENTER_MODE mode=mission_select full_run=false`.
3. **S-02 — Release guard on test controls:** **PASSED**.
   - `ActionRegistry` gates `dev_only=true` actions (`test_complete_phase`, `test_advance_phase`) on `OS.is_debug_build()`, `ConsoleKit` hides the `DEV` tab in release, and `_execute_phase_step()` early-returns `[TEST] BLOCKED reason=release_build` when `not OS.is_debug_build()`.
   - Headless check confirmed `[VERIFY] debug_build=true has_test=true avail_test=true` in debug.
4. **All 6 consoles (`ConsoleKit`):** **PASSED** (all 6 placements wired and verified in-engine; screenshots captured for Float Cabin, Deck 1, Deck 2, Airlock, Elevator, and Rover).
5. **Consoles do live work:** **PASSED** (`ActionRegistry` executes `airlock_cycle`, `elev_down`, `board_rover`, `menu`, `status_callout`, etc. identically from HUD, 3D console tap, and Command Palette).
6. **Voice:** **ENVIRONMENT-BLOCKED (Spike Gate)**. `emulator-5554` has no Android `SpeechRecognizer` / ASR service (`[VOICE] UNAVAILABLE no_android_speech_recognizer_plugin_or_service`). Command Palette on `COMMS` + `TALK` HUD button shipped and verified.
7. **Performance (`>= 42.5 fps` floor) & cleanliness:** **PASSED**.
   - Mission Select: `54.6–60.1 fps` (`draws=58`)
   - Float Cabin (steady state): `49.8–54.8 fps`
   - Surface Deck 1: `46.7–55.9 fps` (`draws=149–251`)
   - Surface Deck 2 / Airlock: `44.3–55.0 fps` (`draws=57–112`)
   - Elevator: `51.5–60.4 fps` (`draws=17–119`)
   - LTV Rover `DRIVING`: `47.7–60.5 fps` (`draws=41–56`)
   - Zero `SCRIPT ERROR` lines; `verify_input.json` removed from `user://` and `/sdcard/`, app relaunched cleanly at Mission Select.

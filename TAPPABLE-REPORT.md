# Shackleton 2030 — Fully Tappable Report (`0.11.1`, `versionCode 37`)

**Base commit:** `889490a` (`0.11.0`)
**Version:** `0.11.1` (`version/code=37` in `game/export_presets.cfg`, `TAPPABLE-0.11.1` in `pipeline/manifest.json`)
**APK:** `game/build/shackleton-wave1.apk`
**Input method:** Real OS mouse input into PICO Emulator (`click_emu.ps1` via `schtasks /IT`), zero `verify_input.json`, zero `phase_step`.

---

## 1. Part A — Elevator Exit (`surface_scene.gd`, `console_kit.gd`, `voice_layer.gd`)

- **End-state tracking (`_elev_arrived_end`):** Set to `"bottom"` / `"top"` only upon ride completion in `_tick_elevator()`, cleared on `start_elevator()` or exit. Stepping onto the elevator from the airlock keeps `RIDE DOWN — SURFACE` as primary.
- **Primary `STEP OFF`:** At arrival with player aboard (`_at_elev_bottom_arrival()` / `_at_elev_top_arrival()`), primary context chip, `ActionRegistry` (`step_off_bottom` / `step_off_top` / `step_off_elevator`), `ConsoleKit` `ELEVATOR` page (`STEP OFF` accented), `VoiceLayer` (`"step off"`), and world taps on `_elevator_group` resolve to `STEP OFF — SURFACE` / `STEP OFF — AIRLOCK DECK`.
- **Demoted return ride:** `elev_up` / `elev_down` are excluded from `_interact` at arrival states and rendered as non-accented secondary buttons on `ConsoleKit` `ELEVATOR` / `COMMS` pages.
- **Shared exit implementation:** `_step_off_elevator()` and walk-off/click-move-off both call `_complete_bottom_exit()`, logging `[EVA] ELEVATOR_EXIT end=bottom`, `[EVA] SURFACE_START`, and firing `elevator_bottom_exit`. Top exit shares `_complete_top_exit()`.
- **Callouts:** `"Elevator at surface. Step off onto Shackleton rim."` / `"Elevator at airlock deck. Step off to the deck."`

---

## 2. Part B — Click-to-Move (`surface_scene.gd`)

- **Locomotion:** In `Mode.WALKING` (surface and decks), ground/deck taps hitting no HUD/Console and no world interactable set `_click_move_target` (`_try_ground_click_move()`), place `ClickMoveBeacon`, log `[EVA] CLICKMOVE target=(x,z)`, smoothly turn `look_yaw` toward travel direction, and synthesize stick input in `_gather_move_input()` until arrival within `1.0 m` (`[EVA] CLICKMOVE ARRIVE`).
- **Precedence:** Panels/HUD/Consoles (`main.gd`) -> World interactables (`handle_world_tap`) -> Ground/deck click-to-move.
- **Retarget & Cancel:** New ground tap retargets; tapping within `1.8 m` of `player_pos` while moving cancels (`_cancel_click_move`); `stop_move` registered in `ActionRegistry` + `VoiceLayer` (`"stop"`) + `COMMS` palette.

---

## 3. Part C — Tap-Completeness Audit Table

| State | Exit / Next Step | Tap Path | Status |
|---|---|---|---|
| Mission Select | Enter any mode | `MenuOverlay` / `MissionSelect` card tap (`NEW GAME`, `8 · SURFACE`, etc.) | Already fine |
| Float Cabin | Descend to surface | `FloatCabinConsole` `COMMS`/`ELEVATOR` `RIDE DOWN` (`elev_down`), or floor hatch tap (`(0.0, 0.35, 1.10)` added in `main.gd`) | **Fixed here** |
| Deck 1 (Cabin Deck) | Climb down to Deck 2 | HUD `F · CLIMB DOWN — AIRLOCK DECK` / `deck1_floor` hatch tap / click-to-move | Already fine |
| Shaft (Hatch Transit) | Arrive at destination deck | Auto-completes; HUD `M · MENU` | Already fine |
| Deck 2 (Airlock Bay) | Enter airlock / climb up | HUD `F · ENTER AIRLOCK` / `airlock_inner` tap / `ConsoleKit` / click-to-move | Already fine |
| Airlock (Unlocked, both dirs) | Exit to Elevator / Deck 2 | HUD `F · EXIT ...` / `airlock_outer` & `airlock_inner` taps / `airlock_chamber_console` + alignment glide near `z=4.38` | **Fixed here** |
| Airlock / Hatch (Locked) | Unlock or dismiss | `LockedPanel` `UNLOCK & OPEN` / `CLOSE` / tap-outside | Already fine |
| Elevator Boarding (Top/Bot) | Call or start ride | `call_top`/`call_bottom` button tap / `RIDE DOWN`/`RIDE UP` HUD & `ELEVATOR` console | Already fine |
| Elevator Riding (Mid-ride) | Complete ride / Respawn / Menu | Auto-completes; HUD `R · AIRLOCK RESPAWN`, `TALK`, `M · MENU` | Already fine |
| Elevator Arrival (Bot/Top) | Step off to Surface / Deck 2 | HUD `F · STEP OFF — SURFACE` / `AIRLOCK DECK`, platform tap, `ELEVATOR` console `STEP OFF`, or ground click-to-move off | **Fixed here** |
| Surface Walking | Traverse, scan, mark, board, extract | Click-to-move + HUD `C · SCAN`, `B · MARK`, `L · LAMP`, `TALK`, `M · MENU`, `F` context / marker & rover taps | **Fixed here** |
| Surface Driving (`DRIVING`) | Step down / Menu / Scan / Mark | HUD `STEP DOWN`, `M · MENU`, `C · SCAN`, `B · MARK`, `F · STOP`, `ConsoleKit` `OPS` | Already fine |
| Extraction (`_extracting` / loaded) | Load canister / continue | Auto-completes in `2.2 s`; HUD `M · MENU`, click-to-move, `BOARD ROVER`, `RIDE UP` | Already fine |
| Menus (`MenuOverlay` / Consoles) | Close / select action | `[X CLOSE]` or tap-outside | Already fine |

---

## 4. Acceptance Criteria Verification (`emulator-5554`)

1. **Off at the bottom (Part A):** **PASSED.** On bottom arrival (`tappable_elev_bottom.png`), primary chip reads `F · STEP OFF — SURFACE` and callout `"Elevator at surface. Step off onto Shackleton rim."`; clicking logged `[EVA] ELEVATOR_EXIT end=bottom pos=(0.00,0.36,7.60)` and `[EVA] SURFACE_START pos=(0.0,0.4,7.6)`.
2. **No accidental rides:** **PASSED.** 10 s of empty-sky taps on the surface (`01:25:23–01:25:31`) produced zero rides and zero mode changes.
3. **Deliberate return:** **PASSED.** `ELEVATOR_UP` arrived at top (`tappable_elev_top_arrival.png`) showing `F · STEP OFF — AIRLOCK DECK` and `"Elevator at airlock deck. Step off to the deck."`; clicking logged `[EVA] ELEVATOR_EXIT end=top pos=(0.00,35.00,4.45)`.
4. **Click-to-move (Part B):** **PASSED.** Ground taps logged `[EVA] CLICKMOVE target=(-1.32,13.66)` -> `stick=(0.00,1.00)` `key=(0.00,0.00)` `yaw=165.8` -> `[EVA] CLICKMOVE ARRIVE pos=(-1.08,12.69)`, and `[EVA] CLICKMOVE target=(-10.44,22.08)` -> `[EVA] CLICKMOVE ARRIVE pos=(-9.68,21.43)`.
5. **Walk-off parity:** **PASSED.** Both `STEP OFF` and walk-off/click-move-off execute `_complete_bottom_exit()` / `_complete_top_exit()`.
6. **Sweep (Part C):** **PASSED.** Audit table above; Float Cabin floor-hatch tap and `airlock_outer` near-door alignment glide added.
7. **Mouse-only journey:** **PASSED.** `NEW GAME` (`full_run=true`) -> Float Cabin -> `FloatCabinConsole` `RIDE DOWN` -> Powered Descent (`CONTACT vspeed=1.10`) -> Deck 1 -> Deck 2 -> Airlock (`airlock_inner` -> `airlock_outer`) -> Elevator -> `STEP OFF` -> Click-to-Move -> `B · MARK` -> `F · EXTRACT REGOLITH` (`Canister loaded: 12.0 kg`) — all with mouse clicks only (`key=(0.00,0.00)`, zero `phase_step`).
8. **No regressions & FPS:** **PASSED.** Descent `54.8–59.2 fps`, Surface/Decks `42.8–60.0 fps` (steady-state `52.0–60.0 fps`, `draws=7–132`), zero `SCRIPT ERROR`s, zero package edits.

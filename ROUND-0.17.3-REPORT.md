# Shackleton 2030 — Round 0.17.3 Report (`Real Hatches + The Seat Is a Cockpit`)

- **Version:** `0.17.3` (`version/code=47`)
- **Base Commit:** `ca9e7d5`
- **Desktop Pre-Export Verification:** Passed (`test_0173.gd` — `seat_console_dist=0.68 m`, console mirror sync, click-to-seat + buckle + re-unbuckle, float-cabin hatch open + sink, Deck 1 ↔ Deck 2 shaft hatch both directions)
- **Export & Install:** One `--export-debug "PICO OpenXR arm64"` export and one `adb -s emulator-5554 install -r`

## Summary of Changes

### 1a. Landed Shaft (`game/scripts/surface_scene.gd`)
- **Unlocked Step 0 shaft traversal:** `_is_hatch_locked("deck1_floor")` now returns `false` (previously `step < 1` locked the very hatch Objective Step 0 directs the player to take).
- **Immediate bidirectional re-arming:** Removed the `st == 6` (`ARRIVED`) block in `_can_activate_hatch("deck1_floor")` so a player arriving on Deck 2 can click the shaft/ladder to return UP to Deck 1 immediately without leaving the shaft zone.
- **Generous click targets (both directions):** Widened `_floor_hatch_asm` raycast AABB in `handle_world_tap()` (`(-0.90, -0.45, -0.90)` size `(1.80, 0.90, 1.80)` on Deck 1; `(-0.90, -3.00, -0.90)` size `(1.80, 3.45, 1.80)` on Deck 2 covering both the ceiling hatch and `HlsShaftLadder`).
- **Visor prompt:** Added `_visor_hatch_lbl` (`SurfaceVisorHatchPrompt`) on `_head_rig`, displaying `"CLICK FLOOR HATCH — DESCEND TO AIRLOCK DECK"` on Deck 1 and `"CLICK HATCH / LADDER — RETURN TO CABIN DECK"` on Deck 2 when standing near (`<= 2.35 m`) or looking at the shaft.

### 1b. Float-Cabin Plate (`game/scripts/cabin_builder.gd`, `game/scripts/main.gd`, `game/scripts/zero_g_rig.gd`)
- **Real hinged hatch + shaft cutout:** Replaced the solid `DeckSlab` in `CabinBuilder` with `HlsShellKit.make_round_disc_with_hole(..., 0.56, 0.54, 1.66, _mat_deck)` and dark shaft collar walls (`y = -2.4..0.0`), and mounted the `"HATCH — BEGIN DESCENT"` plate inside `FloatFloorHatchPivot` (`open_floor_hatch()` swings `-92°` into the shaft).
- **Jitter-tolerant click + continuous sink:** `main.gd` tests `_ray_hits_cabin_floor_hatch()` (`AABB((-0.70, -0.20, 0.40), (1.40, 0.50, 1.40))`) on LMB/touch press or release (`drag <= 40 px`), opens `FloatFloorHatchPivot`, sets `rig.external_sink_active = true`, sinks the player continuously into the shaft (`0.95 s`), and hands off to `_begin_descent("hatch")`.
- **Visor prompt:** Standing within `2.2 m` of the float-cabin hatch while unbuckled displays `"CLICK THE HATCH — BEGIN DESCENT"` on the visor layer.

### 2. Mirrored Cabin Consoles (`game/scripts/console_kit.gd`, `game/scripts/main.gd`)
- Added `page_changed` signal + `get_page()` to `ConsoleKit` and synced all `_cabin_consoles` (`FloatCabinConsole`, `SeatConsole_seat_port`, `SeatConsole_seat_stbd`) in `main.gd` so changing a page on any monitor updates every monitor, and all three share the same live `con_state` dictionary.

### 3. Seat Cockpit Consoles (`game/scripts/main.gd`)
- Mounted `SeatConsole_seat_port` and `SeatConsole_seat_stbd` (`780 x 390`, `Vector2(0.56, 0.28)`) at `0.68 m` forward and `0.11 m` below each seat's `eye_world`, angled to the sitter, registered in `all_monitors` with full belted interaction (all tabs and buttons including `UNBUCKLE` and `DESCEND TO SURFACE`).

### 4. Click a Seat = Sit + Buckle (`game/scripts/zero_g_rig.gd`, `game/scripts/cabin_builder.gd`, `game/scripts/main.gd`)
- Clicking either cabin crew seat while standing now calls `occupy_seat_belted(s_hit)` and emits `seat_belted(s_hit)` instead of `_occupy_seat(s_hit)`.
- Built `SeatbeltRig` on both `CrewSeatPort` and `CrewSeatStbd`, wired `_on_seat_belted()` to show the belt and arm `set_buckle_target()`, and fixed `_execute_unbuckle()` so players can unbuckle cleanly after re-buckling in either seat.

### 5. Pod Label Polish (`game/scripts/cabin_builder.gd`)
- Pulled `SeatbeltBuckle` inward/forward (`Vector3(0.06, 1.00, -0.48)`) with `pixel_size = 0.0011` and `font_size = 32` so the full word `"UNBUCKLE"` reads cleanly inside the default seated view without clipping.

## True-Eye Evidence (`evidence/round-0.17.3/`, uncommitted)
- **`(a)` `evidence_a_seated_console.png`:** Seated view with `SeatConsole_seat_port` readable at arm's reach (`0.68 m`), `FloatCabinConsole` on the left, persistent visor hint, and unclipped `"UNBUCKLE"` pod below.
- **`(b)` `evidence_b_two_monitors.png`:** Both `FloatCabinConsole` and `SeatConsole_seat_port` in one frame showing the identical `"COMMS"` page, plus `"CLICK THE HATCH — BEGIN DESCENT"` visor prompt.
- **`(c)` `evidence_c_cabin_hatch_sink.png`:** Float-cabin `"HATCH — BEGIN DESCENT"` plate swung `-92°` open into the shaft recess while the player sinks continuously into the shaft.
- **`(d)` `evidence_d_seat_clicked.png`:** After clicking `seat_port` from standing: seated, belted, visor hint up, and mirrored consoles active.
- **`(e)` `evidence_e_shaft_down.png`:** Landed Deck 1 with `FloorHatch` open, looking down the shaft toward the airlock deck.
- **`(f)` `evidence_f_shaft_up.png`:** From Deck 2 below, looking up `HlsShaftLadder` toward `DECK 1 — CABIN ↑` confirming the return path.

## Standard Capture Tour (`evidence/tour-20261227-221505/`, uncommitted)
- `14` shots `CAPTURED` (`0` script errors across all runs), `3` declared `UNREACHABLE` (`04`, `06`, `10`).
- Verified `02_cabin_main_monitor.png` (`FPS: 60`), `05_airlock_interior.png` (`FPS: 60`), `15_reactor_yard.png` (`FPS: 60`), and `16_viper_prospect.png` (`FPS: 60`) — zero regressions.

# Shackleton 2030 — Hatch Button & Prompt Fix Report (`0.9.1` / `versionCode 33`)

**Date:** 2026-12-25  
**Base Commit:** `f6beea4` (`0.9.0`)  
**Target Version:** `0.9.1` (`version/code=33` in `game/export_presets.cfg`)

---

## 1. Root Cause of the Missing Prompt (Fix 2)

At Deck 1 spawn (`CABIN_DECK_SPAWN = (0.0, 38.0, -0.45)`), no context chip rendered for two compounding reasons:
1. **`FloorHatch/Transit` zone excluded Deck 1 spawn:** `FloorHatch` sits at `(0.0, 38.0, 1.50)` and previously had `zone_size = Vector3(2.2, 4.0, 1.9)`, covering only world `z = 0.55..2.45`. At `z = -0.45`, the player was `1.00 m` outside the zone, so `hatch_transit.can_activate()` returned `false` and suppressed the `SharedInteract` point.
2. **Non-compliant single mid-shaft anchor:** In `0.9.0`, `"deck1_hatch"` used a single `SharedInteract` anchor floating mid-shaft at `(0.0, DECK1_Y - 1.5, 1.50)` instead of evaluating each side from its natural standing area at standing height.

**Fix:**
- Expanded `FloorHatch/Transit` `zone_center = Vector3(0.0, -1.3, -0.45)` and `zone_size = Vector3(2.8, 4.0, 3.7)` (world `z = -0.80..2.90`) so Deck 1 spawn (`z = -0.45`) and Deck 2 staging (`z = 1.50..2.35`) are both inside the activation zone. Expanded `AirlockInnerHatch` `zone_size.z` to `2.0` (`z = 1.65..3.65`) so `CABIN_BAY_POS (z = 1.75)` is also covered.
- Replaced all single-anchor transit points with **per-side** `SharedInteract` points at standing height.

---

## 2. Per-Side Transit Prompt Anchor Table

| Point ID | Hatch / Control | Side | Anchor (World) | Radius | Unlocked Label | Locked Label |
|---|---|---|---|---|---|---|
| `deck1_hatch_down` | `FloorHatch` | Deck 1 | `(0.0, 38.0, 0.85)` | `2.2 m` | `CLIMB DOWN — AIRLOCK DECK` | `LOCKED — AIRLOCK DECK` |
| `deck2_hatch_up` | `FloorHatch` | Deck 2 | `(0.0, 35.0, 1.50)` | `2.2 m` | `CLIMB UP — CABIN DECK` | `LOCKED — CABIN DECK` |
| `airlock_inner_in` | `AirlockInnerHatch` | Cabin Bay | `(0.0, 35.0, 2.20)` | `2.0 m` | `ENTER AIRLOCK` | `LOCKED — AIRLOCK` |
| `airlock_inner_out` | `AirlockInnerHatch` | Airlock | `(0.0, 35.0, 3.10)` | `2.0 m` | `EXIT TO AIRLOCK DECK` | `LOCKED — AIRLOCK DECK` |
| `airlock_outer_out` | `AirlockOuterHatch` | Airlock | `(0.0, 35.0, 4.05)` | `2.0 m` | `EXIT TO ELEVATOR DECK` | `LOCKED — ELEVATOR DECK` |
| `airlock_outer_in` | `AirlockOuterHatch` | Elevator Deck | `(0.0, 35.0, 4.95)` | `2.0 m` | `ENTER AIRLOCK` | `LOCKED — AIRLOCK` |

---

## 3. Assembly & Call-Button Clicking (Fix 1)

- **`game/scripts/main.gd` (`_process_menu_interaction` & `_input`):**
  - Added `InputEventScreenTouch` support alongside `InputEventMouseButton` so emulator mouse-as-touch clicks set `_lmb_down` and `_ptr_pos`.
  - When `_lmb_down and _has_ptr` is active without an XR trigger press, the mouse pointer ray (`menu_cam` + `_ptr_pos`) takes precedence over the idle simulated `menu_right` pose.
  - When no `BeatPanel` is hit, `main.gd` calls `active_scene.call("handle_world_tap", ray_orig, ray_dir)`.
- **`game/scripts/surface_scene.gd` (`handle_world_tap`):**
  - Intersects `ray_orig / ray_dir` (within `6.0 m`) against local-space wrapper `AABB`s covering every visible piece of `FloorHatch`, `AirlockInnerHatch`, and `AirlockOuterHatch` (door panel, frame, floor plate, light strip, handles, label plate), plus sphere hitboxes around the top (`(-1.14, 36.14, 4.70)`, `r=0.38 m`) and bottom (`_bot_call_world + (0, 1.1, 0)`, `r=0.48 m`) elevator call buttons.
  - Zero edits inside `game/hatch_transit/` or any other package folder.
  - Same-frame guard (`_world_tap_frame`) prevents double-activation with `_interact_nearest()`, and a mutual-exclusion check in `_try_activate_hatch` prevents two hatches from starting simultaneously.

---

## 4. Locked Hatch Wiring & Panel (Fix 3)

| Hatch ID | Locked When | Unlocked When |
|---|---|---|
| `deck1_floor` | `objectives.current_idx < 1` | `current_idx >= 1` (`take_floor_hatch` and onward) |
| `airlock_inner` | `objectives.current_idx < 2` (e.g. while `take_floor_hatch` is active) | `current_idx >= 2` (`cycle_airlock_out` and onward) |
| `airlock_outer` | `current_idx < 2`, or `current_idx == 2` before entering the airlock (`not _airlock_inner_entered and player_pos.z < 2.65`) | Inside airlock at `current_idx >= 2`, or `current_idx >= 3` |

- Clicking a locked hatch (assembly or chip) or pressing `F` opens `HatchLockedPanel` (`BeatPanel` attached to `_head_rig` at `(0.0, 0.02, -0.68)`), displaying `HATCH LOCKED`, the current objective text, **`[UNLOCK & OPEN]`**, and **`[CLOSE]`** (while keeping look and movement live).
- Clicking `[UNLOCK & OPEN]` logs `[UNLOCK] hatch=<id> step=<n>`, closes the panel, activates the hatch, and reconciles the objective thread upon completion (`_reconcile_objectives_to`).

---

## 5. Verification Evidence (Real OS Mouse Clicks in PICO Emulator)

All emulator tests used real Windows `mouse_event` LMB clicks (`click_emu.ps1` via `schtasks /IT`) into the `PICO Emulator` window with **no `verify_input.json`**.

1. **Click the hatch from spawn (Criterion 1 & 2):**
   - Deck 1 spawn rendered `F · CLIMB DOWN — AIRLOCK DECK` on `UnitHudPanel` with the lit `FloorHatch` in front of the player (`deck1_before_click.png`).
   - Real mouse click at `(0.52, 0.85)` directly on `FloorHatch` logged:
     - `[HATCH] STARTED hatch=deck1_floor from=cabin_deck to=airlock_deck`
     - `[HATCH] COMPLETED hatch=deck1_floor to=airlock_deck` (`7.11 s`)
     - `[DECK] TRANSIT from=cabin to=airlock pos=(0.00,35.00,2.25)`
     - `[UX] OBJECTIVE 3 "Enter the airlock and cycle out"`
   - Reverse chip `F · CLIMB UP — CABIN DECK` verified on Deck 2 (`deck2_after_arrival.png` / `unlocked_passage.png`).
2. **Locked flow (Criterion 3):**
   - On Deck 2 with `OBJECTIVE 2 "Take the floor hatch down to the airlock deck"` active, real mouse click at `(0.50, 0.50)` on `AirlockInnerHatch` logged:
     - `[HATCH] ASSEMBLY_CLICK target=airlock_inner dist=0.65`
     - `[HATCH] LOCKED_PROMPT hatch=airlock_inner obj="OBJECTIVE — Take the floor hatch down to the airlock deck"`
   - `HatchLockedPanel` rendered `HATCH LOCKED` + `[UNLOCK & OPEN]` + `[CLOSE]` (`locked_panel.png`).
   - Real mouse click on `[UNLOCK & OPEN]` logged:
     - `[DISPLAY] TAP id=hatch_locked_panel ctrl=unlock_open state=PRESSED fs=true`
     - `[UNLOCK] hatch=airlock_inner step=2`
     - `[HATCH] STARTED hatch=airlock_inner from=airlock_deck to=airlock` (`unlocked_passage.png`).
3. **No regressions:**
   - Headless boot check: `0` `SCRIPT ERROR` / parse errors.
   - Zero edits inside `game/hatch_transit/` or any other package directory.
   - Surface / Deck 1 / Deck 2 stereo FPS: **44.2–55.2 fps** (above `42.5 fps` floor).

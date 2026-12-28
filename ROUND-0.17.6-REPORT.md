# Shackleton 2030 — Round 0.17.6 Report (`The Airlock System Is There — Unseal It`)

- **Version:** `0.17.6` (`version/code=50`)
- **Base Commit:** `df12eb1`
- **Export & Install:** One `--export-debug "PICO OpenXR arm64"` export and one `adb -s emulator-5554 install -r`

## 1. Root Cause Diagnosis (`game/scripts/surface_scene.gd`)
Instrumentation (`[HATCH_DIAG]`) on human-style jittered clicks (`2–6 px`) across the entire Deck 1 ↔ Airlock ↔ Surface path identified **two** click-interception bugs (same class: closer phantom volumes eating clicks aimed at hatches):
1. **Deck 1 `crew_talk` sphere stealing floor-hatch clicks:** `_companion` (`SPEC. KOWALSKI`) spawned at `x = 0.68, z = 0.45` with a `0.70 m` `crew_talk` sphere (`dcomp = 0.72 m`), which reached across `x = 0` and intercepted rays aimed at the Deck 1 floor hatch (`df = 1.87 m`) before `deck1_floor` could win (`[HATCH] ASSEMBLY_CLICK target=crew_talk dist=0.72`).
2. **Self-enclosing AABBs (`dist = 0.00`) on Deck 2 & Elevator Top:**
   - On Deck 2 (`(0.0, 35.0, 2.25)`), the Deck 2 `_floor_hatch_asm` AABB extended to `z = 2.40` (enclosing the player's eye at `z = 2.25`), so clicks aimed at `airlock_inner` returned `df = 0.00` and were eaten by `deck1_floor`.
   - On the top elevator landing (`(0.0, 35.0, 5.27)`), `_elevator_group`'s AABB (`2.6 m` tall) enclosed the player's eye at `y = 36.65`, so clicks aimed back at `airlock_outer` returned `de_top = 0.00` and triggered `elev_down` instead of re-entering the airlock.

## 2. Fixes Applied (`game/scripts/surface_scene.gd`)
- Moved Deck 1 `_companion` standby position to `x = 1.25` (clear of the central hatch lane) and tightened `crew_talk` sphere radius to `0.48 m`.
- Scoped Deck 2 shaft/ladder click AABB to the shaft/ladder volume (`(-0.65, -2.75, -0.70)` size `(1.30, 3.20, 1.05)` → world `z = 0.80..1.85`) so it does not enclose the Deck 2 landing spot (`z = 2.25`).
- Scoped `_elevator_group` click AABB (top & bottom) to the platform deck (`(-1.35, -0.35, -1.35)` size `(2.70, 0.55, 2.70)`) so it does not enclose the player's eye when looking at `airlock_outer`.
- Updated Deck 1 visor prompt (`_visor_hatch_lbl`) to `"CLICK THE HATCH — DOWN TO THE AIRLOCK DECK"` (and `"CLICK HATCH / LADDER — RETURN TO CABIN DECK"` on Deck 2).

## 3. Bidirectional Click-Only Proof (`evidence/round-0.17.6/`)
Full journey completed by jittered human-style clicks only (zero keyboard):
1. **Deck 1 → Floor Hatch → Shaft → Deck 2:** `[HATCH] STARTED hatch=deck1_floor from=cabin_deck to=airlock_deck` → `[DECK] TRANSIT from=cabin to=airlock pos=(0.00,35.00,2.25)` (`01_deck1_hatch_open.png`, `02_mid_shaft_down.png`, `03_airlock_deck.png`).
2. **Deck 2 → Inner Hatch → Airlock:** `[HATCH] STARTED hatch=airlock_inner from=airlock_deck to=airlock` → `[HATCH] COMPLETED hatch=airlock_inner to=airlock` (`04_inside_airlock.png`).
3. **Airlock → Outer Door → Elevator Deck (to Surface):** `[HATCH] STARTED hatch=airlock_outer from=airlock to=elevator_deck` → `[HATCH] COMPLETED hatch=airlock_outer to=elevator_deck` (`05_outer_door_open_to_surface.png`).
4. **Return (`elevator_deck → airlock_outer → airlock_inner → deck1_floor` UP to Deck 1):**
   - `[HATCH] STARTED hatch=airlock_outer from=elevator_deck to=airlock` → `[HATCH] COMPLETED`
   - `[HATCH] STARTED hatch=airlock_inner from=airlock to=airlock_deck` → `[HATCH] COMPLETED`
   - `[HATCH] STARTED hatch=deck1_floor from=airlock_deck to=cabin_deck` → `[DECK] TRANSIT from=airlock to=cabin pos=(0.00,38.00,0.65)` (`06_mid_shaft_up.png`).

## 4. Deck 2 Click-to-Move, Arrival Facing & Lighting (Addendum)
- **Root Cause:** `_try_ground_click_move()` in `surface_scene.gd` clamped `_on_airlock_deck` clicks to `absf(p.x) <= 2.2` and `p.z >= -2.5` (cutting off the outer half of the `4.22 m` Deck 2 disc) and blocked clicks inside the airlock (`AIRLOCK_INNER_Z..AIRLOCK_OUTER_Z`) and horizontal clicks (`dir.y >= -0.015`). Additionally, `FALL_LANDED` at `(0, 35.00, 1.90)` preserved the downward shaft pitch, leaving the player facing a dark wall, and Deck 2 / the shaft lacked `OmniLight3D`s.
- **Fixes Applied (`game/scripts/surface_scene.gd`):**
  - Expanded `_try_ground_click_move()` on `_on_airlock_deck` to accept the full `DECK_DISC_RADIUS - 0.18` (`4.04 m` radius / `8.08 m` width) for `p.z < AIRLOCK_INNER_Z`, plus the airlock/apron (`absf(p.x) <= 1.15`, `p.z <= 5.8`), and horizontal-look projection (`dir.y < 0.12`). Scoped Deck 2 `deck1_floor` raycast to `ray_dir.y > -0.20` so downward floor clicks never accidentally climb back up the shaft.
  - Oriented `FALL_LANDED` (`(0, 35.00, 1.90)`), `deck1_floor` arrival, `_step_off_elevator()`, and `_step_off_elevator_top()` toward open space with visor prompts.
  - Added 3 shadowless `OmniLight3D`s illuminating the shaft, Deck 2 bay (`7.5 m` range), and airlock chamber (`evidence/round-0.17.6/03_airlock_deck_lit.png`).
- **Log Proof (`[EVA] INPUT` across 3 click points on Deck 2):**
  - Landed: `[DECK] FALL_LANDED to=airlock pos=(0.00,35.00,1.90)` (`yaw=-3.14`, visor=`AIRLOCK DECK — CLICK INNER HATCH OR WALK DECK`)
  - Point 1: `[EVA] INPUT stick=(0.00,1.00) key=(0.00,0.00) pos=(-1.54,35.00,0.84) yaw=55.5`
  - Point 2: `[EVA] INPUT stick=(0.00,0.00) key=(0.00,0.00) pos=(-3.12,35.00,-0.46) yaw=49.8`
  - Point 3: `[EVA] INPUT stick=(0.00,1.00) key=(0.00,0.00) pos=(-0.96,35.00,-0.22) yaw=-96.4` → `pos=(1.27,35.00,0.03)`

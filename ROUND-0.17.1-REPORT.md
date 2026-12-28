# Shackleton 2030 — `0.17.1` Report (VIPER to the Light, Locker Shift, Player-Anchored Tour)

- **Version:** `0.17.1` / `versionCode 45` (`a15f65a`)
- **Tour Output (uncommitted on disk):** `evidence/tour-20261227-204046/`

## Item 1 — VIPER Into the Light (`game/scripts/surface_scene.gd`)
- **Shadow boundary in code:** `surface_scene.gd:554` computes permanent shadow via `psr = 1.0 - smoothstep(shadow_x_start - 22.0, shadow_x_start + 16.0, v_world_pos.x)` with `SHADOW_ENTER_X = 220.0`. Ground with `x <= 198.0` is `100%` sunlit (`psr = 1.0`); ground with `x >= 236.0` is `100%` shadowed.
- **Teaching hotspot 0:** `(268.0, 18.0)`. No fully sunlit ground exists within `15 m` (`x = 253.0` is still inside `psr = 0.0`).
- **New VIPER coordinates:** `Vector3(198.0, sample_terrain_y(198.0, 18.0), 18.0)` (`70.0 m` west of teaching hotspot 0 — the nearest `100%` sunlit ground to hotspot 0).
- **Behavior unchanged:** Facing hotspot 0 `(268.0, y, 18.0)`, `set_headlights(true)`, continuous mast pan oscillation (`-60°..+60°`), drill inactive, wheels still, zero collision or interaction wiring.

## Item 2 — Port Locker Shift (`game/scripts/cabin_builder.gd`)
- **Console unchanged:** `FloatCabinConsole` remains at `(-3.25, 1.68, -1.35)` facing `(-0.4, 1.68, 0.4)` with registered stand-point `(-2.15, 1.68, -0.75)`.
- **Locker rearrangement:** `CabinBuilder._build_stowage_lockers()` previously placed both port and starboard 3-column × 2-tier locker banks at `[76.0, 96.0, 116.0]` degrees (`6` units per side, `12` total), causing the `-76°` port column to overlap `FloatCabinConsole` (`-67.4°`).
- **New layout:** Starboard bank remains at `[76.0, 96.0, 116.0]`; port bank slid aft along the curved hull wall to `[102.0, 120.0, 138.0]` degrees. All `12` locker units remain in the cabin (nothing deleted), and the entire `FloatCabinConsole` panel is unobstructed from `(-2.15, 1.68, -0.75)`.

## Item 3 — Player-Anchored Tour Results (`evidence/tour-20261227-204046/`)
- **One export + one install** of `0.17.1` (`versionCode 45`) to `emulator-5554`.
- **14 shots captured (`0` script errors across all runs), 3 declared `UNREACHABLE`** (`04_wakeup_unbuckled`, `06_elevator_top`, `10_processor`).
- **Re-shot targets verified:**
  - `00_control_no_fps` (`59.4 fps`, no `FPS` label) & `02_cabin_main_monitor` (`59.1 fps`, `FPS: 61` visible): From `[-2.15, 1.68, -0.75]` aimed at `[-3.25, 1.68, -1.35]`, the **entire** `FloatCabinConsole` is in frame with zero locker occlusion.
  - `05_airlock_interior` (`60.2 fps`, `FPS: 59` visible): From `[0.0, 36.65, 3.05]` inside the Deck 2 airlock (`ELEVATOR_TOP_Y = 35.0`) aimed at `[0.0, 36.65, 4.45]`, the `"AIRLOCK"` sign reads correctly above the `"ELEVATOR DECK"` outer hatch.
  - `15_reactor_yard` (`59.2 fps`, `FPS: 59` visible): From `[-65.0, y+1.68, -192.5]` (`~7 m` from `+X` fence line), the `ReactorYard` towers, converter stack, fence, and `"0.0 KW"` junction box are clearly visible.
  - `16_viper_prospect` (`59.8 fps`, `FPS: 60` visible): From `[203.0, y+1.68, 14.0]` aimed at `(198.0, y+1.1, 18.0)`, `ViperRover` is clearly sunlit — silver body, blue solar panels, wheels, mast, and both headlights ON are all identifiable.

# Shackleton 2030 — Round 0.17.4 Report (`Unbuckle Must Work + Tap-to-Expand Monitor`)

- **Version:** `0.17.4` (`version/code=48`)
- **Base Commit:** `7670460`
- **Export & Install:** One `--export-debug "PICO OpenXR arm64"` export and one `adb -s emulator-5554 install -r`

## 1. Unbuckle Root Cause & Fix (`game/scripts/zero_g_rig.gd`, `game/scripts/main.gd`)
- **Root Cause (from `[BELT_CLICK_DIAG]`):** `_raycast_displays()` in `zero_g_rig.gd` called `d3.get_screen_size()` expecting meters, but `ConsoleKit.get_screen_size()` returns `_canvas.size` (`780 × 390` **pixels**). That made every `ConsoleKit` in the cabin raycast as a **780 m × 390 m** plane, so stage `(a)_console` intercepted every click anywhere in the cabin (on `seat_console_seat_stbd` across the cabin at `uv=(0.495, 0.500)`) before `(c)_buckle` or `(d)_seat` could ever run. Additionally, re-seating did not immediately `redraw(true)` the seat consoles, leaving `UNBUCKLE` on `COMMS` stale for up to `0.35 s`.
- **Fix:**
  - Updated `_raycast_displays()` in `zero_g_rig.gd` to call `(d3 as ConsoleKit).raycast_uv(ray_origin, dir, best_dist)` (using `panel_size` in meters) for `ConsoleKit` instances.
  - Added immediate `mc.redraw(true)` across `_cabin_consoles` in `main.gd`'s `_on_seat_belted()` so `UNBUCKLE` is armed on frame 0 of seating.
- **Verification with Human-Style Jittered Clicks (`2–6 px` press→motion→release on desktop):**
  1. **Release pod (`SeatbeltBuckle`, 4 px jitter):** `[BELT_CLICK_DIAG] stage=(c)_buckle disc=0.1156 t_b=0.160 buckle_world=(-1.67756, 1.0, 0.587711) radius=0.34` → `[START] UNBUCKLED` (`is_belted=false`, banner cleared; frame: `evidence/round-0.17.4/ev1_unbuckled_pod.png`).
  2. **Console `UNBUCKLE` button (5 px jitter):** `[BELT_CLICK_DIAG] stage=(a)_console ... d_hit=true(seat_console_seat_port)` → `[CONSOLE] ACTION id=seat_console_seat_port action=unbuckle_seatbelt` → `[START] UNBUCKLED` (`is_belted=false`; frame: `evidence/round-0.17.4/ev1_unbuckled_console.png`).
  3. **Own seat (`seat_port`, 4 px jitter):** `[BELT_CLICK_DIAG] stage=(c)_buckle disc=-0.0625 t_b=-1.000` → `[BELT_CLICK_DIAG] stage=(d)_seat hit=true id=seat_port dist=0.050 occupied=false` → `[START] UNBUCKLED` (`is_belted=false`; frame: `evidence/round-0.17.4/ev1_unbuckled_seat.png`).

## 2. Tap-to-Expand Monitor (`game/scripts/zero_g_rig.gd`)
- While belted, tapping `SeatConsole_seat_port` (either `[ + ]` or non-button area) opens `GlassMonitorOverlay` (`[DISPLAY] OPEN_FULLSCREEN id=seat_console_seat_port`) with `[ X ]` in the top-right and all buttons live and mapped at the expanded size, without changing pages (`COMMS`) or unbuckling.
- Tapping `[ X ]`, non-button background on the expanded console, or outside the overlay shrinks it back to normal (`[DISPLAY] CLOSE_FULLSCREEN`). If unbuckled while expanded, `unbuckle_and_release()` automatically closes the overlay.
- **Evidence (`evidence/round-0.17.4/`):** `ev2_normal.png` (normal) → `ev2_expanded.png` (expanded, buttons legible, page=`COMMS`, `is_belted=true`) → shrunk back cleanly.

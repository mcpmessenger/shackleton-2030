# Shackleton 2030 — Crew Integration Report (v0.2.4)

**Version:** `0.2.4` (`version/code=16`)  
**Target:** `com.shackleton2030.game` on `emulator-5554` (PICO OpenXR arm64, stereo)  
**Directive:** `shackleton-crew-integration-directive.md`

---

## 1. Pad Video (`pad.ogv`)
- Transcoded `C:\Users\senti\shackleton-clips\artemis1-launch-source.mp4` to `game/media/pad.ogv` (24 fps Ogg Theora, `168,184` bytes).
- Confirmed runtime registration in Beat 4 (`evidence/wave25-beat4-logcat.txt`):
  `[BEAT4] CLIP_REGISTERED id=pad path=res://media/pad.ogv`

---

## 2. Crew Package & Orion Fit-Check (Part 1)
- Installed `C:\Users\senti\OneDrive\Desktop\crew\crew\` verbatim to `game/crew/` (`astronaut.tscn`, `scripts/astronaut.gd`, `scripts/suit_mesh.gd`, `INTEGRATION.md`, `BUILD_REPORT.md`) with zero edits to any package file.
- **Fit-check (`ORION_SEAT_Z_OFFSET = -0.10`):** Seated crew shifted `-0.10 m` along seat forward (`-Z` in seat space) so the PLSS backpack clears the Orion seatback with zero geometry clipping (`evidence/wave25-orion-fitcheck.png`).
- **Orion Seating Map (`Beat4Orion._spawn_orion_crew`):**
  - `SeatCommander` (`SEAT_X = -1.02`): Red accent (`idle=false`)
  - `SeatPilot` (`SEAT_X = -0.34`): Blue accent (`idle=true`)
  - `SeatSpecialist` (`SEAT_X = +0.34`): Gold accent (`idle=false`)
  - `SeatPlayer` (`SEAT_X = +1.02`): Empty (player seat)
- Look targets cleared during ascent and hard dock, and updated at `0.15 s` intervals toward the player's head during coast and approach (`10.0 <= _t < 24.0`).

---

## 3. 2+2 Split & HLS Cabin Companion (Part 2)
- **Orion Transfer (`OrionNdsTunnel._spawn_remaining_orion_crew`):** Commander (red) and Specialist (gold) remain seated in Orion during Beat 5 / axial transfer.
- **HLS Cabin (`main.gd`):** Pilot (`HlsCompanionPilot`, blue accent) spawns in `float` pose at `(0.75, 0.12, -1.75)` with `24°` yaw — `0.12 m` above the cabin floor, clearly visible in front of the forward window and clear of spawn, ceiling tunnel, and displays (`evidence/wave25-cabin-companion.png`).
- Head tracking updates `hls_companion.set_look_target(head_pos)` at `0.20 s` intervals. Ship's Computer remains the only voice.

---

## 4. Click-to-Seat in HLS Cabin (Part 3)
- Wired `seat_port` and `seat_stbd` fixture colliders into `ZeroGRig.set_seat_targets()`.
- Clicking either seat (mouse LMB, gamepad A, or XR trigger ray) glides the rig smoothly (`0.45 s`) to the seat eye position (`eye_world = xf.origin + (0, 0.44, -0.02)`), zeroes velocity, and suspends float physics while preserving free look, displays/overlay interaction, and rail grabs.
- **Verified Log (`evidence/wave25-cabin-seat-logcat.txt`):**
  - `[SEAT] OCCUPIED seat=seat_stbd eye=(1.82,1.16,1.05)` (`evidence/wave25-cabin-seated.png`)
  - `[SEAT] RELEASED seat=seat_stbd reason=thrust_input vel=0.25`

---

## 5. Performance & Error Summary

| Scenario | Steady Samples (`t >= 6.0s`) | Average FPS | Target | Errors (`ERROR:`) | Evidence |
| :--- | :---: | :---: | :---: | :---: | :--- |
| **Beat 4 (Orion + 3 Crew)** | `n=57` | **45.36 FPS** | `>= 38.0` | `0` | `evidence/wave25-beat4-logcat.txt` |
| **HLS Cabin (+ Companion)** | `n=50` | **49.33 FPS** | `>= 42.5` | `0` | `evidence/wave25-cabin-fps-logcat.txt` |

**Performance Levers Used:**
1. Disabled shadow casting (`SHADOW_CASTING_SETTING_OFF`) on `Skeleton/Body` and `Skeleton/Harness` for all spawned `Astronaut` instances (`Beat4Orion._disable_crew_shadows`).
2. Throttled `hls_companion.set_look_target(head_pos)` updates in `main.gd` from per-frame to `0.20 s` (`5 Hz`).

---

## 6. Input & Test Disclosure
- Automated emulator verification used `user://verify_input.json` (`force_offline: true`, synthetic `look_at_world`, `pointer_norm`, `lmb`, and `stick` segments) to drive camera aim, click-to-seat (`seat_stbd`), and thrust release on `emulator-5554`.
- `verify_input.json` was removed after verification and `0.2.4` was relaunched cleanly at Mission Select.
- All `game/orion_capsule/` and `game/crew/` package files remain unmodified; `ship_state.gd`, `ship_computer.gd`, `callouts_wave1.json`, and `exterior_view.gd` were untouched.

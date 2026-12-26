# Shackleton 2030 — Chain & Extraction Report (`0.10.0` / `versionCode 35`)

**Date:** 2026-12-25  
**Base Commit:** `583486e` (`0.9.2`)  
**Target Version:** `0.10.0` (`version/code=35` in `game/export_presets.cfg`)

---

## Part A — Zone Handoff Fix & No Silent Refusals

### A1. Zone Changes (Old → New, World Boxes) & Coverage Table

| Hatch | Old Zone (World Box) | New Zone (World Box) | Served Standing Box(es) | Inbound Deposit Point(s) | Contained? |
|---|---|---|---|---|---|
| `FloorHatch` (`deck1_floor`, `(0, 38.0, 1.50)`) | `x ∈ [-1.40, 1.40]`, `y ∈ [34.7, 38.7]`, `z ∈ [-0.80, 2.90]` | `x ∈ [-1.50, 1.50]`, `y ∈ [34.6, 38.8]`, `z ∈ [-0.90, 2.70]` (`zone_center=(0,-1.3,-0.60)`, `zone_size=(3.0,4.2,3.6)`) | Deck 1: `x ∈ [-1.42,1.42]`, `z ∈ [-1.02,2.42]`; Cabin Bay: `x ∈ [-0.95,0.95]`, `z ∈ [1.05,2.65]` | Deck 1 spawn `(0,38.0,-0.45)`; Deck 1 return `(0,38.0,0.65)`; Deck 2 deposit `(0,35.0,2.25)` | **YES** |
| `AirlockInnerHatch` (`airlock_inner`, `(0, 35.0, 2.65)`) | `x ∈ [-0.95, 0.95]`, `y ∈ [34.75, 36.65]`, `z ∈ [1.65, 3.65]` | `x ∈ [-1.10, 1.10]`, `y ∈ [34.7, 36.9]`, `z ∈ [1.05, 4.25]` (`zone_center=(0,0.8,0)`, `zone_size=(2.2,2.2,3.2)`) | Cabin Bay: `z ∈ [1.05, 2.65]`; Airlock entry/return: `z ∈ [2.65, 4.25]` | Cabin Bay `(0,35.0,1.75)` & `(0,35.0,2.25)`; Airlock `(0,35.0,3.40)` & `(0,35.0,3.77)` | **YES** |
| `AirlockOuterHatch` (`airlock_outer`, `(0, 35.0, 4.52)`) | `x ∈ [-0.95, 0.95]`, `y ∈ [34.75, 36.65]`, `z ∈ [3.72, 5.32]` | `x ∈ [-1.10, 1.10]`, `y ∈ [34.7, 36.9]`, `z ∈ [2.67, 5.57]` (`zone_center=(0,0.8,0.40)`, `zone_size=(2.2,2.2,2.9)`) | Airlock Room: `z ∈ [2.65, 4.52]`; Outer Apron / Elevator Landing: `z ∈ [4.52, 5.57]` | Airlock deposit `(0,35.0,3.40)`; Elevator Deck deposit `(0,35.0,5.27)` | **YES** |

### A2. Refusal Feedback Wiring (`game/scripts/surface_scene.gd`)
- `handle_world_tap()` tests all hatch assemblies and elevator call buttons on the player's deck/area even when `can_activate()` is false or `_hatch_carrying` is true:
  - **Busy (`state in [2, 3, 4, 5]`):** sets `_refusal_hint = "PASSAGE IN PROGRESS"` (`2.6 s` HUD banner) and logs `[HATCH] REFUSED hatch=<id> reason=busy`.
  - **Out of zone / `ARRIVED` awaiting exit:** sets `_refusal_hint = "STEP CLOSER — <DESTINATION>"`, pulses the hatch light strip amber (`set_light_state("cycle")`), and logs `[HATCH] REFUSED hatch=<id> reason=zone`.
  - **Locked:** opens `HatchLockedPanel` (`0.9.1`).
  - **Elevator call buttons (`call_top` / `call_bottom`):** logs `[ELEV] REFUSED ctrl=<id> reason=busy|zone` with visible HUD hint (`ELEVATOR AT DECK OR IN MOTION` / `STEP CLOSER — CALL BUTTON`).
  - **Extraction (`extract_marker_*`):** logs `[EXTRACT] REFUSED hotspot=<n> reason=busy|zone` with visible HUD hint (`EXTRACTION IN PROGRESS` / `CARRY RIG LOADED` / `STEP CLOSER — MARKED HOTSPOT`).

---

## Part B — Daily 3: Extraction (`game/scripts/surface_scene.gd`, `game/scripts/objective_system.gd`)

- **Deterministic Yield Formula:**
  $$\text{yield\_kg} = \text{round\_to\_0.1}(12.0 + \text{ice\_pct} \times 0.45)$$
  where `ice_pct` is `sample_ice_concentration(marker_pos)` from the seeded field (`PROSPECT_FIELD_SEED = 20300624`).
- **Control & Beat:**
  - Planting a survey marker (`drop_survey_marker()`) registers a `SharedInteract` point `"extract_marker_<idx>"` (`EXTRACT REGOLITH`, radius `4.5 m`) and clickable marker hitbox (`radius = 0.90 m`).
  - Activation logs `[EXTRACT] START hotspot=<n>`, positions the unit via `SharedCarry` (`_carry.start_glide(..., "extract_hotspot_<n>", marker_pos)`), runs a `2.2 s` real-time drill/scoop beat (`ExtractionScoopRig`, `32` tris), then enables `RegolithCanister` (`96` tris) on `_head_rig` at `(0.28, -0.34, -0.58)`.
  - Total new geometry = `128` tris (`<= 2,500` tris budget).
  - Logs `[EXTRACT] LOADED kg=<yield> ice=<pct>`, updates HUD metric to `LOAD <kg> KG`, and completes objective step `"extract_load"` (`"Extract a load at a marked hotspot"`, anchor `"marked_hotspot"`).

---

## Verification Evidence

1. **Criterion 1 — Handoff test (`emulator-5554`, `xr=stereo`, real OS mouse clicks via `click_emu.ps1`):**
   - `FloorHatch` → `AirlockInnerHatch` deposited player at `(0.00, 35.00, 3.40)`.
   - With zero manual repositioning, `F · EXIT TO ELEVATOR DECK` rendered on `UnitHudPanel` (`airlock_handoff_before.png`).
   - Real mouse click on `AirlockOuterHatch` started and completed the passage (`[HATCH] COMPLETED hatch=airlock_outer to=elevator_deck`), advancing to `[UX] OBJECTIVE 4 "Board the elevator and ride it down"` and boarding/descending the elevator (`elevator_handoff_after.png`, `ELEV / ALT 30.3 M` → `27.1 M`).
2. **Criterion 5 — Extraction (`emulator-5554`, `xr=stereo`, `verify_input.json` at hotspot 1 `(268.0, 18.0)`):**
   - **Session 1:** `[PROSPECT] MARKER conc=92.7 pos=(268.0,18.0)` → `[EXTRACT] START hotspot=1` → `[EXTRACT] LOADED kg=53.7 ice=92.7` (`12.0 + 92.7 * 0.45 = 53.715 → 53.7 kg`). `RegolithCanister` visibly carried and `LOAD 53.7 KG` rendered (`extraction_canister.png`).
   - **Session 2 (deterministic repeat):** `[PROSPECT] MARKER conc=92.7 pos=(268.0,18.0)` → `[EXTRACT] START hotspot=1` → `[EXTRACT] LOADED kg=53.7 ice=92.7` (identical `53.7 kg`).
3. **No Regressions & FPS:**
   - Headless boot check: `0` `SCRIPT ERROR` / parse errors.
   - Zero edits inside `game/hatch_transit/` or any other package directory.
   - Steady-state `surface` stereo FPS: **42.0–60.3 fps** (low end `42.0` during initial shader warm-up on Deck 2; steady-state `43.5–60.3 fps` across Deck 1, Airlock, and Surface).

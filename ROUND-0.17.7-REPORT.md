# Shackleton 2030 — Round 0.17.7 Report

**Version:** `0.17.7` (`versionCode 51`)  
**Base Commit:** `8af9a16`  
**Date:** Dec 28, 2026  

---

## Item 4 — Physical Transfer Only (Full-Run Cabin Floor Hatch)

### Diagnosis
- Instrumented and verified `_process_cabin_hatch_click()` and `_ray_hits_cabin_floor_hatch()` in `game/scripts/main.gd` under `start_mode=full` (`full_run=true`).
- In `full_run` mode, there is **no** objective or mode lock blocking the cabin floor hatch (`_start_cabin_hatch_descent()` works identically in `full_run=true` and `false` once `rig.is_belted` is false).
- However, the standing raycast hit-box in `_ray_hits_cabin_floor_hatch()` (`AABB(Vector3(-0.70, -0.20, 0.40), Vector3(1.40, 0.50, 1.40))`) and press-to-release drag tolerance (`40.0 px`) were tight for natural standing/floating clicks near the hatch rim, causing off-center or slightly jittered clicks to fall through silently (`RELEASE branch=none`).

### Fix (`game/scripts/main.gd`)
- Expanded `_ray_hits_cabin_floor_hatch()` bounding box to `AABB(Vector3(-0.85, -0.30, 0.25), Vector3(1.70, 0.70, 1.70))` so clicks across the entire rounded-corner plate and bolted flange register reliably.
- Increased `hatch_ready` press-to-release drag tolerance from `40.0` to `60.0` px (`drag_px <= 60.0`).
- Physical transfer inventory check:
  - Cabin floor hatch → descent: physical click on plate opens hatch & sinks into shaft (`_start_cabin_hatch_descent`).
  - Deck 1 floor hatch → Deck 2 airlock deck: physical click on hatch (`_try_activate_hatch("deck1_floor")`) + walk/climb shaft both directions.
  - Airlock inner hatch & outer door: physical click on each door (`_try_activate_hatch("airlock_inner" / "airlock_outer")`) both directions.
  - Surface elevator: physical click on car/call buttons (`_try_toggle_elevator()`).

### Proof (`start_mode=full`, standing jittered click, 4.6 px drag)
```text
[START] UNBUCKLED
[CABIN_CLICK_DIAG] PRESS best_mon=none console_btn=false drag_px=0.0 pressed_on_hatch=true hits_hatch=true belted=false
[CABIN_CLICK_DIAG] RELEASE branch=hatch best_mon=none console_btn=false lmb_rel=true xr=false drag_px=4.6 pressed_on_hatch=true hits_hatch=false belted=false
[UX] CABIN_FLOOR_HATCH_OPENED sinking_into_shaft
[UX] DESCENT_VIA hatch
[W2] ENTER_MODE mode=descent full_run=true
```

---

## Item 5 — Hatch Shape Audit (One Hatch, One Shape)

Every hatch assembly in the project was audited per face:

| Hatch Assembly | Location | Top / Front Face | Bottom / Back Face | Action Taken |
| :--- | :--- | :--- | :--- | :--- |
| `OrionDockingHatch` | Float Cabin ceiling (`cabin_builder.gd`) | Round (`TorusMesh` + round collar) | Round | Reserved round forward docking hatch — kept as-is. |
| `FloatFloorHatch` | Float Cabin floor (`cabin_builder.gd`) | Rounded-corner square (`1.08 × 1.08 m`, `make_rounded_rect_hatch`) | Rounded-corner square (double-sided flange + door) | Already matched on both faces. |
| `FloorHatch` | Landed Deck 1 ↔ Deck 2 shaft (`surface_scene.gd`) | Rounded-corner rectangle (`1.08 × 1.24 m`, `y = 38.02`) | **Missing** ceiling-side rounded-corner flange (`y = 37.48`) | **Rebuilt:** added `fh_bot` (`make_rounded_rect_hatch(1.08, 1.24, 0.20, 0.10)`) at `y = -0.52` (`37.48`) on the Deck 2 ceiling face of the shaft (duplicate `door_pivot` freed). |
| `AirlockInnerHatch` | Deck 2 cabin bay ↔ airlock (`surface_scene.gd`) | Rounded-corner rectangle (`1.20 × 1.88 m`, `make_rounded_rect_hatch`) | Rounded-corner rectangle (`z_face in [hz, -hz]`) | Already matched on both faces. |
| `AirlockOuterHatch` | Airlock ↔ exterior apron (`surface_scene.gd`) | Rounded-corner rectangle (`1.20 × 1.88 m`, `make_rounded_rect_hatch`) | Rounded-corner rectangle (`z_face in [hz, -hz]`) | Already matched on both faces. |

### Visual Evidence (`evidence/round-0.17.7/`)
- `evidence/round-0.17.7/deck1_floor_above.png`: Deck 1 looking down at `FloorHatch` (`(0, 38.0, 1.50)`) — rounded-corner rectangle frame & door.
- `evidence/round-0.17.7/deck1_floor_below.png`: Deck 2 looking straight up at `FloorHatch` (`(0, 37.48, 1.50)`) — matching rounded-corner rectangle frame & door.

# Shackleton 2030 — Visual Pass (0.2.1-wave2-visual) — Completion Note

**Builder:** Claude Code, driven by Muse from `shackleton-visual-pass-prd.md` (Will's call, Dec 23, 2026).
**Status:** Build completed, exported, and installed — the run's $5 credit died at the finish line ("Credit balance is too low", EXIT=1) before the report and commit. This note was written by Muse from independent verification, and the commit was made by Muse to protect the work. The changes themselves are entirely the builder's.

## What the pass changed (from the working-tree diff)

- New `game/scripts/visual_grade.gd` (the shared ACES grade) and `game/scripts/engine_flicker_light.gd` (plume flicker light).
- Materials/lighting/grade edits across: cabin_builder.gd, crew_display.gd, exterior_view.gd, spacecraft_models.gd, mission_select.gd, beat1_launch.gd, beat2_leo_topoff.gd, beat3_heo_topoff.gd, beat4_orion.gd, beat5_tli_transfer.gd, project.godot, export_presets.cfg.
- Evidence: `evidence/visualpass-before/` and `evidence/visualpass-after/` — 5 matched viewpoints each (cabin-spawn, cabin-window, beat2-docking, beat5-tli, mission-select).

## Muse's independent verification (Dec 23, 2026, ~7:00 PM CT)

- Installed build confirmed: versionName **0.2.1-wave2-visual**, updated 6:42 PM CT.
- FPS from the builder's own logcats, re-averaged by Muse (steady state, t ≥ 6 s):
  - Beat 2: **59.8 FPS** avg (n=60), **0** ERROR lines.
  - Cabin: **42.5 FPS** avg (n=60), **0** ERROR lines — consistent with the Wave 2 cabin measurement (~40); the cabin FPS criterion stays OPEN (see below).
  - Beat 5: **48.5 FPS** avg (n=52), **1** ERROR line — the already-known Beat 5 → cabin transition line (`rb->get_view_count() != p_camera_data->view_count`), not a new defect.
- Visual check (Muse, cabin-window after-shot): Earth small and clear of the limb with a visible atmosphere rim; terrain relief shading with long polar shadows; cabin panels graded with soft light falloff.

## Open items carried forward

- **Cabin FPS (~42)** vs the ≥ 50 criterion: two independent measurements now agree (Antigravity ~40, Muse 42.5). Treated as a real cabin cost until a quiet-host run says otherwise; a cabin perf item belongs in a future batch (prime suspect class: per-frame display SubViewport updates).
- The single Beat 5 transition ERROR remains logged as a known issue.

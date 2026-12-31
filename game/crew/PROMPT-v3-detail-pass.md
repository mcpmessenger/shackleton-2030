# CREW PACKAGE v3 — Astronaut detail pass 2 (Godot 4.8, GDScript)

This is a REVISION of the existing crew package (v2), not a new build. Start from the v2 files — `astronaut.tscn`, `scripts/astronaut.gd`, `scripts/suit_mesh.gd`, `scripts/visor.gdshader` — and evolve them in place: same file layout, same `class_name Astronaut`, same everything the game already calls. **If the v2 files are not in this session, stop and say so before building.**

v2 gave the figure its helmet (framed reflective visor, sunshade lip, lamp pods, camera, neck disconnect) and its gloves (jointed curled fingers, wrist bearings). v3 gives the rest of the suit the same level of care. The v2 helmet and gloves carry over — do not redo them.

## What v3 adds

1. **The chest control unit becomes a real module.** Today's chest box is a slab. Build it out: a raised button cluster (small cylinders/discs of two sizes), two rotary dials with a pointer notch, one small dark display rectangle (emissive-off dark glass, no text), two guarded toggles, and two umbilical port rings on its lower edge. Controls are geometry, not texture. No readable words anywhere — labels, if any, are plain bars and ticks.
2. **The PLSS backpack gets its panels.** Recessed panel seams on the rear and side faces, a vent grille (a row of thin slots) low on one side, a short whip antenna from the top corner, and two horizontal tank bands. **Hard fence: the backpack may not extend any farther behind the figure than v2 does (z +0.52 m in the Orion seat pose, +0.44 m in the HLS seat pose, measured from the figure origin) — the capsule couch fit is already solved against v2's depth. Detail goes on the surfaces, not into new depth.**
3. **Suit construction reads hard vs soft.** The torso is a hard shell: give it clean panel seams (thin recessed lines across the chest shell and around the waist bearing). The limbs are soft goods: add accordion bellows — short stacked rings — at the shoulders, elbows, hips, and knees, and a subtle fabric panel split down the arms and legs. Same silhouette, same proportions; this is surface construction, not a re-proportioning.
4. **Boots finish the figure.** A toe cap, a shin panel, and sole tread: a row of block lugs under each boot, visible from the side and below.
5. **Waist and tether.** A waist bearing ring with segment lines, two umbilical ports on the figure's left side at waist height, and a safety tether: a smooth curve of thin tube from the waist, ending in two simple hook clips resting against the thigh. Static — it is part of the figure in every pose and must not clip the seats in either seated pose (route it along the body's side, inside the seated silhouette).

## Budgets and fences (unchanged from v2 unless stated)

- **Interface is frozen.** Same poses (`seated_orion`, `seated_hls`, `float`, `stand`), same callables (`set_pose`, `get_pose`, `set_look_target`, `clear_look_target`, `set_accent`), same signal (`pose_changed(pose_name)`), same exported `accent_color`, same anchors (`EyePoint`, `ChestPoint`), same origin (feet) and forward (−Z). Seated eye heights stay EXACTLY as v2 (Orion 1.16 m above the seat anchor). Idle motion stays as v2.
- **Triangles: ≤ 25,000 per figure in any pose** (v2 is 18,588 seated — you have roughly 6,000 to spend; if a detail does not fit, cut the detail, never raise the cap). One shared mesh across instances, as v2.
- **Materials: at most 5** (v2 uses 3; you may add one fabric gray and one dark rubber for the hard/soft contrast). The v2 visor shader carries over unchanged.
- **Draw calls:** no more than v2 + 2 per figure on either renderer.
- Helmets stay ON in every pose. No faces, heads, or hair. No logos, flags, patches with readable text, or real-mission markings. Original work, modeled from general knowledge of modern EVA suits.
- The package's own check suite (48 checks in v2) must still pass in full; add checks for the new fences (backpack depth in both seated poses, tether not clipping either seat pose, tri count per pose).

## Deliverables

The complete updated package in the same layout as v2 (`astronaut.tscn`, `scripts/…`, `INTEGRATION.md`, `BUILD_REPORT.md`) — full files, not a diff. `BUILD_REPORT.md` states: what changed vs v2 area by area, the new triangle count per pose, the material count, the draw-call counts, and the check results, including the new fence checks. `INTEGRATION.md` stays accurate for the unchanged interface and notes anything an integrator must re-verify (expected answer: the Orion couch fit, because the backpack surfaces changed even though its depth did not).

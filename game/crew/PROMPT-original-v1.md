# PRD — Crew figures package for Shackleton 2030 (Godot 4.8)

**For: a Claude GUI build session. Self-contained — this document is the whole brief; you have no other project files. Deliverable: ONE Godot package folder the game's builder will instance six times.**

## What this is

Shackleton 2030 is a first-person VR mission game (Godot 4.8, PICO emulator) flying a Starship HLS lunar mission. The player rides an Orion capsule (already built — a separate package with four seats in a row) and transfers into the HLS cabin. Until now the player has flown alone. This package adds the crew: suited astronaut figures who ride Orion with the player, split 2 + 2 at the transfer (authentic Artemis pattern), work the HLS cabin and the surface alongside the player.

## Deliverable

A folder `crew/` containing:

- `astronaut.tscn` — root `Astronaut` (Node3D), ONE suited figure, fully posed by script or scene (either is fine; GDScript + text .tscn only, no addons, no C#)
- Any scripts under `crew/scripts/`
- `INTEGRATION.md` — interface, pose list, anchor transforms, triangle count, judgment calls
- `BUILD_REPORT.md` — what was built, what was tested, what was not

The game instances `astronaut.tscn` six times (4 in Orion, 2 in the HLS; the surface EVA reuses the HLS instances). It must be cheap: the target scenes already run close to their frame budgets.

## The figure

- **Suit:** white EVA suit in the AxEMU family look — hard upper torso, white fabric limbs, a boxy PLSS backpack, chest control unit with a few small colored buttons/knobs, helmet with an **opaque gold or dark visor**. **No face, no head, no hair** — the visor is never transparent and never opens.
- **Proportions:** adult human, ~1.85 m standing in the suit. Segmented, readable silhouette at 2–5 m: helmet, torso, backpack, arms with elbow bend, gloved hands, legs, boots.
- **Identity without faces:** each instance gets a **suit accent color** (leg stripes + arm band + backpack stripe) set from an exported property `accent_color` — the game will use muted red / blue / gold / gray to tell crewmates apart. No names, no flags, no logos, no mission patches with readable text.
- **Budget:** ≤ 25,000 triangles per figure, ≤ 10 materials, no SubViewports, no per-frame code beyond the idle motion below.

## Poses (the core of the work)

Poses are selected by a callable `set_pose(name)`. Cross-fade or snap is your choice; snap is acceptable if clean. Required poses:

1. **`seated_orion`** — strapped into an Orion couch: seated, knees bent ~90°, feet on a foot plate line, arms resting forward-down toward the lap/panel reach position, five-point harness straps VISIBLE across the torso (dark straps over the white suit). Must fit this exact seat geometry: seats in a single row, centres 0.68 m apart; seat pan at ~0.55 m height, occupant eye at 1.16 m above the capsule floor when seated. The figure's root origin sits at the seat anchor (floor point below the seat centre); pose the body from there.
2. **`seated_hls`** — same idea, slightly more upright working posture for the HLS cabin seats (descent flown seated): arms forward as if at controls, harness visible.
3. **`float`** — relaxed zero-g drift pose: slight knee bend, arms loose at sides with a gentle curl, toes pointed. This is the HLS companion's default in the cabin.
4. **`stand`** — surface EVA stance: standing straight, slight suit stiffness, for the lunar surface.

## Motion (subtle, cheap)

- **Idle breathing/sway** in every pose: a barely-there torso rise/fall (~4 s cycle) and, in `float`, a very slow whole-body bob/rotation drift. Amplitudes small enough to read as alive, never as animation calling attention to itself.
- **Head look:** a callable `set_look_target(world_position)` that turns the helmet (yaw ±60°, pitch ±25°, clamped, smooth) toward a point; `clear_look_target()` eases it back to forward. The game will point heads at the player or at whatever the crew member is "watching."
- That's all. No walking, no arm gestures, no lip sync, no ragdoll.

## Interface contract (exact)

- Signals: `pose_changed(pose_name)`
- Callables: `set_pose(name: String)`, `get_pose() -> String`, `set_look_target(pos: Vector3)`, `clear_look_target()`, `set_accent(color: Color)`
- Exported property: `accent_color: Color`
- Anchors (Marker3D children of the root): `EyePoint` (at the helmet visor centre, per pose — move it with the pose), `ChestPoint` (chest unit centre — the game may attach a small status light here later)
- Origin: at the feet/floor point when standing; when seated, at the seat anchor described above. Forward = −Z. Metres. Root unscaled.

## Fences

- Helmets on, visors opaque, always. No faces — this is deliberate: suited figures only.
- No logos, flags, readable text, or real mission markings.
- Original work only, modeled to the general AxEMU family look (the game's style anchor is NASA-distributed imagery; nothing traced or copied as an asset).
- Package-only: you are not integrating into the game. If the brief is silent on a choice, make it, note it in INTEGRATION.md.

## Acceptance (verified later, after integration)

1. Four instances seated in the Orion row read instantly as crew — harnesses, visors, accent colors distinct.
2. Pose switches are clean; `float` beside the player in the cabin reads as a companion, not a mannequin (idle motion present but subtle).
3. Helmets track a look target smoothly within the clamps.
4. Six instances in one scene cost no more than ~150k triangles total and no measurable frame drop beyond the figures' raster cost.
5. `stand` on a flat surface plants both boots flat, no interpenetration with the ground plane.

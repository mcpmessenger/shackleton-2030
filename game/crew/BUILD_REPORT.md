# Build report

## Built
`astronaut.tscn`, `scripts/astronaut.gd` (interface, posing, idle, head look),
`scripts/suit_mesh.gd` (procedural geometry). GDScript only, no addons, no imported assets.

## Second pass: helmet and gloves
Rounded framed visor with reflective shader, sunshade lip, outer shell, lamp pods, camera,
visor pivots, latched neck disconnect. Gloves with wrist bearing, grip pad, knuckle guard,
jointed curled fingers and thumb; palms turn down in the seated poses. Modeled from general
knowledge of the AxEMU look, not checked against reference photos.

## Tested (Godot 4.8 stable, Linux VM, software rendering)
48 scripted checks, all passing:
- triangle, material and SubViewport budgets
- each pose: harness visibility, eye height, foot height, seated width under 0.68 m
- stand: both soles flat on y = 0, also during idle
- set_pose before add_child, while detached, while hidden
- accent is per instance, mesh is shared
- head look: forward, left, right clamp, up/down clamps, figure moved and rotated,
  target behind (no flip-flop), easing, clear
- idle motion present and small in stand, seated and float

Also: still renders of the poses in the Compatibility renderer, plus a Vulkan Mobile
renderer pass; draw calls counted in both.

## Found and fixed during the build
- Godot 4.8 kept stale bone transforms when a figure was posed before it was ready or while
  detached. Posing is now applied only inside the tree.
- Seated elbows were wider than the seat pitch.
- Float toes dipped 6 mm below the origin.

## Not tested
- PICO emulator or headset, stereo/multiview, frame time. Acceptance item 4 is only shown
  for triangle and draw-call counts.
- Fit against the real Orion couches and HLS cabin (not available), including backpack
  clipping and hand reach to panels.
- Motion watched live. Idle and head turn were checked numerically, not by eye.
- The game's own lighting.

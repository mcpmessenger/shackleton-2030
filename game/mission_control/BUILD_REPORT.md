# Build report

## Status: not yet run in Godot
No Godot engine or GDScript checker was available in the build environment.
**No script or scene here has been parsed or executed.** Expect to fix something on first load.

## Built
Room shell and tiers, 10 consoles with 30 monitors, chairs, placards, red phone, lamps,
screen wall, five SubViewports, banner, clock, six lights, five anchors, full interface,
and a test scene with a 5 s generated test clip.

## Checked (outside the engine)
- Test clip: ffprobe reports Theora video, Vorbis audio, 640x360, 5.0 s.
- Brackets balance in all scripts and none are space-indented.
- Coastline polygons have no crossing edges.
- Sightlines from the eye point, by arithmetic: the wall is clear above 0.29 m
  (front monitors), and the banner starts at 0.30 m. The margin is small.
- Triangle count: about 4,900, estimated from the primitives.

## Not tested
- Loading, rendering, layout and text fit on every screen.
- Video playback, cover scaling, both signals.
- Lighting and colour balance (energies are first guesses).
- Frame rate in the PICO emulator; draw calls; monitor shimmer or z-fighting in VR.

## How to verify (acceptance 1-3)
1. Open `test/test_room.tscn` and press F6 (flat desktop window, not VR).
2. Read the Output panel: every line should say PASS, ending "0 failure(s)".
   It checks triangles, viewport count, anchors, signals, end of clip and `stop_clip`.
3. Watch the window: test pattern fills the main screen, then the map returns;
   telemetry, comms, banner and clock change. These visuals are not checked automatically.

To use your own test file, replace `test/test_clip.ogv` (under 9 s, or lengthen the wait in the test).

Acceptance 4 (frame budget) needs the integrator's measurement. If it is over, first set
`animate_consoles = false`, then lower the viewport sizes in `mission_control.gd`.

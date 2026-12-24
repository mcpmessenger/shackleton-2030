# Orion capsule interior: integration notes (Godot 4.8)

## Install
1. Copy the folder to `res://orion_capsule/` (the scene references that exact path).
2. Instance `res://orion_capsule/orion_capsule.tscn`.
3. Call the API only after the capsule is in the scene tree.

Geometry, controls and displays are built by script in `_ready()`, so the editor viewport shows only the anchors and lights until you run.

## Coordinates
Origin = centre of the cabin floor. +Y up, forward = -Z, +X right. Metres. Keep the root unscaled.

| Item | Value |
|---|---|
| Cabin length | z = -2.00 (nose bulkhead) to +1.35 (aft bulkhead) |
| Cabin width at the panel (z = -0.85) | 3.36 m (3.9 m at the widest) |
| Ceiling | about 2.2 m |
| Docking axis | x = 0, y = 1.50, along -Z |
| Forward hatch plane | z = -2.00, normal on the Z axis |
| Clear opening | 0.88 m diameter |
| Collar | z = -2.00 to -2.30. **The tunnel mates at z = -2.30** (flange radius 0.44 to 0.53) |

## Anchors (children of OrionCapsule)
| Name | Position | Orientation |
|---|---|---|
| SeatCommander | (-1.02, 1.16, -0.04) | identity (looks -Z) |
| SeatPilot | (-0.34, 1.16, -0.04) | identity |
| SeatPlayer | (0.34, 1.16, -0.04) | identity |
| SeatSpecialist | (1.02, 1.16, -0.04) | identity |
| HatchForward | (0, 1.50, -2.00) | identity |
| HatchSide | (-1.92, 1.10, 0.40) | -Z points out of the hatch (-X) |
| SpawnFloat | (0, 1.72, 0.55) | identity |
| WindowReveal | (0.755, 1.898, -0.993) | -Z = (0.197, 0.380, -0.904), through the right rendezvous window |

**Framing the HLS:** the centre ray from WindowReveal is 25° off the docking axis. A 4.5 m radius hull centred on that axis is hit by the centre ray if its near end is within about 9 m of the anchor. The window also shows roughly 20° either side of the ray. A smaller or farther target should be placed along the anchor's -Z.

## Signals
- `hatch_forward_opened` (emitted when the 2.2 s animation finishes)
- `hatch_forward_closed` (same)
- `button_pressed(id: String)`
- `display_page_changed(seat: String, page: String)`; seat is `commander` (left), `pilot` (centre) or `specialist` (right); page is `pfd`, `systems`, `camera` or `dock`

## Callables
Required by the PRD:
- `set_flight_state(state)`: `pad`, `ascent`, `coast`, `docked`
- `set_attitude(pitch_deg, roll_deg, yaw_deg)`: pitch nose-up positive (90 = vertical on the pad), roll right-wing-down positive, yaw as a compass heading
- `play_camera_feed(clip_id)`

Added for integration:
- `press_control(id) -> bool`, `release_control(id)`
- `raycast_control(from, direction, max_distance = 2.0) -> String` (world space)
- `get_control_ids()`
- `register_camera_clip(clip_id, path)`
- `set_display_page(seat, page)`, `get_display_page(seat)`
- `set_forward_hatch(open)`, `set_side_hatch(open)`, `is_forward_hatch_open()`
- `set_dock_telemetry(range_m, rate_mps, align_x_deg, align_y_deg, roll_err_deg = 0)`

## Wiring input
Either raycast and press:

    var id := capsule.raycast_control(hand.global_position, -hand.global_basis.z)
    if id != "":
        capsule.press_control(id)
    # on trigger release:
    capsule.release_control(id)

or use physics. Every control has an `Area3D` named `Hit` in group `orion_control`, with meta `control_id`, on collision layer 20 (export `control_collision_layer`). The ray must have `collide_with_areas = true`.

`comms_ptt` stays lit until `release_control("comms_ptt")` is called.

**Reach:** from SeatPlayer's eye, the centre and right panel controls are 0.8 to 1.15 m away and the left side is 1.1 to 1.6 m. A seated player needs a pointer ray. Direct hand touch works only when leaning in or floating.

## Camera clips
**Godot plays Ogg Theora (`.ogv`) only. MP4 will not play.** Convert the footage first:

    ffmpeg -i artemis_sep.mp4 -c:v libtheora -q:v 7 -an booster_sep.ogv

Then:

    capsule.register_camera_clip("booster_sep", "res://media/booster_sep.ogv")
    capsule.set_flight_state("ascent")
    capsule.play_camera_feed("booster_sep")

| State | Default clip id |
|---|---|
| pad | pad |
| ascent | booster_sep |
| coast | service_module |
| docked | docking |

- A state change loads and starts that state's clip on the centre display's player, if one is registered. It does not switch the page.
- `play_camera_feed` also switches the centre display to CAMERA (export `auto_show_feed`).
- Feed audio is muted (export `feed_volume_db = -80`).
- With no clip, the page shows NO SIGNAL.
- Player node: `Displays/DisplayCenter/Viewport/FeedPlayer`.

## Displays
Three `SubViewport`s at 640x480 (export `display_resolution`), one per unit, on 0.40 x 0.30 m quads. They refresh at 10 Hz, and every frame while video plays.

The nav ball is a canvas shader inside the display viewport, so it adds no viewport.

## DOCK page
In `docked`, a built-in 45 s approach runs from 20 m to HARD DOCK. If the game moves the real HLS, call `set_dock_telemetry` every frame instead; the first call turns the built-in approach off for good.

**Timing:** if your game sets `docked` only after capture, call `set_dock_telemetry(0, 0, 0, 0)` first so the page reads HARD DOCK.

## Lights (under `Lights/`)
| Node | Type | Role |
|---|---|---|
| CabinFore, CabinAft | Omni | cabin light; colour and energy set by the `cabin_light` control |
| PanelGlow | Omni | cool glow off the displays |
| ForwardBay | Omni | hatch area |
| SunShaft | Spot | sunlight through the port side; sways and flickers during ascent, with shadows (export `ascent_shadows`) |

- To drive SunShaft yourself during ascent, edit `_process` in `orion_capsule.gd`: it overwrites SunShaft's rotation and energy.
- There is no WorldEnvironment. Test renders used colour ambient (0.50, 0.55, 0.62) at energy 0.35.
- An outside DirectionalLight can leak in unless its shadows are on, or its cull mask excludes the capsule.

## Node map
    OrionCapsule (Node3D)
      SeatPlayer, SeatCommander, SeatPilot, SeatSpecialist
      HatchForward, HatchSide, SpawnFloat, WindowReveal
      Lights/ CabinFore, CabinAft, PanelGlow, ForwardBay, SunShaft
      ClickPlayer (AudioStreamPlayer3D)
      Interior/                      (runtime)
        Shell, WindowFrames, Window* (glass), Structure, Seats
        Panel/ PanelStatic, <control id>/{Mover, Lamp, Hit}, labels
        HatchForwardCollar, HatchForwardHingeMount
        HatchForwardHinge/{Door, DoorBody}, HatchSideHinge/{Door, DoorBody}
        Handrails, Rail* (Area3D), Stowage, LightStrips, WallCollision
      Displays/ DisplayLeft, DisplayCenter, DisplayRight (runtime)

## Physics
- `WallCollision` (shell) and a box on each hatch door, on layer 1. Turn off with `build_wall_collision = false`.
- Seats, panel and stowage have no collision.
- The five handrails are `Area3D`s in groups `orion_grabbable` and `grabbable`.

## Budget (measured)
| Measure | Value |
|---|---|
| Triangles | 102,995 mesh + about 790 for labels |
| SubViewports | 3 |
| Draw calls | 416 (seat view) to 481 (aft view) |

Draw calls were measured in the Compatibility renderer, mono, 1280x800, during ascent. **Frame rate in the PICO emulator and the Mobile renderer were not tested.** If draw calls are too high, the first things to try are `ascent_shadows = false`, then merging the 75 `Label3D` nodes.

## Judgment calls
1. **Vessel shape:** superelliptical cross-sections, tapering to the nose. The centre line rises toward the nose so the hatch clears the panel.
2. **Hatch axis height:** 1.50 m. The PRD puts the origin on the floor and the hatch above the panel, so the docking axis is parallel to -Z, not through the origin.
3. **Seat order, left to right:** commander, pilot, player (mission specialist 1), specialist (mission specialist 2). Eye height 1.16 m.
4. **Forward hatch** swings into the cabin, hinged on the left. **Side hatch** swings out, has a window and a wheel.
5. **Windows:** 0.28 to 0.30 m wall portholes, 0.25 m rendezvous windows. The side hatch window is extra to the six.
6. **"Blue-collar language":** read as blue collar bands near both ends of each grabbable rail, plus blue grips on hatch wheels. Check this against the HLS cabin.
7. **Telemetry** (MET, altitude, velocity, G, atmosphere, power) is a cosmetic display profile, not flight data. MET starts when the state leaves `pad`.
8. **SYSTEMS responds to** bus, battery, array, fan and CO2 switches, both hatches and breaker count. Other switches change only their own state and lamp.
9. **Abort switch:** blocked while the cover is down; closing the cover returns it to safe. It triggers nothing beyond `button_pressed`.
10. **Click sound** is synthesised in code; replace it with the `click_stream` export.
11. **No exterior hull.** The wall is visible from inside only.
12. `mouse_debug = true` lets you click controls with a desktop camera.

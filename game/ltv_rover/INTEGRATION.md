# LTV Rover: integration notes

Built and checked with Godot 4.8 stable, Compatibility renderer.

## Install
Copy the whole `ltv_rover/` folder anywhere under `res://` and instance `ltv_rover.tscn`.
References inside the scene are relative, so the folder can be moved or renamed.
The root script declares `class_name LTVRover`, so keep only one copy in a project.

## Node tree
    LTVRover (Node3D, ltv_rover.gd)
    ├─ Body                 MeshInstance3D   chassis, seats, rails, console, suspension, mast
    ├─ HeadlightLenses      MeshInstance3D
    ├─ ConsoleDisplay       MeshInstance3D   console_display.gd
    ├─ WheelFL              Node3D           yaws with steering
    │   ├─ Tire             MeshInstance3D   spins about local X
    │   └─ Hub              MeshInstance3D   hub motor and fender, does not spin
    ├─ WheelFR              same
    ├─ WheelRL              same, no yaw
    ├─ WheelRR              same, no yaw
    ├─ SeatDriver           Marker3D
    ├─ SeatPassenger        Marker3D
    ├─ DeckBoard            Marker3D
    ├─ HeadlightL           SpotLight3D      hidden by default
    └─ HeadlightR           SpotLight3D      hidden by default

All contract anchors are direct children of the root (`$SeatDriver`, `$WheelFL`, ...).
`Body`, `HeadlightLenses`, `Tire` and `Hub` are geometry nodes, not part of the contract.

## Coordinates (root space, metres, forward = -Z)
| Node | X | Y | Z |
|---|---|---|---|
| SeatDriver | -0.46 | 1.00 | -0.05 |
| SeatPassenger | +0.46 | 1.00 | -0.05 |
| DeckBoard | 0.00 | 0.56 | +1.38 |
| WheelFL / FR | -1.32 / +1.32 | 0.40 | -1.30 |
| WheelRL / RR | -1.32 / +1.32 | 0.40 | +1.30 |
| ConsoleDisplay | 0.00 | 1.17 | -0.64 |
| HeadlightL / R | -0.66 / +0.66 | 0.76 | -1.66 |

Deck floor 0.55, seat pan top 0.88, wheel diameter 0.8, deck 1.9 x 3.2.
Overall bounds: 2.96 wide, 2.31 high (mast), 3.40 long.

## API (on the root)
- `set_drive(throttle: float, steer: float)`: clamped to -1..1. Positive steer is right.
  Full steer is 22 degrees, reached at 1.5 rad/s. Throttle is stored and has no visual effect.
- `set_speed_mps(v: float)`: signed, positive is forward. Spins all four wheels at v / 0.4 rad/s.
- `set_headlights(on: bool)`: both spotlights plus lens glow.
- `set_display_texture(tex: Texture2D)`: applies the texture; `null` restores the dark idle screen.
- `display_material: StandardMaterial3D`: readable on the root and on `ConsoleDisplay`.
  Unshaded, unique per instance. Screen quad is 0.34 x 0.20 m (1.7:1), UV (0,0) at the
  viewer's top-left. If you assign `albedo_texture` directly, also set `albedo_color` to
  white, or the texture is multiplied by the dark idle colour.

No signals, autoloads, physics bodies or particles. The package never moves the rover.

## Counts (counted in engine)
| Item | Actual | Budget |
|---|---|---|
| Triangles | 23,502 | 30,000 |
| Materials | 4 (paint, metal, lens, display) | 6 |
| Mesh instances | 11 | 20 |
| Surfaces | 16 | |
| Draw calls, one sun, no shadows | 16 | |
| Draw calls, one sun with shadows | 32 (47,004 primitives) | |

Per mesh: Body 5,680; Tire 4,112 x 4; Hub 336 x 4; lenses 28; display 2.

## Assumptions
1. "Yaw the front wheels proportional to speed_mps": spin is proportional to speed; yaw is
   proportional to the steer input, so the wheels also turn when parked.
2. Eye height: the crew figure's eye is 0.75 m above its seat anchor, giving 1.75 m.
   If your figure differs, offset the figure, or move the anchor and check the seat.
3. Suited crew wear a life-support backpack, so each seat has a low lumbar pad and an open
   frame above it, with the pad face about 0.24 m behind the anchor. Not tested with your figure.
4. Wheels sit outboard of the 1.9 m deck (track 2.64 m) so the front pair can steer and the
   suspension arms show.
5. The stowage bed is two trays with a 0.6 m aisle, so a crew member can board at DeckBoard
   and walk forward. The rear handrail is open there.
6. Headlight range, energy and angle (25 m, 6.0, 32 degrees, 9 degrees down) are starting
   values; tune them in your lighting.

## Self-check
Verified by script, in a fresh project with the folder moved to `res://vendor/moved/`:
- Contract node names and types, root type, four API methods.
- Headlights off by default, on, off again. Display texture applies; two instances do not share it.
- Spin amount for a known speed and time step; steer direction and 22 degree limit; rear wheels fixed.
- Triangle, material, mesh and draw-call counts; lowest point within 2 mm of ground; no
  physics bodies or particles.
- Sampled points on the body surface stay outside each wheel envelope (front at five yaw
  angles from -22 to +22 degrees). Fender-to-body clearance is not part of this test.

Checked by eye in renders (3/4 front, side, rear, top, ~30 m, driver's seat):
- Reads as a low open work vehicle at 30 m. Wheels are open wire mesh. Two seats side by side,
  console between and ahead of them, rear stowage present. No text or logo geometry was modelled.

Not verified:
- **60 FPS on your hardware.** The only renderer available here was software (Mesa llvmpipe),
  which measured 23 FPS without shadows and 13 with, at 1280x720. That says nothing about a GPU.
- PICO / Android, stereo rendering, and in-headset comfort and sightlines.
- Fit with the real crew figures.
- Thin mesh wires may shimmer at distance in a headset; enable MSAA if so.

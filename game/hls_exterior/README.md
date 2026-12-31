# hls_exterior: Starship HLS exterior (9 m)

Built with Blender (bpy 5.3.1), tested in Godot 4.8 stable. Appearance follows the official
HLS lunar-surface render (NASA and SpaceX logos are not modelled). Copy this folder to
`res://hls_exterior/` (the scene and test use that path).

Metres, Y-up, forward -Z, elevator face +Z. Origin: ground plane, hull centreline.
Height 50.0 m, hull radius 4.5 m. Footprint about 14.6 x 14.6 m at zero extension.

## Use

```gdscript
var hls = preload("res://hls_exterior/hls_exterior.tscn").instantiate()
add_child(hls)
hls.set_leg_extension(0, 1.25)
```

## API (all positions are local to the HLSExterior root)

| Function | Notes |
|---|---|
| `set_leg_extension(i: int, meters: float)` | Clamped 0.0..2.5 |
| `get_foot_rest_position(i: int) -> Vector3` | Pad centre at zero extension |
| `get_foot_position(i: int) -> Vector3` | Pad centre at current extension |
| `set_all_extensions(values: Array)` | Needs exactly 4 values |

An invalid index or array size pushes an error and changes nothing
(the getters return `Vector3.ZERO`).

**"Pad centre" is the centre of the flat bottom (contact) face**, so its y is the
height the pad touches. The pad's ball joint is 0.45 m above it.

## Legs

| Leg | Azimuth from +Z toward +X | Rest position (x, y, z) |
|---|---|---|
| 0 | 45 | (6.152, 0, 6.152) |
| 1 | 135 | (6.152, 0, -6.152) |
| 2 | 225 | (-6.152, 0, -6.152) |
| 3 | 315 | (-6.152, 0, 6.152) |

The strut is 26.42 degrees from vertical. For extension `e`:

- vertical drop = `e * 0.8956` (max 2.239 m)
- outward shift = `e * 0.4450` (max 1.112 m)

So for terrain fitting:

1. Extension only reaches **downward**. Set the ship's height from the highest
   terrain sample, then extend the other legs.
   For a pad to drop `h` metres, use `e = h / 0.8956`.
2. The pad moves outward as it extends, so on slopes sample again at
   `get_foot_position(i)` and repeat once or twice.
3. Total height difference the legs can absorb is about 2.24 m.

## Elevator clearance

No leg geometry comes within 4.32 m of the +Z centreline (|x|) in front of z = 4.5.
The track runs from y = 1.6 (hull base) to 33.9, where it meets the housing.
The ground clearance under the hull is 1.6 m.

## Node list

```
HLSExterior (Node3D, hls_exterior.gd)
├─ Model (hls_exterior.glb)
│  ├─ Hull              barrel and pointed nose
│  ├─ Windows           10 frames with crossbars, visible from both sides
│  ├─ WindowPanes       lit panes, visible from outside only
│  ├─ ViewportInner     cabin-side wall with 10 openings
│  ├─ ElevatorHousing   y 33.9..37.2, above the track
│  ├─ ElevatorRail      +Z face
│  ├─ ThrusterRing      black band y 31..32.8, six groups of three ports
│  ├─ Details           hatch outline, lamp housings
│  ├─ LegRecesses       dark panels behind each leg
│  ├─ EngineSkirt       y 1.6..3.1, open underneath
│  ├─ EngineBells       6 simple bells, inside the skirt
│  └─ Leg0_Root .. Leg3_Root   (Node3D at the hip pivot, y 8.4, local +Z outward)
│     ├─ Leg{i}_Strut    clevis, upper strut, braces
│     ├─ Leg{i}_Piston   sliding inner strut and ball
│     └─ Leg{i}_Foot     pad (origin = contact-face centre)
├─ Lights             HousingLamp, BaseLamp (spots), BlueBeacon (omni)
├─ WindowAnchors      Window0..9, WindowLower0..9 (Marker3D), -Z points out
├─ NoseDock         Marker3D (0, 50, 0)
├─ ElevatorRailTop  Marker3D (0, 33.9, 4.67)
└─ CargoRing        Marker3D (0, 12, 0)
```

## Triangles (budget 30,000)

| Part | Triangles |
|---|---|
| Hull | 4,080 |
| EngineBells | 1,728 |
| Windows | 3,440 |
| ThrusterRing | 816 |
| EngineSkirt | 336 |
| ViewportInner | 520 |
| LegRecesses | 192 |
| WindowPanes | 360 |
| Details | 84 |
| ElevatorHousing | 64 |
| ElevatorRail | 36 |
| All 4 legs | 9,376 |
| Each leg (Strut 1,272 + Piston 544 + Foot 480) | 2,344 |
| **Total** | **20,840** |

## Window viewport (v4 double band)

Twenty openings in two rows of 10 columns, 8.04 degrees apart (`Window0`/`WindowLower0` toward `-X`, `Window9`/`WindowLower9` toward `+X`), centred on `-Z` (front face), with the **pair centred on float cabin eye level (`y = 42.45`)**:

- **Upper row (`Window0..9`):** centred at `y = 42.9344`
- **Lower row (`WindowLower0..9`):** centred at `y = 41.9656` (clear `0.1576 m` horizontal mullion below upper row; outer band span `y = 41.5600 .. 43.3400`)
- **Window dimensions:** outer frame `0.51 x 0.81 m`, clear opening `0.43 x 0.75 m` (each with horizontal crossbar)
- **`ViewportInner`:** single inner wall arc at radius `4.24 m` spanning `y = 41.3000 .. 43.5000` around all 20 openings. All anchor `z < 0`, `-Z` points out.

From inside, the hull and panes are not drawn (backface culling), so you see out
through the openings. Hide `ViewportInner` if your interior has its own wall.

## Lights

Three real lights without shadows, under `Lights`. Hide that node to switch them
off; the windows and lamp faces are emissive and stay lit. Check the frame cost on
the headset.

## Materials

Flat `StandardMaterial3D` colours imported from the GLB, no textures: Hull,
SkirtDark, Black, PortVoid, Trim, LegBlack, MachinedMetal, PadWorn, and two
emissive ones, WindowLit and BlueLight, plus WindowFrame and WindowPane.
There is no collision geometry.

## Self-test

Exit code 0 means every check passed.

```
godot --headless --path <project> --import
godot --headless --path <project> -s res://hls_exterior/self_test.gd
```

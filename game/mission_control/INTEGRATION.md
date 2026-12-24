# Mission Control: integration

Copy the folder into the project (e.g. `res://mission_control/`) and instance `mission_control.tscn`.
Paths inside the package are relative. Root is at the origin, unscaled, metres, wall at -Z.

## Interface
Signals: `clip_started(clip_id)`, `clip_finished(clip_id)`

Callables: `register_clip(id, path)`, `play_clip(id)`, `stop_clip()`,
`set_telemetry(met_s, vehicle, phase, altitude_km, velocity_mps, propellant_pct, next_event)`,
`push_transcript(speaker, line)`, `set_event_banner(text)`, `set_clock(met_s)`.

All may be called before the room enters the tree. A `play_clip` made then starts after `_ready`,
so connect signals before `add_child`.

| Property | Default | Meaning |
|---|---|---|
| `feed_volume_db` | -80 | Clip audio. -80 is silent; 0 is full volume. |
| `animate_consoles` | true | 10 Hz console redraw. |

## Clip behaviour
- Expected ids: `hls_launch`, `leo_topoff`, `heo_topoff`, `sls_launch` (any id works).
- `.ogv` only; `res://`, `user://` or absolute paths.
- Video covers the main screen; a non-16:9 clip is centre-cropped.
- Unregistered id or missing file: tracking board, no signals (a missing file also warns).
- `play_clip` during a clip replaces it. Neither that nor `stop_clip` emits `clip_finished`.
- A damaged file that opens but never ends will never emit `clip_finished`.

## Screen map
| Surface | Size (m) | Centre | Source |
|---|---|---|---|
| Main | 6.6 x 3.71 | (0, 2.52, -4.94) | MainViewport 1280x720: clip or tracking board |
| Telemetry (left) | 2.5 x 3.2 | (-4.7, 2.45, -4.94) | TelemetryViewport 640x820 |
| Comms (right) | 2.5 x 3.2 | (4.7, 2.45, -4.94) | CommsViewport 640x820 |
| Console monitors (30) | 0.45 x 0.27 | on desks | ConsoleViewport0/1, 1024x640, 2x2 atlas each |
| Event banner | 6.6 x 0.30 | (0, 0.45, -4.93) | Label3D |
| Mission clock | | (0, 4.54, -4.92) | Label3D |

## Anchors
| Node | Position | Note |
|---|---|---|
| PlayerStand | (0, 0.6, 3.6) | **Floor** under the player, on a 0.6 m platform. Put the XR origin here. |
| PlayerStand/Eye | (0, 2.3, 3.6) | 1.7 m eye point, for a non-XR camera. |
| ScreenMain / Left / Right | screen centres | Face +Z. |
| ConsoleFlight | (0, 0.3, 1.6) | Floor at the flight director's chair. A figure here faces -Z. Seat top is +0.50. |

## Budgets
- Triangles: about 5,000 by count of the builder's primitives, plus label text. Limit 200,000.
- SubViewports: 5. Boards redraw on change, at most 10 Hz. Main updates every frame only during a clip.
- Lights: 6 omni, no shadows: SpillMain, SpillLeft, SpillRight, CeilingFill, RearFill, FlightLamp.
- Geometry is merged per material (about 24 meshes) plus 12 labels.
- Scripted per-frame work: none, apart from a few frames at clip start to fit the video.

## Judgment calls
- Ceiling is 4.7 m and the main screen 6.6 m wide, so clock, screen and banner all fit.
- Three floor tiers (0, 0.3, 0.6 m) keep the wall and banner visible over the consoles.
- Role placards are on chair backs. Rear-row ones read from PlayerStand; front-row ones are mostly
  hidden behind the rear desks.
- The ground track is illustrative (28.5 degree orbit driven by MET), not an ephemeris.
  It does not change for high orbit or translunar phases.
- MET does not advance on its own; the game drives it.
- Telemetry shows `---` until first fed. Comms keeps 12 entries; long ones wrap and the oldest
  may scroll off.
- No WorldEnvironment in the room. The look depends on the game's: keep ambient light low.
- `test/` is optional and can be deleted before shipping.

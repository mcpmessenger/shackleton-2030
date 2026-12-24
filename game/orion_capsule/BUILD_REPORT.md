# Orion capsule interior: build report

## Built
- Curved, tapering pressure vessel with ribs, stringers, cable runs and floor deck
- Four empty couches abreast with five-point harnesses, headrests, armrests and foot plates
- Wraparound panel: three glass displays and two breaker wings, every control labelled
- Four wall portholes and two forward rendezvous windows, cut through the wall
- Animated forward hatch with 0.3 m collar, and side hatch with wheel
- Five grabbable rails, netted stowage bags, equipment lockers
- Cabin lighting with three modes and an ascent sun shaft

## Controls (71)
Every one animates, changes state and emits `button_pressed(id)`.

| IDs | What it does |
|---|---|
| `page_left`, `page_center`, `page_right` | cycle that display: PFD, SYSTEMS, CAMERA, DOCK |
| `feed_select` | shows CAMERA on the centre display, then cycles feeds |
| `cabin_light` | warm, white, low |
| `hatch_fwd`, `hatch_side` | open and close the hatch; lamp lit when open |
| `comms_ptt` | lit while held |
| `las_guard`, `las_arm` | flip cover and the ceremonial switch (visual only) |
| `gnc_imu`, `gnc_star`, `gnc_rcs_a`, `gnc_rcs_b`, `gnc_auto` | toggle and lamp |
| `pwr_bus_a`, `pwr_bus_b`, `pwr_batt_1`, `pwr_batt_2`, `pwr_array` | toggle; shown on SYSTEMS |
| `ecls_o2`, `ecls_n2`, `ecls_h2o`, `ecls_htr`, `ecls_scrub` | toggle; `ecls_scrub` off raises CO2 |
| `left_sw_1` to `5`, `right_sw_1` to `5` | toggle and lamp |
| `cabin_fan` | latching button; shown on SYSTEMS |
| `mstr_alarm_ack`, `event_timer`, `suit_loop`, `flt_ctl_mode`, `att_hold`, `nav_update`, `met_sync`, `vent_isol`, `press_eq`, `dock_light`, `dock_target` | latching button and lamp |
| `cb_a_01` to `12`, `cb_b_01` to `12` | breakers; pop out when open; closed count and load shown on SYSTEMS |

## Pages (all available on each of the three displays)
| Page | Content |
|---|---|
| PFD | live nav ball, roll scale, pitch/roll/yaw, altitude, velocity, G, phase |
| SYSTEMS | power synoptic, cabin atmosphere, consumables, hatch and vehicle status |
| CAMERA | the supplied clip, or NO SIGNAL |
| DOCK | alignment cross, range, rate, alignment errors, approach status |

Defaults: left PFD, centre SYSTEMS, right DOCK.

## Tested on Godot 4.8 stable (Linux)
Passed, with no script errors:
- All controls move, change and signal; hatch signals fire in order
- Every control can be hit by ray from at least one seat eye position
- No geometry inside the 0.88 m opening with the hatch open
- A 0.5 m sphere floats from SpawnFloat through the hatch without hitting wall collision
- A generated `.ogv` test clip plays on the panel
- A stand-in hull outside is visible through the rendezvous window

Not tested: PICO emulator frame rate, Mobile renderer, a real headset, and the real Artemis footage.

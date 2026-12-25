# Build report: crew package v3

Built from the v2 sources in the combined session file.

## Read this first: the v2 check suite was not supplied
The session file holds the package but not its 48-check script, so "the 48 checks still pass" is
**not verified**. I wrote a new suite (`tests/checks.gd`) from the list in the v2 report, confirmed it
passes on unmodified v2 (43 checks, v2 triangle and draw-call numbers reproduced), then added the v3
fences. Result on v3: **87 checks, 0 failed**. Run your original 48 before accepting.

## Changes against v2
| Area | Change |
|---|---|
| Chest unit | Module with bezelled dark display, two dials with pointer notches and ticks, 3 large + 4 small buttons, two guarded toggles, two port rings, plain label bars. |
| Backpack | Core pulled in 8 mm with panels on top so the gaps read as seams; side vent with slots (low, left); two tank bands; whip antenna on the top left corner. |
| Hard torso | Real grooves: two horizontal (waist and chest) and six vertical. |
| Soft goods | Accordion rings at shoulders, elbows, hips and knees; inlaid panel splits on arms and legs; new fabric material. |
| Boots | Toe cap, shin panel with rib, midsole, six block lugs per boot. Lug bottoms sit at v2's sole height. |
| Waist and tether | Bearing with 12 segment lines, two ports on the left, tether with two open hooks. |
| Helmet, gloves | Geometry unchanged. |
| Other | Joint spheres use fewer triangles to fit the budget. Ankle metal cuff 3.5 mm wider to stop z-fighting. |
| Code | `suit_mesh.gd` carries the geometry work; `astronaut.gd` only adds the two materials. Scene and visor shader are identical to v2. |

## Numbers
| | v2 | v3 | Limit |
|---|---|---|---|
| Triangles, seated | 18,588 | 24,626 | 25,000 |
| Triangles, float / stand | 18,312 | 24,350 | 25,000 |
| Materials | 3 | 5 | 5 |
| Draw calls, six figures, Compatibility (seated / stand) | 24 / 18 | 36 / 30 | +2 per figure (at the limit) |
| Draw calls, six figures, Mobile (seated / stand) | 12 / 6 | 12 / 6 | +2 per figure |

Draw calls: four accent colours, no shadows. Triangle headroom is 374.

## Fence checks
| Check | seated_orion | seated_hls |
|---|---|---|
| Backpack rearmost z (v2 measured) | 0.5203 (0.5203) | 0.4416 (0.4416) |
| Tether lowest y (pan 0.55) | 0.558 | 0.558 |
| Tether rearmost z (check limit 0.19) | 0.124 | 0.114 |
| Tether outermost, left (check limit 0.27) | 0.249 | 0.249 |
| Tether gap to upper arm / forearm | 20 / 18 mm | 54 / 62 mm |

The spec's 0.52 / 0.44 are v2's depths rounded; the checks compare against the measured v2 values.
The seat limits for the tether are my own stand-ins (pan height, pelvis back, side width), since the
seat models were not available. EyePoint and ChestPoint match v2 in all four poses.

## Found and fixed during the build
- The toe cap and the ankle cuff z-fought.
- The first tether route cut about 12 mm into the left arm in the Orion pose.

## Not tested
- The original 48 checks (see above).
- Fit against the real Orion couches and HLS cabin.
- PICO emulator or headset, stereo, frame time. The extra triangles and two materials have a cost
  that only the device can show.
- Motion watched live. Renders are stills from the Compatibility renderer (software, Linux).

# Build report: crew package v5 (walk + reflective visor)

Built on v4. `suit_mesh.gd` and `astronaut.tscn` are unchanged.

## Gait math
1. Stride (one cycle, two steps): L = min(0.6 + 1.2 v, 2.6) m; 2.04 m at 1.2 m/s.
2. Frequency: the phase advances by v*dt / L, so f = v / L (0.588 Hz at 1.2 m/s).
3. Phases: left = phase, right = phase + 0.5 cycle; arms follow the opposite foot.
4. Stance fraction 0.62 (slow) to 0.30 (v >= 1 m/s); planted feet hold their ground point, swing is a smootherstep.
5. Lope: when both feet are up, hop height = 1.62 * airtime^2 / 8 (capped at 5 cm), plus 11 cm crouch and 2.2 cm bob.

## Self-test: `tests/checks.gd`, 132 checks, 0 failed (headless, Godot 4.8 stable)
The 87 checks from v4 are still green; 45 are new.

| Check | Result |
|---|---|
| Frequency at 1.2 m/s | expected 0.588 Hz, measured 0.588 Hz |
| Left/right phase offset | 3.14 rad |
| Hip swing at 1.2 m/s | 71 degrees peak to peak |
| Knees bending backwards | never (0.3 to 2.5 m/s and turning) |
| Planted sole movement | 1.6 mm per frame at 0.3 m/s, under 0.05 mm at 0.7 to 2.5 m/s and turning |
| Largest joint step at 60 fps | walking 8.4, starting 11.6, stopping 11.6, resuming 5.1 degrees |
| Back to idle after speed 0 | within 0.5 s (0.04 degrees off the stand pose) |
| Tether to left arm while walking | at least 41 mm clear (separate measurement) |

The planted-foot test counts any sole corner within 1.5 mm of the ground on two frames running.

## Visor
Headless cannot render, so the tests cover wiring only. The reflection was checked by eye in
`demo/`: screenshot 2 shows the red structure in the gold, and screenshot 3, after turning 180
degrees, shows the green one. Screenshots were taken with the Mobile renderer; Compatibility was
checked by pixel values.

Found during the build: on Compatibility a probe set to update every frame stayed black, so the
default is a throttled 10 Hz refresh.

## Demo
Open `demo/demo.tscn` to watch him walk a loop. Screenshots are in `demo/screenshots/`.
To retake them: `godot --path <project> res://crew/demo/demo.tscn -- shots` with `SHOT_DIR` set.

## Limits and not tested
- **The old "v2 + 2 draw calls" budget can no longer be claimed.** The probe adds render passes
  that Godot's draw counter does not report.
- PICO, headset, stereo and frame time.
- Flat ground only; no slope or rock foot placement. No sideways or backward walk.
- Walking in the real game, and motion watched live (checked numerically and from stills).
- Your original 48 checks, which were never supplied.

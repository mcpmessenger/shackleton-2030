# Shackleton 2030

A true-3D Starship HLS game in Godot 4.8 for the PICO Space Program hackathon
(submission deadline Feb 1, 2027). You are an Optimus-class humanoid robot
stationed at Shackleton Crater, on the Moon's south pole. There is no operator
and no return leg: the game is an endless, stat-tracked mining loop — prospect
icy regolith in permanent shadow, extract it, haul it, process it into water,
oxygen, and propellant, and bank it in the cargo Starship. The ledger is the
score.

Current build: **0.28.1** (versionCode 82), package `com.shackleton2030.game`.

## The loop

1. Wake belted into the seat in the landed HLS cabin and ride the descent —
   you stay in the chair until touchdown.
2. Cross **Deck 1** (berths, main monitor) and take the floor hatch down the
   shaft to **Deck 2**.
3. Cycle the **Deck 2 airlock** — a cylindrical pressure vessel that sits in a
   fairing on the hull — and ride the elevator 35 m down to the surface.
4. On the surface: prospect the shadowed crater floor, scan for ice, extract,
   haul by rover, process, and bank the yield in the Starship depot.

The front half of the mission — Mission Control, Orion, launch, transfer — is
built but **parked**: it is a prologue, off the main path. The playable game
starts in the Starship.

## The spaces

- **Float cabin** — the orbital zero-g cabin (parked prologue): handrails,
  lockers, crew seats, docking hatch, live displays.
- **Deck 1 berths** — the landed living deck: two-tier berths, desk, and the
  main monitor (ship computer, map, descent control).
- **Deck 2 airlock** — the transfer deck: cabin bay, the airlock cylinder,
  and the surface elevator.

## Input

On PICO hardware the game plays on the XR controllers (thumbsticks, trigger,
A button). In the PICO emulator a physical keyboard delivers no input to the
game, so the emulator build is fully playable by mouse clicks and drags
alone — every transfer, including every hatch, works by clicking the physical
hatch or door in the world.

## How it's built

Shackleton 2030 is built by an agentic pipeline: a human director, an AI
specifier/verifier, an AI builder, and two MCP servers — one that plays the
game, one that builds its assets. Every round ships only after independent
verification and a human playtest.

```mermaid
flowchart TD
    W["Will — director<br/>calls, cuts, playtest gate"] -->|fragments + verdicts| M["Muse — specs +<br/>independent verification"]
    M -->|one directive| A["Antigravity — builder"]
    C["Claude sessions — asset packages<br/>crew · HLS · hopper · VIPER"] -->|packages| A
    A -->|298 tools| B["Breakpoint MCP"]
    A --> BL["Blender MCP"]
    B -->|input injection · state reads · screenshots| G["Godot — Shackleton 2030"]
    BL -->|GLBs + textures| G
    G -->|scenario results + evidence| A
    A -->|push master → main| GH[("GitHub")]
    M -->|verify head, diff, tests| GH
    G -->|APK + adb| E["PICO emulator"]
    E -->|playtest| W
```

## Grounding

The setting follows NASA's Moon Base Update (Dec 21, 2026): a base on the
Shackleton Connecting Ridge, robots first in Phase One. Terrain is baked from
LOLA elevation data; the reactor yard is modeled on NASA's published
fission-surface-power concept renders (Kilopower lineage — no Lunar
Reactor-1 design exists yet). Mission date is locked to 2030-06-24T12:00Z.

## Layout

| Path | Purpose |
|---|---|
| `game/` | The Godot 4.8 project (scenes, scripts, data) |
| `game/optimus_player/` | The player character package (Optimus-class robot) |
| `assets/` | Generated asset pipeline output |
| `*-REPORT.md` | Per-build reports: what changed, how it was verified |

Build evidence (screenshots, logs) is kept locally under `evidence/` and is
not tracked in this repo.

## Building the APK

Requirements: Godot 4.8-stable with Android export templates, JDK 17,
Android SDK (build-tools 34+, platform 35+). The Godot editor settings must
point at the JDK and SDK (`export/android/java_sdk_path`,
`export/android/android_sdk_path`).

```
cd game
godot --headless --path . --import
godot --headless --path . --export-debug "PICO OpenXR arm64" build/shackleton-wave1.apk
```

(The export path is the preset's configured name; the APK it produces is the
current build.) The export uses a Gradle build (`game/android/build`, from
the 4.8 template) and the GodotVR **OpenXR Vendors** plugin 5.2.1
(`game/addons/godotopenxrvendors`) with the PICO vendor enabled. That plugin
supplies the Khronos OpenXR loader and PICO manifest metadata
(`pvr.app.type=vr`). The prebuilt (non-Gradle) template produces an APK with
**no** OpenXR loader, so don't use it.

`game/tools/make_action_map.gd` regenerates `openxr_action_map.tres`.

Desktop preview (no headset): `godot --path game --xr-mode off`.

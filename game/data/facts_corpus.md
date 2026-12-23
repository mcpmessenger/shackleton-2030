# Starship / HLS — measurements & facts for the build

Sources: SpaceX official Starship page (spacex.com/vehicles/starship), SpaceX Starship Wikipedia data (cross-checked across both, Dec 23, 2026), Ringwatchers (ringwatchers.com — Starbase vehicle documentation; their ship/booster chronicles and diagrams are the deep-reference for per-vehicle detail and ring counts). NASA for HLS configuration facts.

## The stack (current generation, Block 3 / V3)

- **Total height:** 124.4 m (408 ft) — taller than Saturn V (110.6 m)
- **Diameter:** 9 m (30 ft), both stages
- **Liftoff mass:** ~5,300 t fully fueled
- **Liftoff thrust:** ~81 MN (33 Raptors)
- **Propellant:** methalox — liquid methane / liquid oxygen

## Super Heavy booster

- **Height:** 71 m (Block 1/2) → 72.3 m (Block 3)
- **Engines:** 33 × Raptor (13 gimbaling for steering; boostback uses the 13, landing burn ends on 3)
- **Propellant capacity:** ~3,650 t
- Returns to the launch tower and is caught by the Mechazilla chopstick arms

## The ship (Starship upper stage)

- **Height:** 50.3 m (Block 1), 52.1 m (Block 2), ~61 m (Block 3)
- **Engines:** 6 × Raptor — 3 sea-level + 3 vacuum (the big bells)
- **Propellant capacity:** 1,500 t (Block 2) → 1,600 t (Block 3)
- **Payload volume:** ~614 m³ (usable bay ~8 m diameter) — the cabin volume the float sequence lives in
- **Structure:** stainless steel, built from stacked rings 1.83 m (6 ft) tall, ~4 mm wall — the ring seams are a visible texture cue (this is literally what Ringwatchers count)

## Raptor

- ~1.3 m diameter, ~2.9–3.1 m tall, ~250 tf thrust (Raptor 3 class), full-flow staged combustion

## Starship HLS (our lander — the Artemis III configuration)

- A Starship variant: **no heat shield, no flaps** — it never re-enters an atmosphere
- **WHITE in every scene, including launch (Will's ruling, Dec 23, 2026).** HLS carries no black re-entry tiles — the black-tile look belongs to the standard Earth-return ship and tanker variants only. HLS and the depot use a light insulating tile (micrometeoroid + cryo insulation), and the vehicle reads white overall. Any generated or modeled asset showing a tiled black HLS fails the style gate.
- **Solar array band near the nose** in NASA/SpaceX renders
- **Crew cabin near the top**, docking port at the nose
- **Elevator** on the exterior to lower crew and cargo the ~30+ m to the surface
- **Landing thrusters mounted high on the body** (final-descent thrusters, to limit regolith blast), main Raptors for the bulk of the descent
- Landing legs for the surface; loiters in lunar near-rectilinear halo orbit (NRHO) awaiting the crew's Orion
- Scale anchor for the game: the ship stands ~17 stories tall on the surface; the elevator ride down is a gameplay beat, not a cutscene detail

## Mission profile — the two top-offs (official HLS ConOps; Will: "include LEO and HEO top-off")

HLS cannot launch with enough propellant to land on the Moon and come back — so the real mission tops off **twice**, and both are game beats:

1. **LEO aggregation + top-off #1.** A depot Starship launches first to low Earth orbit; a fleet of tanker Starships (10+ flights; published estimates run ~10–16 total launches) fills it over weeks. HLS launches with near-empty tanks, rendezvous and docks with the depot in LEO, and fills (~1,200 t class propellant load). Docking is belly-to-belly through the same propellant loading port used on the ground.
2. **HEO top-off #2 (the final fill).** Analysis of the Artemis III ConOps (MIT THERMOS study, NASA Human Lander Challenge) found a LEO-only fill leaves HLS slightly short for the lunar round trip — the last refueling should happen in a **highly elliptical orbit**, roughly TLI −1,600 to −1,000 m/s: the depot boosts to HEO and tops off HLS there. This is the detail that separates a docs-accurate HLS game from a generic one.
3. **Departure.** TLI burn, ~6-day coast to lunar orbit. Classic plan: NRHO, where Orion docks. **NASA's revised architecture (announced Oct 23, 2026):** Orion rendezvous and docks with HLS in **Earth orbit**, the combined stack performs TLI to **low lunar orbit**, lands, and returns to Orion there. The game follows the revised profile; NRHO remains the loiter orbit for the uncrewed demo pattern.
4. Then: powered descent → Shackleton rim → surface ops → ascent → Orion → home. (Boil-off is a real mission pressure throughout — cryocoolers/MLI on depot and HLS; a legitimate ambient detail for the displays: tank percentages creep down during loiter.)

Sources: NASA, "NASA, Partners Accelerate Lander Development for 2028 Moon Missions" (nasa.gov, 2026); Starship HLS, Wikipedia (ConOps and variants); MIT THERMOS paper, NASA Human Lander Challenge 2025 / IEEE Aeroconf 2026 (HEO final-fill finding).

## Descent & propulsion facts (Will's questions, Dec 23, 2026 — verified)

- **No bellyflop at the Moon, ever.** The lunar "atmosphere" is an exosphere — effectively vacuum. No aerobraking, no flip maneuver, no plasma. Every change of velocity in this game is a burn; that's why HLS needs the top-offs and the thruster ring. The bellyflop belongs to the Earth-return ship, which is not in this game.
- **The Raptors do the heavy burns:** launch, TLI, lunar-orbit insertion, and powered descent down to ~100 m. (Under the revised 2026 profile, HLS performs TLI with the crew vehicle docked, then inserts the stack into low lunar orbit before undocking for descent.)
- **The last ~100 meters belong to the thruster ring.** At ~100 m the Raptors cut and a ring of high-thrust thrusters in the **mid-body** section — burning **gaseous oxygen and methane (hot-gas methalox)** — flies the touchdown, so the Raptor plume never excavates the regolith or sandblasts the ship. The same ring starts the ascent off the surface. Reported arrangement: packs of three around the body. In game terms: the descent has two engine notes — Raptor roar, then the quieter, sharper crackle of the ring for the part the player actually flies by hand.
- RCS attitude control is also methox (gaseous CH₄/O₂ from tank boil-off) — one propellant family across the whole vehicle.

## Crew transfer — official baseline vs the Dragon idea (Dec 23, 2026)

- **Official baseline (NASA, revised 2026 architecture):** crew launches on **SLS/Orion**. Artemis III (late 2027) is an Earth-orbit rendezvous/docking test; Artemis IV (early 2028) is the first landing. Orion docks with HLS in Earth orbit; HLS performs TLI with Orion attached; the stack enters low lunar orbit; HLS undocks and descends; after ascent, crew returns to Orion for the ride home.
- **The Dragon path is a live proposal, not the baseline:** replacing SLS/Orion crew transport with a Falcon 9 / Crew Dragon taxi to LEO has been publicly proposed (Zubrin and others), and NASA has an open RFI for commercial crew transport to lunar orbit interoperable with both landers. Note the docking connection either way: Starship's androgynous docking system is derived from Dragon's flight-proven system (SpaceX's own Moon page).
- **Game decision (Will, Dec 23, 2026): STAY OFFICIAL.** Crew launches on SLS/Orion and docks with HLS in Earth orbit, per the revised NASA profile. The Dragon/Falcon 9 boarding variant was considered and declined — docs accuracy wins. (Consequence for the art bible: Orion + SLS assets join the manifest as reference vehicles; the game's visual language stays SpaceX-style for HLS itself, NASA-accurate for Orion.)

## Flight-profile facts (for the launch liturgy)

- Max-Q ≈ T+~1 min; the stack throttles down through it
- MECO → **hot staging**: ship's Raptors ignite while still attached, venting through the slatted interstage — then separation
- Booster: boostback burn → entry burn → landing burn → tower catch
- Ship: burn to SECO (second-stage engine cutoff), then coast

## Game scale rules (derived)

- Godot: 1 unit = 1 m, true scale everywhere. The player is ~1.8 m against a 52 m ship — the size contrast is the experience; never shrink the ship to feel "game-sized."
- Moon gravity 1.62 m/s²; signal delay Earth↔Moon ~1.3 s one way; Earth↔Mars 3–22 min one way (fiction uses ~7 min, gameplay compresses it).

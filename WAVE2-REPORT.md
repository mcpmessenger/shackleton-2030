# WAVE2-REPORT — Shackleton 2030 (0.2.0-wave2, versionCode 11)

Build: `game/build/shackleton-wave1.apk`, installed and run on `emulator-5554` (PICO emulator, stereo).

## Summary

| AC | Result |
|----|--------|
| 1. Mission Select lists beats 1–5 + full run; each loads and completes | PASS (evidence below) |
| 2. Beat 2 belly-to-belly + opposing gauges; Beat 4 capture + HLS reveal through Orion window | PASS |
| 3. Computer probe set (telemetry / FACTS / refusal), live | PASS |
| 4. Network off: local mode stated out loud, callouts serve, beats completable | PASS |
| 5. FPS >= 50 avg in every beat; zero Godot `ERROR:` | **PARTIAL** — see "Open issues" |
| 6. Report, version, local commit, no push | this file |

## Per-beat evidence (60 s logcat samples, `evidence/wave2-*`)

| Beat | Avg FPS (n) | ERROR lines | Milestones logged |
|------|-------------|-------------|-------------------|
| Mission Select | steady 60 after t=3 s | 0 | buttons 0–6, computer badge |
| 1 HLS Launch | 59.01 (62) | 0 | LIFTOFF → MAX_Q → HOT_STAGE → STAGE_SEP → SECO, `[BEAT1] COMPLETE` |
| 2 LEO Top-Off | 59.17 (61) | 0 | `CAPTURE belly_to_belly=true`, `TRANSFER` (HLS up / Depot down), `COMPLETE` |
| 3 HEO Top-Off | 59.28 (62) | 0 | `CAPTURE profile=adopted_study_profile`, `COMPLETE`; on-screen "ADOPTED STUDY PROFILE" |
| 4 Orion Ride | 58.67 (62) | 0 | `SRB_SEP met=02:12`, `MECO`, `HLS_WINDOW_REVEAL` (80 m, 17.9 m), `DOCKING_CAPTURE`, `COMPLETE hls_computer_spoke=false` |
| 5 TLI/Transfer → cabin | 50.96 (43) incl. cabin tail | 1 (see below) | `[FARFIELD]` Earth/Moon logs, `LOI_COMPLETE`, `HANDOFF_TO_WAVE1_CABIN`, `w2_b5_arrival` |

Screenshots: `wave2-mission-select.png`, `wave2-beat1-launch.png`, `wave2-beat2-leo.png`, `wave2-beat3-heo.png`, `wave2-beat4-orion-reveal.png`, `wave2-beat5-tli.png`, `wave2-beat5-arrival.png`.

Beat 2/3 vantage disclosure: the observer camera is a free vantage ~62 m off the ships' flank, ships standing upright side by side so the docking seam is seen in profile. Both hulls are taller than the frame at the top edge and the status panel covers their lower third.

Beat 4: Mission Control voice only; the Ship's Computer never speaks (`hls_computer_spoke=false`).

## Ship's Computer (§A6B)

Model: `openai/gpt-4.1-mini` through the local host relay (`game/tools/openrouter_relay.py`). The key is read from the environment only; it is not in the repo, APK or logs.

Live probe set (`wave2-computer-online-logcat.txt`, snapshot taken at ask time: `lox=78.4 press=101.2 alt=100.0 o2=21.4`):

| Probe | Latency | Reply |
|-------|---------|-------|
| (a) telemetry | 1983 ms | "Current LOX percentage is 78.4%, cabin pressure is 101.2 kPa, and orbital altitude is 100.0 km." (matches snapshot) |
| (b) FACTS | 1533 ms | "The Starship HLS upper stage is approximately 61 meters tall, has a diameter of 9 meters, and is equipped with 6 Raptor engines." (matches `FACTS.md`, Block 3) |
| (c) out of corpus | 1005 ms | "No data on file." |

All under the 2.5 s budget; zero errors. Disclosure: the first connectivity probe at t=0.5 s logged `LOCAL_MODE reason=relay_unreachable` while the emulator route warmed up. The three probes 3 s later succeeded live.

Offline (`wave2-computer-offline-logcat.txt`, `force_offline`): `LOCAL_MODE reason=forced_offline`, spoken/captioned "Local mode active. Serving onboard telemetry and scripted callouts." Probe (a) answered locally from ShipState: "Local mode active. LOX 78.4 percent, methane 82.1 percent, cabin pressure 101.2 kilopascals, altitude 100.0 kilometers." Scripted callouts served; beats 1–5 do not depend on the network.

## Changes made in the final polish pass

- Mission Select starfield moved to 1600–2100 m (was rendering as large squares).
- Beats 2 and 3: ships upright side by side (belly collars meet in profile) instead of the end-on view.
- Beat 1 stage-sep framing lowered.
- The Mission Select/beat XR rig is detached from the tree while the cabin is active.

## Open issues (not hidden)

1. **Cabin FPS ~40 (target 50).** Steady-state cabin in the emulator measured 40.4 avg (n=26), 40.3 with the Comms panel disabled, 40.0 with it enabled. Draw counts and primitives match the Wave 1 logs, which averaged about 55 in the same emulator. The cause is not isolated. The Comms panel and the menu rig were ruled out by A/B. The host was at ~73% CPU during these runs, so host contention is possible but not proven. Needs a re-measure on a quiet host or a Wave 1 baseline run on the current host.
2. **One Godot `ERROR:` at the Beat 5 → cabin handoff:** `Condition "rb->get_view_count() != p_camera_data->view_count" is true.` It occurs once, on the frame where the XR camera is swapped, and does not repeat. Not fixed. Beats 1–4, Mission Select and the cabin run have zero errors.
3. `android:usesCleartextTraffic="true"` and `permissions/internet=true` were added so the emulator can reach the relay at `10.0.2.2:8765`.
4. The relay runs on the host, so live mode needs the relay process running (`adb reverse tcp:8765 tcp:8765` was also used).

## Manifest additions

`pipeline/manifest.json`: AST-0017 … AST-0046 (30 entries, 46 total) with SHA-256 hashes. AST-0001 … AST-0016 are unchanged.

## Fences

Wave 1 files untouched: `cabin_builder.gd`, `handrail_registry.gd`, `crew_display.gd`, `zero_g_rig.gd`, `exterior_view.gd`, `callouts_wave1.json`. No git push.

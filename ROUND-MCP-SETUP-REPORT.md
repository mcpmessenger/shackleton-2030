# Shackleton 2030 — Round MCP Setup Report: Breakpoint MCP + Proof Run

**Date:** Dec 28, 2026  
**Repo:** `C:\Users\senti\shackleton-2028` (`master`)  
**Godot:** `C:\Users\senti\Godot\Godot_v4.8-stable_win64.exe` (`4.8.stable.official.6b1d9928d`)  
**Fences:** No game-code changes (`addons/breakpoint_mcp/`, `game/project.godot` plugin enable, MCP client config, and this report only).

---

## Part 1 — Installation, Wiring & Secret Hygiene

### 1. Installed Components & Versions
| Component | Version | Location / Source |
|---|---|---|
| Node.js | `v24.18.0` | Pre-installed (`node --version`) |
| npm | `11.16.0` | Pre-installed (`npm --version`) |
| `breakpoint-mcp` (npm host) | `1.95.0` | npm package `breakpoint-mcp` |
| `breakpoint_mcp` (Godot addon) | `1.24.0` | `game/addons/breakpoint_mcp/` (installed via `npx -y breakpoint-mcp init` in `game/`) |
| `project.godot` plugin enable | — | `[editor_plugins]` `enabled=PackedStringArray("res://addons/breakpoint_mcp/plugin.cfg")` |

### 2. Antigravity MCP Wiring & Verification
- **Client config:** Added `"godot"` to `C:\Users\senti\.gemini\antigravity\mcp_config.json`:
  ```json
  "godot": {
    "command": "npx",
    "args": ["-y", "breakpoint-mcp"],
    "env": {
      "GODOT_BIN": "C:\\Users\\senti\\Godot\\Godot_v4.8-stable_win64.exe",
      "GODOT_PROJECT": "C:\\Users\\senti\\shackleton-2028\\game",
      "BREAKPOINT_PRIVILEGED_GROUPS": "code-execution"
    }
  }
  ```
- **Verification:**
  1. **Live editor & bridge health (`npx -y breakpoint-mcp doctor --require-live`):** Passed all required checks:
     - `editor-bridge` (`127.0.0.1:9080` reachable, bridge answered)
     - `gdscript-lsp` (`127.0.0.1:6005` reachable)
     - `gdscript-dap` (`127.0.0.1:6006` reachable)
     - `addon-running-editor` (`1.24.0`, live on editor-bridge)
  2. **MCP stdio handshake & tool catalog:** Spawned `npx -y breakpoint-mcp` over stdio (`initialize` -> `notifications/initialized` -> `tools/list`), returning `serverInfo: {"name": "breakpoint-mcp", "version": "1.95.0"}` and **298 tools** (with `BREAKPOINT_PRIVILEGED_GROUPS=code-execution`; 285 tools in secure-default mode).
  3. **In-session Antigravity router note:** Calling `list_resources(ServerName="godot")` inside the active Antigravity session returned `server godot is not allowed in this context` because Antigravity snapshots `mcp_config.json` at session/IDE startup rather than hot-reloading mid-session. Restarting/reloading Antigravity picks up the `"godot"` entry. All Part 2 proof-run calls were executed through the live `npx -y breakpoint-mcp` stdio MCP server.

### 3. Secret Hygiene
- **Secret file location:** `game/.godot/breakpoint_mcp.secret` (64 bytes, auto-minted by the editor plugin on first load; value intentionally omitted).
- **Gitignore verification:** `git check-ignore -v game/.godot/breakpoint_mcp.secret` matched `.gitignore:1:.godot/`. Not tracked or committed to git.

### 4. Editor Load Check
- Launched `Godot_v4.8-stable_win64_console.exe --editor --path C:\Users\senti\shackleton-2028\game`:
  - `[breakpoint_mcp] plugin enabled`
  - `[breakpoint_mcp] listening on 127.0.0.1:9080`
  - **0 script errors** (only pre-existing `WARNING: Property not found: 'xr/openxr/extensions/hand_tracking'.`).

---

## Part 2 — Proof Run

Driven from the editor-launched desktop build via `breakpoint-mcp` (`godot_run_project`, `runtime_inject_input`, `runtime_get_property`, `runtime_call_method`, `runtime_get_log`, `runtime_screenshot`). Screenshots saved to `evidence/mcp-proof/` (gitignored).

### Per-Step Proof Table

| Step | Driven How | Assertion Result | Screenshot |
|---|---|---|---|
| 1. Mission select (`mission_select`) | `godot_run_project` | **PASS** — `active_mode == "mission_select"`, `bridge_ready == true` | `01_menu.png` |
| 2. NEW GAME (HLS spine) | **Input injection** (`runtime_inject_input` `key` `KEY_0` = 48 press/release) | **PASS** — `active_mode == "surface"` (`SurfaceScene` in `ORBIT_HOLD`, `_player_deck == 0`, `_is_belted == true`) | — |
| 3. Wake -> take control -> orbit cabin | Wait 7.2s + **Input injection** (`runtime_inject_input` LMB click at `(640, 360)`) | **PASS** — `_wake_active == false` after click | `02_cabin_orbit.png` |
| 4. Begin descent -> touchdown (`SEATED_HELD`) | **Runtime call** (`SurfaceScene.begin_cabin_descent()`) + poll `_flight_stage` | **PASS** — `_flight_stage == 0` (`LANDED`), `_is_belted == true` after 26.1s | `03_landed_held.png` |
| 5. **(a) Belt-critical: Drag-look in `SEATED_HELD`** | **Input injection** (`runtime_inject_input` RMB press `(640, 360)` -> 15 `mouse_motion` steps -> RMB release `(440, 260)`) | **PASS** — Before: `look_yaw=-0.4189`, `look_pitch=-0.2094`; After: `look_yaw=0.2211`, `look_pitch=0.1106`. `03_landed_held.png` vs `04_after_drag.png` visibly differ. | `04_after_drag.png` |
| 6. **(b) Belt-critical: Click visor `UNBUCKLE` chip** | **Input injection** (`runtime_inject_input` LMB click at `(285.2, 448.6)` on `SurfaceScene/EvaHeadRig/UnitHudPanel`) | **BLOCKED (Game Bug Exposed)** — Raycast hit `unit_hud_panel` (`dist=0.91`) and logged `[DISPLAY] TAP id=unit_hud_panel ctrl=unbuckle_seatbelt state=PRESSED fs=true`, **but `_is_belted` remained `True` and `[SEAT] UNBUCKLED` never appeared in the log.** | — |
| 7. **(c) Belt-critical: Click floor hatch -> Deck 1** | Not run (chain stopped at step 6 per evidence rules) | **BLOCKED BY STEP 6** | — |

---

## Game Bug Exposed by Proof Run (Not Fixed Here per Fence)

- **Symptom:** Clicking the visor `UNBUCKLE` chip on `UnitHudPanel` while belted in `SurfaceScene` (`ORBIT_HOLD` or `LANDED`) registers the UI tap (`[DISPLAY] TAP id=unit_hud_panel ctrl=unbuckle_seatbelt state=PRESSED fs=true`) but does **not** unbuckle the player (`_is_belted` stays `true`, no `[SEAT] UNBUCKLED` log).
- **Root Cause (`game/scripts/surface_scene.gd`):**
  - `_refresh_hud()` (line 5102) emits button `"id": "unbuckle_seatbelt"` on `panel` (`UnitHudPanel`), whose `button_pressed` signal is connected to `_on_hud_button(btn_id: String)` (line 2022).
  - `_on_hud_button()` (lines 2190–2216) handles `elev_down`, `elev_up`, `step_off`, `interact`, `headlights`, `toggle_scanner`, `drop_marker`, `exit_rover`, `reset_airlock`, `menu`, and `voice_ptt`, **but has no `elif btn_id == "unbuckle_seatbelt":` branch** (e.g. calling `_registry.execute("unbuckle_seatbelt")` or `unbuckle_cabin_seat()`). The signal is silently dropped.

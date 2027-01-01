import base64
import os
import sys
import time

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject, inject_key,
    parse_vec, poll_until, set_prop, step, step_frames, v3,
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.28.2"
KEY_4 = 52
KEY_SPACE = 32


def save_shot(mcp, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(OUT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))
            return


def read_alt_slot(mcp):
    strip_path = "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/StatusStrip"
    cells = get_prop(mcp, strip_path, "_cells")
    val_txt = str(get_prop(mcp, f"{strip_path}/@VBoxContainer/@HBoxContainer2/Label", "text") or "")
    # Parse via cell["value"] text directly from runtime_get_property on StatusStrip or _cells
    alt_cell = cells.get("alt", {})
    # Also read label text via call_m on get_player_agl_m or StatusStrip
    return alt_cell


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S19.0 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        inject_key(mcp, KEY_4)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 15.0, "surface")
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "panel") is not None, 10.0, "SurfaceScene ready")
        step_frames(mcp, 4)

        strip_path = "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/StatusStrip"

        # (1) Standing on the surface -> slot 1 is ALT and reads ~0.0 M
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        ty = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [0.0, 14.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty, 14.0))
        call_m(mcp, "SurfaceScene", "_refresh_hud", [True])
        step_frames(mcp, 3)
        cells0 = get_prop(mcp, strip_path, "_cells")
        agl0 = float(call_m(mcp, "SurfaceScene", "get_player_agl_m", []))
        save_shot(mcp, "01_surface_alt_zero.png")
        step("S19.1 surface_alt_zero",
             "alt" in cells0 and "o2" not in cells0 and agl0 <= 0.15 and float(cells0["alt"]["pct"]) <= 0.5,
             f"has_alt={'alt' in cells0}, agl={agl0:.2f}m, bar_pct={cells0.get('alt', {}).get('pct')}")

        # (2) Jetpack thrust to >= 11 m -> ALT tracks true height within 0.5 m & double-digit screenshot
        inject(mcp, {"kind": "key", "keycode": KEY_SPACE, "pressed": True})
        apex_agl = 0.0
        hud_pct_at_apex = 0.0
        t0 = time.time()
        try:
            while time.time() - t0 < 6.0:
                pos = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
                gy = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [pos[0], pos[2]]))
                true_agl = max(0.0, pos[1] - gy)
                if true_agl > apex_agl:
                    apex_agl = true_agl
                if true_agl >= 11.0:
                    save_shot(mcp, "02_mid_jetpack_double_digit_alt.png")
                    break
                time.sleep(0.08)
        finally:
            inject(mcp, {"kind": "key", "keycode": KEY_SPACE, "pressed": False})

        step_frames(mcp, 2)
        cells_air = get_prop(mcp, strip_path, "_cells")
        hud_pct_at_apex = float(cells_air["alt"]["pct"])
        hud_m_at_apex = (hud_pct_at_apex / 100.0) * 50.0
        pos_f = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        gy_f = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [pos_f[0], pos_f[2]]))
        true_agl_f = max(0.0, pos_f[1] - gy_f)
        step("S19.2 jetpack_alt_tracks_height",
             apex_agl >= 10.0 and abs(hud_m_at_apex - true_agl_f) <= 0.5,
             f"true_agl={true_agl_f:.2f}m, hud_m={hud_m_at_apex:.2f}m, apex={apex_agl:.2f}m")

        # (3) Board elevator at Deck 2, ride down -> ALT falls by ~35 m (+/- 2 m)
        set_prop(mcp, "SurfaceScene", "_airborne", False)
        set_prop(mcp, "SurfaceScene", "_hop_vel_y", 0.0)
        elev_top = float(get_prop(mcp, "SurfaceScene", "ELEVATOR_TOP_Y") or 35.0)
        set_prop(mcp, "SurfaceScene", "elev_y", elev_top)
        set_prop(mcp, "SurfaceScene", "elev_dir", 0)
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", True)
        set_prop(mcp, "SurfaceScene", "_player_deck", 2)
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, elev_top, 5.65))
        call_m(mcp, "SurfaceScene", "_refresh_hud", [True])
        step_frames(mcp, 3)

        alt_top = float(call_m(mcp, "SurfaceScene", "get_player_agl_m", []))
        cells_top = get_prop(mcp, strip_path, "_cells")
        hud_top_m = (float(cells_top["alt"]["pct"]) / 100.0) * 50.0

        call_m(mcp, "SurfaceScene", "start_elevator", [-1])
        poll_until(lambda: float(get_prop(mcp, "SurfaceScene", "elev_y")) <= 0.45, 65.0, "elevator reached bottom")
        step_frames(mcp, 4)

        alt_bot = float(call_m(mcp, "SurfaceScene", "get_player_agl_m", []))
        cells_bot = get_prop(mcp, strip_path, "_cells")
        hud_bot_m = (float(cells_bot["alt"]["pct"]) / 100.0) * 50.0
        drop = hud_top_m - hud_bot_m
        step("S19.3 elevator_ride_alt_drop",
             33.0 <= drop <= 37.0 and abs(alt_top - hud_top_m) <= 0.5 and abs(alt_bot - hud_bot_m) <= 0.5,
             f"top={hud_top_m:.1f}m, bot={hud_bot_m:.1f}m, drop={drop:.1f}m")
    finally:
        if run_id:
            try:
                mcp.call("godot_stop_project", {"run_id": run_id})
            except Exception:
                pass


if __name__ == "__main__":
    main()

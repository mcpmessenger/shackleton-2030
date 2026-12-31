import base64
import math
import os
import sys
import time

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject, inject_key,
    inject_rmb_drag, parse_vec, poll_until, set_prop, step, step_frames, v3,
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.26.0"
KEY_8 = 56
KEY_W = 87


def save_shot(mcp, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(OUT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))
            return


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S15.0 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        # Stage to surface EVA
        inject_key(mcp, KEY_8)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface")
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        ty = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [0.0, 14.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty, 14.0))
        # Place companion 4.5m in front of camera, turn 180 deg, and backpedal (KEY_S) so he walks toward us in frame
        comp_path = "SurfaceScene/HlsShipRoot/HlsCrewmate"
        inject_rmb_drag(mcp, 640, 360, 1260, 360, steps=8)
        inject_rmb_drag(mcp, 640, 360, 1140, 360, steps=8)
        step_frames(mcp, 2)
        ahead_w = parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "to_global", [v3(0.0, 0.0, -8.0)]))
        ty_c = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [ahead_w[0], ahead_w[2]]))
        set_prop(mcp, comp_path, "position", v3(ahead_w[0], ty_c, ahead_w[2]))
        step_frames(mcp, 1)

        cyc0 = float(get_prop(mcp, comp_path, "_cycle"))
        max_spd = 0.0
        inject(mcp, {"kind": "key", "keycode": KEY_W, "pressed": True})
        step_frames(mcp, 4)
        save_shot(mcp, "03_crew_mid_stride.png")
        print(f"[S15_SHOT] comp_pos={get_prop(mcp, comp_path, 'global_position')} player_pos={get_prop(mcp, 'SurfaceScene', 'player_pos')} spd={get_prop(mcp, comp_path, '_speed')}")
        for i in range(14):
            time.sleep(0.10)
            spd = float(get_prop(mcp, comp_path, "_speed"))
            if spd > max_spd:
                max_spd = spd
        inject(mcp, {"kind": "key", "keycode": KEY_W, "pressed": False})
        cyc1 = float(get_prop(mcp, comp_path, "_cycle"))
        step("S15.1 companion_walks_and_gait_advances",
             max_spd > 0.5 and cyc1 > cyc0 + 0.1,
             f"max_speed={max_spd:.2f} m/s, cycle {cyc0:.2f}->{cyc1:.2f}")

        # Wait for companion to settle at trailing spot -> speed returns to ~0
        poll_until(lambda: float(get_prop(mcp, comp_path, "_speed")) < 0.06, 8.0, "companion stops")
        time.sleep(0.3)
        spd_end = float(get_prop(mcp, comp_path, "_speed"))
        step("S15.2 companion_stops_at_idle",
             spd_end < 0.12,
             f"end_speed={spd_end:.3f} m/s")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    main()

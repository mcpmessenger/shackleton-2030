import sys
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject_key,
    inject_lmb_click, parse_vec, poll_until, step, v3,
)


def main():
    mcp = McpClient()
    run_id = None
    try:
        run_res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = run_res.get("id")
        step("S3.1 launch_game", bool(run_res.get("bridge_ready")), f"bridge_ready={run_res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        inject_key(mcp, 48)  # KEY_0 -> NEW GAME
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "active_mode == surface")
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_wake_ready_for_click") is True, 15.0, "_wake_ready_for_click")
        inject_lmb_click(mcp, 640, 360)
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_wake_active") is False, 5.0, "_wake_active == false")

        robot_path = "SurfaceScene/SurfaceOptimusPlayer"
        seated_eye = float(call_m(mcp, robot_path, "get_eye_height", []))
        cull_mask = int(get_prop(mcp, "MenuXROrigin/MenuXRCamera", "cull_mask"))
        step("S3.2 seated_eye_and_fp_layer20",
             abs(seated_eye - 1.248) < 0.005 and (cull_mask & (1 << 19)) == 0,
             f"eye_height={seated_eye:.3f}, cull_mask={cull_mask}")

        hud_path = "SurfaceScene/EvaHeadRig/UnitHudPanel"
        psize = parse_vec(get_prop(mcp, hud_path, "panel_size"))
        wpt = call_m(mcp, hud_path, "to_global", [v3(((22.0 + 125.0) / 740.0 - 0.5) * psize[0], (0.5 - (232.0 + 27.0) / 400.0) * psize[1], 0.0)])
        spt = parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [wpt]))
        inject_lmb_click(mcp, spt[0], spt[1])
        poll_until(lambda: abs(float(call_m(mcp, robot_path, "get_eye_height", [])) - 1.62) < 0.01, 5.0, "standing eye 1.62")
        stand_eye = float(call_m(mcp, robot_path, "get_eye_height", []))
        step("S3.3 standing_eye_height", abs(stand_eye - 1.62) < 0.01, f"eye_height={stand_eye:.3f}")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print("SCENARIO S3 FAILED:", exc, file=sys.stderr)
        sys.exit(1)

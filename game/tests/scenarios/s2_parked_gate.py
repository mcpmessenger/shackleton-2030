import sys
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject_key,
    inject_lmb_click, parse_vec, poll_until, step, v3,
)


def panel_btn_pt(mcp, panel_path, rx, ry, rw, rh):
    psize = parse_vec(get_prop(mcp, panel_path, "panel_size"))
    lx = ((rx + rw * 0.5) / 960.0 - 0.5) * psize[0]
    ly = (0.5 - (ry + rh * 0.5) / 600.0) * psize[1]
    wpt = call_m(mcp, panel_path, "to_global", [v3(lx, ly, 0.0)])
    return parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [wpt]))


def main():
    mcp = McpClient()
    run_id = None
    try:
        run_res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = run_res.get("id")
        step("S2.1 launch_game", bool(run_res.get("bridge_ready")), f"bridge_ready={run_res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        panel_path = "MissionSelect/MissionSelectPanel"
        p0 = panel_btn_pt(mcp, panel_path, 26, 174, 446, 88)
        inject_lmb_click(mcp, p0[0], p0[1])  # stage-1 expand

        parked = [
            ("mission_control", 49, (26, 174, 446, 88)),
            ("beat4", 52, (26, 280, 446, 88)),
            ("beat5", 53, (488, 280, 446, 88)),
        ]
        for bid, kc, rect in parked:
            pt = panel_btn_pt(mcp, panel_path, *rect)
            inject_lmb_click(mcp, pt[0], pt[1])
            ok_click = get_prop(mcp, ".", "active_mode") == "mission_select"
            inject_key(mcp, kc)
            ok_key = get_prop(mcp, ".", "active_mode") == "mission_select"
            step(f"S2.2 gate_{bid}", ok_click and ok_key, "click + key stayed at mission_select")

        entries = extract_json(mcp.call("runtime_get_log", {"since_seq": 0})).get("entries", [])
        msgs = [e.get("message", "") for e in entries]
        for bid, _, _ in parked:
            blocked = any(f"[GAME] BLOCKED parked={bid}" in m for m in msgs)
            started = any(f"[GAME] START parked={bid}" in m for m in msgs)
            step(f"S2.3 log_{bid}", blocked and not started, f"blocked={blocked}, started={started}")

        inject_key(mcp, 48)  # KEY_0 -> NEW GAME
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "NEW GAME -> surface")
        step("S2.4 regression_new_game", True, "active_mode=surface")

        inject_key(mcp, 77)  # KEY_M -> mission_select
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 5.0, "return to menu")
        inject_key(mcp, 55)  # KEY_7 -> descent
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "descent", 10.0, "KEY_7 -> descent")
        step("S2.5 regression_direct_descent", True, "active_mode=descent")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print("SCENARIO S2 FAILED:", exc, file=sys.stderr)
        sys.exit(1)

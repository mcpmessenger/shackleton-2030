import sys
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject_key,
    inject_lmb_click, inject_rmb_drag, parse_vec, poll_until, step, v3,
)


def clamp_val(v, lo, hi):
    return max(lo, min(hi, v))


def main():
    mcp = McpClient()
    run_id = None
    try:
        run_res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = run_res.get("id")
        step("S1.1 launch_game", bool(run_res.get("bridge_ready")), f"bridge_ready={run_res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        inject_key(mcp, 50)  # KEY_2 -> HLS CABIN (direct entry)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "active_mode == surface")
        step("S1.2 new_game_enter", True, "active_mode=surface")

        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_wake_ready_for_click") is True, 15.0, "_wake_ready_for_click")
        inject_lmb_click(mcp, 640, 360)
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_wake_active") is False, 5.0, "_wake_active == false")
        step("S1.3 wake_handover", True, "_wake_active=False")

        call_m(mcp, "SurfaceScene", "begin_cabin_descent", [])
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_flight_stage") == 0, 45.0, "LANDED")
        belted = get_prop(mcp, "SurfaceScene", "_is_belted")
        step("S1.4 touchdown_seated_held", belted is True, f"_flight_stage=0, _is_belted={belted}")

        yaw0 = get_prop(mcp, "SurfaceScene", "look_yaw")
        pitch0 = get_prop(mcp, "SurfaceScene", "look_pitch")
        inject_rmb_drag(mcp, 640, 360, 440, 260, steps=15)
        yaw1 = get_prop(mcp, "SurfaceScene", "look_yaw")
        pitch1 = get_prop(mcp, "SurfaceScene", "look_pitch")
        step("S1.5 seated_held_drag", abs(yaw1 - yaw0) > 0.01 and abs(pitch1 - pitch0) > 0.01,
             f"yaw {yaw0:.4f}->{yaw1:.4f}, pitch {pitch0:.4f}->{pitch1:.4f}")

        hud_path = "SurfaceScene/EvaHeadRig/UnitHudPanel"
        psize = parse_vec(get_prop(mcp, hud_path, "panel_size"))
        uv = parse_vec(call_m(mcp, hud_path, "get_chip_uv", ["unbuckle_seatbelt"]))
        wpt = call_m(mcp, hud_path, "to_global", [v3((uv[0] - 0.5) * psize[0], (0.5 - uv[1]) * psize[1], 0.0)])
        spt = parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [wpt]))
        inject_lmb_click(mcp, spt[0], spt[1])
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_is_belted") is False, 5.0, "_is_belted == false")
        entries = extract_json(mcp.call("runtime_get_log", {"since_seq": 0})).get("entries", [])
        unb_log = any("[SEAT] UNBUCKLED" in e.get("message", "") for e in entries)
        step("S1.6 hud_unbuckle_click", unb_log, "[SEAT] UNBUCKLED logged, _is_belted=False")

        cam_path = "MenuXROrigin/MenuXRCamera"
        hatch_pos = get_prop(mcp, "SurfaceScene/HlsShipRoot/FloatFloorHatchTransit", "global_position")
        for _ in range(10):
            behind = call_m(mcp, cam_path, "is_position_behind", [hatch_pos])
            hs = parse_vec(call_m(mcp, cam_path, "unproject_position", [hatch_pos]))
            if not behind and 480 <= hs[0] <= 750 and 200 <= hs[1] <= 460:
                break
            if behind:
                inject_rmb_drag(mcp, 640, 360, 420, 420, steps=10)
            else:
                inject_rmb_drag(mcp, 640, 360, 640 + clamp_val((hs[0] - 576) * 0.45, -180, 180),
                                360 + clamp_val((hs[1] - 324) * 0.45, -140, 140), steps=10)
        hs = parse_vec(call_m(mcp, cam_path, "unproject_position", [hatch_pos]))
        inject_lmb_click(mcp, hs[0], hs[1])
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_player_deck") == 1, 6.0, "_player_deck == 1")
        step("S1.7 floor_hatch_deck1", True, "_player_deck=1")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print("SCENARIO S1 FAILED:", exc, file=sys.stderr)
        sys.exit(1)

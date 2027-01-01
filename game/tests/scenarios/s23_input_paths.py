import base64
import math
import os
import sys
import time

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject, inject_key,
    inject_rmb_drag, parse_vec, poll_until, set_prop, step, step_frames, v2, v3,
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.30.1"
KEY_4 = 52
KEY_UP = 4194320


def save_shot(mcp, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(OUT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))
            return


def wrap_angle(a):
    while a > math.pi:
        a -= 2.0 * math.pi
    while a < -math.pi:
        a += 2.0 * math.pi
    return a


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S23.0 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        inject_key(mcp, KEY_4)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 15.0, "surface")
        step_frames(mcp, 8)
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        ty = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [0.0, 40.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty, 40.0))
        step_frames(mcp, 6)

        # (4) Wait for HlsCrewmate to reach the surface near (0, ty, 40), face him, and measure 2 Hz probe refreshes
        cpos = parse_vec(call_m(mcp, "SurfaceScene", "get_companion_pos", []))
        for _ in range(60):
            if abs(cpos[1] - ty) < 1.0 and math.hypot(cpos[0] - 0.0, cpos[2] - 40.0) < 5.0:
                break
            time.sleep(0.1)
            step_frames(mcp, 4)
            cpos = parse_vec(call_m(mcp, "SurfaceScene", "get_companion_pos", []))
        if abs(cpos[1] - ty) >= 1.5:
            set_prop(mcp, "SurfaceScene/HlsCrewmate", "global_position", v3(0.0, ty, 37.5))
            step_frames(mcp, 4)
        # Turn to face HlsCrewmate, measure 2 Hz probe refreshes, and capture face-on visor shot
        def face_companion():
            cp_now = parse_vec(call_m(mcp, "SurfaceScene", "get_companion_pos", []))
            pp_now = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
            dyaw_c = math.atan2(-(cp_now[0] - pp_now[0]), -(cp_now[2] - pp_now[2]))
            dist_xz = max(0.2, math.hypot(cp_now[0] - pp_now[0], cp_now[2] - pp_now[2]))
            dpitch_c = math.atan2((cp_now[1] + 1.55) - (pp_now[1] + 1.62), dist_xz)
            for _ in range(10):
                cy = float(get_prop(mcp, "SurfaceScene", "look_yaw"))
                cp = float(get_prop(mcp, "SurfaceScene", "look_pitch"))
                d = wrap_angle(dyaw_c - cy)
                dp = dpitch_c - cp
                if abs(d) < 0.04 and abs(dp) < 0.04:
                    break
                inject_rmb_drag(mcp, 640, 360, 640 + max(-300, min(300, -d / 0.0028)), 360 + max(-200, min(200, -dp / 0.0028)), steps=6)
                step_frames(mcp, 2)

        face_companion()
        # Stand 1.8m from companion so dist <= 2.5m and probe updates regardless of companion gait
        cp_s = parse_vec(call_m(mcp, "SurfaceScene", "get_companion_pos", []))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(cp_s[0], ty, cp_s[2] + 1.8))
        step_frames(mcp, 4)
        vp0 = call_m(mcp, "SurfaceScene", "get_visor_probe_state", [])
        for _ in range(5):
            cp_s = parse_vec(call_m(mcp, "SurfaceScene", "get_companion_pos", []))
            set_prop(mcp, "SurfaceScene", "player_pos", v3(cp_s[0], ty, cp_s[2] + 1.5))
            time.sleep(0.55)
            step_frames(mcp, 4)
        vp1 = call_m(mcp, "SurfaceScene", "get_visor_probe_state", [])
        p_adv = int(vp1["player_probe_refreshes"]) - int(vp0["player_probe_refreshes"])
        c_adv = int(vp1["crew_probe_refreshes"]) - int(vp0["crew_probe_refreshes"])
        # Close-up face-on shot of HlsCrewmate's visor on the surface
        cp_shot = parse_vec(call_m(mcp, "SurfaceScene", "get_companion_pos", []))
        pp_shot = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        to_px = pp_shot[0] - cp_shot[0]
        to_pz = pp_shot[2] - cp_shot[2]
        to_len = max(0.01, math.hypot(to_px, to_pz))
        ux, uz = to_px / to_len, to_pz / to_len
        set_prop(mcp, "SurfaceScene", "_script_cam_pos", v3(cp_shot[0] + ux * 1.15, cp_shot[1] + 1.62, cp_shot[2] + uz * 1.15))
        set_prop(mcp, "SurfaceScene", "_script_cam_look", v3(cp_shot[0], cp_shot[1] + 1.58, cp_shot[2]))
        set_prop(mcp, "SurfaceScene", "_script_cam_override", True)
        step_frames(mcp, 4)
        save_shot(mcp, "01_crewmate_visor_surface.png")
        set_prop(mcp, "SurfaceScene", "_script_cam_override", False)
        step_frames(mcp, 2)
        step("S23.4 visor_probes_refresh_in_surface_scene",
             p_adv >= 2 and c_adv >= 2 and vp1["player_probe_scene"] == "SurfaceScene" and vp1["crew_probe_scene"] == "SurfaceScene",
             f"player_adv={p_adv} ({vp1['player_probe_scene']}), crew_adv={c_adv} ({vp1['crew_probe_scene']})")

        # Reset to open flat area at (0, ty, 40) facing North (yaw ~ 0)
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty, 40.0))
        for _ in range(10):
            cy = float(get_prop(mcp, "SurfaceScene", "look_yaw"))
            cp = float(get_prop(mcp, "SurfaceScene", "look_pitch"))
            d = wrap_angle(0.0 - cy)
            if abs(d) < 0.04 and abs(cp) < 0.04:
                break
            inject_rmb_drag(mcp, 640, 360, 640 + max(-300, min(300, -d / 0.0028)), 360 + max(-200, min(200, cp / 0.0028)), steps=6)
            step_frames(mcp, 2)
        step_frames(mcp, 6)

        # (1) Forward JOY-AXIS event -> displacement aligns with facing (dot > 0.9) & model yaw faces travel within 10 deg
        p0 = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        yaw0 = float(get_prop(mcp, "SurfaceScene", "look_yaw"))
        fwd_x, fwd_z = -math.sin(yaw0), -math.cos(yaw0)
        inject(mcp, {"kind": "joypad_motion", "axis": 1, "value": -1.0})
        time.sleep(1.2)
        step_frames(mcp, 6)
        rob_yaw = float(call_m(mcp, "SurfaceScene", "get_robot_yaw", []))
        p1 = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        inject(mcp, {"kind": "joypad_motion", "axis": 1, "value": 0.0})
        step_frames(mcp, 6)

        dx, dz = p1[0] - p0[0], p1[2] - p0[2]
        dist_joy1 = math.hypot(dx, dz)
        dot_fwd = ((dx / dist_joy1) * fwd_x + (dz / dist_joy1) * fwd_z) if dist_joy1 > 0.1 else 0.0
        travel_yaw = math.atan2(-dx, -dz)
        yaw_err_deg = math.degrees(abs(wrap_angle(rob_yaw - travel_yaw)))
        step("S23.1 joy_forward_aligns_facing_and_model_yaw",
             dot_fwd > 0.9 and yaw_err_deg <= 10.0 and dist_joy1 > 1.0,
             f"dot={dot_fwd:.3f}, model_yaw_err={yaw_err_deg:.2f}deg, dist={dist_joy1:.2f}m")

        # (2) Arrow-key UP moves >= 2 M in 2.3 s (+ mid-stride rear camera screenshot walking AWAY)
        p_ak0 = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        inject(mcp, {"kind": "key", "keycode": KEY_UP, "pressed": True})
        time.sleep(2.3)
        step_frames(mcp, 2)
        p_ak1 = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        set_prop(mcp, "SurfaceScene", "_script_cam_pos", v3(p_ak1[0] - fwd_x * 3.2, p_ak1[1] + 2.1, p_ak1[2] - fwd_z * 3.2))
        set_prop(mcp, "SurfaceScene", "_script_cam_look", v3(p_ak1[0] + fwd_x * 1.0, p_ak1[1] + 1.0, p_ak1[2] + fwd_z * 1.0))
        set_prop(mcp, "SurfaceScene", "_script_cam_override", True)
        step_frames(mcp, 3)
        save_shot(mcp, "02_player_mid_stride.png")
        set_prop(mcp, "SurfaceScene", "_script_cam_override", False)
        inject(mcp, {"kind": "key", "keycode": KEY_UP, "pressed": False})
        step_frames(mcp, 6)
        dist_arrow = math.hypot(p_ak1[0] - p_ak0[0], p_ak1[2] - p_ak0[2])
        step("S23.2 arrow_up_moves_2m_in_2s",
             dist_arrow >= 2.0,
             f"dist_arrow={dist_arrow:.2f}m in 2.3s")

        # (3) Joypad left stick forward moves same distance class as arrow key (>= 2 M in 2.3 s, within 25%)
        p_j0 = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        inject(mcp, {"kind": "joypad_motion", "axis": 1, "value": -1.0})
        time.sleep(2.3)
        step_frames(mcp, 2)
        p_j1 = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        inject(mcp, {"kind": "joypad_motion", "axis": 1, "value": 0.0})
        step_frames(mcp, 4)
        dist_joy2 = math.hypot(p_j1[0] - p_j0[0], p_j1[2] - p_j0[2])
        ratio_diff = abs(dist_joy2 - dist_arrow) / max(dist_arrow, 0.01)
        step("S23.3 joy_left_stick_matches_arrow_distance",
             dist_joy2 >= 2.0 and ratio_diff <= 0.25,
             f"dist_joy={dist_joy2:.2f}m vs dist_arrow={dist_arrow:.2f}m (diff={ratio_diff*100:.1f}%)")

        # (5) XR left-stick source merges into the shared move vector (data check; desktop has no OpenXR HMD)
        set_prop(mcp, "SurfaceScene", "_xr_stick_test", v2(0.0, 1.0))
        step_frames(mcp, 2)
        merged_v = parse_vec(call_m(mcp, "SurfaceScene", "get_merged_move_input", []))
        set_prop(mcp, "SurfaceScene", "_xr_stick_test", v2(0.0, 0.0))
        step_frames(mcp, 2)
        step("S23.5 xr_stick_merges_into_move_vector",
             merged_v[1] <= -0.95 and abs(merged_v[0]) < 0.05,
             f"xr_stick=(0,1) -> merged={merged_v}")
    finally:
        if run_id:
            mcp.stop_game(run_id)


if __name__ == "__main__":
    main()

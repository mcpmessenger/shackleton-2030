import base64
import math
import os
import sys
import time

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject, inject_key,
    inject_lmb_click, inject_rmb_drag, parse_vec, poll_until, set_prop, step, step_frames, v3,
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.29.0"
KEY_4 = 52
KEY_W = 87


def save_shot(mcp, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(OUT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))
            return


def hud_btn_pt(mcp, ctrl_id):
    hud_path = "SurfaceScene/EvaHeadRig/UnitHudPanel"
    uv = parse_vec(call_m(mcp, hud_path, "get_chip_uv", [ctrl_id]))
    psize = parse_vec(get_prop(mcp, hud_path, "panel_size"))
    if uv[0] < 0.0:
        return None
    wpt = call_m(mcp, hud_path, "to_global", [
        v3((uv[0] - 0.5) * psize[0], (0.5 - uv[1]) * psize[1], 0.0)
    ])
    return parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [wpt]))


def click_hud_ctrl(mcp, ctrl_id):
    pt = hud_btn_pt(mcp, ctrl_id)
    assert pt is not None, f"HUD control not visible: {ctrl_id}"
    inject_lmb_click(mcp, pt[0], pt[1])
    step_frames(mcp, 4)


def wrap_angle(a):
    while a > math.pi:
        a -= 2.0 * math.pi
    while a < -math.pi:
        a += 2.0 * math.pi
    return a


def look_at_world(mcp, eye_pos, target_pos):
    dx = target_pos[0] - eye_pos[0]
    dy = target_pos[1] - eye_pos[1]
    dz = target_pos[2] - eye_pos[2]
    horiz = max(0.01, math.hypot(dx, dz))
    desired_yaw = math.atan2(-dx, -dz)
    desired_pitch = math.atan2(dy, horiz)
    for _ in range(14):
        cur_yaw = float(get_prop(mcp, "SurfaceScene", "look_yaw"))
        cur_pitch = float(get_prop(mcp, "SurfaceScene", "look_pitch"))
        dyaw = wrap_angle(desired_yaw - cur_yaw)
        dpitch = desired_pitch - cur_pitch
        if abs(dyaw) < 0.04 and abs(dpitch) < 0.04:
            return
        px = max(-350.0, min(350.0, -dyaw / 0.0028))
        py = max(-220.0, min(220.0, -dpitch / 0.0028))
        inject_rmb_drag(mcp, 640, 360, 640 + px, 360 + py, steps=6)
        step_frames(mcp, 2)


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S21.0 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        inject_key(mcp, KEY_4)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 15.0, "surface")
        step_frames(mcp, 6)

        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        ty = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [0.0, 40.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty, 40.0))
        rpos = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        look_at_world(mcp, [0.0, ty + 1.62, 40.0], rpos)

        # (1) Fire SCAN -> sensor outlines active, reticle on rover ghost shows name + distance
        click_hud_ctrl(mcp, "toggle_scanner")
        call_m(mcp, "SurfaceScene", "_refresh_hud", [True])
        step_frames(mcp, 3)
        ptimer = float(get_prop(mcp, "SurfaceScene", "_sensor_ping_timer"))
        pill_txt = str(call_m(mcp, "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/PromptPill", "verb_text", []) or "")
        save_shot(mcp, "02_rover_ghost_outline.png")
        step("S21.1 scan_activates_ghost_and_reticle_pill",
             ptimer > 3.0 and "VIPER ROVER" in pill_txt and "M" in pill_txt,
             f"timer={ptimer:.2f}s, pill={pill_txt!r}")

        # (2) Ghosts expire after ~6 s
        time.sleep(6.2)
        step_frames(mcp, 3)
        ptimer_end = float(get_prop(mcp, "SurfaceScene", "_sensor_ping_timer"))
        step("S21.2 sensor_outlines_expire", ptimer_end <= 0.01, f"timer_after_6s={ptimer_end:.3f}s")

        # (3) Open MAP via chip -> movement captured, live markers match node positions within 2 m
        click_hud_ctrl(mcp, "open_map")
        map_path = "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/SuitMapPanel"
        map_vis = bool(get_prop(mcp, map_path, "visible"))
        act_id = str(get_prop(mcp, "SurfaceScene", "_active_terminal_id"))

        pos_before = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        inject(mcp, {"kind": "key", "keycode": KEY_W, "pressed": True})
        step_frames(mcp, 10)
        inject(mcp, {"kind": "key", "keycode": KEY_W, "pressed": False})
        pos_after = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        moved_w = math.hypot(pos_after[0] - pos_before[0], pos_after[2] - pos_before[2])
        step("S21.3 map_opens_captures_movement",
             map_vis and act_id == "map" and moved_w < 0.02,
             f"vis={map_vis}, id={act_id}, moved_w={moved_w:.4f}")

        # Verify plotted markers match live nodes within 2.0 m
        mdata = call_m(mcp, "SurfaceScene", "_build_suit_map_data", [])
        m_rov = parse_vec(mdata["rover_pos"])
        m_hop = parse_vec(mdata["hopper_pos"])
        live_hop = parse_vec(get_prop(mcp, "SurfaceScene/HopperDrone", "global_position"))
        err_rov = math.hypot(m_rov[0] - rpos[0], m_rov[2] - rpos[2])
        err_hop = math.hypot(m_hop[0] - live_hop[0], m_hop[2] - live_hop[2])
        step("S21.4 map_markers_match_live_nodes",
             err_rov <= 2.0 and err_hop <= 2.0,
             f"err_rover={err_rov:.2f}m, err_hopper={err_hop:.2f}m")

        # (4) Confirmed scan flips zone marker
        call_m(mcp, "SurfaceScene", "_mark_zone_scanned", [v3(268.0, 0.0, 18.0), 88.0])
        mdata2 = call_m(mcp, "SurfaceScene", "_build_suit_map_data", [])
        call_m(mcp, map_path, "update_map", [mdata2])
        step_frames(mcp, 4)
        save_shot(mcp, "03_suit_map_open.png")
        z0_status = str(mdata2["zones"][0]["status"])
        step("S21.5 confirmed_scan_flips_zone", z0_status == "confirmed", f"zone0={z0_status}")

        # Close map via BACK
        click_hud_ctrl(mcp, "__back")
        map_vis_after = bool(get_prop(mcp, map_path, "visible"))
        step("S21.6 map_close_returns_to_room", not map_vis_after, f"map_vis_after={map_vis_after}")
    finally:
        if run_id:
            try:
                mcp.call("godot_stop_project", {"run_id": run_id})
            except Exception:
                pass


if __name__ == "__main__":
    main()

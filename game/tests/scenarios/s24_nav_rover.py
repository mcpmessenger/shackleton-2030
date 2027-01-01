import base64
import math
import os
import time
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject, inject_key,
    inject_lmb_click, inject_rmb_drag, parse_vec, poll_until, set_prop, step, step_frames, v2, v3,
)

SHOT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.31.0"

KEY_W = 87
KEY_UP = 4194320
KEY_4 = 52


def save_shot(mcp, name):
    os.makedirs(SHOT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(SHOT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))


def hud_px_to_screen(mcp, px_x, px_y):
    hud_path = "SurfaceScene/EvaHeadRig/UnitHudPanel"
    psize = parse_vec(get_prop(mcp, hud_path, "panel_size"))
    u, v = px_x / 1600.0, px_y / 900.0
    wpt = call_m(mcp, hud_path, "to_global", [
        v3((u - 0.5) * psize[0], (0.5 - v) * psize[1], 0.0)
    ])
    return parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [wpt]))


def click_hud_ctrl(mcp, ctrl_id):
    pt = parse_vec(call_m(mcp, "SurfaceScene", "get_hud_ctrl_screen_pos", [ctrl_id]))
    if pt[0] < 0:
        raise RuntimeError(f"HUD ctrl not visible: {ctrl_id}")
    inject_lmb_click(mcp, pt[0], pt[1])
    step_frames(mcp, 4)


def inject_rmb_click(mcp, x, y):
    inject(mcp, {"kind": "mouse_motion", "position": v2(x, y), "relative": v2(0, 0), "button_mask": 0})
    step_frames(mcp, 1)
    inject(mcp, {"kind": "mouse_button", "button": 2, "pressed": True, "position": v2(x, y), "button_mask": 2})
    step_frames(mcp, 1)
    inject(mcp, {"kind": "mouse_button", "button": 2, "pressed": False, "position": v2(x, y), "button_mask": 0})
    step_frames(mcp, 3)


def wrap_angle(a):
    while a > math.pi:
        a -= 2.0 * math.pi
    while a < -math.pi:
        a += 2.0 * math.pi
    return a


def face_yaw(mcp, target_yaw):
    for _ in range(10):
        cy = float(get_prop(mcp, "SurfaceScene", "look_yaw"))
        cp = float(get_prop(mcp, "SurfaceScene", "look_pitch"))
        d = wrap_angle(target_yaw - cy)
        if abs(d) < 0.04 and abs(cp) < 0.04:
            return
        inject_rmb_drag(mcp, 640, 360, 640 + max(-300, min(300, -d / 0.0028)), 360 + max(-200, min(200, cp / 0.0028)), steps=6)
        step_frames(mcp, 2)


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S24.0 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        inject_key(mcp, KEY_4)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 15.0, "surface")
        step_frames(mcp, 6)

        # Move onto open surface at (0, ty, 60) facing North (yaw=0)
        ty = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [0.0, 60.0]))
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty, 60.0))
        step_frames(mcp, 4)
        # Re-apply once in case a frame of fall_recovery ran during teleport
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty, 60.0))
        face_yaw(mcp, 0.0)
        step_frames(mcp, 4)

        # (1) Open map, RMB ~40 M ahead on map canvas -> NAV destination set, counts down, arrives <= 3 M
        click_hud_ctrl(mcp, "open_map")
        map_path = "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/SuitMapPanel"
        poll_until(lambda: bool(get_prop(mcp, map_path, "visible")), 5.0, "map open")
        c_rect = call_m(mcp, map_path, "get_canvas_global_rect", [])
        if isinstance(c_rect, dict) and "position" in c_rect:
            rx, ry = float(c_rect["position"]["x"]), float(c_rect["position"]["y"])
            rw, rh = float(c_rect["size"]["x"]), float(c_rect["size"]["y"])
        elif isinstance(c_rect, dict) and "x" in c_rect:
            rx, ry = float(c_rect["x"]), float(c_rect["y"])
            rw, rh = float(c_rect.get("width", c_rect.get("w", 1460))), float(c_rect.get("height", c_rect.get("h", 650)))
        else:
            vals = parse_vec(c_rect)
            rx, ry, rw, rh = vals[0], vals[1], vals[2], vals[3]
        # Right-click 40 M West (left on map canvas, open terrain)
        c_cx = rx + rw * 0.5
        c_cy = ry + rh * 0.5
        px_per_m = min(rw, rh) / 530.0
        target_scr = hud_px_to_screen(mcp, c_cx - 40.0 * px_per_m, c_cy)
        inject_rmb_click(mcp, target_scr[0], target_scr[1])
        step_frames(mcp, 4)
        nav0 = call_m(mcp, "SurfaceScene", "get_nav_state", [])
        save_shot(mcp, "01_map_nav_destination.png")
        d0 = float(nav0.get("dist_m", 0.0))
        click_hud_ctrl(mcp, "open_map")
        poll_until(lambda: not bool(get_prop(mcp, map_path, "visible")), 5.0, "map closed")

        time.sleep(2.5)
        step_frames(mcp, 2)
        nav_mid = call_m(mcp, "SurfaceScene", "get_nav_state", [])
        d_mid = float(nav_mid.get("dist_m", 999.0))
        poll_until(lambda: not bool((call_m(mcp, "SurfaceScene", "get_nav_state", []) or {}).get("active", False)), 50.0, "nav arrival")
        nav_end = call_m(mcp, "SurfaceScene", "get_nav_state", [])
        step("S24.1 map_rmb_nav_autowalk_arrives",
             bool(nav0.get("has_dest")) and 30.0 <= d0 <= 50.0 and d_mid < d0 - 1.5 and "ARRIVED" in str(nav_end.get("status", "")),
             f"d0={d0:.1f}m, d_mid={d_mid:.1f}m, end_status={nav_end.get('status')!r}")

        # (2) Manual key press mid-walk cancels NAV within 0.5 s
        click_hud_ctrl(mcp, "open_map")
        poll_until(lambda: bool(get_prop(mcp, map_path, "visible")), 5.0, "map open 2")
        inject_rmb_click(mcp, target_scr[0], target_scr[1])
        step_frames(mcp, 4)
        nav_k0 = call_m(mcp, "SurfaceScene", "get_nav_state", [])
        inject(mcp, {"kind": "key", "keycode": KEY_W, "pressed": True})
        time.sleep(0.25)
        step_frames(mcp, 3)
        inject(mcp, {"kind": "key", "keycode": KEY_W, "pressed": False})
        step_frames(mcp, 2)
        nav_k1 = call_m(mcp, "SurfaceScene", "get_nav_state", [])
        click_hud_ctrl(mcp, "open_map")
        step("S24.2 manual_key_cancels_nav",
             bool(nav_k0.get("active")) and not bool(nav_k1.get("active")),
             f"before={nav_k0.get('active')}, after={nav_k1.get('active')}")

        # (3) Destination behind ship hull -> NAV · BLOCKED, no clip-through
        ty_hull = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [0.0, 12.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty_hull, 12.0))
        face_yaw(mcp, 0.0)
        call_m(mcp, "SurfaceScene", "set_nav_world", [v3(0.0, 0.0, -25.0), "SHIP_REAR", ""])
        min_r = 999.0
        t_start = time.monotonic()
        blocked = False
        while time.monotonic() - t_start < 15.0:
            pp = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
            min_r = min(min_r, math.hypot(pp[0], pp[2]))
            ns = call_m(mcp, "SurfaceScene", "get_nav_state", [])
            if "BLOCKED" in str(ns.get("status", "")):
                blocked = True
                break
            time.sleep(0.25)
        step("S24.3 hull_blocks_nav_no_clip",
             blocked and min_r >= 4.45,
             f"blocked={blocked}, min_r_from_ship={min_r:.2f}m")

        # (4) Rover inputs: WASD, Arrow keys, Joypad axis
        rp0 = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(rp0[0], rp0[1], rp0[2] + 2.0))
        step_frames(mcp, 4)
        call_m(mcp, "SurfaceScene", "board_rover", [])
        poll_until(lambda: int(get_prop(mcp, "SurfaceScene", "mode")) == 2, 5.0, "rover driving mode")
        step_frames(mcp, 6)

        def test_rover_drive(kind, payload):
            inject(mcp, payload | {"pressed": True} if kind == "key" else payload)
            time.sleep(1.2)
            step_frames(mcp, 2)
            spd = float(get_prop(mcp, "SurfaceScene", "rover_speed"))
            inject(mcp, payload | {"pressed": False} if kind == "key" else {"kind": "joypad_motion", "axis": 1, "value": 0.0})
            time.sleep(0.8)
            step_frames(mcp, 2)
            return spd

        spd_wasd = test_rover_drive("key", {"kind": "key", "keycode": KEY_W})
        spd_arrow = test_rover_drive("key", {"kind": "key", "keycode": KEY_UP})
        spd_joy = test_rover_drive("joy", {"kind": "joypad_motion", "axis": 1, "value": -1.0})
        step("S24.4 rover_input_parity",
             spd_wasd > 1.0 and spd_arrow > 1.0 and spd_joy > 1.0,
             f"wasd={spd_wasd:.2f}m/s, arrow={spd_arrow:.2f}m/s, joy={spd_joy:.2f}m/s")

        # (5) Rover TV map live & matches SuitMap marker count + cockpit screenshot
        save_shot(mcp, "02_rover_cockpit_tv_map.png")
        call_m(mcp, "SurfaceScene", "open_visor_terminal", ["map"])
        poll_until(lambda: bool(get_prop(mcp, map_path, "visible")), 5.0, "suit map in rover")
        step_frames(mcp, 4)
        suit_mc = int(call_m(mcp, map_path, "get_marker_count", []))
        tv_st = call_m(mcp, "SurfaceScene", "get_rover_tv_map_state", [])
        call_m(mcp, "SurfaceScene", "close_visor_terminal", [])
        step("S24.5 rover_tv_matches_suit_map",
             bool(tv_st.get("has_texture")) and int(tv_st.get("marker_count", -1)) == suit_mc and suit_mc > 0,
             f"tv_tex={tv_st.get('has_texture')}, tv_markers={tv_st.get('marker_count')}, suit_markers={suit_mc}")

        # (7) Rover NAV-drive >= 20 m hands-off via terrain click, mid-drive TV screenshot, arrives <= 3.0 m
        r_start = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        ryaw = float(get_prop(mcp, "SurfaceScene", "rover_yaw"))
        rfwd_x, rfwd_z = -math.sin(ryaw), -math.cos(ryaw)
        # Look level ahead along rover heading and left-click terrain ~25-40 m ahead
        face_yaw(mcp, ryaw)
        inject_lmb_click(mcp, 640, 376)
        step_frames(mcp, 4)
        rnav0 = call_m(mcp, "SurfaceScene", "get_nav_state", [])
        if not bool(rnav0.get("has_dest")):
            # Fallback if terrain click missed: click via suit map 28 m ahead
            call_m(mcp, "SurfaceScene", "open_visor_terminal", ["map"])
            poll_until(lambda: bool(get_prop(mcp, map_path, "visible")), 5.0, "map for rover nav")
            step_frames(mcp, 4)
            t_scr = hud_px_to_screen(mcp, c_cx, c_cy - 28.0 * px_per_m)
            inject_rmb_click(mcp, t_scr[0], t_scr[1])
            step_frames(mcp, 4)
            call_m(mcp, "SurfaceScene", "close_visor_terminal", [])
            rnav0 = call_m(mcp, "SurfaceScene", "get_nav_state", [])
        d_r0 = float(rnav0.get("dist_m", 0.0))
        time.sleep(2.5)
        step_frames(mcp, 3)
        # Frame dashboard TV briefly while mid-drive (look slightly right)
        inject_rmb_drag(mcp, 640, 360, 580, 360, steps=6)
        step_frames(mcp, 4)
        os.makedirs(r"C:\Users\senti\shackleton-2028\evidence\0.31.3", exist_ok=True)
        scr_tv = mcp.call("runtime_screenshot", {})
        for item in scr_tv.get("content", []):
            if item.get("type") == "image":
                with open(r"C:\Users\senti\shackleton-2028\evidence\0.31.3\01_rover_nav_mid_drive_tv.png", "wb") as f:
                    f.write(base64.b64decode(item["data"]))
        poll_until(lambda: not bool((call_m(mcp, "SurfaceScene", "get_nav_state", []) or {}).get("active", False)), 30.0, "rover nav arrival")
        r_end = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        rnav_end = call_m(mcp, "SurfaceScene", "get_nav_state", [])
        driven_m = math.hypot(r_end[0] - r_start[0], r_end[2] - r_start[2])
        step("S24.7 rover_nav_drive_arrives",
             bool(rnav0.get("has_dest")) and driven_m >= 20.0 and "ARRIVED" in str(rnav_end.get("status", "")),
             f"d0={d_r0:.1f}m, driven={driven_m:.1f}m, status={rnav_end.get('status')!r}")

        # (8) Manual drive key cancels rover NAV
        call_m(mcp, "SurfaceScene", "open_visor_terminal", ["map"])
        poll_until(lambda: bool(get_prop(mcp, map_path, "visible")), 5.0, "map for rover cancel")
        t_scr2 = hud_px_to_screen(mcp, c_cx, c_cy - 30.0 * px_per_m)
        inject_rmb_click(mcp, t_scr2[0], t_scr2[1])
        step_frames(mcp, 3)
        call_m(mcp, "SurfaceScene", "close_visor_terminal", [])
        rnav_c0 = call_m(mcp, "SurfaceScene", "get_nav_state", [])
        inject(mcp, {"kind": "key", "keycode": KEY_W, "pressed": True})
        time.sleep(0.25)
        step_frames(mcp, 3)
        inject(mcp, {"kind": "key", "keycode": KEY_W, "pressed": False})
        step_frames(mcp, 2)
        rnav_c1 = call_m(mcp, "SurfaceScene", "get_nav_state", [])
        step("S24.8 rover_nav_manual_cancel",
             bool(rnav_c0.get("active")) and not bool(rnav_c1.get("active")),
             f"before={rnav_c0.get('active')}, after={rnav_c1.get('active')}")

        # (6) Exit rover, capture monochrome click-to-move ring, then Airlock check
        call_m(mcp, "SurfaceScene", "exit_rover", [])
        step_frames(mcp, 6)
        inject_rmb_drag(mcp, 640, 360, 640, 410, steps=6)
        step_frames(mcp, 2)
        inject_lmb_click(mcp, 640, 420)
        step_frames(mcp, 3)
        scr_ring = mcp.call("runtime_screenshot", {})
        for item in scr_ring.get("content", []):
            if item.get("type") == "image":
                with open(r"C:\Users\senti\shackleton-2028\evidence\0.31.3\02_click_move_ring_monochrome.png", "wb") as f:
                    f.write(base64.b64decode(item["data"]))
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", True)
        set_prop(mcp, "SurfaceScene", "_player_deck", 2)
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, 35.0, 1.5))
        face_yaw(mcp, math.pi)
        step_frames(mcp, 4)
        hl_count = int(call_m(mcp, "SurfaceScene", "get_interact_highlight_count", []))
        save_shot(mcp, "03_airlock_no_blue_slabs.png")
        step("S24.6 no_interactable_blue_highlights", hl_count == 0, f"highlight_count={hl_count}")
    finally:
        if run_id:
            try:
                mcp.call("godot_stop_project", {"run_id": run_id})
            except Exception:
                pass


if __name__ == "__main__":
    main()

import base64
import os
import sys
import time

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject, inject_key,
    parse_vec, poll_until, set_prop, step, step_frames, v2, v3,
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.23.0"
KEY_0 = 48
KEY_SPACE = 32


def save_shot(mcp, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(OUT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))
            return


def hud_btn_screen_pt(mcp, rx, ry, rw, rh):
    hud_path = "SurfaceScene/EvaHeadRig/UnitHudPanel"
    psize = parse_vec(get_prop(mcp, hud_path, "panel_size"))
    ctrl_id = "drift_rise" if rx == 22 else "drift_sink"
    uv = parse_vec(call_m(mcp, hud_path, "get_chip_uv", [ctrl_id]))
    wpt = call_m(mcp, hud_path, "to_global", [
        v3((uv[0] - 0.5) * psize[0], (0.5 - uv[1]) * psize[1], 0.0)
    ])
    return parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [wpt]))


def hold_hud_btn(mcp, rect, sec):
    pt = hud_btn_screen_pt(mcp, *rect)
    inject(mcp, {"kind": "mouse_motion", "position": v2(pt[0], pt[1]), "relative": v2(0, 0), "button_mask": 0})
    step_frames(mcp, 1)
    inject(mcp, {"kind": "mouse_button", "button": 1, "pressed": True, "position": v2(pt[0], pt[1]), "button_mask": 1})
    time.sleep(sec)
    inject(mcp, {"kind": "mouse_button", "button": 1, "pressed": False, "position": v2(pt[0], pt[1]), "button_mask": 0})
    step_frames(mcp, 2)


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")
        inject_key(mcp, KEY_0)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface")
        call_m(mcp, "SurfaceScene", "_skip_wakeup_to_ready", [])
        call_m(mcp, "SurfaceScene", "_complete_wakeup", [])
        step_frames(mcp, 3)

        # Unbuckle in ORBIT_HOLD -> zero-G drift engages
        call_m(mcp, "SurfaceScene", "unbuckle_cabin_seat", [])
        step_frames(mcp, 3)
        zg = bool(call_m(mcp, "SurfaceScene", "is_zero_g_drift", []))
        step("S8.1 unbuckle_zero_g", zg, f"is_zero_g_drift={zg}")

        p0 = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        # Hold RISE via HUD chip
        hold_hud_btn(mcp, (22, 232, 108, 54), 1.4)
        p_up_rel = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        time.sleep(0.5)  # momentum carry after release
        p_up_carry = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        save_shot(mcp, "mid_drift_high.png")
        dy_up = p_up_carry[1] - p0[1]
        step("S8.2 drift_rise_and_momentum", dy_up > 0.5 and p_up_carry[1] > p_up_rel[1],
             f"y {p0[1]:.2f}->{p_up_rel[1]:.2f}->carry {p_up_carry[1]:.2f} (dy=+{dy_up:.2f}m)")

        # Hold SINK via HUD chip
        hold_hud_btn(mcp, (136, 232, 108, 54), 1.6)
        p_dn = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        save_shot(mcp, "mid_drift_low.png")
        dy_dn = p_up_carry[1] - p_dn[1]
        step("S8.3 drift_sink", dy_dn > 0.5, f"y {p_up_carry[1]:.2f}->{p_dn[1]:.2f} (dy=-{dy_dn:.2f}m)")

        # 3-axis XZ drift + momentum carry via KEY_W (87) + KEY_D (68)
        inject(mcp, {"kind": "key", "keycode": 87, "pressed": True})
        inject(mcp, {"kind": "key", "keycode": 68, "pressed": True})
        time.sleep(0.9)
        p_xz_rel = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        inject(mcp, {"kind": "key", "keycode": 87, "pressed": False})
        inject(mcp, {"kind": "key", "keycode": 68, "pressed": False})
        time.sleep(0.5)
        p_xz_carry = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        dxz_move = ((p_xz_rel[0] - p_dn[0]) ** 2 + (p_xz_rel[2] - p_dn[2]) ** 2) ** 0.5
        dxz_carry = ((p_xz_carry[0] - p_xz_rel[0]) ** 2 + (p_xz_carry[2] - p_xz_rel[2]) ** 2) ** 0.5
        step("S8.3b drift_xz_and_momentum", dxz_move > 0.3 and dxz_carry > 0.05,
             f"xz_move={dxz_move:.2f}m, xz_carry={dxz_carry:.2f}m")

        # Descend -> surface -> hop
        call_m(mcp, "SurfaceScene", "begin_cabin_descent", [])
        poll_until(lambda: int(get_prop(mcp, "SurfaceScene", "_flight_stage")) == 0, 35.0, "LANDED")
        call_m(mcp, "SurfaceScene", "unbuckle_cabin_seat", [])
        step_frames(mcp, 2)
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        set_prop(mcp, "SurfaceScene", "mode", 1)
        ty = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [0.0, 12.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty, 12.0))
        step_frames(mcp, 4)

        inject_key(mcp, KEY_SPACE)
        poll_until(lambda: bool(get_prop(mcp, "SurfaceScene", "_airborne")), 2.0, "airborne")
        max_y = ty
        t0 = time.time()
        shot_taken = False
        while time.time() - t0 < 4.5:
            py = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[1]
            if py > max_y:
                max_y = py
            if not shot_taken and py - ty >= 0.9:
                save_shot(mcp, "hop_apex.png")
                shot_taken = True
            if not bool(get_prop(mcp, "SurfaceScene", "_airborne")):
                break
            time.sleep(0.05)

        air_after = bool(get_prop(mcp, "SurfaceScene", "_airborne"))
        land_y = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[1]
        apex = max_y - ty
        step("S8.4 lunar_hop", (1.0 <= apex <= 1.4) and not air_after and abs(land_y - ty) < 0.05,
             f"apex={apex:.2f}m, landed_y={land_y:.2f} vs terrain={ty:.2f}")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    main()

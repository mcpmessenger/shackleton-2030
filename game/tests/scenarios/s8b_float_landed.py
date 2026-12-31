import math
import sys
import time

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject, inject_key,
    inject_rmb_drag, parse_vec, poll_until, step, step_frames, v2, v3,
)

KEY_8 = 56
KEY_F = 70
KEY_W = 87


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


def walk_to(mcp, tx, tz, tol=0.35, timeout=10.0):
    t0 = time.time()
    while time.time() - t0 < timeout:
        pos = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        dx = tx - pos[0]
        dz = tz - pos[2]
        if math.hypot(dx, dz) <= tol:
            inject(mcp, {"kind": "key", "keycode": KEY_W, "pressed": False})
            return True
        desired_yaw = math.atan2(-dx, -dz)
        cur_yaw = float(get_prop(mcp, "SurfaceScene", "look_yaw"))
        diff = desired_yaw - cur_yaw
        while diff > math.pi:
            diff -= 2.0 * math.pi
        while diff < -math.pi:
            diff += 2.0 * math.pi
        if abs(diff) > 0.12:
            px = max(-350.0, min(350.0, -diff / 0.0028))
            inject_rmb_drag(mcp, 640, 360, 640 + px, 360, steps=4)
        inject(mcp, {"kind": "key", "keycode": KEY_W, "pressed": True})
        time.sleep(0.12)
    inject(mcp, {"kind": "key", "keycode": KEY_W, "pressed": False})
    return False


def wait_hatches_idle(mcp, timeout=12.0):
    ctrls = ["_float_hatch_ctrl", "_floor_hatch_ctrl"]
    poll_until(
        lambda: all(int(get_prop(mcp, "SurfaceScene", f"{c}:state")) not in (2, 3, 4, 5) for c in ctrls),
        timeout,
        "hatches idle",
    )


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        # Enter post-landing surface mode (Deck 2 airlock, LANDED)
        inject_key(mcp, KEY_8)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface")
        step_frames(mcp, 3)

        # Climb Deck 2 -> Deck 1 -> Float Cabin (Deck 0) via ceiling hatches
        assert walk_to(mcp, 0.0, 1.50, 0.35, 10.0), "Walk to Deck 2 floor hatch"
        inject_key(mcp, KEY_F)
        poll_until(lambda: int(get_prop(mcp, "SurfaceScene", "_player_deck")) == 1, 10.0, "deck 1")
        wait_hatches_idle(mcp)

        assert walk_to(mcp, 0.0, 1.10, 0.35, 10.0), "Walk to Deck 1 ceiling hatch"
        inject_key(mcp, KEY_F)
        poll_until(lambda: int(get_prop(mcp, "SurfaceScene", "_player_deck")) == 0, 10.0, "deck 0 (float cabin)")
        wait_hatches_idle(mcp)

        stage = int(get_prop(mcp, "SurfaceScene", "_flight_stage"))
        belted = bool(get_prop(mcp, "SurfaceScene", "_is_belted"))
        if belted:
            call_m(mcp, "SurfaceScene", "unbuckle_cabin_seat", [])
            step_frames(mcp, 2)
        zg = bool(call_m(mcp, "SurfaceScene", "is_zero_g_drift", []))
        step("S8b.1 landed_float_cabin_zero_g", stage == 0 and zg,
             f"flight_stage={stage}, belted={belted}, is_zero_g_drift={zg}")

        p0 = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        hold_hud_btn(mcp, (22, 232, 108, 54), 1.4)
        p_up = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        dy_up = p_up[1] - p0[1]
        step("S8b.2 landed_drift_rise", dy_up > 0.5, f"y {p0[1]:.2f}->{p_up[1]:.2f} (dy=+{dy_up:.2f}m)")

        hold_hud_btn(mcp, (136, 232, 108, 54), 1.6)
        p_dn = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        dy_dn = p_up[1] - p_dn[1]
        step("S8b.3 landed_drift_sink", dy_dn > 0.5, f"y {p_up[1]:.2f}->{p_dn[1]:.2f} (dy=-{dy_dn:.2f}m)")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print("SCENARIO S8b FAILED:", exc, file=sys.stderr)
        sys.exit(1)

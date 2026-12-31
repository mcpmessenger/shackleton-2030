import math
import sys
import time

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject, inject_key,
    inject_rmb_drag, parse_vec, poll_until, set_prop, step, step_frames, v2, v3,
)


def hud_btn_screen_pt(mcp, rx, ry, rw, rh):
    hud_path = "SurfaceScene/EvaHeadRig/UnitHudPanel"
    psize = parse_vec(get_prop(mcp, hud_path, "panel_size"))
    wpt = call_m(mcp, hud_path, "to_global", [
        v3(((rx + rw * 0.5) / 740.0 - 0.5) * psize[0], (0.5 - (ry + rh * 0.5) / 400.0) * psize[1], 0.0)
    ])
    return parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [wpt]))


def hold_hud_button(mcp, rect, hold_sec):
    pt = hud_btn_screen_pt(mcp, *rect)
    inject(mcp, {"kind": "mouse_motion", "position": v2(pt[0], pt[1]), "relative": v2(0, 0), "button_mask": 0})
    step_frames(mcp, 1)
    inject(mcp, {"kind": "mouse_button", "button": 1, "pressed": True, "position": v2(pt[0], pt[1]), "button_mask": 1})
    time.sleep(hold_sec)
    inject(mcp, {"kind": "mouse_button", "button": 1, "pressed": False, "position": v2(pt[0], pt[1]), "button_mask": 0})
    step_frames(mcp, 2)


def wrap_angle(a):
    while a > math.pi:
        a -= 2.0 * math.pi
    while a < -math.pi:
        a += 2.0 * math.pi
    return a


def turn_look_toward(mcp, target_xyz):
    for _ in range(14):
        cam_pos = parse_vec(get_prop(mcp, "MenuXROrigin/MenuXRCamera", "global_position"))
        dx = target_xyz[0] - cam_pos[0]
        dy = target_xyz[1] - cam_pos[1]
        dz = target_xyz[2] - cam_pos[2]
        desired_yaw = math.atan2(-dx, -dz)
        desired_pitch = max(-0.75, min(0.55, math.atan2(dy, max(0.01, math.hypot(dx, dz)))))
        cur_yaw = float(get_prop(mcp, "SurfaceScene", "look_yaw"))
        cur_pitch = float(get_prop(mcp, "SurfaceScene", "look_pitch"))
        dyaw = wrap_angle(desired_yaw - cur_yaw)
        dpitch = desired_pitch - cur_pitch
        if abs(dyaw) < 0.05 and abs(dpitch) < 0.05:
            return
        px = max(-350.0, min(350.0, -dyaw / 0.0028))
        py = max(-220.0, min(220.0, -dpitch / 0.0028))
        inject_rmb_drag(mcp, 640, 360, 640 + px, 360 + py, steps=6)
        step_frames(mcp, 1)


def aim_and_click_world(mcp, target_xyz):
    turn_look_toward(mcp, target_xyz)
    step_frames(mcp, 2)
    spt = parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [v3(*target_xyz)]))
    inject(mcp, {"kind": "mouse_motion", "position": v2(spt[0], spt[1]), "relative": v2(0, 0), "button_mask": 0})
    step_frames(mcp, 1)
    inject(mcp, {"kind": "mouse_button", "button": 1, "pressed": True, "position": v2(spt[0], spt[1]), "button_mask": 1})
    step_frames(mcp, 1)
    inject(mcp, {"kind": "mouse_button", "button": 1, "pressed": False, "position": v2(spt[0], spt[1]), "button_mask": 0})
    step_frames(mcp, 2)


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S9.1 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        # Stage to surface directly via KEY_8 (56) and board rover
        inject_key(mcp, 56)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface")
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        call_m(mcp, "SurfaceScene", "board_rover", [])
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "mode") == 2, 5.0, "Mode.DRIVING == 2")

        # Drive a few metres
        pos0 = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        inject(mcp, {"kind": "key", "keycode": 87, "pressed": True})
        time.sleep(2.0)
        inject(mcp, {"kind": "key", "keycode": 87, "pressed": False})
        poll_until(lambda: abs(float(get_prop(mcp, "SurfaceScene", "rover_speed"))) < 0.05, 5.0, "rover stops")
        pos1 = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        driven = math.hypot(pos1[0] - pos0[0], pos1[2] - pos0[2])
        step("S9.2 drive_and_stop", driven >= 1.5, f"driven={driven:.2f}m")

        # Exit rover -> WALKING
        call_m(mcp, "SurfaceScene", "exit_rover", [])
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "mode") == 1, 5.0, "Mode.WALKING == 1")
        p_exit = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        rpos = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        latch0 = bool(get_prop(mcp, "SurfaceScene", "_rover_exit_latch"))
        step("S9.3 exit_rover_latched", latch0, f"mode=1, _rover_exit_latch={latch0}")

        # Helper to ground-click in a direction relative to rover_pos
        to_rover = (rpos[0] - p_exit[0], rpos[2] - p_exit[2])
        norm = max(0.01, math.hypot(to_rover[0], to_rover[1]))
        ux, uz = to_rover[0] / norm, to_rover[1] / norm
        # 1) past the rover, 2) beside the rover, 3) away from the rover
        dirs = [
            ("past_rover", (rpos[0] + ux * 5.0, rpos[2] + uz * 5.0)),
            ("beside_rover", (rpos[0] - uz * 5.0, rpos[2] + ux * 5.0)),
            ("away_from_rover", (rpos[0] - ux * 5.0, rpos[2] - uz * 5.0)),
        ]
        for idx, (label, (tx, tz)) in enumerate(dirs, start=4):
            ty = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [tx, tz]))
            p_before = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
            aim_and_click_world(mcp, (tx, ty, tz))
            mode_now = int(get_prop(mcp, "SurfaceScene", "mode"))
            cm_active = bool(get_prop(mcp, "SurfaceScene", "_click_move_active"))
            time.sleep(0.45)
            p_after = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
            moved = math.hypot(p_after[0] - p_before[0], p_after[2] - p_before[2])
            step(
                f"S9.{idx} ground_click_{label}",
                mode_now == 1 and (cm_active or moved > 0.2),
                f"mode={mode_now}, click_move={cm_active}, moved={moved:.2f}m",
            )
            # Let click-move finish or pause briefly
            time.sleep(0.3)

        # Let S9.6 walk finish (> 2.8 m from rover so latch clears), then walk back within 3.5 m
        poll_until(
            lambda: math.hypot(
                parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[0] - rpos[0],
                parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[2] - rpos[2],
            ) > 2.95 and not bool(get_prop(mcp, "SurfaceScene", "_rover_exit_latch")),
            6.0,
            "latch clears beyond 2.8 m",
        )
        p_pre = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        vx = p_pre[0] - rpos[0]
        vz = p_pre[2] - rpos[2]
        vlen = max(0.01, math.hypot(vx, vz))
        if vlen > 3.5:
            # Click 2.4 m to the side of the rover so the ray clears the 1.10 m rover sphere
            px_s, pz_s = -vz / vlen, vx / vlen
            back_x = rpos[0] + px_s * 2.4
            back_z = rpos[2] + pz_s * 2.4
            back_y = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [back_x, back_z]))
            aim_and_click_world(mcp, (back_x, back_y, back_z))
            poll_until(
                lambda: math.hypot(
                    parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[0] - rpos[0],
                    parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[2] - rpos[2],
                ) <= 3.5,
                8.0,
                "walk back near rover",
            )
        # Stop any residual click-move and ensure backstop timer (1500ms) has elapsed
        call_m(mcp, "SurfaceScene", "_cancel_click_move", ["test_ready"])
        time.sleep(0.5)
        # Click directly on rover body: rover_pos + (0, 0.80, 0)
        aim_and_click_world(mcp, (rpos[0], rpos[1] + 0.80, rpos[2]))
        poll_until(lambda: int(get_prop(mcp, "SurfaceScene", "mode")) == 2, 5.0, "reboard Mode.DRIVING == 2")
        step("S9.7 click_rover_body_reboards", True, "mode=2 (DRIVING)")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print("SCENARIO S9 FAILED:", exc, file=sys.stderr)
        sys.exit(1)

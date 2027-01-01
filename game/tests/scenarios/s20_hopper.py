import base64
import math
import os
import sys
import time

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject_key,
    inject_lmb_click, inject_rmb_drag, parse_vec, poll_until, set_prop, step, step_frames, v3,
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.29.0"
KEY_4 = 52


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
        step("S20.0 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        inject_key(mcp, KEY_4)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 15.0, "surface")
        step_frames(mcp, 6)

        hopper_path = "SurfaceScene/HopperDrone"
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        ty = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [-32.0, -184.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(-32.0, ty, -184.0))
        step_frames(mcp, 4)

        # (1) Parked at start
        air0 = bool(call_m(mcp, hopper_path, "is_airborne", []))
        prop0 = float(call_m(mcp, hopper_path, "get_propellant", []))
        hpos0 = parse_vec(get_prop(mcp, hopper_path, "global_position"))
        step("S20.1 hopper_parked_at_start",
             not air0 and abs(prop0 - 100.0) < 0.1,
             f"airborne={air0}, prop={prop0:.1f}, pos=({hpos0[0]:.1f},{hpos0[2]:.1f})")

        # (2) Click hopper to ARM
        look_at_world(mcp, [-32.0, ty + 1.62, -184.0], hpos0)
        spt_h = parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [v3(hpos0[0], hpos0[1], hpos0[2])]))
        inject_lmb_click(mcp, spt_h[0], spt_h[1])
        step_frames(mcp, 4)
        armed = bool(get_prop(mcp, "SurfaceScene", "_hopper_armed"))
        step("S20.2 arm_hopper_by_click", armed, f"_hopper_armed={armed}")

        # (3) Click open terrain ~32 m away -> hop + land within 5 m + propellant down + ping fired
        tgt_x, tgt_z = -10.0, -165.0
        tgt_y = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [tgt_x, tgt_z]))
        look_at_world(mcp, [-32.0, ty + 1.62, -184.0], [tgt_x, tgt_y, tgt_z])
        spt_t = parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [v3(tgt_x, tgt_y, tgt_z)]))
        pings_before = int(get_prop(mcp, "SurfaceScene", "_hopper_ping_count"))
        inject_lmb_click(mcp, spt_t[0], spt_t[1])
        poll_until(lambda: bool(call_m(mcp, hopper_path, "is_airborne", [])), 5.0, "hopper takeoff")
        time.sleep(1.2)
        hpos_mid = parse_vec(get_prop(mcp, hopper_path, "global_position"))
        look_at_world(mcp, [-32.0, ty + 1.62, -184.0], hpos_mid)
        step_frames(mcp, 2)
        save_shot(mcp, "01_hopper_midflight.png")

        poll_until(lambda: not bool(call_m(mcp, hopper_path, "is_airborne", [])), 20.0, "hopper landed")
        step_frames(mcp, 10)
        time.sleep(1.8)
        hpos1 = parse_vec(get_prop(mcp, hopper_path, "global_position"))
        htgt = parse_vec(get_prop(mcp, "SurfaceScene", "_hopper_target"))
        prop1 = float(call_m(mcp, hopper_path, "get_propellant", []))
        pings_after = int(get_prop(mcp, "SurfaceScene", "_hopper_ping_count"))
        err_m = math.hypot(hpos1[0] - htgt[0], hpos1[2] - htgt[2])
        tgt_err = math.hypot(htgt[0] - tgt_x, htgt[2] - tgt_z)
        step("S20.3 hopper_hop_lands_burns_pings",
             err_m <= 5.0 and prop1 < 98.0 and pings_after > pings_before,
             f"landed_err={err_m:.2f}m (tgt_err={tgt_err:.2f}m, tgt=({htgt[0]:.1f},{htgt[2]:.1f}), pos=({hpos1[0]:.1f},{hpos1[2]:.1f})), prop={prop0:.1f}->{prop1:.1f}, pings={pings_before}->{pings_after}")

        # (4) Refill ticks up when player is within 6 m of hopper
        set_prop(mcp, "SurfaceScene", "player_pos", v3(hpos1[0] + 2.5, hpos1[1], hpos1[2]))
        prop_before_refill = float(call_m(mcp, hopper_path, "get_propellant", []))
        time.sleep(1.0)
        prop_after_refill = float(call_m(mcp, hopper_path, "get_propellant", []))
        step("S20.4 refill_near_player",
             prop_after_refill > prop_before_refill + 5.0,
             f"prop={prop_before_refill:.1f}->{prop_after_refill:.1f}")
    finally:
        if run_id:
            try:
                mcp.call("godot_stop_project", {"run_id": run_id})
            except Exception:
                pass


if __name__ == "__main__":
    main()

import base64
import math
import os
import sys
import time
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject, inject_key,
    inject_lmb_click, parse_vec, poll_until, set_prop, step, step_frames, v2, v3,
)

SHOT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.21.7"


def save_shot(mcp, name):
    os.makedirs(SHOT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(SHOT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))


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


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S5.1 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        # Stage to surface directly via KEY_8 (56) and board rover
        inject_key(mcp, 56)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface")
        call_m(mcp, "SurfaceScene", "board_rover", [])
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "mode") == 2, 5.0, "Mode.DRIVING == 2")
        step("S5.2 board_rover_seated", True, "mode=2 (DRIVING)")

        # Driver first-person screenshot
        time.sleep(1.2)  # allow 1.1s sit transition to settle
        save_shot(mcp, "02_rover_driver_fp.png")

        # Side-camera screenshot showing OptimusPlayer v2 ON the driver seat
        rpos = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        mcp.call("runtime_node_add", {"parent": "SurfaceScene", "type": "Camera3D", "name": "RoverSideCam", "confirm": True})
        cam_side = "SurfaceScene/RoverSideCam"
        call_m(mcp, "SurfaceScene/SurfaceOptimusPlayer", "set_first_person", [False])
        set_prop(mcp, cam_side, "global_position", v3(rpos[0] - 2.4, rpos[1] + 1.35, rpos[2] + 0.1))
        call_m(mcp, cam_side, "look_at", [v3(rpos[0] - 0.3, rpos[1] + 0.95, rpos[2] - 0.1), v3(0, 1, 0)])
        set_prop(mcp, cam_side, "cull_mask", 1048575)
        set_prop(mcp, cam_side, "current", True)
        step_frames(mcp, 3)
        save_shot(mcp, "01_rover_seated_side.png")

        # Restore driver FP camera
        call_m(mcp, "SurfaceScene/SurfaceOptimusPlayer", "set_first_person", [True])
        set_prop(mcp, "MenuXROrigin/MenuXRCamera", "current", True)
        step_frames(mcp, 2)

        # Hold FWD via injected HUD press ~3s
        pos0 = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        hold_hud_button(mcp, (22, 232, 166, 42), 3.0)
        spd_fwd = float(get_prop(mcp, "SurfaceScene", "rover_speed"))
        pos1 = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        dist = math.hypot(pos1[0] - pos0[0], pos1[2] - pos0[2])
        step("S5.3 hold_fwd_drive", spd_fwd > 0.0 and dist >= 2.0, f"rover_speed={spd_fwd:.2f}, dist={dist:.2f}m")

        # Hold LEFT via injected HUD press ~1.5s (while rover is rolling from FWD)
        yaw0 = float(get_prop(mcp, "SurfaceScene", "rover_yaw"))
        hold_hud_button(mcp, (366, 232, 166, 42), 1.5)
        yaw1 = float(get_prop(mcp, "SurfaceScene", "rover_yaw"))
        step("S5.4 hold_left_steer", abs(yaw1 - yaw0) > 0.05, f"rover_yaw {yaw0:.3f}->{yaw1:.3f}")

        # Release all -> decelerates to 0
        poll_until(lambda: abs(float(get_prop(mcp, "SurfaceScene", "rover_speed"))) < 0.05, 5.0, "rover decelerates to 0")
        spd_stop = float(get_prop(mcp, "SurfaceScene", "rover_speed"))
        step("S5.5 release_decel_to_zero", abs(spd_stop) < 0.05, f"rover_speed={spd_stop:.3f}")

        # exit_rover -> walking mode restored
        call_m(mcp, "SurfaceScene", "exit_rover", [])
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "mode") == 1, 5.0, "Mode.WALKING == 1")
        step("S5.6 exit_rover_walking", True, "mode=1 (WALKING)")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print("SCENARIO S5 FAILED:", exc, file=sys.stderr)
        sys.exit(1)

import base64
import math
import os
import sys

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject_key,
    inject_lmb_click, inject_rmb_drag, parse_vec, poll_until, set_prop, step, step_frames, v3,
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.25.1"
KEY_4 = 52


def save_shot(mcp, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(OUT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))
            return


def panel_angular_offset_deg(mcp):
    cam_path = "MenuXROrigin/MenuXRCamera"
    hud_path = "SurfaceScene/EvaHeadRig/UnitHudPanel"
    cpos = parse_vec(get_prop(mcp, cam_path, "global_position"))
    cfwd_pt = parse_vec(call_m(mcp, cam_path, "to_global", [v3(0.0, 0.0, -1.0)]))
    ppos = parse_vec(get_prop(mcp, hud_path, "global_position"))
    fx, fy, fz = cfwd_pt[0] - cpos[0], cfwd_pt[1] - cpos[1], cfwd_pt[2] - cpos[2]
    fl = math.sqrt(fx * fx + fy * fy + fz * fz)
    px, py, pz = ppos[0] - cpos[0], ppos[1] - cpos[1], ppos[2] - cpos[2]
    pl = math.sqrt(px * px + py * py + pz * pz)
    dot = max(-1.0, min(1.0, (fx * px + fy * py + fz * pz) / (fl * pl)))
    return math.degrees(math.acos(dot))


def drag_look_to(mcp, target_yaw_rad):
    for _ in range(12):
        cur_yaw = float(get_prop(mcp, "SurfaceScene", "look_yaw"))
        dyaw = math.atan2(math.sin(target_yaw_rad - cur_yaw), math.cos(target_yaw_rad - cur_yaw))
        if abs(dyaw) < 0.04:
            return
        px = max(-350.0, min(350.0, -dyaw / 0.0028))
        inject_rmb_drag(mcp, 640, 360, 640 + px, 360, steps=6)
        step_frames(mcp, 1)


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S12b.1 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        # Enter surface mode (on foot on surface)
        inject_key(mcp, KEY_4)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface")
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        ty = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [0.0, 12.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty, 12.0))
        step_frames(mcp, 4)

        # (a) Rotate look yaw +60 and -60 -> panel angular offset from camera forward < 5 deg
        drag_look_to(mcp, math.radians(60.0))
        step_frames(mcp, 4)
        ang_pos60 = panel_angular_offset_deg(mcp)
        save_shot(mcp, "01_hud_follow_yaw_pos60.png")

        drag_look_to(mcp, math.radians(-60.0))
        step_frames(mcp, 4)
        ang_neg60 = panel_angular_offset_deg(mcp)
        step("S12b.2 head_follow_yaw_60",
             ang_pos60 < 5.0 and ang_neg60 < 5.0,
             f"ang_pos60={ang_pos60:.3f} deg, ang_neg60={ang_neg60:.3f} deg")

        # (b) Move to dark spot, verify LAMP chip present, click it, verify headlamp active
        dark_y = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [240.0, 18.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(240.0, dark_y, 18.0))
        set_prop(mcp, "SurfaceScene", "headlights_on", False)
        call_m(mcp, "SurfaceScene", "_refresh_hud", [True])
        step_frames(mcp, 3)

        hud_path = "SurfaceScene/EvaHeadRig/UnitHudPanel"
        rail_path = "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/ChipRail"
        chips_before = get_prop(mcp, rail_path, "_chips")
        lamp_before = [c for c in chips_before if c.get("id") == "headlamp"]
        psize = parse_vec(get_prop(mcp, hud_path, "panel_size"))
        uv = parse_vec(call_m(mcp, hud_path, "get_chip_uv", ["headlamp"]))
        wpt = call_m(mcp, hud_path, "to_global", [v3((uv[0] - 0.5) * psize[0], (0.5 - uv[1]) * psize[1], 0.0)])
        pt = parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [wpt]))
        inject_lmb_click(mcp, pt[0], pt[1])
        step_frames(mcp, 4)

        lamp_on = bool(get_prop(mcp, "SurfaceScene", "headlights_on"))
        chips_after = get_prop(mcp, rail_path, "_chips")
        lamp_after = [c for c in chips_after if c.get("id") == "headlamp"]
        save_shot(mcp, "02_lamp_dark_active.png")
        step("S12b.3 lamp_chip_toggle_active",
             len(lamp_before) == 1 and lamp_on and len(lamp_after) == 1 and lamp_after[0].get("state") == "active",
             f"lamp_on={lamp_on}, before={lamp_before}, after={lamp_after}")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    main()

import base64
import os
import sys

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject_key,
    parse_vec, poll_until, set_prop, step, step_frames, v3,
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.26.0"
KEY_8 = 56


def save_shot(mcp, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(OUT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))
            return


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S16.0 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        inject_key(mcp, KEY_8)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface")
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        ty = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [0.0, 14.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty, 14.0))
        call_m(mcp, "SurfaceScene", "_refresh_hud", [True])
        step_frames(mcp, 4)

        # 1600x900 -> scale equals vc78 (1.0)
        call_m(mcp, "SurfaceScene", "set_viewport_size", [1600, 900])
        step_frames(mcp, 4)
        s_16_9 = float(get_prop(mcp, "SurfaceScene", "hud_fit_scale"))
        step("S16.1 fit_scale_1600x900",
             abs(s_16_9 - 1.0) < 0.001,
             f"scale_1600x900={s_16_9:.4f}")

        # Live resize to 900x900 -> scale < 1.0 and all 4 HUD corners inside [0..900, 0..900]
        call_m(mcp, "SurfaceScene", "set_viewport_size", [900, 900])
        step_frames(mcp, 5)
        s_sq = float(get_prop(mcp, "SurfaceScene", "hud_fit_scale"))
        hud_path = "SurfaceScene/EvaHeadRig/UnitHudPanel"
        psize = parse_vec(get_prop(mcp, hud_path, "panel_size"))
        cam_path = "MenuXROrigin/MenuXRCamera"
        corners_ok = True
        corner_pts = []
        for sx in (-0.5, 0.5):
            for sy in (-0.5, 0.5):
                wpt = call_m(mcp, hud_path, "to_global", [v3(sx * psize[0], sy * psize[1], 0.0)])
                pt = parse_vec(call_m(mcp, cam_path, "unproject_position", [wpt]))
                corner_pts.append((round(pt[0], 1), round(pt[1], 1)))
                if not (0.0 <= pt[0] <= 900.0 and 0.0 <= pt[1] <= 900.0):
                    corners_ok = False
        save_shot(mcp, "04_hud_fit_900x900.png")
        step("S16.2 fit_scale_900x900_inside_frustum",
             s_sq < 1.0 and corners_ok,
             f"scale_900x900={s_sq:.4f}, corners={corner_pts}")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    main()

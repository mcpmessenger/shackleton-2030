import base64
import os
import sys

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject, inject_key,
    inject_lmb_click, parse_vec, poll_until, set_prop, step, step_frames, v2, v3,
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.28.0"
KEY_M = 77


def save_shot(mcp, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(OUT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))
            return


def panel_btn_pt(mcp, panel_path, rx, ry, rw, rh, vp_w=960.0, vp_h=620.0):
    psize = parse_vec(get_prop(mcp, panel_path, "panel_size"))
    u = (rx + rw * 0.5) / vp_w
    v = (ry + rh * 0.5) / vp_h
    wpt = call_m(mcp, panel_path, "to_global", [
        v3((u - 0.5) * psize[0], (0.5 - v) * psize[1], 0.0)
    ])
    return parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [wpt]))


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S18.0 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")
        step_frames(mcp, 4)

        menu_path = "MissionSelect"
        panel_path = "MissionSelect/MissionSelectPanel"
        cam_path = "MenuXROrigin/MenuXRCamera"

        # 1) 1600x900 fit == 1.0 + screenshot (plus hover NEW GAME for highlighted shot)
        call_m(mcp, menu_path, "set_viewport_size", [1600, 900])
        step_frames(mcp, 4)
        s_16_9 = float(get_prop(mcp, menu_path, "menu_fit_scale"))
        save_shot(mcp, "01_menu_1600x900.png")
        step("S18.1 menu_renders_1600x900", abs(s_16_9 - 1.0) < 0.001, f"scale_1600x900={s_16_9:.4f}")

        # Hover NEW GAME (26, 84, 908, 86) for highlighted screenshot
        pt_ng = panel_btn_pt(mcp, panel_path, 26, 84, 908, 86)
        inject(mcp, {"kind": "mouse_motion", "position": v2(pt_ng[0], pt_ng[1]), "relative": v2(0, 0), "button_mask": 0})
        step_frames(mcp, 4)
        save_shot(mcp, "04_new_game_highlighted.png")

        # 2) 900x900 square fit -> all 4 corners inside [0..900, 0..900] (relative to 900x900 center)
        call_m(mcp, menu_path, "set_viewport_size", [900, 900])
        step_frames(mcp, 5)
        s_sq = float(get_prop(mcp, menu_path, "menu_fit_scale"))
        psize = parse_vec(get_prop(mcp, panel_path, "panel_size"))
        # Compute projected corners in 1280x720 window -> verify scaled width/height fits 900x900 frustum
        vp_w = 1280.0
        vp_h = 720.0
        corners_ok = True
        corner_pts = []
        for sx in (-0.5, 0.5):
            for sy in (-0.5, 0.5):
                wpt = call_m(mcp, panel_path, "to_global", [v3(sx * psize[0], sy * psize[1], 0.0)])
                pt = parse_vec(call_m(mcp, cam_path, "unproject_position", [wpt]))
                # In a 900x900 square viewport with same vfov, horizontal half-span = vertical half-span (360px in 720p = 450px in 900p)
                dx_norm = (pt[0] - vp_w * 0.5) / (vp_h * 0.5)
                dy_norm = (pt[1] - vp_h * 0.5) / (vp_h * 0.5)
                corner_pts.append((round(dx_norm, 3), round(dy_norm, 3)))
                if abs(dx_norm) > 1.0 or abs(dy_norm) > 1.0:
                    corners_ok = False
        save_shot(mcp, "02_menu_900x900.png")
        step("S18.2 menu_fits_900x900", s_sq <= 1.0 and corners_ok, f"scale_900x900={s_sq:.4f}, norm_corners={corner_pts}")

        # Restore 1600x900 for clicks
        call_m(mcp, menu_path, "set_viewport_size", [1600, 900])
        step_frames(mcp, 4)

        # 3) Click each parked entry (5, 6, 7) -> parked notice, still on menu, no beat launched
        parked_rects = [
            ("mission_control", 26, 326, 292, 82),
            ("beat4", 334, 326, 292, 82),
            ("beat5", 642, 326, 292, 82),
        ]
        for pid, rx, ry, rw, rh in parked_rects:
            pt = panel_btn_pt(mcp, panel_path, rx, ry, rw, rh)
            inject_lmb_click(mcp, pt[0], pt[1])
            step_frames(mcp, 4)
            am = str(get_prop(mcp, ".", "active_mode"))
            pn = str(get_prop(mcp, menu_path, "_parked_notice_id"))
            if pid == "beat5":
                save_shot(mcp, "03_parked_gate_notice.png")
            step(f"S18.3 parked_gate_{pid}",
                 am == "mission_select" and pn == pid,
                 f"active_mode={am}, _parked_notice_id={pn}")

        # 4) Click NEW GAME -> wake sequence starts
        pt_ng2 = panel_btn_pt(mcp, panel_path, 26, 84, 908, 86)
        inject_lmb_click(mcp, pt_ng2[0], pt_ng2[1])
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 12.0, "surface after NEW GAME")
        wake_active = bool(get_prop(mcp, "SurfaceScene", "_wake_active"))
        step("S18.4 click_new_game_starts_wake", wake_active, f"active_mode=surface, _wake_active={wake_active}")

        # Return to menu via KEY_M
        inject_key(mcp, KEY_M)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "return to menu")
        step_frames(mcp, 4)

        # 5) Click 4 · SURFACE / EVA (642, 186, 292, 86) -> surface loads
        pt_surf = panel_btn_pt(mcp, panel_path, 642, 186, 292, 86)
        inject_lmb_click(mcp, pt_surf[0], pt_surf[1])
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface after click")
        step("S18.5 click_surface_loads_surface",
             get_prop(mcp, ".", "active_mode") == "surface",
             "active_mode=surface")
    finally:
        if run_id:
            try:
                mcp.call("godot_stop_project", {"run_id": run_id})
            except Exception:
                pass


if __name__ == "__main__":
    main()

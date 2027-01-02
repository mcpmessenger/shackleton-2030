import base64
import os
import sys

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject_key, inject_lmb_click,
    parse_vec, poll_until, step, step_frames, v3
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\v032_item3"
KEY_4 = 52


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


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")
        inject_key(mcp, KEY_4)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface")
        step_frames(mcp, 6)

        map_path = "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/SuitMapPanel"

        # (a) Open map -> set wide -> close -> reopen -> still wide
        click_hud_ctrl(mcp, "open_map")
        click_hud_ctrl(mcp, "__map_range")
        assert call_m(mcp, map_path, "get_range_mode", []) == "wide"
        save_shot(mcp, "01_map_wide_open.png")
        click_hud_ctrl(mcp, "__back")
        click_hud_ctrl(mcp, "open_map")
        assert call_m(mcp, map_path, "get_range_mode", []) == "wide", "wide did not persist across close/reopen"

        # Toggle to orbital -> close -> board rover -> open -> still orbital
        click_hud_ctrl(mcp, "__map_range")
        assert call_m(mcp, map_path, "get_range_mode", []) == "orbital"
        save_shot(mcp, "02_map_sized_orbital.png")

        # (b) Size check
        pos = parse_vec(get_prop(mcp, map_path, "position"))
        sz = parse_vec(get_prop(mcp, map_path, "size"))
        assert pos[0] == 24.0 and pos[1] == 184.0, f"Unexpected pos: {pos}"
        assert sz[0] >= 1552.0 and sz[1] >= 564.0, f"Unexpected size: {sz}"
        step("I3.b size", True, f"pos={pos}, size={sz}")

        click_hud_ctrl(mcp, "__back")

        # (c) Rover cab display while driving
        call_m(mcp, "SurfaceScene", "board_rover", [])
        step_frames(mcp, 14)  # let _rover_tv_timer (>= 0.12s) refresh
        tv_state = call_m(mcp, "SurfaceScene", "get_rover_tv_map_state", [])
        assert tv_state.get("range_mode") == "orbital", f"Rover TV range mismatch: {tv_state}"
        tv_map = "SurfaceScene/RoverTvViewport/RoverTvMap"
        tv_sz = parse_vec(get_prop(mcp, tv_map, "size"))
        assert tv_sz[0] == 640.0 and tv_sz[1] == 400.0, f"Rover TV map size mismatch: {tv_sz}"
        # Frame the rover's center ConsoleDisplay from the driver cab seat
        call_m(mcp, "SurfaceScene", "set", ["look_pitch", -0.58])
        step_frames(mcp, 3)
        save_shot(mcp, "03_rover_cab_display.png")
        call_m(mcp, "SurfaceScene", "set", ["look_pitch", 0.0])
        step("I3.c rover_display", True, f"tv_sz={tv_sz}, range={tv_state.get('range_mode')}")

        # Phase change: open map in driving mode -> still orbital; exit rover -> reload surface -> still orbital
        click_hud_ctrl(mcp, "open_map")
        assert call_m(mcp, map_path, "get_range_mode", []) == "orbital"
        click_hud_ctrl(mcp, "__back")
        call_m(mcp, "SurfaceScene", "exit_rover", [])
        step_frames(mcp, 2)
        call_m(mcp, ".", "_enter_mode", ["mission_select", False])
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")
        inject_key(mcp, KEY_4)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface reload")
        step_frames(mcp, 6)
        click_hud_ctrl(mcp, "open_map")
        assert call_m(mcp, map_path, "get_range_mode", []) == "orbital", "orbital did not persist across session reload"
        step("I3.a persistence", True, "persisted across close/reopen, rover phase change, and session reload")

        print("ITEM3_SECTION_E_PASS")
    finally:
        if run_id:
            try:
                mcp.call("godot_stop_project", {"id": run_id})
            except Exception:
                pass


if __name__ == "__main__":
    main()

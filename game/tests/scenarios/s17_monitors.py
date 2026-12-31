import base64
import math
import os
import sys
import time

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject, inject_key,
    inject_lmb_click, inject_rmb_drag, parse_vec, poll_until, set_prop, step, step_frames, v3,
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.27.0"
KEY_4 = 52
KEY_W = 87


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
        step("S17.0 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        inject_key(mcp, KEY_4)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface")
        step_frames(mcp, 6)

        elev_top_y = float(get_prop(mcp, "SurfaceScene", "ELEVATOR_TOP_Y") or 35.0)
        ship_y = float(parse_vec(get_prop(mcp, "SurfaceScene/HlsShipRoot", "position"))[1])
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", True)
        set_prop(mcp, "SurfaceScene", "_player_deck", 2)
        deck2_y = elev_top_y + ship_y

        # Capture Will's two door framings (Part 1 + Part 3)
        # 1) Elevator top facing airlock
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, deck2_y, 5.10))
        look_at_world(mcp, [0.0, deck2_y + 1.62, 5.10], [0.0, deck2_y + 1.40, 4.52])
        time.sleep(1.5)
        mon_a = extract_json(mcp.call("runtime_get_monitors", {}))["monitors"]
        save_shot(mcp, "01_elevator_top_facing_airlock.png")

        # 2) Inside airlock facing inner hatch
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, deck2_y, 3.60))
        look_at_world(mcp, [0.0, deck2_y + 1.62, 3.60], [0.0, deck2_y + 1.40, 2.65])
        time.sleep(1.5)
        mon_b = extract_json(mcp.call("runtime_get_monitors", {}))["monitors"]
        save_shot(mcp, "02_inside_airlock_facing_inner.png")
        print(f"[S17_PERF] elev_top_fps={mon_a['time/fps']} dc={mon_a['render/total_draw_calls']} | airlock_in_fps={mon_b['time/fps']} dc={mon_b['render/total_draw_calls']}")

        # (1) Airlock wall screen (AirlockChamberConsole at (-1.05, 1.35, 3.12)) shows a designed readout in-world
        al_mon_path = "SurfaceScene/HlsShipRoot/HlsAirlockDeck/AirlockChamberConsole"
        sig_al = get_prop(mcp, al_mon_path, "_last_sig")
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.15, deck2_y, 3.12))
        look_at_world(mcp, [0.15, deck2_y + 1.62, 3.12], [-1.05, deck2_y + 1.35, 3.12])
        save_shot(mcp, "03_airlock_wall_screen_in_world.png")
        step("S17.1 airlock_wall_screen_designed_readout",
             bool(sig_al) and "AIRLOCK 1" in str(sig_al),
             f"has_sig={bool(sig_al)}")

        # (2) Click airlock wall screen -> fullscreen readout in view; close -> back in room
        wpt_al = call_m(mcp, al_mon_path, "to_global", [v3(0.0, 0.0, 0.03)])
        spt_al = parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [wpt_al]))
        inject_lmb_click(mcp, spt_al[0], spt_al[1])
        step_frames(mcp, 4)
        act_id = str(get_prop(mcp, "SurfaceScene", "_active_terminal_id"))
        tp_vis = bool(get_prop(mcp, "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/TilePanel", "visible"))
        save_shot(mcp, "04_airlock_fullscreen.png")
        step("S17.2a airlock_click_opens_fullscreen",
             act_id == "airlock" and tp_vis,
             f"active_terminal_id={act_id}, tile_panel_vis={tp_vis}")

        # Verify movement captured while fullscreen
        pos_before_w = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        inject(mcp, {"kind": "key", "keycode": KEY_W, "pressed": True})
        step_frames(mcp, 10)
        inject(mcp, {"kind": "key", "keycode": KEY_W, "pressed": False})
        pos_after_w = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        moved_w = math.hypot(pos_after_w[0] - pos_before_w[0], pos_after_w[2] - pos_before_w[2])
        step("S17.2b movement_captured_while_fullscreen", moved_w < 0.02, f"moved_w={moved_w:.4f}")

        # Close via BACK button -> back in the room
        click_hud_ctrl(mcp, "__back")
        act_after_close = str(get_prop(mcp, "SurfaceScene", "_active_terminal_id"))
        tp_vis_after = bool(get_prop(mcp, "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/TilePanel", "visible"))
        step("S17.2c close_returns_to_room",
             act_after_close == "" and not tp_vis_after,
             f"active_terminal_id={act_after_close!r}, tile_panel_vis={tp_vis_after}")

        # (3) Main console (CabinBayDeckMonitor at (-1.20, 1.38, 2.22)) -> fullscreen -> FILL H2O -> close -> persisted
        set_prop(mcp, "SurfaceScene", "_loop:tank_water_L", 40.0)
        set_prop(mcp, "SurfaceScene", "_carrying_canister", False)
        call_m(mcp, "SurfaceScene", "_refresh_consoles_now", [])
        step_frames(mcp, 2)

        main_mon_path = "SurfaceScene/HlsShipRoot/HlsAirlockDeck/CabinBayDeckMonitor"
        set_prop(mcp, "SurfaceScene", "player_pos", v3(-1.20, deck2_y, 0.85))
        look_at_world(mcp, [-1.20, deck2_y + 1.62, 0.85], [-1.20, deck2_y + 1.38, 2.22])
        save_shot(mcp, "05_main_console_in_world.png")

        wpt_mc = call_m(mcp, main_mon_path, "to_global", [v3(0.0, 0.0, 0.03)])
        spt_mc = parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [wpt_mc]))
        inject_lmb_click(mcp, spt_mc[0], spt_mc[1])
        step_frames(mcp, 4)
        mc_id = str(get_prop(mcp, "SurfaceScene", "_active_terminal_id"))
        mc_vis = bool(get_prop(mcp, "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/TilePanel", "visible"))
        save_shot(mcp, "06_main_console_fullscreen.png")
        step("S17.3a main_console_opens_fullscreen",
             mc_id == "processor" and mc_vis,
             f"active_terminal_id={mc_id}, tile_panel_vis={mc_vis}")

        # Operate FILL H2O from fullscreen
        click_hud_ctrl(mcp, "term_fill_water")
        water_after = float(get_prop(mcp, "SurfaceScene", "_loop:tank_water_L"))
        carrying = bool(get_prop(mcp, "SurfaceScene", "_carrying_canister"))
        kind = str(get_prop(mcp, "SurfaceScene", "_carry_kind"))
        step("S17.3b fill_h2o_from_fullscreen",
             abs(water_after - 15.0) < 0.05 and carrying and kind == "water",
             f"tank_water_L={water_after}, carrying={carrying}, kind={kind}")

        # Click away (outside TilePanel) -> closes fullscreen; value persisted
        inject_lmb_click(mcp, 24, 24)
        step_frames(mcp, 4)
        mc_after_close = str(get_prop(mcp, "SurfaceScene", "_active_terminal_id"))
        water_persisted = float(get_prop(mcp, "SurfaceScene", "_loop:tank_water_L"))
        step("S17.3c click_away_closes_and_persists",
             mc_after_close == "" and abs(water_persisted - 15.0) < 0.05,
             f"active_terminal_id={mc_after_close!r}, tank_water_L={water_persisted}")

        # Capture remaining ship screens in-world for report inventory
        set_prop(mcp, "SurfaceScene", "_player_deck", 1)
        d1_y = float(get_prop(mcp, "SurfaceScene", "DECK1_Y") or 38.0) + ship_y
        set_prop(mcp, "SurfaceScene", "player_pos", v3(1.50, d1_y, 0.25))
        look_at_world(mcp, [1.50, d1_y + 1.62, 0.25], [2.92, d1_y + 1.38, 0.25])
        save_shot(mcp, "07_deck1_screen_in_world.png")

        set_prop(mcp, "SurfaceScene", "_player_deck", 0)
        fc_y = float(get_prop(mcp, "SurfaceScene", "FLOAT_CABIN_Y") or 40.8) + ship_y
        set_prop(mcp, "SurfaceScene", "player_pos", v3(-0.80, fc_y, -0.30))
        look_at_world(mcp, [-0.80, fc_y + 1.62, -0.30], [-2.25, fc_y + 1.38, -1.55])
        save_shot(mcp, "08_float_cabin_console_in_world.png")
    finally:
        if run_id:
            try:
                mcp.call("godot_stop_project", {"run_id": run_id})
            except Exception:
                pass


if __name__ == "__main__":
    main()

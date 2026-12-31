import base64
import math
import os
import sys
import time

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject, inject_lmb_click,
    inject_rmb_drag, parse_vec, poll_until, step, step_frames, v2, v3,
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.25.2"


def save_shot(mcp, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(OUT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))
            return


def panel_btn_pt(mcp, panel_path, rx, ry, rw, rh):
    psize = parse_vec(get_prop(mcp, panel_path, "panel_size"))
    wpt = call_m(mcp, panel_path, "to_global", [
        v3(((rx + rw * 0.5) / 960.0 - 0.5) * psize[0],
           (0.5 - (ry + rh * 0.5) / 560.0) * psize[1], 0.0)
    ])
    return parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [wpt]))


def chip_screen_pt(mcp, ctrl_id):
    hud_path = "SurfaceScene/EvaHeadRig/UnitHudPanel"
    psize = parse_vec(get_prop(mcp, hud_path, "panel_size"))
    uv = parse_vec(call_m(mcp, hud_path, "get_chip_uv", [ctrl_id]))
    if uv[0] < 0.0 or uv[1] < 0.0:
        return None
    wpt = call_m(mcp, hud_path, "to_global", [
        v3((uv[0] - 0.5) * psize[0], (0.5 - uv[1]) * psize[1], 0.0)
    ])
    return parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [wpt]))


def log_state(mcp, label):
    belted = bool(get_prop(mcp, "SurfaceScene", "_is_belted"))
    on_deck = bool(get_prop(mcp, "SurfaceScene", "_on_airlock_deck"))
    deck = int(get_prop(mcp, "SurfaceScene", "_player_deck"))
    zg = bool(call_m(mcp, "SurfaceScene", "is_zero_g_drift", []))
    pos = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
    stage = int(get_prop(mcp, "SurfaceScene", "_flight_stage"))
    mode = int(get_prop(mcp, "SurfaceScene", "mode"))
    print(f"[S13_STATE:{label}] mode={mode} stage={stage} _is_belted={belted} _on_airlock_deck={on_deck} _player_deck={deck} is_zero_g_drift={zg} y={pos[1]:.3f} pos=({pos[0]:.2f},{pos[1]:.2f},{pos[2]:.2f})")
    return {"belted": belted, "on_deck": on_deck, "deck": deck, "zg": zg, "pos": pos, "stage": stage, "mode": mode}


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S13.1 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        # Click NEW GAME (26, 84, 908, 72) — if first click only expands, click again
        menu_panel = "MissionSelect/MissionSelectPanel"
        p_exp = panel_btn_pt(mcp, menu_panel, 26, 84, 908, 72)
        inject_lmb_click(mcp, p_exp[0], p_exp[1])
        step_frames(mcp, 4)
        if get_prop(mcp, ".", "active_mode") == "mission_select":
            p_ng = panel_btn_pt(mcp, menu_panel, 26, 84, 908, 72)
            inject_lmb_click(mcp, p_ng[0], p_ng[1])
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 12.0, "NEW GAME -> surface")
        st_enter = log_state(mcp, "after_new_game")

        # Wait for real wake sequence to reach _wake_ready_for_click == True, then click to take control
        poll_until(lambda: bool(get_prop(mcp, "SurfaceScene", "_wake_ready_for_click")), 12.0, "wake_ready_for_click")
        inject_lmb_click(mcp, 640.0, 360.0)
        poll_until(lambda: not bool(get_prop(mcp, "SurfaceScene", "_wake_active")), 5.0, "wake_completed")
        step_frames(mcp, 3)
        st_wake = log_state(mcp, "after_wake_click")

        # Check UNBUCKLE chip and click by on-screen UV
        pt_unb = chip_screen_pt(mcp, "unbuckle_seatbelt")
        step("S13.2 unbuckle_chip_visible", pt_unb is not None, f"pt={pt_unb}")
        if pt_unb is None:
            raise RuntimeError("UNBUCKLE chip not visible")
        inject_lmb_click(mcp, pt_unb[0], pt_unb[1])
        poll_until(lambda: not bool(get_prop(mcp, "SurfaceScene", "_is_belted")), 5.0, "unbuckled")
        time.sleep(0.9)  # observe push-off impulse & hover with zero input
        st_unb = log_state(mcp, "after_unbuckle")
        save_shot(mcp, "01_unbuckled_hover.png")
        step("S13.2b unbuckle_pushoff_hover",
             st_unb["zg"] and st_unb["pos"][1] > 41.22,
             f"y={st_unb['pos'][1]:.3f} (>41.22m from 41.15m)")

        # Hold RISE chip
        pt_rise = chip_screen_pt(mcp, "drift_rise")
        step("S13.3 rise_chip_visible", pt_rise is not None, f"pt={pt_rise}")
        if pt_rise is not None:
            inject(mcp, {"kind": "mouse_motion", "position": v2(pt_rise[0], pt_rise[1]), "relative": v2(0, 0), "button_mask": 0})
            step_frames(mcp, 1)
            inject(mcp, {"kind": "mouse_button", "button": 1, "pressed": True, "position": v2(pt_rise[0], pt_rise[1]), "button_mask": 1})
            time.sleep(1.2)
            inject(mcp, {"kind": "mouse_button", "button": 1, "pressed": False, "position": v2(pt_rise[0], pt_rise[1]), "button_mask": 0})
            step_frames(mcp, 3)
        st_rise = log_state(mcp, "after_rise")
        save_shot(mcp, "02_mid_drift.png")

        # Let RISE momentum settle briefly, then look forward-right-down across cabin and click the floor -> 3D drift moves toward floor
        time.sleep(0.5)
        st_pre_floor = log_state(mcp, "before_floor_click")
        inject_rmb_drag(mcp, 640, 360, 720, 450, steps=8)
        step_frames(mcp, 2)
        floor_pt = [640.0, 380.0]
        inject_lmb_click(mcp, floor_pt[0], floor_pt[1])
        step_frames(mcp, 2)
        logs = [e.get("message", "") for e in extract_json(mcp.call("runtime_get_log", {"since_seq": 0})).get("entries", [])[-15:]]
        print("[S13_FLOOR_LOGS]", logs)
        print(f"[S13_FLOOR_CLICK] floor_pt={floor_pt} _click_move_active={get_prop(mcp, 'SurfaceScene', '_click_move_active')} target={get_prop(mcp, 'SurfaceScene', '_click_move_target')}")
        time.sleep(2.2)
        st_floor = log_state(mcp, "after_floor_click")

        dy_rise = st_rise["pos"][1] - st_unb["pos"][1]
        dy_floor = st_floor["pos"][1] - st_pre_floor["pos"][1]
        dxz_floor = math.hypot(st_floor["pos"][0] - st_pre_floor["pos"][0], st_floor["pos"][2] - st_pre_floor["pos"][2])
        step("S13.4 human_float_verified",
             st_unb["zg"] and (not st_floor["belted"]) and (dy_rise > 0.35) and (dy_floor < -0.10) and (dxz_floor > 0.15),
             f"zg={st_unb['zg']}, belted={st_floor['belted']}, dy_rise={dy_rise:.3f}m, floor_3d=(dxz={dxz_floor:.3f}m, dy={dy_floor:.3f}m)")

        # Part 2 proof: sink/land or descend first, then centre floor hatch and click it -> transit fires, RISE does NOT trigger
        call_m(mcp, "SurfaceScene", "begin_cabin_descent", [])
        poll_until(lambda: int(get_prop(mcp, "SurfaceScene", "_flight_stage")) == 0 and bool(get_prop(mcp, "SurfaceScene", "_is_belted")), 45.0, "touchdown")
        pt_unb2 = chip_screen_pt(mcp, "unbuckle_seatbelt")
        inject_lmb_click(mcp, pt_unb2[0], pt_unb2[1])
        poll_until(lambda: not bool(get_prop(mcp, "SurfaceScene", "_is_belted")), 5.0, "unbuckled_landed")
        cam_path = "MenuXROrigin/MenuXRCamera"
        hatch_pos = get_prop(mcp, "SurfaceScene/HlsShipRoot/FloatFloorHatchTransit", "global_position")
        for _ in range(14):
            behind = call_m(mcp, cam_path, "is_position_behind", [hatch_pos])
            hs = parse_vec(call_m(mcp, cam_path, "unproject_position", [hatch_pos]))
            if not behind and 540 <= hs[0] <= 700 and 240 <= hs[1] <= 420:
                break
            if behind:
                inject_rmb_drag(mcp, 640, 360, 420, 360, steps=10)
            else:
                dx = max(-180, min(180, (hs[0] - 620) * 0.45))
                dy = max(-140, min(140, (hs[1] - 330) * 0.45))
                inject_rmb_drag(mcp, 640, 360, 640 + dx, 360 + dy, steps=10)
            step_frames(mcp, 2)
        hs = parse_vec(call_m(mcp, cam_path, "unproject_position", [hatch_pos]))
        print(f"[S13_HATCH_CLICK] hs={hs} player_pos={get_prop(mcp, 'SurfaceScene', 'player_pos')}")
        inject_lmb_click(mcp, hs[0], hs[1])
        poll_until(lambda: int(get_prop(mcp, "SurfaceScene", "_player_deck")) == 1, 10.0, "deck 1 via hatch click")
        held_btn = str(get_prop(mcp, "SurfaceScene", "_hud_drive_held"))
        step("S13.5 hatch_click_beats_rise",
             int(get_prop(mcp, "SurfaceScene", "_player_deck")) == 1 and held_btn != "drift_rise",
             f"deck={get_prop(mcp, 'SurfaceScene', '_player_deck')}, _hud_drive_held={held_btn!r}")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    main()

import base64
import os
import sys
import time

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject, inject_key,
    parse_vec, poll_until, set_prop, step, step_frames, v2, v3,
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.26.0"
KEY_4 = 52


def save_shot(mcp, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(OUT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))
            return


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


def hold_jet_chip(mcp, sec, shot_after_s=None, shot_name=None):
    pt = chip_screen_pt(mcp, "jetpack")
    if pt is None:
        raise RuntimeError("JET chip not visible")
    inject(mcp, {"kind": "mouse_motion", "position": v2(pt[0], pt[1]), "relative": v2(0, 0), "button_mask": 0})
    step_frames(mcp, 1)
    inject(mcp, {"kind": "mouse_button", "button": 1, "pressed": True, "position": v2(pt[0], pt[1]), "button_mask": 1})
    if shot_after_s is not None and shot_name is not None and shot_after_s < sec:
        time.sleep(shot_after_s)
        save_shot(mcp, shot_name)
        time.sleep(sec - shot_after_s)
    else:
        time.sleep(sec)
    inject(mcp, {"kind": "mouse_button", "button": 1, "pressed": False, "position": v2(pt[0], pt[1]), "button_mask": 0})
    step_frames(mcp, 2)


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S14.0 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        # Stage to surface on foot (clear of airlock refill radius: z=18.0)
        inject_key(mcp, KEY_4)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface")
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        ty = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [0.0, 18.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty, 18.0))
        call_m(mcp, "SurfaceScene", "_refresh_hud", [True])
        step_frames(mcp, 4)

        # (1) Hold JET by chip -> rises >= 3 m, propellant decreases
        p0 = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        prop0 = float(get_prop(mcp, "SurfaceScene", "jetpack_propellant"))
        hold_jet_chip(mcp, 1.2, shot_after_s=0.45, shot_name="01_jetpack_midflight_plume.png")
        poll_until(lambda: parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[1] - p0[1] >= 3.2, 5.0, "rise >= 3m")
        p1 = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        prop1 = float(get_prop(mcp, "SurfaceScene", "jetpack_propellant"))
        dy1 = p1[1] - p0[1]
        step("S14.1 jet_chip_rise_and_burn",
             dy1 >= 3.0 and prop1 < prop0,
             f"dy=+{dy1:.2f}m, prop {prop0:.1f}->{prop1:.1f}")

        # (2) Displaced flight + pulse JET to brake for soft landing (<= 2.5 m/s), player remains at landing site
        inject(mcp, {"kind": "key", "keycode": 87, "pressed": True})
        time.sleep(0.8)
        inject(mcp, {"kind": "key", "keycode": 87, "pressed": False})
        poll_until(lambda: float(get_prop(mcp, "SurfaceScene", "_hop_vel_y")) < -2.0 and parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[1] - float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[0], parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[2]])) < 3.5, 10.0, "approach ground for braking")
        hold_jet_chip(mcp, 0.55)
        poll_until(lambda: not bool(get_prop(mcp, "SurfaceScene", "_airborne")), 12.0, "soft landing")
        on_deck2 = bool(get_prop(mcp, "SurfaceScene", "_on_airlock_deck"))
        p_land = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        disp_m = ((p_land[0] - p0[0]) ** 2 + (p_land[2] - p0[2]) ** 2) ** 0.5
        os.makedirs(r"C:\Users\senti\shackleton-2028\evidence\0.31.4", exist_ok=True)
        scr_soft = mcp.call("runtime_screenshot", {})
        for item in scr_soft.get("content", []):
            if item.get("type") == "image":
                with open(r"C:\Users\senti\shackleton-2028\evidence\0.31.4\01_soft_landing_site.png", "wb") as f:
                    f.write(base64.b64decode(item["data"]))
        step("S14.2 soft_landing_no_respawn",
             (not on_deck2) and disp_m >= 1.0,
             f"_airborne=False, _on_airlock_deck={on_deck2}, disp={disp_m:.2f}m, pos={p_land}")

        # (3) Burn until < 30 -> strip slot 4 reads PROP with amber state
        set_prop(mcp, "SurfaceScene", "jetpack_propellant", 29.8)
        hold_jet_chip(mcp, 0.75)
        poll_until(lambda: not bool(get_prop(mcp, "SurfaceScene", "_airborne")), 12.0, "land after amber burn")
        call_m(mcp, "SurfaceScene", "_refresh_hud", [True])
        step_frames(mcp, 3)
        prop3 = float(get_prop(mcp, "SurfaceScene", "jetpack_propellant"))
        strip_path = "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/StatusStrip"
        ctx4_col = call_m(mcp, strip_path, "bar_color", ["ctx4"])
        # Amber is Color(1.0, 0.706, 0.33)
        is_amber = float(ctx4_col.get("r", 0)) > 0.9 and 0.55 < float(ctx4_col.get("g", 0)) < 0.85
        save_shot(mcp, "02_prop_amber_strip.png")
        step("S14.3 prop_under_30_amber",
             prop3 < 30.0 and is_amber,
             f"prop={prop3:.2f}, ctx4_col={ctx4_col}")

        # (4) Park within 6 m of airlock exterior (0, ty, 5.4) -> propellant ticks up
        prop_pre = float(get_prop(mcp, "SurfaceScene", "jetpack_propellant"))
        ty_air = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [0.0, 5.4]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty_air, 5.4))
        time.sleep(0.8)
        prop_post = float(get_prop(mcp, "SurfaceScene", "jetpack_propellant"))
        step("S14.4 refill_near_airlock",
             prop_post > prop_pre + 5.0,
             f"prop {prop_pre:.1f}->{prop_post:.1f}")

        # (5) Move clear, rise ~25 m, cut thrust, fall -> crash -> respawned at airlock with propellant 100
        set_prop(mcp, "SurfaceScene", "jetpack_propellant", 100.0)
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty, 18.0))
        call_m(mcp, "SurfaceScene", "_refresh_hud", [True])
        step_frames(mcp, 3)
        p_start = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        hold_jet_chip(mcp, 4.2)
        p_peak = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        agl_peak = p_peak[1] - p_start[1]
        poll_until(lambda: bool(get_prop(mcp, "SurfaceScene", "_on_airlock_deck")), 15.0, "crash respawn at airlock")
        prop_resp = float(get_prop(mcp, "SurfaceScene", "jetpack_propellant"))
        deck_resp = int(get_prop(mcp, "SurfaceScene", "_player_deck"))
        pill_txt = str(call_m(mcp, "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/PromptPill", "verb_text", []) or "")
        step("S14.5 high_fall_crash_respawn",
             agl_peak >= 18.0 and deck_resp == 2 and prop_resp == 100.0 and "CRASH LANDING" in pill_txt,
             f"agl_peak={agl_peak:.2f}m, deck={deck_resp}, prop={prop_resp:.1f}, pill={pill_txt!r}")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    main()

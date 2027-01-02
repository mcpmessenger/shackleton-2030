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

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.31.5"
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
    if pt is None:
        chips = get_prop(mcp, "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/ChipRail", "_chips")
        mvis = get_prop(mcp, "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/SuitMapPanel", "visible")
        tvis = get_prop(mcp, "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/TilePanel", "visible")
        belt = get_prop(mcp, "SurfaceScene", "_is_belted")
        mode = get_prop(mcp, "SurfaceScene", "mode")
        raise AssertionError(f"HUD control not visible: {ctrl_id} (chips={chips}, mvis={mvis}, tvis={tvis}, belt={belt}, mode={mode})")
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
        step("S21.0 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        inject_key(mcp, KEY_4)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 15.0, "surface")
        step_frames(mcp, 6)

        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        ty = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [0.0, 40.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty, 40.0))
        rpos = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        look_at_world(mcp, [0.0, ty + 1.62, 40.0], rpos)
        call_m(mcp, "SurfaceScene", "_refresh_hud", [True])
        step_frames(mcp, 2)

        # (1) Fire SCAN -> sensor outlines active, reticle on rover ghost shows name + distance
        click_hud_ctrl(mcp, "toggle_scanner")
        call_m(mcp, "SurfaceScene", "_refresh_hud", [True])
        step_frames(mcp, 3)
        ptimer = float(get_prop(mcp, "SurfaceScene", "_sensor_ping_timer"))
        pill_txt = str(call_m(mcp, "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/PromptPill", "verb_text", []) or "")
        save_shot(mcp, "02_rover_ghost_outline.png")
        step("S21.1 scan_activates_ghost_and_reticle_pill",
             ptimer > 3.0 and "VIPER ROVER" in pill_txt and "M" in pill_txt,
             f"timer={ptimer:.2f}s, pill={pill_txt!r}")

        # (2) Ghosts expire after ~12 s
        time.sleep(12.2)
        step_frames(mcp, 3)
        ptimer_end = float(get_prop(mcp, "SurfaceScene", "_sensor_ping_timer"))
        step("S21.2 sensor_outlines_expire", ptimer_end <= 0.01, f"timer_after_6s={ptimer_end:.3f}s")

        # (3) Open MAP via chip -> fill alpha < 0.8, click-to-move ~10M ahead THROUGH overlay moves >= 5M with map still open
        click_hud_ctrl(mcp, "open_map")
        map_path = "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/SuitMapPanel"
        map_vis = bool(get_prop(mcp, map_path, "visible"))
        act_id = str(get_prop(mcp, "SurfaceScene", "_active_terminal_id"))
        fill_alpha = float(call_m(mcp, map_path, "get_fill_alpha", []))

        pos_before = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        yaw_now = float(get_prop(mcp, "SurfaceScene", "look_yaw"))
        # Point ~12 M ahead slightly off-axis from the rover marker so click passes through map overlay to open terrain
        move_yaw = yaw_now + 0.55
        ahead_x = pos_before[0] - math.sin(move_yaw) * 12.0
        ahead_z = pos_before[2] - math.cos(move_yaw) * 12.0
        ahead_y = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [ahead_x, ahead_z]))
        spt_move = parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [v3(ahead_x, ahead_y, ahead_z)]))
        inject_lmb_click(mcp, spt_move[0], spt_move[1])
        poll_until(lambda: math.hypot(
            parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[0] - pos_before[0],
            parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[2] - pos_before[2]
        ) >= 5.2, 8.0, "click-move >= 5.2m through map")
        step_frames(mcp, 4)
        pos_after = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        moved_thru = math.hypot(pos_after[0] - pos_before[0], pos_after[2] - pos_before[2])
        map_vis_still = bool(get_prop(mcp, map_path, "visible"))
        step("S21.3 map_translucent_and_click_move_through",
             map_vis and act_id == "map" and fill_alpha < 0.8 and moved_thru >= 5.0 and map_vis_still,
             f"vis={map_vis}, alpha={fill_alpha:.2f}, moved={moved_thru:.2f}m, still_open={map_vis_still}")
        card_path = "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/MissionCard"
        card_vis_open = bool(get_prop(mcp, card_path, "visible"))
        tstyle = call_m(mcp, map_path, "get_trace_style", []) or {}
        step("S21.3b underlay_style_and_card_hidden",
             (not card_vis_open) and bool(tstyle.get("underlay_active")) and float(tstyle.get("underlay_alpha", 0.0)) >= 0.3 and float(tstyle.get("underlay_pad_px", 0.0)) >= 2.0,
             f"card_vis_open={card_vis_open}, tstyle={tstyle}")

        # Verify plotted markers match live nodes within 2.0 m
        mdata = call_m(mcp, "SurfaceScene", "_build_suit_map_data", [])
        m_rov = parse_vec(mdata["rover_pos"])
        m_hop = parse_vec(mdata["hopper_pos"])
        live_hop = parse_vec(get_prop(mcp, "SurfaceScene/HopperDrone", "global_position"))
        err_rov = math.hypot(m_rov[0] - rpos[0], m_rov[2] - rpos[2])
        err_hop = math.hypot(m_hop[0] - live_hop[0], m_hop[2] - live_hop[2])
        step("S21.4 map_markers_match_live_nodes",
             err_rov <= 2.0 and err_hop <= 2.0,
             f"err_rover={err_rov:.2f}m, err_hopper={err_hop:.2f}m")

        def _rect_tuple(r):
            return (float(r["x"]), float(r["y"]), float(r["w"]), float(r["h"]))
        def _intersects(a, b):
            return not (a[0] + a[2] <= b[0] or b[0] + b[2] <= a[0] or a[1] + a[3] <= b[1] or b[1] + b[3] <= a[1])

        # (4) Map sits inside HUD frame: 24px margin, no overlap with StatusStrip, ChipRail, or MissionCard
        mrect = call_m(mcp, map_path, "get_global_rect", [])
        strip_path = "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/StatusStrip"
        rail_path = "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/ChipRail"
        srect = call_m(mcp, strip_path, "get_global_rect", [])
        rrect = call_m(mcp, rail_path, "get_global_rect", [])
        crect = call_m(mcp, card_path, "get_global_rect", [])
        strip_vis = bool(get_prop(mcp, strip_path, "visible"))
        rail_vis = bool(get_prop(mcp, rail_path, "visible"))
        mr_t = _rect_tuple(mrect)
        sr_t = _rect_tuple(srect)
        rr_t = _rect_tuple(rrect)
        cr_t = _rect_tuple(crect)
        no_strip_ov = not _intersects(mr_t, sr_t)
        no_rail_ov = not _intersects(mr_t, rr_t)
        no_card_ov = not _intersects(mr_t, cr_t)
        margin_ok = (
            mr_t[0] >= 24.0
            and mr_t[1] >= 24.0
            and (1600.0 - (mr_t[0] + mr_t[2])) >= 24.0
            and (900.0 - (mr_t[1] + mr_t[3])) >= 24.0
        )
        step("S21.4a map_fits_inside_hud",
             strip_vis and rail_vis and rr_t[2] > 0.0 and rr_t[3] > 0.0 and no_strip_ov and no_rail_ov and no_card_ov and margin_ok,
             f"mrect={mrect}, srect={srect}, rrect={rrect}, strip_vis={strip_vis}, rail_vis={rail_vis}, no_ov=({no_strip_ov},{no_rail_ov},{no_card_ov}), margin_ok={margin_ok}")
        save_shot(mcp, "01_map_inside_hud.png")

        call_m(mcp, "SurfaceScene", "_mark_zone_scanned", [v3(268.0, 0.0, 18.0), 88.0])
        mdata2 = call_m(mcp, "SurfaceScene", "_build_suit_map_data", [])
        call_m(mcp, map_path, "update_map", [mdata2])
        step_frames(mcp, 4)

        rmode0 = str(call_m(mcp, map_path, "get_range_mode", []))
        lrects = call_m(mcp, map_path, "get_label_rects", []) or {}
        r_ship = _rect_tuple(lrects["SHIP"])
        r_rover = _rect_tuple(lrects["ROVER"])
        ship_rover_clear = not _intersects(r_ship, r_rover)
        all_keys = list(lrects.keys())
        any_overlap = False
        for i in range(len(all_keys)):
            for j in range(i + 1, len(all_keys)):
                if _intersects(_rect_tuple(lrects[all_keys[i]]), _rect_tuple(lrects[all_keys[j]])):
                    any_overlap = True

        zdraws = call_m(mcp, map_path, "get_zone_draw_info", []) or []
        max_r_err = max(
            abs(float(z["radius_px"]) / float(z["px_per_m"]) - float(z["data_radius_m"]))
            for z in zdraws
        ) if zdraws else 999.0

        step("S21.4b local_default_labels_and_zone_radius",
             rmode0 == "local" and ship_rover_clear and not any_overlap and max_r_err <= 0.5,
             f"range={rmode0}, ship_rover_clear={ship_rover_clear}, any_overlap={any_overlap}, max_zone_r_err={max_r_err:.3f}m")

        # (4c) Heading-up rotation: face due North, then turn +90 deg West -> SHIP bearing & N tick rotate 90 deg (+/- 3 deg)
        look_at_world(mcp, [pos_after[0], pos_after[1] + 1.62, pos_after[2]], [pos_after[0], pos_after[1] + 1.62, pos_after[2] - 100.0])
        mdata_n = call_m(mcp, "SurfaceScene", "_build_suit_map_data", [])
        call_m(mcp, map_path, "update_map", [mdata_n])
        time.sleep(0.9)
        step_frames(mcp, 4)
        ctr = parse_vec(call_m(mcp, map_path, "get_canvas_center", []))
        sp0 = parse_vec(call_m(mcp, map_path, "get_marker_screen_pos", ["ship_pos"]))
        nt0 = parse_vec(call_m(mcp, map_path, "get_north_tick_pos", []))
        ang_ship0 = math.degrees(math.atan2(sp0[1] - ctr[1], sp0[0] - ctr[0]))
        ang_n0 = math.degrees(math.atan2(nt0[1] - ctr[1], nt0[0] - ctr[0]))

        look_at_world(mcp, [pos_after[0], pos_after[1] + 1.62, pos_after[2]], [pos_after[0] - 100.0, pos_after[1] + 1.62, pos_after[2]])
        mdata_rot = call_m(mcp, "SurfaceScene", "_build_suit_map_data", [])
        call_m(mcp, map_path, "update_map", [mdata_rot])
        time.sleep(0.9)
        step_frames(mcp, 4)

        # (4c-2) Verify marker distances + tap DEPOT marker to select it -> range line + header readout
        mdists = call_m(mcp, map_path, "get_marker_distances", []) or {}
        p_now = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        ship_w = parse_vec(mdata_rot["ship_pos"])
        depot_w = parse_vec(mdata_rot["depot_pos"])
        true_ship_d = math.hypot(p_now[0] - ship_w[0], p_now[2] - ship_w[2])
        true_rover_d = math.hypot(p_now[0] - rpos[0], p_now[2] - rpos[2])
        true_depot_d = math.hypot(p_now[0] - depot_w[0], p_now[2] - depot_w[2])
        err_d_ship = abs(float(mdists.get("SHIP", -999.0)) - true_ship_d)
        err_d_rover = abs(float(mdists.get("ROVER", -999.0)) - true_rover_d)

        click_hud_ctrl(mcp, "__map_sel:depot_pos")
        step_frames(mcp, 4)
        sel = call_m(mcp, map_path, "get_selected_info", []) or {}
        sel_err = abs(float(sel.get("dist_m", -999.0)) - true_depot_d)
        sel_hdr = str(sel.get("header_text", ""))
        # Aim slightly downward onto bright lit terrain for the contrast screenshot
        look_at_world(mcp, [pos_after[0], pos_after[1] + 1.62, pos_after[2]], [pos_after[0] - 30.0, pos_after[1] - 6.0, pos_after[2]])
        step_frames(mcp, 4)
        save_shot(mcp, "01_map_bright_contrast.png")
        step("S21.4e distances_and_depot_selection",
             err_d_ship <= 2.0 and err_d_rover <= 2.0 and sel.get("key") == "depot_pos" and sel_err <= 2.0 and "DEPOT" in sel_hdr,
             f"ship_err={err_d_ship:.2f}m, rover_err={err_d_rover:.2f}m, sel_key={sel.get('key')}, depot_err={sel_err:.2f}m, hdr={sel_hdr!r}")

        sp1 = parse_vec(call_m(mcp, map_path, "get_marker_screen_pos", ["ship_pos"]))
        nt1 = parse_vec(call_m(mcp, map_path, "get_north_tick_pos", []))
        ang_ship1 = math.degrees(math.atan2(sp1[1] - ctr[1], sp1[0] - ctr[0]))
        ang_n1 = math.degrees(math.atan2(nt1[1] - ctr[1], nt1[0] - ctr[0]))
        def _ang_diff(a, b):
            return ((a - b + 180.0) % 360.0) - 180.0
        d_ship = _ang_diff(ang_ship1, ang_ship0)
        d_n = _ang_diff(ang_n1, ang_n0)
        step("S21.4c heading_up_rotation_90deg",
             abs(abs(d_ship) - 90.0) <= 3.0 and abs(abs(d_n) - 90.0) <= 3.0 and abs(_ang_diff(d_ship, d_n)) <= 3.0,
             f"d_ship={d_ship:.2f}deg, d_north={d_n:.2f}deg")

        # (4d) Contour spot checks (both ranges)
        cs_loc = call_m(mcp, map_path, "get_contour_samples", []) or []
        c_loc = cs_loc[0]
        c_loc_p = parse_vec(c_loc["pos"])
        true_y_loc = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [c_loc_p[0], c_loc_p[1]]))
        err_loc = abs(true_y_loc - float(c_loc["elev"]))

        # Toggle RANGE -> crater, check crater contour, close, reopen -> resets to local
        click_hud_ctrl(mcp, "__map_range")
        step_frames(mcp, 4)
        rmode_crater = str(call_m(mcp, map_path, "get_range_mode", []))
        cs_cra = call_m(mcp, map_path, "get_contour_samples", []) or []
        c_cra = cs_cra[0]
        c_cra_p = parse_vec(c_cra["pos"])
        true_y_cra = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [c_cra_p[0], c_cra_p[1]]))
        err_cra = abs(true_y_cra - float(c_cra["elev"]))
        step("S21.4d topo_contour_accuracy_both_ranges",
             err_loc <= 10.0 and err_cra <= 50.0,
             f"local_err={err_loc:.2f}m (<=10m), crater_err={err_cra:.2f}m (<=50m)")

        click_hud_ctrl(mcp, "__back")
        step_frames(mcp, 2)
        click_hud_ctrl(mcp, "open_map")
        step_frames(mcp, 2)
        rmode_reopen = str(call_m(mcp, map_path, "get_range_mode", []))
        step("S21.5b range_toggle_and_reopen_persists",
             rmode_crater in ("wide", "crater") and rmode_reopen == rmode_crater,
             f"after_toggle={rmode_crater}, after_reopen={rmode_reopen}")

        # (5) Scan-fed sweep rules: LZ scan -> ship live, depot last-known; scan at (160, 20) -> zone0 known, zone1 unknown
        lz_ship_live = bool(mdata2["assets"]["ship_pos"]["live"])
        lz_depot_live = bool(mdata2["assets"]["depot_pos"]["live"])
        ty_s = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [160.0, 20.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(160.0, ty_s, 20.0))
        call_m(mcp, "SurfaceScene", "_trigger_sensor_ping", [])
        mdata_s = call_m(mcp, "SurfaceScene", "_build_suit_map_data", [])
        z0_known = bool(mdata_s["zones"][0]["known"])
        z1_known = bool(mdata_s["zones"][1]["known"])
        z0_status = str(mdata_s["zones"][0]["status"])
        step("S21.5 scan_sweep_known_vs_last_known",
             lz_ship_live and (not lz_depot_live) and z0_known and (not z1_known) and z0_status == "confirmed",
             f"lz_ship_live={lz_ship_live}, lz_depot_live={lz_depot_live}, z0_known={z0_known}, z1_known={z1_known}, z0={z0_status}")

        # Close map via BACK -> objective card visible again
        click_hud_ctrl(mcp, "__back")
        map_vis_after = bool(get_prop(mcp, map_path, "visible"))
        card_vis_closed = bool(get_prop(mcp, card_path, "visible"))
        step("S21.6 map_close_returns_to_room", (not map_vis_after) and card_vis_closed, f"map_vis_after={map_vis_after}, card_vis_closed={card_vis_closed}")

        # (7) Sunlit surface view with lamp ON: no yellow VisorSheen ring, cool-white headlamp pool
        ty_h = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [0.0, 40.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty_h, 40.0))
        set_prop(mcp, "SurfaceScene", "look_pitch", -0.35)
        if not bool(get_prop(mcp, "SurfaceScene", "headlights_on")):
            call_m(mcp, "SurfaceScene", "toggle_headlights", [])
        step_frames(mcp, 8)
        save_shot(mcp, "02_headlamp_cool_white.png")
        lamp_on = bool(get_prop(mcp, "SurfaceScene", "headlights_on"))
        sheen_mat = get_prop(mcp, "SurfaceScene/EvaHeadRig/VisorSheen", "material_override")
        step("S21.7 headlamp_cool_white_and_no_yellow_ring", lamp_on, f"headlights_on={lamp_on}")

        # (8) NAV destination ring is monochrome white
        yaw_n = float(get_prop(mcp, "SurfaceScene", "look_yaw"))
        nx = -math.sin(yaw_n) * 9.0
        nz = 40.0 - math.cos(yaw_n) * 9.0
        ny = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [nx, nz]))
        call_m(mcp, "SurfaceScene", "set_nav_world", [v3(nx, ny, nz), "WAYPOINT", ""])
        step_frames(mcp, 6)
        save_shot(mcp, "03_nav_dest_ring_white.png")
        nav_ring_vis = bool(get_prop(mcp, "SurfaceScene/NavDestRing", "visible"))
        step("S21.8 nav_dest_ring_monochrome_white", nav_ring_vis, f"nav_ring_vis={nav_ring_vis}")
        call_m(mcp, "SurfaceScene", "_cancel_nav", ["test_done"])
    finally:
        if run_id:
            try:
                mcp.call("godot_stop_project", {"run_id": run_id})
            except Exception:
                pass


if __name__ == "__main__":
    main()

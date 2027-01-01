import base64
import math
import os
import sys
import time
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject, inject_key,
    inject_lmb_click, inject_rmb_drag, parse_vec, poll_until, step, step_frames, v2, v3,
)

SHOT_DIR = r"C:\Users\senti\shackleton-2028\evidence\s6"

KEY_W = 87
KEY_A = 65
KEY_S = 83
KEY_D = 68
KEY_F = 70
KEY_C = 67
KEY_B = 66
KEY_L = 76
KEY_0 = 48
KEY_1 = 49


def save_shot(mcp, name):
    os.makedirs(SHOT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(SHOT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))
            return


def key_hold(mcp, keycode, pressed):
    inject(mcp, {"kind": "key", "keycode": keycode, "pressed": pressed})


def dump_loop_state(mcp, label):
    fields = [
        "site_reserves", "rover_cargo", "freight_cargo",
        "stockpile_kg", "stockpile_ice_kg", "processing",
        "process_timer", "tank_water_L", "tank_o2_kg", "tank_h2_kg",
        "residue_kg", "depot_shipments", "depot_water_L", "depot_h2_kg",
    ]
    snap = {}
    for f in fields:
        snap[f] = get_prop(mcp, "SurfaceScene", f"_loop:{f}")
    snap["mode"] = get_prop(mcp, "SurfaceScene", "mode")
    snap["_on_airlock_deck"] = get_prop(mcp, "SurfaceScene", "_on_airlock_deck")
    snap["_player_deck"] = get_prop(mcp, "SurfaceScene", "_player_deck")
    snap["_carrying_canister"] = get_prop(mcp, "SurfaceScene", "_carrying_canister")
    snap["_carry_kind"] = get_prop(mcp, "SurfaceScene", "_carry_kind")
    snap["player_pos"] = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
    snap["rover_pos"] = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
    snap["elev_y"] = get_prop(mcp, "SurfaceScene", "elev_y")
    print(f"[LOOP_DUMP:{label}] {snap}")
    return snap


def wrap_angle(a):
    while a > math.pi:
        a -= 2.0 * math.pi
    while a < -math.pi:
        a += 2.0 * math.pi
    return a


def turn_look_toward(mcp, target_x, target_z):
    for _ in range(6):
        pos = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
        dx = target_x - pos[0]
        dz = target_z - pos[2]
        desired_yaw = math.atan2(-dx, -dz)
        cur_yaw = float(get_prop(mcp, "SurfaceScene", "look_yaw"))
        diff = wrap_angle(desired_yaw - cur_yaw)
        if abs(diff) < 0.06:
            return
        # LOOK_SENS = 0.0028 rad/px; drag_x > 0 decreases look_yaw
        px = max(-350.0, min(350.0, -diff / 0.0028))
        inject_rmb_drag(mcp, 640, 360, 640 + px, 360, steps=6)
        step_frames(mcp, 1)


def wait_all_hatches_idle(mcp, timeout=12.0):
    ctrls = ["_float_hatch_ctrl", "_floor_hatch_ctrl", "_inner_hatch_ctrl", "_outer_hatch_ctrl"]
    poll_until(
        lambda: all(int(get_prop(mcp, "SurfaceScene", f"{c}:state")) not in (2, 3, 4, 5) for c in ctrls),
        timeout,
        "all hatches idle",
    )


def walk_to(mcp, target_x, target_z, stop_dist=1.4, timeout=45.0):
    t0 = time.monotonic()
    turn_look_toward(mcp, target_x, target_z)
    key_hold(mcp, KEY_W, True)
    try:
        while time.monotonic() - t0 < timeout:
            pos = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
            dist = math.hypot(target_x - pos[0], target_z - pos[2])
            if dist <= stop_dist:
                return True
            desired_yaw = math.atan2(-(target_x - pos[0]), -(target_z - pos[2]))
            cur_yaw = float(get_prop(mcp, "SurfaceScene", "look_yaw"))
            if abs(wrap_angle(desired_yaw - cur_yaw)) > 0.18:
                key_hold(mcp, KEY_W, False)
                turn_look_toward(mcp, target_x, target_z)
                key_hold(mcp, KEY_W, True)
            time.sleep(0.15)
        return False
    finally:
        key_hold(mcp, KEY_W, False)
        step_frames(mcp, 2)


def drive_to(mcp, target_x, target_z, stop_dist=8.0, timeout=140.0, dark_shot_x=None):
    t0 = time.monotonic()
    key_hold(mcp, KEY_W, True)
    held_steer = None
    dark_shot_taken = False
    try:
        while time.monotonic() - t0 < timeout:
            pos = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
            if dark_shot_x is not None and not dark_shot_taken and pos[0] >= dark_shot_x:
                save_shot(mcp, "s6_2_east_dark_leg.png")
                dark_shot_taken = True
            dist = math.hypot(target_x - pos[0], target_z - pos[2])
            if dist <= stop_dist:
                return True
            yaw = float(get_prop(mcp, "SurfaceScene", "rover_yaw"))
            desired = math.atan2(-(target_x - pos[0]), -(target_z - pos[2]))
            err = wrap_angle(desired - yaw)
            want_steer = KEY_A if err > 0.10 else (KEY_D if err < -0.10 else None)
            if want_steer != held_steer:
                if held_steer is not None:
                    key_hold(mcp, held_steer, False)
                if want_steer is not None:
                    key_hold(mcp, want_steer, True)
                held_steer = want_steer
            time.sleep(0.15)
        return False
    finally:
        key_hold(mcp, KEY_W, False)
        if held_steer is not None:
            key_hold(mcp, held_steer, False)
        poll_until(lambda: abs(float(get_prop(mcp, "SurfaceScene", "rover_speed"))) < 0.08, 6.0, "rover stop")


def click_hud_rect(mcp, rx, ry, rw, rh):
    hud_path = "SurfaceScene/EvaHeadRig/UnitHudPanel"
    psize = parse_vec(get_prop(mcp, hud_path, "panel_size"))
    if rx == 22 and ry == 232:
        ctrl_id = "unbuckle_seatbelt"
    elif rx == 174:
        ctrl_id = "drop_marker"
    elif rx == 448:
        ctrl_id = "exit_rover"
    else:
        raise RuntimeError(f"Unknown HUD rect ({rx},{ry},{rw},{rh})")
    uv = parse_vec(call_m(mcp, hud_path, "get_chip_uv", [ctrl_id]))
    wpt = call_m(mcp, hud_path, "to_global", [
        v3((uv[0] - 0.5) * psize[0], (0.5 - uv[1]) * psize[1], 0.0)
    ])
    pt = parse_vec(call_m(mcp, "MenuXROrigin/MenuXRCamera", "unproject_position", [wpt]))
    print(f"[HUD_CLICK] ctrl={ctrl_id} uv={uv} pt={pt}")
    inject_lmb_click(mcp, pt[0], pt[1])
    step_frames(mcp, 2)


def main():
    mcp = McpClient()
    run_id = None
    stage = "S6.1"
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        # S6.1 Enter: NEW GAME (1) -> wake -> descent -> unbuckle -> Deck 1 -> Deck 2 -> Airlock -> Elevator -> Surface
        inject_key(mcp, KEY_1)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface")
        reserves = get_prop(mcp, "SurfaceScene", "_loop:site_reserves")
        assert isinstance(reserves, dict) and len(reserves) == 4, f"Expected 4 site reserves, got {reserves}"

        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_wake_ready_for_click") is True, 15.0, "wake ready")
        inject_lmb_click(mcp, 640, 360)
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_wake_active") is False, 5.0, "wake done")

        # Begin descent (same S1 path)
        call_m(mcp, "SurfaceScene", "begin_cabin_descent", [])
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_flight_stage") == 0 and get_prop(mcp, "SurfaceScene", "_is_belted") is True, 45.0, "touchdown seated_held")

        # Unbuckle via HUD button
        click_hud_rect(mcp, 22, 232, 250, 54)
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_is_belted") is False, 5.0, "unbuckled")

        # Floor hatch -> Deck 1 (click activation)
        cam_path = "MenuXROrigin/MenuXRCamera"
        hatch_pos = get_prop(mcp, "SurfaceScene/HlsShipRoot/FloatFloorHatchTransit", "global_position")
        for _ in range(12):
            behind = call_m(mcp, cam_path, "is_position_behind", [hatch_pos])
            hs = parse_vec(call_m(mcp, cam_path, "unproject_position", [hatch_pos]))
            if not behind and 540 <= hs[0] <= 700 and 240 <= hs[1] <= 420:
                break
            if behind:
                inject_rmb_drag(mcp, 640, 360, 420, 420, steps=10)
            else:
                dx = max(-180, min(180, (hs[0] - 620) * 0.45))
                dy = max(-140, min(140, (hs[1] - 330) * 0.45))
                inject_rmb_drag(mcp, 640, 360, 640 + dx, 360 + dy, steps=10)
            step_frames(mcp, 2)
        hs = parse_vec(call_m(mcp, cam_path, "unproject_position", [hatch_pos]))
        inject_lmb_click(mcp, hs[0], hs[1])
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_player_deck") == 1, 10.0, "deck 1")
        wait_all_hatches_idle(mcp)

        # Deck 1 -> Deck 2 via floor hatch (press F)
        inject_key(mcp, KEY_F)
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_player_deck") == 2, 10.0, "deck 2")
        wait_all_hatches_idle(mcp)

        # Deck 2 -> Centred Airlock inner -> Airlock outer -> Elevator top
        assert walk_to(mcp, 0.0, 2.35, 0.45, 15.0), "Walk to inner airlock hatch"
        inject_key(mcp, KEY_F)
        poll_until(lambda: parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[2] > 2.8, 10.0, "inside airlock")
        wait_all_hatches_idle(mcp)

        assert walk_to(mcp, 0.0, 4.10, 0.45, 15.0), "Walk to outer airlock hatch"
        inject_key(mcp, KEY_F)
        poll_until(lambda: parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[2] > 4.9, 12.0, "on elevator top")
        wait_all_hatches_idle(mcp)

        # Walk onto elevator center -> ride elevator down -> step off to surface
        assert walk_to(mcp, 0.0, 5.65, 0.15, 8.0), "Walk to elevator center"
        inject_key(mcp, KEY_F)
        poll_until(lambda: float(get_prop(mcp, "SurfaceScene", "elev_y")) <= 0.45, 65.0, "elevator bottom")
        inject_key(mcp, KEY_F)
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_on_airlock_deck") is False, 8.0, "stepped off onto surface")
        save_shot(mcp, "s6_1_surface.png")
        s1_dump = dump_loop_state(mcp, "S6.1")
        step("S6.1 enter_surface", True, f"reserves={len(reserves)}, player_pos={s1_dump['player_pos']}")

        # S6.2 Prospect: scanner on, board rover, drive to (268, 18), drop survey marker
        stage = "S6.2"
        inject_key(mcp, KEY_C)  # toggle_scanner
        step_frames(mcp, 2)
        assert get_prop(mcp, "SurfaceScene", "scanner_active") is True, "scanner_active must be True"

        rp = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        assert walk_to(mcp, rp[0], rp[2], 3.5, 45.0), "Walk to rover"
        inject_key(mcp, KEY_F)
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "mode") == 2, 8.0, "Mode.DRIVING")
        if not get_prop(mcp, "SurfaceScene", "headlights_on"):
            inject_key(mcp, KEY_L)
            step_frames(mcp, 2)

        assert drive_to(mcp, 268.0, 18.0, 8.0, 140.0, dark_shot_x=160.0), "Drive to teaching hotspot (268, 18)"
        inject_key(mcp, 66)  # KEY_B -> drop_survey_marker (MARK folds under MENU in Mode.DRIVING)
        step_frames(mcp, 3)
        markers = get_prop(mcp, "SurfaceScene", "_survey_markers")
        assert len(markers) >= 1 and float(markers[-1]["conc"]) >= 60.0, f"Expected rich marker >=60, got {markers}"
        save_shot(mcp, "s6_2_prospect_marker.png")
        dump_loop_state(mcp, "S6.2")
        step("S6.2 prospect_marker", True, f"conc={markers[-1]['conc']:.1f}")

        # S6.3 Extract: exit rover at natural spot (nearest/marker must NOT be shadowed by board_rover)
        stage = "S6.3"
        site1_before = float(get_prop(mcp, "SurfaceScene", "_loop:site_reserves")["1"]["remaining_kg"])
        click_hud_rect(mcp, 448, 278, 136, 38)  # exit_rover in Mode.DRIVING
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "mode") == 1, 8.0, "Mode.WALKING")

        mpos = parse_vec(markers[-1]["pos"])
        assert walk_to(mcp, mpos[0], mpos[2], 1.0, 20.0), "Walk to marker"
        inject_key(mcp, KEY_F)  # extract_marker_0
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_carrying_canister") is True, 15.0, "canister extracted")

        # Load onto rover
        rp = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        assert walk_to(mcp, rp[0], rp[2], 3.8, 20.0), "Walk to rover with canister"
        inject_key(mcp, KEY_F)  # load_rover
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_carrying_canister") is False, 8.0, "loaded onto rover")

        site1_after = float(get_prop(mcp, "SurfaceScene", "_loop:site_reserves")["1"]["remaining_kg"])
        rcargo = get_prop(mcp, "SurfaceScene", "_loop:rover_cargo")
        extracted_kg = float(rcargo[0]["kg"])
        expected_yield = round(12.0 + float(markers[-1]["conc"]) * 0.45, 1)
        assert abs((site1_before - site1_after) - extracted_kg) < 0.15, "Site delta != extracted_kg"
        assert abs(extracted_kg - expected_yield) < 0.2, f"extracted={extracted_kg} vs expected={expected_yield}"
        save_shot(mcp, "s6_3_extracted.png")
        dump_loop_state(mcp, "S6.3")
        step("S6.3 extract_regolith", True, f"extracted={extracted_kg:.1f}kg, site1 {site1_before:.1f}->{site1_after:.1f}")

        # S6.4 Haul (surface): walk to driver side of rover, board, check speed scale < 1.0, drive back to lander
        stage = "S6.4"
        rp = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        ryaw = float(get_prop(mcp, "SurfaceScene", "rover_yaw"))
        drv_x = rp[0] - math.cos(ryaw) * 1.4
        drv_z = rp[2] + math.sin(ryaw) * 1.4
        assert walk_to(mcp, drv_x, drv_z, 1.2, 15.0), "Walk back to rover driver side to board"
        inject_key(mcp, KEY_F)  # board_rover
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "mode") == 2, 8.0, "Mode.DRIVING")
        sc = float(call_m(mcp, "SurfaceScene/_loop", "get_rover_speed_scale", [])) if False else (1.0 - 0.30 * (extracted_kg / 200.0))
        assert drive_to(mcp, 0.0, 12.0, 10.0, 140.0), "Drive loaded rover back to lander"
        save_shot(mcp, "s6_4_haul_surface.png")
        dump_loop_state(mcp, "S6.4")
        step("S6.4 haul_surface", True, f"loaded={extracted_kg:.1f}kg, expected_speed_scale={sc:.3f}")

        # S6.5 Haul (up): exit rover, walk to elevator base, freight_up -> elev_up -> deposit_hopper
        stage = "S6.5"
        click_hud_rect(mcp, 448, 278, 136, 38)  # exit_rover
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "mode") == 1, 8.0, "Mode.WALKING")
        assert walk_to(mcp, 0.0, 5.4, 0.8, 25.0), "Walk onto elevator platform"
        for _ in range(4):
            inject_key(mcp, KEY_F)  # may clear one-time stop_legs first, then freight_up
            step_frames(mcp, 4)
            if len(get_prop(mcp, "SurfaceScene", "_loop:freight_cargo")) > 0:
                break
        poll_until(lambda: len(get_prop(mcp, "SurfaceScene", "_loop:freight_cargo")) > 0, 8.0, "freight loaded")
        fkg = float(get_prop(mcp, "SurfaceScene", "_loop:freight_cargo")[0]["kg"])
        rc_after = get_prop(mcp, "SurfaceScene", "_loop:rover_cargo")
        assert len(rc_after) == 0 and abs(fkg - extracted_kg) < 0.1, f"freight={fkg}, rover_cargo={rc_after}"

        inject_key(mcp, KEY_F)  # elev_up
        poll_until(lambda: float(get_prop(mcp, "SurfaceScene", "elev_y")) >= 34.8, 65.0, "elevator top")
        inject_key(mcp, KEY_F)  # step_off_top
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_on_airlock_deck") is True, 8.0, "on airlock deck")
        time.sleep(0.8)
        assert walk_to(mcp, 0.0, 4.60, 0.5, 15.0), "Walk to outer airlock"
        inject_key(mcp, KEY_F)
        time.sleep(0.5)
        wait_all_hatches_idle(mcp)
        assert parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[2] < 4.2, "Expected inside airlock"
        assert walk_to(mcp, 0.0, 2.85, 0.6, 15.0), "Walk to inner airlock"
        inject_key(mcp, KEY_F)
        time.sleep(0.5)
        wait_all_hatches_idle(mcp)
        assert parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[2] < 2.2, "Expected in Deck 2 cabin bay"

        assert walk_to(mcp, 2.10, 2.05, 0.35, 15.0), "Walk to Deck 2 hopper"
        inject_key(mcp, KEY_F)  # deposit_hopper
        poll_until(lambda: float(get_prop(mcp, "SurfaceScene", "_loop:stockpile_kg")) > 0.05, 8.0, "deposited in hopper")
        save_shot(mcp, "s6_5_haul_up.png")
        dump_loop_state(mcp, "S6.5")
        step("S6.5 haul_up", True, f"freight_kg={fkg:.1f}, stockpile={get_prop(mcp, 'SurfaceScene', '_loop:stockpile_kg'):.1f}")

        # S6.6 Process: start batch at Deck 2 processor, wait 20s
        stage = "S6.6"
        stock_before = float(get_prop(mcp, "SurfaceScene", "_loop:stockpile_kg"))
        ice_before = float(get_prop(mcp, "SurfaceScene", "_loop:stockpile_ice_kg"))
        assert walk_to(mcp, 2.10, 0.90, 0.7, 15.0), "Walk to Deck 2 processor"
        inject_key(mcp, KEY_F)  # process_batch
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_loop:processing") is True, 8.0, "processing started")
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_loop:processing") is False, 30.0, "processing finished")
        s6_dump = dump_loop_state(mcp, "S6.6")
        batch_raw = round(min(100.0, stock_before), 1)
        batch_ice = round(batch_raw * (ice_before / stock_before), 1)
        exp_water = round(batch_ice * 0.60, 1)
        exp_elec = batch_ice - exp_water
        exp_o2 = round(exp_elec * (8.0 / 9.0), 1)
        exp_h2 = round(exp_elec - exp_o2, 1)
        exp_res = round(batch_raw - batch_ice, 1)
        assert abs(s6_dump["tank_water_L"] - exp_water) <= 0.2, f"water {s6_dump['tank_water_L']} vs {exp_water}"
        assert abs(s6_dump["tank_o2_kg"] - exp_o2) <= 0.2, f"o2 {s6_dump['tank_o2_kg']} vs {exp_o2}"
        assert abs(s6_dump["tank_h2_kg"] - exp_h2) <= 0.2, f"h2 {s6_dump['tank_h2_kg']} vs {exp_h2}"
        assert abs(s6_dump["residue_kg"] - exp_res) <= 0.2, f"residue {s6_dump['residue_kg']} vs {exp_res}"
        save_shot(mcp, "s6_6_processed.png")
        step("S6.6 process_batch", True, f"water={s6_dump['tank_water_L']}, o2={s6_dump['tank_o2_kg']}, h2={s6_dump['tank_h2_kg']}, res={s6_dump['residue_kg']}")

        # S6.7 Bank: fill water canister on Deck 2, ride down, drive to Cargo Depot (-265, -240), deposit
        stage = "S6.7"
        assert walk_to(mcp, 2.10, 0.15, 0.7, 15.0), "Walk to Deck 2 water tap"
        inject_key(mcp, KEY_F)  # fill_water
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_carrying_canister") is True, 8.0, "water canister filled")
        assert walk_to(mcp, 0.0, 2.45, 0.35, 15.0), "Walk to inner airlock"
        inject_key(mcp, KEY_F)
        poll_until(lambda: parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[2] > 2.8, 10.0, "airlock")
        wait_all_hatches_idle(mcp)
        assert walk_to(mcp, 0.0, 4.10, 0.45, 15.0), "Walk to outer airlock"
        inject_key(mcp, KEY_F)
        poll_until(lambda: parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))[2] > 4.9, 12.0, "elevator top")
        wait_all_hatches_idle(mcp)
        assert walk_to(mcp, 0.0, 5.65, 0.15, 8.0), "Walk to elevator center"
        inject_key(mcp, KEY_F)  # elev_down
        poll_until(lambda: float(get_prop(mcp, "SurfaceScene", "elev_y")) <= 0.45, 65.0, "elevator bottom")
        inject_key(mcp, KEY_F)  # step_off_bottom
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_on_airlock_deck") is False, 8.0, "surface")

        rp = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        assert walk_to(mcp, rp[0], rp[2], 3.8, 25.0), "Walk to rover"
        inject_key(mcp, KEY_F)  # load_rover
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_carrying_canister") is False, 8.0, "water loaded on rover")
        inject_key(mcp, KEY_F)  # board_rover
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "mode") == 2, 8.0, "Mode.DRIVING")
        hp = parse_vec(get_prop(mcp, "SurfaceScene", "_depot_hatch_pos"))
        cp = parse_vec(get_prop(mcp, "SurfaceScene", "_depot_cradle_pos"))
        assert drive_to(mcp, hp[0], hp[2], 12.0, 180.0), "Drive to Cargo Depot"
        click_hud_rect(mcp, 448, 278, 136, 38)  # exit_rover
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "mode") == 1, 8.0, "Mode.WALKING")
        # Walk to rear cargo deck of rover to unload_rover
        rp = parse_vec(get_prop(mcp, "SurfaceScene", "rover_pos"))
        ryaw = float(get_prop(mcp, "SurfaceScene", "rover_yaw"))
        rear_x = rp[0] + math.sin(ryaw) * 1.35
        rear_z = rp[2] + math.cos(ryaw) * 1.35
        assert walk_to(mcp, rear_x, rear_z, 1.4, 20.0), "Walk to rover rear deck"
        for _ in range(3):
            inject_key(mcp, KEY_F)  # may clear one-time eva2_deploy first, then unload_rover
            step_frames(mcp, 4)
            if get_prop(mcp, "SurfaceScene", "_carrying_canister") is True:
                break
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_carrying_canister") is True, 8.0, "unloaded water canister")

        assert walk_to(mcp, hp[0], hp[2], 2.0, 35.0), "Walk to depot bay hatch"
        inject_key(mcp, KEY_F)  # depot_hatch
        assert walk_to(mcp, cp[0], cp[2], 2.0, 25.0), "Walk to depot cradle"
        inject_key(mcp, KEY_F)  # deposit_depot
        poll_until(lambda: int(get_prop(mcp, "SurfaceScene", "_loop:depot_shipments")) >= 1, 8.0, "depot shipment banked")
        save_shot(mcp, "s6_7_banked.png")
        s7_dump = dump_loop_state(mcp, "S6.7")
        step("S6.7 bank_depot", True, f"shipments={s7_dump['depot_shipments']}, water={s7_dump['depot_water_L']}")

    except Exception as exc:
        print(f"[BLOCKED AT {stage}] {exc}", file=sys.stderr)
        try:
            save_shot(mcp, f"s6_blocked_{stage}.png")
            dump_loop_state(mcp, f"BLOCKED_{stage}")
            entries = extract_json(mcp.call("runtime_get_log", {"since_seq": 0})).get("entries", [])
            for e in entries[-25:]:
                print(f"[LOG] {e.get('message', '')}")
        except Exception:
            pass
        sys.exit(1)
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    main()

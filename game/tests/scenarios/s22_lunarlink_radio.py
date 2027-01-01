import base64
import math
import os
import sys
import time

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject_key,
    inject_lmb_click, inject_rmb_drag, parse_vec, poll_until, set_prop, step, step_frames, v3,
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.30.0"
KEY_0 = 48
KEY_1 = 49
KEY_3 = 51
KEY_4 = 52
KEY_M = 77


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
        inject_rmb_drag(mcp, 640, 360, 640 + px, 360 + py, steps=8)
        step_frames(mcp, 2)


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S22.0 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        inject_key(mcp, KEY_4)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 15.0, "surface")
        step_frames(mcp, 8)
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        ty = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [0.0, 40.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty, 40.0))
        call_m(mcp, "SurfaceScene", "_refresh_hud", [True])
        step_frames(mcp, 4)

        # (1) Constellation sky state & LINK text
        sky0 = call_m(mcp, "SurfaceScene", "get_lunarlink_sky_state", [])
        link0 = str(call_m(mcp, "SurfaceScene", "get_lunarlink_text", []))
        vc0 = int(sky0.get("visible_count", 0))
        expected_link = "LUNARLINK · NO PASS" if vc0 <= 0 else f"LUNARLINK · {vc0} SATS"
        look_at_world(mcp, [0.0, ty + 1.62, 40.0], [0.0, 2000.0, -1600.0])
        step_frames(mcp, 3)
        save_shot(mcp, "01_sky_satellites.png")
        step("S22.1 constellation_and_link_count",
             vc0 >= 1 and link0 == expected_link,
             f"visible_count={vc0}, link={link0!r}")

        # (2) 6-sat train spectacle pass via sky-clock test hook (t=120.0 s)
        call_m(mcp, "SurfaceScene", "set_lunarlink_sky_clock", [120.0])
        step_frames(mcp, 2)
        sky_t = call_m(mcp, "SurfaceScene", "get_lunarlink_sky_state", [])
        t_vis = int(sky_t.get("train_visible", 0))
        t_pos = sky_t.get("train_positions", [])
        mid_t = t_pos[2] if len(t_pos) >= 3 else {"x": 0.0, "y": 2400.0, "z": 0.0}
        look_at_world(mcp, [0.0, ty + 1.62, 40.0], [float(mid_t["x"]), float(mid_t["y"]), float(mid_t["z"])])
        step_frames(mcp, 3)
        save_shot(mcp, "02_sky_train.png")
        step("S22.2 train_six_sats_in_sky",
             t_vis == 6,
             f"train_visible={t_vis}, link={sky_t.get('link_text')!r}")

        # (3) Open RADIO -> defaults to COUNTRY and reaches PLAYING within 15 s
        click_hud_ctrl(mcp, "open_radio")
        poll_until(lambda: bool((call_m(mcp, "SurfaceScene/LunarlinkRadio", "get_state", []) or {}).get("is_playing", False)), 15.0, "COUNTRY playing")
        st_country = call_m(mcp, "SurfaceScene/LunarlinkRadio", "get_state", [])
        save_shot(mcp, "03_radio_country.png")
        step("S22.3 radio_default_country_plays",
             st_country.get("channel") == "COUNTRY" and bool(st_country.get("is_playing")) and int(st_country.get("bytes_received", 0)) > 0,
             f"ch={st_country.get('channel')}, status={st_country.get('status_text')!r}, bytes={st_country.get('bytes_received')}")

        # (3b) Spot-check REGGAE and RAP live streams
        click_hud_ctrl(mcp, "__radio_ch:REGGAE")
        poll_until(lambda: bool((call_m(mcp, "SurfaceScene/LunarlinkRadio", "get_state", []) or {}).get("is_playing", False)), 15.0, "REGGAE playing")
        st_reggae = call_m(mcp, "SurfaceScene/LunarlinkRadio", "get_state", [])
        click_hud_ctrl(mcp, "__radio_ch:RAP")
        poll_until(lambda: bool((call_m(mcp, "SurfaceScene/LunarlinkRadio", "get_state", []) or {}).get("is_playing", False)), 15.0, "RAP playing")
        st_rap = call_m(mcp, "SurfaceScene/LunarlinkRadio", "get_state", [])
        step("S22.3b reggae_and_rap_streams",
             bool(st_reggae.get("is_playing")) and bool(st_rap.get("is_playing")),
             f"REGGAE={st_reggae.get('status_text')!r} ({st_reggae.get('bytes_received')}B), RAP={st_rap.get('status_text')!r} ({st_rap.get('bytes_received')}B)")

        # (4) Switch to SYNTH -> plays with no network
        click_hud_ctrl(mcp, "__radio_ch:SYNTH")
        step_frames(mcp, 4)
        st_synth = call_m(mcp, "SurfaceScene/LunarlinkRadio", "get_state", [])
        step("S22.4 synth_plays_no_network",
             st_synth.get("channel") == "SYNTH" and bool(st_synth.get("is_playing")),
             f"ch={st_synth.get('channel')}, status={st_synth.get('status_text')!r}")

        # (4b) SYNTH 60 s continuous soak (15 loop wraps) + 10 rapid channel switches ending on SYNTH
        soak_ok = True
        for i in range(12):
            time.sleep(5.0)
            step_frames(mcp, 2)
            st_soak = call_m(mcp, "SurfaceScene/LunarlinkRadio", "get_state", [])
            if not (st_soak and st_soak.get("channel") == "SYNTH" and bool(st_soak.get("is_playing"))):
                soak_ok = False
                break
        step("S22.4b synth_60s_continuous_soak",
             soak_ok,
             f"after_60s={call_m(mcp, 'SurfaceScene/LunarlinkRadio', 'get_state', [])}")

        rapid_seq = ["COUNTRY", "SYNTH", "REGGAE", "SYNTH", "RAP", "SYNTH", "COUNTRY", "SYNTH", "REGGAE", "SYNTH"]
        for ch_id in rapid_seq:
            call_m(mcp, "SurfaceScene/LunarlinkRadio", "select_and_play", [ch_id])
            step_frames(mcp, 2)
        time.sleep(0.5)
        step_frames(mcp, 4)
        st_rapid = call_m(mcp, "SurfaceScene/LunarlinkRadio", "get_state", [])
        step("S22.4c synth_10_rapid_switches",
             st_rapid.get("channel") == "SYNTH" and bool(st_rapid.get("is_playing")),
             f"ch={st_rapid.get('channel')}, status={st_rapid.get('status_text')!r}")

        # (6) Invalid-URL hook -> SIGNAL LOST — SYNTH
        call_m(mcp, "SurfaceScene/LunarlinkRadio", "force_stream_url", ["http://127.0.0.1:1/bad.mp3"])
        poll_until(lambda: bool((call_m(mcp, "SurfaceScene/LunarlinkRadio", "get_state", []) or {}).get("signal_lost", False)), 8.0, "signal lost fallback")
        st_lost = call_m(mcp, "SurfaceScene/LunarlinkRadio", "get_state", [])
        step("S22.6 invalid_url_flips_to_signal_lost_synth",
             st_lost.get("channel") == "SYNTH" and bool(st_lost.get("signal_lost")) and "SIGNAL LOST" in str(st_lost.get("status_text", "")),
             f"status={st_lost.get('status_text')!r}, err={st_lost.get('last_error')!r}")

        # (5) AUDIO PROOF: with SYNTH playing, fly one powered descent to touchdown
        inject_key(mcp, KEY_M)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select for descent")
        call_m(mcp, ".", "_enter_mode", ["cabin", True])
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 15.0, "cabin/surface mode")
        time.sleep(0.5)
        step_frames(mcp, 8)
        call_m(mcp, "SurfaceScene", "_complete_wakeup", [])
        call_m(mcp, "SurfaceScene/LunarlinkRadio", "select_and_play", ["SYNTH"])
        poll_until(lambda: bool((call_m(mcp, "SurfaceScene/LunarlinkRadio", "get_state", []) or {}).get("is_playing", False)), 10.0, "SYNTH playing before descent")
        call_m(mcp, "SurfaceScene", "begin_cabin_descent", [])
        print("[S22_DESCENT_START] stage=", get_prop(mcp, "SurfaceScene", "_flight_stage"))
        poll_until(lambda: int(get_prop(mcp, "SurfaceScene", "_flight_stage")) == 0, 60.0, "touchdown LANDED")
        st_desc = call_m(mcp, "SurfaceScene/LunarlinkRadio", "get_state", [])
        step("S22.5 descent_with_synth_playing_no_crash",
             int(get_prop(mcp, "SurfaceScene", "_flight_stage")) == 0 and st_desc.get("channel") == "SYNTH" and bool(st_desc.get("is_playing")),
             f"stage={get_prop(mcp, 'SurfaceScene', '_flight_stage')}, ch={st_desc.get('channel')}, radio_playing={st_desc.get('is_playing')}")
    finally:
        if run_id:
            try:
                mcp.call("godot_stop_project", {"run_id": run_id})
            except Exception:
                pass


if __name__ == "__main__":
    main()

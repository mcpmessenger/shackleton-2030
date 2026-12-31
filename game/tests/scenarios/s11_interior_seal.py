import base64
import math
import os
import sys

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject_key, inject_rmb_drag,
    parse_vec, poll_until, set_prop, step, step_frames, v3,
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.24.0"
KEY_0 = 48
KEY_8 = 56


def save_shot(mcp, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(OUT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))
            return


def wrap_angle(a):
    while a > math.pi:
        a -= 2.0 * math.pi
    while a < -math.pi:
        a += 2.0 * math.pi
    return a


def drag_look_to(mcp, target_yaw, target_pitch):
    for _ in range(12):
        cur_yaw = float(get_prop(mcp, "SurfaceScene", "look_yaw"))
        cur_pitch = float(get_prop(mcp, "SurfaceScene", "look_pitch"))
        dyaw = wrap_angle(target_yaw - cur_yaw)
        dpitch = target_pitch - cur_pitch
        if abs(dyaw) < 0.04 and abs(dpitch) < 0.04:
            return
        px = max(-350.0, min(350.0, -dyaw / 0.0028))
        py = max(-220.0, min(220.0, -dpitch / 0.0028))
        inject_rmb_drag(mcp, 640, 360, 640 + px, 360 + py, steps=6)
        step_frames(mcp, 1)


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S11.1 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        # Part 1: Float cabin standing eye window check (v4 band centre 42.45)
        inject_key(mcp, KEY_0)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface")
        call_m(mcp, "SurfaceScene", "_skip_wakeup_to_ready", [])
        call_m(mcp, "SurfaceScene", "_complete_wakeup", [])
        step_frames(mcp, 3)

        # Measure window band center in ship space from shipped WindowAnchors
        w_up = parse_vec(get_prop(mcp, "SurfaceScene/HlsShipRoot/LandedHLS_Main/WindowAnchors/Window4", "position"))
        w_lo = parse_vec(get_prop(mcp, "SurfaceScene/HlsShipRoot/LandedHLS_Main/WindowAnchors/WindowLower4", "position"))
        band_center = 0.5 * (w_up[1] + w_lo[1])
        step("S11.2 v4_window_band_center", abs(band_center - 42.45) <= 0.05,
             f"upper={w_up[1]:.4f}, lower={w_lo[1]:.4f}, center={band_center:.4f}")

        # Stand in cabin center (LANDED) at standing eye (40.80 + 1.62 = 42.42) facing -Z
        set_prop(mcp, "SurfaceScene", "_flight_stage", 0)
        set_prop(mcp, "SurfaceScene", "_ship_alt_m", 0.0)
        set_prop(mcp, "SurfaceScene", "_is_belted", False)
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, 40.80, 0.0))
        step_frames(mcp, 3)
        drag_look_to(mcp, 0.0, 0.0)
        step_frames(mcp, 3)
        save_shot(mcp, "01_cabin_windows_eye_level.png")

        # Part 2 & 3: Deck 2 seal + twin airlocks + tank bulkhead
        set_prop(mcp, "SurfaceScene", "_player_deck", 2)
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, 35.0, 0.35))
        step_frames(mcp, 3)
        drag_look_to(mcp, math.pi, 0.0)  # face +Z toward twin airlocks
        step_frames(mcp, 3)
        save_shot(mcp, "06_twin_airlocks_deck2.png")

        # Beside airlock looking outward & down (B1)
        set_prop(mcp, "SurfaceScene", "player_pos", v3(2.20, 35.0, 2.00))
        step_frames(mcp, 3)
        drag_look_to(mcp, math.pi - 0.5, -0.35)
        step_frames(mcp, 3)
        save_shot(mcp, "02_deck2_airlock_flank_out_down.png")

        # Wall head at 3 azimuths (B2: 2.93 m meets Deck 1 underside)
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, 35.0, 0.80))
        step_frames(mcp, 3)
        for idx, (az, fname) in enumerate([
            (0.0, "03_deck2_wall_head_az0.png"),
            (math.pi * 0.5, "04_deck2_wall_head_az90.png"),
            (-math.pi * 0.5, "05_deck2_wall_head_az270.png"),
        ]):
            drag_look_to(mcp, az, 0.38)
            step_frames(mcp, 3)
            save_shot(mcp, fname)

        # Part 4: Verify TankDomeBulkhead node exists under Deck 2
        has_dome = bool(call_m(mcp, "SurfaceScene/HlsShipRoot/HlsAirlockDeck", "has_node", ["TankDomeBulkhead"]))
        step("S11.3 deck2_seal_and_tank_dome", has_dome, f"TankDomeBulkhead={has_dome}")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print("SCENARIO S11 FAILED:", exc, file=sys.stderr)
        sys.exit(1)

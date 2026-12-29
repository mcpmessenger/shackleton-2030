import base64
import os
import sys
import time
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject_key,
    inject_lmb_click, parse_vec, poll_until, step,
)

SHOT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.21.6"


def save_shot(mcp, name):
    os.makedirs(SHOT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(SHOT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S4.1 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        inject_key(mcp, 48)  # KEY_0 -> NEW GAME
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface")
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_wake_ready_for_click") is True, 15.0, "wake ready")
        inject_lmb_click(mcp, 640, 360)
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_wake_active") is False, 5.0, "wake done")

        stage_names = {0: "LANDED", 1: "ORBIT_HOLD", 2: "DESCEND_RAIL", 3: "DESCEND_QUIET", 4: "DESCEND_AUTOLAND"}
        expected_eye = 1.248
        # Note: initial look_pitch=-0.2094 (-12 deg) lowers eye_y by ~0.025 m vs 0 pitch -> ~1.223 m
        baseline_eye = None
        seen_stages = set()
        samples = []

        def sample_same_frame():
            mcp.call("runtime_time_scale", {"scale": 0.0, "confirm": True})
            st = int(get_prop(mcp, "SurfaceScene", "_flight_stage"))
            alt = float(get_prop(mcp, "SurfaceScene", "_ship_alt_m"))
            cam_y = float(parse_vec(get_prop(mcp, "MenuXROrigin/MenuXRCamera", "global_position"))[1])
            seat_y = float(parse_vec(get_prop(mcp, "SurfaceScene/HlsShipRoot/FloatCabin", "global_position"))[1])
            mcp.call("runtime_time_scale", {"scale": 1.0, "confirm": True})
            head_rel = cam_y - seat_y
            return st, alt, cam_y, seat_y, head_rel

        st0, alt0, cam0, seat0, rel0 = sample_same_frame()
        baseline_eye = rel0
        seen_stages.add(st0)
        samples.append((stage_names[st0], alt0, cam0, seat0, rel0, rel0 - baseline_eye))
        print(f"SAMPLE stage={stage_names[st0]:16s} alt={alt0:7.2f} cam_y={cam0:8.3f} seat_y={seat0:8.3f} head_rel={rel0:.3f} drift={rel0-baseline_eye:+.4f}")

        call_m(mcp, "SurfaceScene", "begin_cabin_descent", [])
        shot_rail = False
        shot_auto = False
        t0 = time.time()
        t_auto = None
        while True:
            st, alt, cam_y, seat_y, head_rel = sample_same_frame()
            drift = head_rel - baseline_eye
            seen_stages.add(st)
            samples.append((stage_names.get(st, str(st)), alt, cam_y, seat_y, head_rel, drift))
            print(f"SAMPLE stage={stage_names.get(st, str(st)):16s} alt={alt:7.2f} cam_y={cam_y:8.3f} seat_y={seat_y:8.3f} head_rel={head_rel:.3f} drift={drift:+.4f}")
            if abs(drift) > 0.05:
                raise AssertionError(f"Head drifted from seat by {drift:+.4f} m (> 0.05 m) at stage={stage_names.get(st)}")

            elapsed = time.time() - t0
            if st == 2 and not shot_rail and elapsed > 7.0:
                save_shot(mcp, "03_after_mid_rail.png")
                shot_rail = True
            if st == 4:
                if t_auto is None:
                    t_auto = time.time()
                elif not shot_auto and (time.time() - t_auto) > 5.5:
                    save_shot(mcp, "04_after_mid_autoland.png")
                    shot_auto = True
            if st == 0:
                break
            if elapsed > 45.0:
                raise AssertionError("Timeout waiting for LANDED")
            time.sleep(0.5)

        belted = get_prop(mcp, "SurfaceScene", "_is_belted")
        max_drift = max(abs(s[5]) for s in samples)
        step("S4.2 offset_within_0.05m", max_drift <= 0.05, f"samples={len(samples)}, max_abs_drift={max_drift:.4f}m, stages={sorted(list(seen_stages))}")
        step("S4.3 landed_still_belted", belted is True, f"_is_belted={belted}, expected_eye={expected_eye}")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print("SCENARIO S4 FAILED:", exc, file=sys.stderr)
        sys.exit(1)

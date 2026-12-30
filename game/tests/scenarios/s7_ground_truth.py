import base64
import math
import os
import sys
import time
from _mcp_common import (
    McpClient, extract_json, get_prop, inject, inject_key,
    parse_vec, poll_until, set_prop, step, step_frames, v3,
)

SHOT_DIR = r"C:\Users\senti\shackleton-2028\evidence\s7"
KEY_W = 87
KEY_8 = 56


def save_shot(mcp, name):
    os.makedirs(SHOT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(SHOT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))
            return


def exact_mesh_y(wx, wz, dem_n, tile_m, lz_x, lz_z, lz_y, yaw_rad, elevs):
    c = math.cos(-yaw_rad)
    s = math.sin(-yaw_rad)
    lx = wx * c + wz * s + lz_x
    lz = -wx * s + wz * c + lz_z
    half_s = tile_m * 0.5
    u = max(0.0, min(1.0, (lx + half_s) / tile_m)) * float(dem_n - 1)
    v = max(0.0, min(1.0, (lz + half_s) / tile_m)) * float(dem_n - 1)
    c0 = min(dem_n - 2, int(math.floor(u)))
    r0 = min(dem_n - 2, int(math.floor(v)))
    fu = u - float(c0)
    fv = v - float(r0)
    h00 = elevs[r0 * dem_n + c0]
    h10 = elevs[r0 * dem_n + c0 + 1]
    h01 = elevs[(r0 + 1) * dem_n + c0]
    h11 = elevs[(r0 + 1) * dem_n + c0 + 1]
    if fu + fv <= 1.0:
        h = h00 + fu * (h10 - h00) + fv * (h01 - h00)
    else:
        h = h11 + (1.0 - fu) * (h01 - h11) + (1.0 - fv) * (h10 - h11)
    return h - lz_y


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "after"
    mcp = McpClient()
    run_id = None
    samples = []
    worst = {"dev": -1.0, "x": 0.0, "z": 0.0, "py": 0.0, "my": 0.0}
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        inject_key(mcp, KEY_8)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface")
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        set_prop(mcp, "SurfaceScene", "mode", 1)
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, 0.35, 10.0))
        step_frames(mcp, 2)

        # Real KEY_W walk check for 1.0s
        inject(mcp, {"kind": "key", "keycode": KEY_W, "pressed": True})
        time.sleep(1.0)
        inject(mcp, {"kind": "key", "keycode": KEY_W, "pressed": False})
        step_frames(mcp, 2)

        dem_n = int(get_prop(mcp, "SurfaceScene", "_dem_n"))
        tile_m = float(get_prop(mcp, "SurfaceScene", "_dem_tile_m"))
        lz_x = float(get_prop(mcp, "SurfaceScene", "_lz_raw_x"))
        lz_z = float(get_prop(mcp, "SurfaceScene", "_lz_raw_z"))
        lz_y = float(get_prop(mcp, "SurfaceScene", "_lz_raw_y"))
        yaw_rad = float(get_prop(mcp, "SurfaceScene", "_terrain_yaw_rad"))
        elevs = [float(x) for x in get_prop(mcp, "SurfaceScene", "_dem_elevs")]

        route = [(0.0, 10.0), (268.0, 18.0), (290.0, -34.0), (0.0, 10.0)]
        pts = []
        for i in range(len(route) - 1):
            x0, z0 = route[i]
            x1, z1 = route[i + 1]
            dist = math.hypot(x1 - x0, z1 - z0)
            n_steps = max(1, int(dist / 5.0))
            for k in range(n_steps):
                t = float(k) / float(n_steps)
                pts.append((x0 + (x1 - x0) * t, z0 + (z1 - z0) * t))

        for wx, wz in pts:
            set_prop(mcp, "SurfaceScene", "player_pos", v3(wx, 0.0, wz))
            step_frames(mcp, 2)
            pos = parse_vec(get_prop(mcp, "SurfaceScene", "player_pos"))
            my = exact_mesh_y(pos[0], pos[2], dem_n, tile_m, lz_x, lz_z, lz_y, yaw_rad, elevs)
            dev = abs(pos[1] - my)
            samples.append((pos[0], pos[2], pos[1], my, dev))
            if dev > worst["dev"]:
                worst = {"dev": dev, "x": pos[0], "z": pos[2], "py": pos[1], "my": my}

        # Screenshot at worst point
        set_prop(mcp, "SurfaceScene", "player_pos", v3(worst["x"], worst["py"], worst["z"]))
        step_frames(mcp, 3)
        save_shot(mcp, f"{mode}_worst.png")
        if mode == "after":
            set_prop(mcp, "SurfaceScene", "player_pos", v3(141.6, 0.0, 14.2))
            step_frames(mcp, 3)
            save_shot(mcp, "after_former_worst.png")

        print(f"[S7:{mode}] samples={len(samples)} max_dev={worst['dev']:.4f}m at=({worst['x']:.1f},{worst['z']:.1f}) player_y={worst['py']:.4f} mesh_y={worst['my']:.4f}")
        if mode == "after":
            step("S7.1 ground_truth_max_dev", worst["dev"] <= 0.05 and len(samples) >= 50,
                 f"samples={len(samples)}, max_dev={worst['dev']:.4f}m <= 0.05m")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print("SCENARIO S7 FAILED:", exc, file=sys.stderr)
        sys.exit(1)

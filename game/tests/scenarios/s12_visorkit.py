import base64
import os
import sys

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject_key,
    poll_until, set_prop, step, step_frames, v3,
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\0.25.0"
KEY_4 = 52


def save_shot(mcp, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(OUT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))
            return


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        step("S12.1 launch_game", bool(res.get("bridge_ready")), f"bridge_ready={res.get('bridge_ready')}")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")

        # Enter surface mode (Deck 2)
        inject_key(mcp, KEY_4)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 10.0, "surface")
        step_frames(mcp, 3)

        # (b) Open the airlock console -> TilePanel shows with CYCLE as its primary tile
        call_m(mcp, "SurfaceScene", "open_visor_terminal", ["airlock"])
        step_frames(mcp, 3)
        tp_vis = bool(get_prop(mcp, "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/TilePanel", "visible"))
        tiles = get_prop(mcp, "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/TilePanel", "_tiles")
        t0 = tiles[0] if tiles else {}
        save_shot(mcp, "02_airlock_tile_panel.png")
        step("S12.2 airlock_tile_panel_cycle_primary",
             tp_vis and t0.get("id") == "term_cycle_airlock" and "CYCLE" in str(t0.get("label", "")) and t0.get("state") == "primary",
             f"visible={tp_vis}, tile0={t0}")

        # Close TilePanel via BACK ("__back")
        call_m(mcp, "SurfaceScene", "close_visor_terminal", [])
        step_frames(mcp, 2)

        # (c) Force power low via debug hook -> POWER bar turns red while 4th-slot bar does NOT move
        set_prop(mcp, "SurfaceScene", "_on_airlock_deck", False)
        ty = float(call_m(mcp, "SurfaceScene", "sample_terrain_y", [0.0, 12.0]))
        set_prop(mcp, "SurfaceScene", "player_pos", v3(0.0, ty, 12.0))
        set_prop(mcp, "SurfaceScene", "power_pct", 15.0)
        call_m(mcp, "SurfaceScene", "_refresh_hud", [True])
        step_frames(mcp, 3)
        save_shot(mcp, "01_eva_hud.png")

        pwr_col = call_m(mcp, "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/StatusStrip", "bar_color", ["power"])
        ctx4_col = call_m(mcp, "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/StatusStrip", "bar_color", ["ctx4"])
        cells = get_prop(mcp, "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/StatusStrip", "_cells")
        pwr_val = float(cells["power"]["pct"])
        ctx4_val = float(cells["ctx4"]["pct"])
        pwr_is_red = float(pwr_col.get("r", 0)) > 0.8 and float(pwr_col.get("g", 1)) < 0.4
        ctx4_unchanged = ctx4_val == 100.0 and float(ctx4_col.get("g", 0)) > 0.85
        step("S12.3 power_low_red_coolant_independent",
             pwr_is_red and ctx4_unchanged,
             f"power={pwr_val}% col={pwr_col}, ctx4={ctx4_val}% col={ctx4_col}")

        # (a) Enter DRIVING -> EXIT ROVER chip is present and primary
        set_prop(mcp, "SurfaceScene", "power_pct", 100.0)
        call_m(mcp, "SurfaceScene", "board_rover", [])
        poll_until(lambda: int(get_prop(mcp, "SurfaceScene", "mode")) == 2, 5.0, "Mode.DRIVING == 2")
        step_frames(mcp, 4)
        save_shot(mcp, "03_driving_hud.png")

        chips = get_prop(mcp, "SurfaceScene/EvaHeadRig/UnitHudPanel/Viewport/Root/ChipRail", "_chips")
        exit_chips = [c for c in chips if c.get("id") == "exit_rover"]
        step("S12.4 driving_exit_rover_primary",
             len(exit_chips) == 1 and exit_chips[0].get("state") == "primary" and exit_chips[0].get("label") == "EXIT ROVER",
             f"chips={chips}")
    finally:
        mcp.stop_game(run_id)
        mcp.close()


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print("SCENARIO S12 FAILED:", exc, file=sys.stderr)
        sys.exit(1)

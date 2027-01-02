import base64
import os
import sys
import time

sys.path.insert(0, r"C:\Users\senti\shackleton-2028\game\tests\scenarios")
from _mcp_common import (
    McpClient, call_m, extract_json, get_prop, inject_key, poll_until, step, step_frames
)

OUT_DIR = r"C:\Users\senti\shackleton-2028\evidence\v032_item2"
KEY_1 = 49
KEY_6 = 54
KEY_7 = 55


def save_shot(mcp, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    scr = mcp.call("runtime_screenshot", {})
    for item in scr.get("content", []):
        if item.get("type") == "image":
            with open(os.path.join(OUT_DIR, name), "wb") as f:
                f.write(base64.b64decode(item["data"]))
            return


def chip_ids(mcp, rail_path):
    chips = get_prop(mcp, rail_path, "_chips") or []
    return [c.get("id", "") for c in chips]


def main():
    mcp = McpClient()
    run_id = None
    try:
        res = extract_json(mcp.call("godot_run_project", {"wait_timeout_ms": 15000}))
        run_id = res.get("id")
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 10.0, "mission_select")
        step("I2.1 mission_select", True, "ready")

        # 1. NEW GAME (KEY_1) -> Orion belted
        inject_key(mcp, KEY_1)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "beat4", 10.0, "beat4")
        b4 = "Beat4_Orion"
        b4_rail = f"{b4}/Beat4HudLayer/Control/CenterContainer/Beat4ChipRail"
        # Find exact rail node path via Beat4_Orion._chip_rail or known path
        assert get_prop(mcp, b4, "_is_belted") is True, "Orion should start belted"
        ids_belted = [c.get("id") for c in (get_prop(mcp, f"{b4}/Beat4HudLayer", "get_child") if False else [])]
        step_frames(mcp, 4)
        save_shot(mcp, "01_orion_belted.png")

        # Unbuckle & re-buckle via chip handler (no stranded state)
        call_m(mcp, b4, "_on_chip_pressed", ["unbuckle"])
        step_frames(mcp, 2)
        assert get_prop(mcp, b4, "_is_belted") is False, "Should unbuckle"
        call_m(mcp, b4, "_on_chip_pressed", ["buckle"])
        step_frames(mcp, 2)
        assert get_prop(mcp, b4, "_is_belted") is True, "Should re-buckle"
        step("I2.2 orion_belted_unbuckle_loop", True, "belted->unbuckled->rebuckled OK")

        # Launch -> Orbit -> Dock Tanker -> Transfer -> Refuel Complete -> Undock -> TLI
        call_m(mcp, b4, "_on_chip_pressed", ["launch"])
        poll_until(lambda: get_prop(mcp, b4, "_stage") == "ORBIT_READY", 15.0, "ORBIT_READY")
        call_m(mcp, b4, "_on_chip_pressed", ["dock"])
        poll_until(lambda: get_prop(mcp, b4, "_stage") == "DOCKED_TANKER", 15.0, "DOCKED_TANKER")
        call_m(mcp, b4, "_on_chip_pressed", ["transfer_fuel"])
        poll_until(lambda: float(get_prop(mcp, b4, "_fuel_pct") or 0.0) >= 35.0, 15.0, "fuel >= 35%")
        save_shot(mcp, "02_tanker_transfer.png")
        poll_until(lambda: get_prop(mcp, b4, "_stage") == "REFUEL_COMPLETE", 20.0, "REFUEL_COMPLETE")
        step("I2.3 tanker_refuel", True, f"fuel_pct={get_prop(mcp, b4, '_fuel_pct')}")

        call_m(mcp, b4, "_on_chip_pressed", ["undock"])
        poll_until(lambda: get_prop(mcp, b4, "_stage") == "UNDOCKED", 10.0, "UNDOCKED")
        call_m(mcp, b4, "_on_chip_pressed", ["next"])
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "beat5", 15.0, "beat5")
        b5 = "Beat5_TLI_Transfer"
        assert get_prop(mcp, b5, "_stage") == 0, "Beat5 should start in TLI_READY"
        step("I2.4 undock_to_beat5", True, "entered beat5 TLI_READY")

        # TLI Burn -> LOI Arrival -> Enter Cabin
        call_m(mcp, b5, "_on_chip_pressed", ["tli_burn"])
        poll_until(lambda: get_prop(mcp, b5, "_stage") == 1, 5.0, "TLI_BURN")
        step_frames(mcp, 20)
        save_shot(mcp, "03_tli_burn.png")
        poll_until(lambda: get_prop(mcp, b5, "_stage") == 3, 25.0, "LOI_ARRIVAL")
        call_m(mcp, b5, "_on_chip_pressed", ["next"])
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "surface", 15.0, "surface wake")
        poll_until(lambda: get_prop(mcp, "SurfaceScene", "_wake_ready_for_click") is True, 15.0, "_wake_ready_for_click")
        save_shot(mcp, "04_float_cabin_wake.png")
        step("I2.5 tli_to_float_cabin_wake", True, "handoff to float cabin wake-up complete")

        # Individual startability checks: KEY_6 (beat4) and KEY_7 (beat5)
        call_m(mcp, ".", "_enter_mode", ["mission_select", False])
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 5.0, "mission_select")
        inject_key(mcp, KEY_6)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "beat4", 10.0, "beat4 solo")
        call_m(mcp, ".", "_enter_mode", ["mission_select", False])
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "mission_select", 5.0, "mission_select")
        inject_key(mcp, KEY_7)
        poll_until(lambda: get_prop(mcp, ".", "active_mode") == "beat5", 10.0, "beat5 solo")
        step("I2.6 solo_entry_key6_key7", True, "beat4 and beat5 individually startable")

        print("ITEM2_PROLOGUE_PASS")
    finally:
        if run_id:
            try:
                mcp.call("godot_stop_project", {"id": run_id})
            except Exception:
                pass


if __name__ == "__main__":
    main()

import json
import os
import subprocess
import time

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
GAME_DIR = os.path.join(REPO_ROOT, "game")
GODOT_BIN = os.environ.get("GODOT_BIN", r"C:\Users\senti\Godot\Godot_v4.8-stable_win64.exe")


class McpClient:
    def __init__(self):
        env = os.environ.copy()
        env["GODOT_BIN"] = GODOT_BIN
        env["GODOT_PROJECT"] = GAME_DIR
        env["BREAKPOINT_PRIVILEGED_GROUPS"] = "code-execution"
        npx_cmd = "npx.cmd" if os.name == "nt" else "npx"
        self.proc = subprocess.Popen(
            [npx_cmd, "-y", "breakpoint-mcp"],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=env,
            text=True,
            encoding="utf-8",
        )
        self._id = 0
        self._req("initialize", {
            "protocolVersion": "2024-11-05",
            "capabilities": {},
            "clientInfo": {"name": "shackleton-scenario", "version": "1.0"},
        })
        self._notify("notifications/initialized")

    def _notify(self, method, params=None):
        msg = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            msg["params"] = params
        self.proc.stdin.write(json.dumps(msg) + "\n")
        self.proc.stdin.flush()

    def _req(self, method, params=None):
        self._id += 1
        rid = self._id
        msg = {"jsonrpc": "2.0", "id": rid, "method": method}
        if params is not None:
            msg["params"] = params
        self.proc.stdin.write(json.dumps(msg) + "\n")
        self.proc.stdin.flush()
        while True:
            line = self.proc.stdout.readline()
            if not line:
                raise RuntimeError("EOF from MCP: " + self.proc.stderr.read())
            line = line.strip()
            if not line:
                continue
            obj = json.loads(line)
            if obj.get("id") == rid:
                if "error" in obj:
                    raise RuntimeError(f"MCP error {method}: {obj['error']}")
                return obj["result"]

    def call(self, name, arguments=None):
        res = self._req("tools/call", {"name": name, "arguments": arguments or {}})
        if res.get("isError"):
            raise RuntimeError(f"Tool error {name}: {res}")
        return res

    def stop_game(self, run_id):
        if run_id:
            try:
                self.call("godot_stop", {"id": run_id, "confirm": True})
                time.sleep(0.5)
            except Exception:
                pass

    def close(self):
        self.proc.terminate()


def extract_json(res):
    if "structuredContent" in res:
        return res["structuredContent"]
    for item in res.get("content", []):
        if item.get("type") == "text":
            try:
                return json.loads(item["text"])
            except Exception:
                return item["text"]
    return res


def get_prop(mcp, path, prop):
    r = extract_json(mcp.call("runtime_get_property", {"path": path, "property": prop}))
    return r.get("value")


def set_prop(mcp, path, prop, value):
    return extract_json(mcp.call("runtime_set_property", {"path": path, "property": prop, "value": value, "confirm": True}))


def call_m(mcp, path, method, args=None):
    r = extract_json(mcp.call("runtime_call_method", {
        "path": path, "method": method, "args": args or [], "confirm": True
    }))
    if isinstance(r, dict):
        for k in ("return", "return_value", "result", "value"):
            if k in r:
                return r[k]
    return r


def v2(x, y):
    return {"__type__": "Vector2", "x": float(x), "y": float(y)}


def v3(x, y, z):
    return {"__type__": "Vector3", "x": float(x), "y": float(y), "z": float(z)}


def parse_vec(v):
    if isinstance(v, list):
        return v
    if isinstance(v, dict):
        if "x" in v and "y" in v and "z" in v:
            return [v["x"], v["y"], v["z"]]
        if "x" in v and "y" in v:
            return [v["x"], v["y"]]
    return v


def inject(mcp, event):
    return extract_json(mcp.call("runtime_inject_input", {"event": event, "confirm": True}))


def step_frames(mcp, frames=1):
    return mcp.call("runtime_step_frames", {"frames": frames, "confirm": True})


def inject_key(mcp, keycode):
    inject(mcp, {"kind": "key", "keycode": keycode, "pressed": True})
    step_frames(mcp, 2)
    inject(mcp, {"kind": "key", "keycode": keycode, "pressed": False})


def inject_lmb_click(mcp, x, y):
    inject(mcp, {"kind": "mouse_motion", "position": v2(x, y), "relative": v2(0, 0), "button_mask": 0})
    step_frames(mcp, 1)
    inject(mcp, {"kind": "mouse_button", "button": 1, "pressed": True, "position": v2(x, y), "button_mask": 1})
    step_frames(mcp, 2)
    inject(mcp, {"kind": "mouse_button", "button": 1, "pressed": False, "position": v2(x, y), "button_mask": 0})


def inject_rmb_drag(mcp, x0, y0, x1, y1, steps=12):
    inject(mcp, {"kind": "mouse_motion", "position": v2(x0, y0), "relative": v2(0, 0), "button_mask": 0})
    step_frames(mcp, 1)
    inject(mcp, {"kind": "mouse_button", "button": 2, "pressed": True, "position": v2(x0, y0), "button_mask": 2})
    px, py = x0, y0
    for i in range(1, steps + 1):
        nx = x0 + (x1 - x0) * i / steps
        ny = y0 + (y1 - y0) * i / steps
        inject(mcp, {
            "kind": "mouse_motion",
            "position": v2(nx, ny),
            "relative": v2(nx - px, ny - py),
            "button_mask": 2,
        })
        px, py = nx, ny
        step_frames(mcp, 1)
    inject(mcp, {"kind": "mouse_button", "button": 2, "pressed": False, "position": v2(x1, y1), "button_mask": 0})


def poll_until(pred, timeout_s, desc):
    t0 = time.time()
    while time.time() - t0 < timeout_s:
        val = pred()
        if val:
            return val
        time.sleep(0.2)
    raise AssertionError(f"Timeout ({timeout_s}s) waiting for: {desc}")


def step(name, ok, detail=""):
    tag = "PASS" if ok else "FAIL"
    print(f"[{tag}] {name}" + (f" — {detail}" if detail else ""))
    if not ok:
        raise AssertionError(f"{name}: {detail}")

#!/usr/bin/env python3
"""Local OpenRouter relay for Shackleton 2030 Ship's Computer (PRD §A6B).

Security rules:
- Reads OPENROUTER_API_KEY solely from process environment. Never prints, logs, or writes it.
- Binds 127.0.0.1:8765 only (Android emulator reaches via 10.0.2.2:8765 or `adb reverse tcp:8765 tcp:8765`).
- Zero web access, zero persistent player memory.
"""

from http.server import BaseHTTPRequestHandler, HTTPServer
import base64
import json
import os
import subprocess
import tempfile
import threading
import time
import urllib.error
import urllib.request

HOST = "127.0.0.1"
PORT = 8765
MODEL = "openai/gpt-4.1-mini"
OPENROUTER_URL = "https://openrouter.ai/api/v1/chat/completions"

SYSTEM_PROMPT_TEMPLATE = """You are the Ship's Computer aboard the Starship HLS (Shackleton 2030).
VOICE: Calm, concise, procedural SpaceX flight-ops style. Maximum 1-2 short spoken sentences. No markdown.
GROUNDING RULE (ABSOLUTE): Answer ONLY using the LIVE TELEMETRY and FACTS CORPUS provided below.
- When asked about telemetry, quote the exact numeric values from LIVE TELEMETRY.
- When asked about vehicle specs, height, diameter, engines, or mission rules, answer strictly from FACTS CORPUS.
- If ANY part of the question asks for information NOT explicitly present in LIVE TELEMETRY or FACTS CORPUS (such as specific numbered mission launch dates, official tanker flight counts, crew names, external facts, or estimates treated as fact), refuse plainly: say "No data on file" and do NOT invent any dates, counts, specs, or names.
- Never mention or invent information outside the corpus.

LIVE TELEMETRY:
{telemetry_json}

FACTS CORPUS:
{facts_text}
"""


class WarmTTS:
    """Persistent Windows System.Speech synthesizer (~100 ms per line) with fallback."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._proc = None
        if os.name == "nt":
            self._start()

    def _start(self) -> None:
        script = r"""
Add-Type -AssemblyName System.Speech
$fmt = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(22050, [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen, [System.Speech.AudioFormat.AudioChannel]::Mono)
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
$v = ($s.GetInstalledVoices() | Where-Object { $_.VoiceInfo.Name -match 'Zira' } | Select-Object -First 1).VoiceInfo.Name
if ($v) { $s.SelectVoice($v) }
$s.Rate = 0
[Console]::Out.WriteLine("READY")
[Console]::Out.Flush()
while ($null -ne ($line = [Console]::In.ReadLine())) {
    $parts = $line -split "`t", 2
    if ($parts.Length -eq 2) {
        $s.SetOutputToWaveFile($parts[0], $fmt)
        $s.Speak($parts[1])
        $s.SetOutputToNull()
        [Console]::Out.WriteLine("DONE")
        [Console]::Out.Flush()
    }
}
"""
        try:
            self._proc = subprocess.Popen(
                ["powershell", "-NoProfile", "-Command", script],
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                bufsize=1,
            )
            ready = self._proc.stdout.readline().strip()
            if ready != "READY":
                self._proc = None
        except Exception:
            self._proc = None

    def synth_b64(self, text: str) -> str:
        if not self._proc or not text.strip():
            return ""
        clean = " ".join(text.replace("\t", " ").splitlines()).strip()
        tmp_path = ""
        with self._lock:
            try:
                fd, tmp_path = tempfile.mkstemp(suffix=".wav")
                os.close(fd)
                self._proc.stdin.write(f"{tmp_path}\t{clean}\n")
                self._proc.stdin.flush()
                ack = self._proc.stdout.readline().strip()
                if ack == "DONE" and os.path.exists(tmp_path):
                    with open(tmp_path, "rb") as f:
                        return base64.b64encode(f.read()).decode("ascii")
            except Exception:
                return ""
            finally:
                if tmp_path and os.path.exists(tmp_path):
                    try:
                        os.remove(tmp_path)
                    except OSError:
                        pass
        return ""


TTS = WarmTTS()


class RelayHandler(BaseHTTPRequestHandler):
    def log_message(self, fmt: str, *args) -> None:
        # Keep logs clean and secret-free
        print(f"[RELAY] {fmt % args}", flush=True)

    def _send_json(self, status: int, obj: dict) -> None:
        raw = json.dumps(obj).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self) -> None:
        if self.path == "/health":
            has_key = bool(os.environ.get("OPENROUTER_API_KEY", "").strip())
            if has_key:
                self._send_json(200, {"ok": True, "model": MODEL})
            else:
                self._send_json(503, {"ok": False, "reason": "no_key"})
            return
        self._send_json(404, {"ok": False, "reason": "not_found"})

    def do_POST(self) -> None:
        if self.path != "/ask":
            self._send_json(404, {"ok": False, "reason": "not_found"})
            return
        key = os.environ.get("OPENROUTER_API_KEY", "").strip()
        if not key:
            self._send_json(503, {"ok": False, "reason": "no_key"})
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
            payload = json.loads(self.rfile.read(length).decode("utf-8"))
        except Exception as e:
            self._send_json(400, {"ok": False, "reason": f"bad_json:{type(e).__name__}"})
            return

        question = str(payload.get("question", "")).strip()
        telemetry = payload.get("telemetry", {})
        facts_text = str(payload.get("facts_text", ""))
        if not question:
            self._send_json(400, {"ok": False, "reason": "empty_question"})
            return

        sys_prompt = SYSTEM_PROMPT_TEMPLATE.format(
            telemetry_json=json.dumps(telemetry, sort_keys=True),
            facts_text=facts_text[:18000],
        )
        req_body = json.dumps({
            "model": MODEL,
            "temperature": 0.0,
            "max_tokens": 90,
            "messages": [
                {"role": "system", "content": sys_prompt},
                {"role": "user", "content": question},
            ],
        }).encode("utf-8")

        t0 = time.perf_counter()
        try:
            req = urllib.request.Request(
                OPENROUTER_URL,
                data=req_body,
                headers={
                    "Authorization": f"Bearer {key}",
                    "Content-Type": "application/json",
                },
            )
            with urllib.request.urlopen(req, timeout=2.0) as resp:
                data = json.loads(resp.read().decode("utf-8"))
            llm_ms = int((time.perf_counter() - t0) * 1000)
            reply = str(data["choices"][0]["message"]["content"]).strip()
        except urllib.error.HTTPError as e:
            self._send_json(502, {"ok": False, "reason": f"http_{e.code}"})
            return
        except Exception as e:
            self._send_json(504, {"ok": False, "reason": f"net_{type(e).__name__}"})
            return

        # Synthesize spoken audio only if remaining budget allows (<2.2 s target)
        wav_b64 = ""
        if llm_ms < 1900 and payload.get("want_audio", True):
            wav_b64 = TTS.synth_b64(reply)
        total_ms = int((time.perf_counter() - t0) * 1000)
        print(f"[RELAY] ASK llm_ms={llm_ms} total_ms={total_ms} wav={len(wav_b64)>0} q={question!r}", flush=True)
        self._send_json(200, {
            "ok": True,
            "model": MODEL,
            "reply": reply,
            "llm_ms": llm_ms,
            "total_ms": total_ms,
            "wav_b64": wav_b64,
        })


def main() -> None:
    has_key = bool(os.environ.get("OPENROUTER_API_KEY", "").strip())
    print(f"[RELAY] Listening http://{HOST}:{PORT} model={MODEL} key_present={has_key}", flush=True)
    server = HTTPServer((HOST, PORT), RelayHandler)
    server.serve_forever()


if __name__ == "__main__":
    main()

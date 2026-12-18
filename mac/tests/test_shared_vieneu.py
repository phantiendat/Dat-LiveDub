"""Check the thin client against a mock DAT shared HTTP service (no model download)."""
import json
import os
from pathlib import Path
import struct
import subprocess
import sys
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    requests = []

    def do_POST(self):
        req = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        self.requests.append((self.path, req))
        if req["input"] == "fail":
            self.send_response(503)
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("X-Audio-Format", "pcm_s16le_mono")
        self.send_header("X-Sample-Rate", "48000")
        self.send_header("Transfer-Encoding", "chunked")
        self.end_headers()
        for pcm in (struct.pack("<hh", 1, -1), struct.pack("<hh", 2, -2)):
            self.wfile.write(b"4\r\n" + pcm + b"\r\n")
            self.wfile.flush()
        self.wfile.write(b"0\r\n\r\n")
        self.wfile.flush()


class TestBridge(unittest.TestCase):
    def setUp(self):
        Handler.requests.clear()
        self.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        bridge = Path(__file__).resolve().parents[1] / "Resources/tts/vieneu_bridge.py"
        self.proc = subprocess.Popen([sys.executable, str(bridge)], stdin=subprocess.PIPE,
                                     stdout=subprocess.PIPE,
                                     env=dict(os.environ, DAT_VIENEU_PORT=str(self.server.server_port)))
        self.assertEqual(self.u32(), 1)

    def tearDown(self):
        self.proc.stdin.close()
        try:
            self.proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            self.proc.kill()
            self.proc.wait()
        self.proc.stdout.close()
        self.server.shutdown()
        self.server.server_close()
        self.thread.join()

    def u32(self):
        return struct.unpack("<I", self.proc.stdout.read(4))[0]

    def send(self, text):
        self.proc.stdin.write(json.dumps({"text": text, "voice": "Thiện Minh"}).encode() + b"\n")
        self.proc.stdin.flush()

    def test_two_prefetch_utterances(self):
        for text in ("Xin chào", "Tạm biệt"):
            self.send(text)
            self.assertEqual(self.u32(), 48000)
            pcm = b""
            while (n := self.u32()):
                pcm += self.proc.stdout.read(n)
            self.assertEqual(pcm, struct.pack("<hhhh", 1, -1, 2, -2))
        self.assertEqual(len(Handler.requests), 2)
        path, req = Handler.requests[0]
        self.assertEqual(path, "/v1/audio/speech")
        self.assertEqual(req, {"model": "v3turbo", "input": "Xin chào",
                               "voice": "Thiện Minh", "response_format": "pcm", "speed": 1})

    def test_service_error_does_not_return_fake_clip(self):
        self.send("fail")
        self.assertEqual(self.u32(), 0)
        self.assertEqual(self.proc.wait(timeout=3), 0)


if __name__ == "__main__":
    unittest.main()

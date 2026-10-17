"""Protocol failure cases; these do not replace the real native HLS sessions."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
FAKE_SERVER = r'''
import json, os, sys
from pathlib import Path
if "--version" in sys.argv:
    print("haskell-language-server version: fake (GHC: 9.12.4)")
    raise SystemExit
mode = os.environ.get("DEV5_FAKE_SERVER_MODE", "ok")
def send(message):
    data = json.dumps({"jsonrpc": "2.0", **message}).encode()
    sys.stdout.buffer.write(f"Content-Length: {len(data)}\r\n\r\n".encode() + data)
    sys.stdout.buffer.flush()
def diagnostic(uri, message):
    send({"method": "textDocument/publishDiagnostics", "params": {"uri": uri, "diagnostics": [
        {"severity": 1, "range": {"start": {"line": 3, "character": 0}, "end": {"line": 3, "character": 20}}, "message": message}]}})
while True:
    headers = {}
    while True:
        line = sys.stdin.buffer.readline()
        if not line:
            raise SystemExit
        if line == b"\r\n":
            break
        key, value = line.decode().split(":", 1)
        headers[key.lower()] = value.strip()
    message = json.loads(sys.stdin.buffer.read(int(headers["content-length"])))
    method = message.get("method")
    if method == "initialize":
        if mode == "exit":
            raise SystemExit(7)
        if mode == "malformed":
            sys.stdout.buffer.write(b"Content-Length: nope\r\n\r\nbad")
            sys.stdout.buffer.flush()
            continue
        send({"id": message["id"], "result": {"capabilities": {"hoverProvider": True}}})
    elif method == "textDocument/didOpen":
        uri = message["params"]["textDocument"]["uri"]
        if "invalid-option" in Path("hie.yaml").read_text():
            diagnostic(uri, "unrecognised flag: -fdev5-intentionally-invalid-option")
    elif method == "textDocument/hover":
        if mode != "timeout":
            send({"id": message["id"], "result": None if mode == "empty-hover" else {"contents": "answer :: Int"}})
    elif method == "textDocument/didChange":
        if mode != "no-diagnostic":
            diagnostic(uri, "Couldn't match type [Char] with Int")
    elif method == "shutdown":
        send({"id": message["id"], "result": None})
    elif method == "exit":
        raise SystemExit
'''


class LspTests(unittest.TestCase):
    def exercise(self, mode="ok", broken=False, version="9.12.4"):
        with tempfile.TemporaryDirectory(prefix="toolchain-lsp-test-") as temporary:
            root = Path(temporary)
            compiler = root / "compiler/bin"
            compiler.mkdir(parents=True)
            ghc = compiler / "ghc"
            ghc.write_text(f"#!{sys.executable}\nprint('9.12.4')\n")
            ghc.chmod(0o755)
            server = root / "hls"
            server.write_text(f"#!{sys.executable}\n" + FAKE_SERVER)
            server.chmod(0o755)
            output = root / "session"
            command = [sys.executable, str(ROOT / "scripts/check-hls-session.py"),
                       "--server", str(server), "--compiler", str(compiler.parent),
                       "--expected-version", version, "--fixtures", str(ROOT / "checks/fixtures/toolchain-smoke/hls"),
                       "--output", str(output), "--timeout", "0.4"]
            if broken:
                command.append("--broken-cradle")
            result = subprocess.run(command, env={**os.environ, "DEV5_FAKE_SERVER_MODE": mode},
                                    capture_output=True, text=True, timeout=20)
            receipt = json.loads((output / "receipt.json").read_text())
            return result, receipt

    def test_protocol_session(self):
        result, receipt = self.exercise()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(receipt["status"], "passed")
        self.assertTrue(receipt["cleanShutdown"])

    def test_failures_cannot_pass(self):
        for mode in ("exit", "malformed", "empty-hover", "timeout", "no-diagnostic"):
            with self.subTest(mode=mode):
                result, receipt = self.exercise(mode)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(receipt["status"], "failed")

    def test_broken_cradle_rejected(self):
        result, receipt = self.exercise(broken=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("initial-error", receipt["failure"])
        self.assertIn("invalid-option", receipt["failure"])

    def test_wrong_compiler_rejected(self):
        result, receipt = self.exercise(version="9.14.1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Wrong HLS/compiler", receipt["failure"])


if __name__ == "__main__":
    unittest.main()

#!/usr/bin/env python3
"""Exercise a bounded LSP session using an explicit HLS and compiler."""

import argparse
import json
import os
from pathlib import Path
import re
import selectors
import signal
import shutil
import subprocess
import tempfile
import time


def compiler_environment(compiler, directory):
    env = dict(os.environ, PATH=str(compiler / "bin") + os.pathsep + os.environ["PATH"],
                   GHC_ENVIRONMENT="-", HOME=str(directory / "home"),
                   XDG_CACHE_HOME=str(directory / "cache"))
    for key in ("GHC_PACKAGE_PATH", "NIX_GHC", "NIX_GHCPKG", "NIX_GHC_LIBDIR"):
        env.pop(key, None)
    return env


class Session:
    def __init__(self, server, compiler, directory, timeout):
        self.process = subprocess.Popen([str(server), "--lsp", "+RTS", "-N2", "-RTS"], cwd=directory,
                                        env=compiler_environment(compiler, directory),
                                        stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                        stderr=subprocess.PIPE, start_new_session=True)
        self.selector = selectors.DefaultSelector()
        for pipe in (self.process.stdout, self.process.stderr):
            os.set_blocking(pipe.fileno(), False)
            self.selector.register(pipe, selectors.EVENT_READ)
        self.buffer = b""
        self.stderr = bytearray()
        self.transcript = []
        self.deadline = time.monotonic() + timeout

    def record(self, direction, message):
        encoded = json.dumps(message)
        self.transcript.append({"direction": direction, "message": message if len(encoded) <= 8192 else
                                {"truncated": encoded[:8192]}})
        del self.transcript[:-128]

    def send(self, message):
        message = {"jsonrpc": "2.0", **message}
        data = json.dumps(message).encode()
        self.process.stdin.write(f"Content-Length: {len(data)}\r\n\r\n".encode() + data)
        self.process.stdin.flush()
        self.record("send", message)

    def receive(self):
        while True:
            if b"\r\n\r\n" in self.buffer:
                headers, body = self.buffer.split(b"\r\n\r\n", 1)
                match = re.search(rb"(?im)^Content-Length:\s*(\d+)\s*$", headers)
                if not match or int(match[1]) > 8 * 1024 * 1024:
                    raise ValueError("Malformed LSP framing")
                size = int(match[1])
                if len(body) >= size:
                    self.buffer = body[size:]
                    message = json.loads(body[:size])
                    self.record("receive", message)
                    if "method" in message and "id" in message:
                        result = ([{} for _ in message.get("params", {}).get("items", [])]
                                  if message["method"] == "workspace/configuration" else None)
                        self.send({"id": message["id"], "result": result})
                    return message
            remaining = self.deadline - time.monotonic()
            if remaining <= 0:
                raise TimeoutError("HLS session timed out")
            if self.process.poll() is not None:
                raise RuntimeError(f"HLS exited with {self.process.returncode}")
            for key, _ in self.selector.select(min(remaining, 1)):
                data = os.read(key.fileobj.fileno(), 65536)
                if not data:
                    self.selector.unregister(key.fileobj)
                elif key.fileobj == self.process.stdout:
                    self.buffer += data
                else:
                    self.stderr.extend(data)
                    del self.stderr[:-65536]

    def response(self, request_id, reject_initial_errors=True):
        while True:
            message = self.receive()
            if message.get("id") == request_id and "method" not in message:
                if "error" in message:
                    raise RuntimeError(f"HLS request failed: {message['error']}")
                return message.get("result")
            if reject_initial_errors and message.get("method") == "textDocument/publishDiagnostics":
                if any(d.get("severity") == 1 for d in message["params"]["diagnostics"]):
                    raise ValueError("initial-error: " + json.dumps(message["params"]["diagnostics"]))

    def close(self):
        # HLS may start its own compiler children. This session owns the process
        # group; cleanup never signals another editor or a user's compiler.
        try:
            os.killpg(self.process.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        if self.process.poll() is None:
            try:
                self.process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                os.killpg(self.process.pid, signal.SIGKILL)
                self.process.wait(timeout=10)
        self.selector.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--server", type=Path, required=True)
    parser.add_argument("--compiler", type=Path, required=True)
    parser.add_argument("--expected-version", required=True)
    parser.add_argument("--fixtures", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--timeout", type=float, default=120)
    parser.add_argument("--broken-cradle", action="store_true")
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    directory = Path(tempfile.mkdtemp(prefix="toolchain-hls-"))
    shutil.copyfile(args.fixtures / "Smoke.hs", directory / "Smoke.hs")
    cradle = (args.fixtures / "hie.yaml").read_text()
    if args.broken_cradle:
        cradle += '      - "-fdev5-intentionally-invalid-option"\n'
    (directory / "hie.yaml").write_text(cradle)
    (directory / "home").mkdir()
    receipt = {"schemaVersion": 1, "status": "failed", "probe": "hls-session"}
    session = None
    try:
        env = compiler_environment(args.compiler, directory)
        compiler_version = subprocess.check_output([str(args.compiler / "bin/ghc"), "--numeric-version"], env=env, text=True, timeout=15).strip()
        server_version = subprocess.check_output([str(args.server), "--version", "+RTS", "-N2", "-RTS"], env=env, text=True, timeout=30).strip()
        if compiler_version != args.expected_version or not re.search(r"GHC[: ]+" + re.escape(compiler_version) + r"\b", server_version):
            raise ValueError(f"Wrong HLS/compiler: {server_version}; compiler {compiler_version}")
        receipt.update(compilerVersion=compiler_version, serverVersion=server_version, runtimeCapabilities=2)
        session = Session(args.server, args.compiler, directory, args.timeout)
        uri = (directory / "Smoke.hs").as_uri()
        session.send({"id": 1, "method": "initialize", "params": {
            "processId": os.getpid(), "rootUri": directory.as_uri(),
            "capabilities": {"textDocument": {"hover": {"contentFormat": ["plaintext", "markdown"]}}},
            "workspaceFolders": [{"uri": directory.as_uri(), "name": "toolchain-smoke"}]}})
        initialized = session.response(1)
        if not isinstance(initialized, dict) or not initialized.get("capabilities", {}).get("hoverProvider"):
            raise ValueError("HLS did not advertise hover support")
        session.send({"method": "initialized", "params": {}})
        text = (directory / "Smoke.hs").read_text()
        session.send({"method": "textDocument/didOpen", "params": {"textDocument": {
            "uri": uri, "languageId": "haskell", "version": 1, "text": text}}})
        session.send({"id": 2, "method": "textDocument/hover", "params": {
            "textDocument": {"uri": uri}, "position": {"line": 5, "character": 14}}})
        hover = session.response(2)
        if not hover or not re.search(r"\bInt\b", json.dumps(hover)):
            raise ValueError(f"HLS hover lacks inferred Int: {hover}")
        session.send({"method": "textDocument/didChange", "params": {
            "textDocument": {"uri": uri, "version": 2},
            "contentChanges": [{"text": text.replace("answer = 42", 'answer = "wrong-type"')}]}})
        while True:
            message = session.receive()
            params = message.get("params", {})
            if message.get("method") == "textDocument/publishDiagnostics" and params.get("uri") == uri:
                errors = [d for d in params.get("diagnostics", []) if d.get("severity") == 1]
                if any(d.get("range", {}).get("start", {}).get("line") == 3
                       and re.search(r"(?i)(match type|expected.*Int|actual.*String)", d.get("message", "")) for d in errors):
                    break
        session.send({"id": 3, "method": "shutdown", "params": None})
        session.response(3, reject_initial_errors=False)
        session.send({"method": "exit", "params": None})
        code = session.process.wait(timeout=15)
        if code != 0:
            raise RuntimeError(f"HLS failed orderly shutdown: {code}")
        receipt.update(status="passed", initialized=True, hover=hover,
                       typeErrorDiagnostics=errors, cleanShutdown=True)
    except Exception as exc:
        receipt["failure"] = f"{type(exc).__name__}: {exc}"
        raise
    finally:
        if session:
            session.close()
            (output / "stderr.log").write_bytes(session.stderr)
            (output / "protocol.json").write_text(json.dumps(session.transcript, indent=2) + "\n")
        shutil.copyfile(directory / "hie.yaml", output / "hie.yaml")
        (output / "receipt.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
        shutil.rmtree(directory)


if __name__ == "__main__":
    main()

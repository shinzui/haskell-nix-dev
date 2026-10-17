import copy
import importlib.util
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest import mock


SCRIPT = Path(__file__).resolve().parents[1] / "toolchain-evidence.py"
spec = importlib.util.spec_from_file_location("toolchain_evidence", SCRIPT)
evidence = importlib.util.module_from_spec(spec)
spec.loader.exec_module(evidence)


class EvidenceTests(unittest.TestCase):
    def setUp(self):
        context = {"system": "aarch64-darwin", "compilerKey": "ghc9124",
                   "sourceRevision": "source", "nixpkgsRevision": "pin", "toolRecipeDigest": "digest",
                   "derivations": {"compiler": "ghc.drv", "hls": "hls.drv"},
                   "outputs": {"compiler": "ghc", "cabal": "cabal", "bundle": "bundle", "hls": "hls"}}
        self.capabilities = {"system": "aarch64-darwin", "cacheConfiguration": {"url": "cache", "publicKey": "key"},
                             "compilers": {"ghc9124": {"available": True, "hlsAvailable": True, "context": context,
                                                       "tools": {"compiler": {"version": "9.12.4"}}}}}
        self.receipt = {"schemaVersion": 1, "kind": "behavioral", "context": copy.deepcopy(context),
                        "nativeSystem": "aarch64-darwin", "receiptLocation": "ci/run", "status": "passed",
                        "execution": {"kind": "native"},
                        "probes": {key: {"status": "passed"} for key in ("ghc-direct", "cabal-offline", "custom-setup", "hls-session")},
                        "observations": {"hlsSession": {"status": "passed", "initialized": True, "compilerVersion": "9.12.4",
                                                         "hover": {"contents": "Int"}, "typeErrorDiagnostics": [{"message": "type mismatch"}], "cleanShutdown": True},
                                         "setupCabalVersion": "3.14.2.0", "setupSupportedFormats": ["3.14"],
                                         "setupFormats": {"3.14": "passed", "3.16": "unsupported-format", "99.0": "unsupported-format"},
                                         "cabalExecutableFormats": {"3.14": "passed", "3.16": "passed", "99.0": "unsupported-format"}}}

    def check(self, receipt=None, kind="behavioral"):
        return evidence.verify(self.capabilities, "ghc9124", receipt or self.receipt, kind)

    def test_complete_behavior(self):
        self.check()

    def test_stale_and_wrong_tool(self):
        for field in ("sourceRevision", "nixpkgsRevision", "toolRecipeDigest", "derivations", "outputs"):
            with self.subTest(field=field):
                receipt = copy.deepcopy(self.receipt)
                receipt["context"][field] = "wrong"
                with self.assertRaises(ValueError):
                    self.check(receipt)

    def test_every_required_probe(self):
        for key in self.receipt["probes"]:
            with self.subTest(key=key):
                receipt = copy.deepcopy(self.receipt)
                receipt["probes"].pop(key)
                with self.assertRaises(ValueError):
                    self.check(receipt)

    def test_unavailable_hls_is_explicit(self):
        self.capabilities["compilers"]["ghc9124"]["hlsAvailable"] = False
        with self.assertRaises(ValueError):
            self.check()
        self.receipt["probes"]["hls-session"] = {"status": "not-available"}
        self.check()

    def test_formats_and_qualification_required(self):
        for field in ("setupCabalVersion", "setupSupportedFormats", "setupFormats", "cabalExecutableFormats", "hlsSession"):
            with self.subTest(field=field):
                receipt = copy.deepcopy(self.receipt)
                receipt["observations"].pop(field)
                with self.assertRaises(ValueError):
                    self.check(receipt)
        self.receipt.pop("execution")
        with self.assertRaises(ValueError):
            self.check()

    def test_fresh_cache_and_miss(self):
        receipt = {"schemaVersion": 1, "kind": "cache", "status": "passed", "context": self.receipt["context"],
                   "nativeSystem": "aarch64-darwin", "receiptLocation": "ci/cache", "workerIdentity": "separate-job",
                   "cacheConfiguration": self.capabilities["cacheConfiguration"], "freshWorker": True,
                   "localBuildsDisabled": True, "initiallyAbsent": ["bundle", "hls"], "substituted": ["bundle", "hls"],
                   "probes": {"substitution": {"status": "passed"}}}
        self.check(receipt, "cache")
        for field, bad in (("freshWorker", False), ("localBuildsDisabled", False),
                           ("initiallyAbsent", ["bundle"]), ("substituted", []),
                           ("workerIdentity", None), ("cacheConfiguration", {})):
            with self.subTest(field=field):
                modified = {**receipt, field: bad}
                with self.assertRaises(ValueError):
                    self.check(modified, "cache")

    def test_policy_matrix_and_missing_runner(self):
        cell = {"available": True, "ciRequired": True}
        policy = {"schemaVersion": 1, "systems": {"aarch64-darwin": {"compilers": {"new-compiler": cell}},
                                                  "aarch64-linux": {"compilers": {"new-compiler": {**cell, "ciRequired": False}}}}}
        self.assertEqual(evidence.matrix(policy, {"aarch64-darwin": "macos"}),
                         {"include": [{"system": "aarch64-darwin", "runner": "macos", "compilers": ["new-compiler"]}]})
        with self.assertRaisesRegex(ValueError, "has no runner"):
            evidence.matrix(policy, {})

    def test_cache_collection_uses_validity_and_explicit_upstream(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            capabilities = root / "capabilities.json"
            capabilities.write_text(json.dumps(self.capabilities))
            output = root / "receipt.json"
            arguments = [str(SCRIPT), "cache", "--capabilities", str(capabilities),
                         "--compiler", "ghc9124", "--store", "local?root=/worker",
                         "--worker-identity", "fresh", "--receipt-location", "ci/cache",
                         "--out", str(output)]
            metadata = {path: {"narHash": "hash"} for path in ("bundle", "cabal", "ghc", "hls")}
            def observed(command):
                if command[:2] == ["nix", "path-info"]:
                    return subprocess.CompletedProcess(command, 0, json.dumps(metadata), "")
                return subprocess.CompletedProcess(command, 0, "[]", "substituted")
            # Local presence is answered only by check-validity. It must never
            # use path-info's exit code (which can be 0 for null metadata).
            missing = subprocess.CompletedProcess([], 1, "", "error: path 'output' is not valid")
            with mock.patch.object(evidence.sys, "argv", arguments), \
                 mock.patch.object(evidence, "native_system", return_value="aarch64-darwin"), \
                 mock.patch.object(evidence.subprocess, "run", return_value=missing) as validity, \
                 mock.patch.object(evidence, "run", side_effect=observed) as commands:
                evidence.main()
            self.assertEqual(validity.call_count, 4)
            self.assertTrue(all(call.args[0][0] == "nix-store" and "--check-validity" in call.args[0]
                                for call in validity.call_args_list))
            receipt = json.loads(output.read_text())
            self.assertEqual(len(receipt["initialValidity"]), 4)
            self.assertEqual(receipt["retrievalCaches"], [self.capabilities["cacheConfiguration"], evidence.UPSTREAM_CACHE])
            command = receipt["command"]
            self.assertEqual(command[command.index("substituters") + 1], "cache https://cache.nixos.org")
            self.assertEqual(command[command.index("--max-jobs") + 1], "0")
            self.assertEqual(command[command.index("--builders") + 1], "")
            self.assertTrue(any(call.args[0][0] == "nix-store" for call in commands.call_args_list))

            output.unlink()
            with mock.patch.object(evidence.sys, "argv", arguments), \
                 mock.patch.object(evidence, "native_system", return_value="aarch64-darwin"), \
                 mock.patch.object(evidence.subprocess, "run", return_value=missing), \
                 mock.patch.object(evidence, "run", return_value=subprocess.CompletedProcess([], 0, '{"bundle": null}', "")) as commands:
                with self.assertRaisesRegex(ValueError, "missing from the declared primary cache"):
                    evidence.main()
            self.assertEqual(commands.call_count, 1)
            self.assertFalse(output.exists())


if __name__ == "__main__":
    unittest.main()

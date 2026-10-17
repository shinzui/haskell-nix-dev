import importlib.util
import json
from pathlib import Path
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "finish-toolchain-smoke.py"
spec = importlib.util.spec_from_file_location("finish_smoke", SCRIPT)
finish = importlib.util.module_from_spec(spec)
spec.loader.exec_module(finish)


class AssemblyTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="toolchain-assembly-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.context = {"system": "fixture-system", "compilerKey": "fixture-ghc"}
        self.base = {"status": "passed", "probes": {name: {"status": "passed"}
                     for name in ("ghc-direct", "cabal-offline", "custom-setup")}}
        (self.root / "receipt.json").write_text(json.dumps(self.base))

    def write_hls(self, positive, negative):
        for name, receipt in (("hls", positive), ("hls-broken", negative)):
            directory = self.root / name
            directory.mkdir(exist_ok=True)
            (directory / "receipt.json").write_text(json.dumps(receipt))

    def test_unavailable_is_explicit_and_missing_program_probe_fails(self):
        policy = {"hlsAvailable": False, "hlsUnavailableReason": "not shipped"}
        result = finish.assemble(self.root, self.context, policy)
        self.assertEqual(result["probes"]["hls-session"]["status"], "not-available")
        self.base["probes"].pop("custom-setup")
        (self.root / "receipt.json").write_text(json.dumps(self.base))
        with self.assertRaisesRegex(ValueError, "Incomplete"):
            finish.assemble(self.root, self.context, policy)

    def test_version_or_pass_label_cannot_replace_editor_session(self):
        self.write_hls({"status": "passed", "serverVersion": "fake"},
                       {"status": "failed", "failure": "invalid-option"})
        with self.assertRaisesRegex(ValueError, "Incomplete native HLS"):
            finish.assemble(self.root, self.context, {"hlsAvailable": True})

    def test_broken_cradle_timeout_cannot_satisfy_negative_probe(self):
        positive = {"status": "passed", "initialized": True, "hover": {"contents": "Int"},
                    "typeErrorDiagnostics": [{"message": "type mismatch"}], "cleanShutdown": True}
        self.write_hls(positive, {"status": "failed", "failure": "TimeoutError: invalid-option"})
        with self.assertRaisesRegex(ValueError, "Timeout"):
            finish.assemble(self.root, self.context, {"hlsAvailable": True})
        self.write_hls(positive, {"status": "failed", "failure": "ValueError: invalid-option"})
        result = finish.assemble(self.root, self.context, {"hlsAvailable": True})
        self.assertEqual(result["probes"]["hls-session"]["status"], "passed")


if __name__ == "__main__":
    unittest.main()

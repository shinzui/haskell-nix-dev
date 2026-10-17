#!/usr/bin/env python3
"""Assemble observations only after all required native probes succeeded."""

import argparse
import json
from pathlib import Path


def assemble(output, context, policy):
    receipt = json.loads((output / "receipt.json").read_text())
    if receipt.get("status") != "passed" or any(
            receipt.get("probes", {}).get(name, {}).get("status") != "passed"
            for name in ("ghc-direct", "cabal-offline", "custom-setup")):
        raise ValueError("Incomplete compiler/Cabal/Setup execution")
    if policy["hlsAvailable"]:
        hls = json.loads((output / "hls/receipt.json").read_text())
        if not (hls.get("status") == "passed" and hls.get("initialized") is True
                and isinstance(hls.get("hover"), dict) and hls["hover"].get("contents")
                and isinstance(hls.get("typeErrorDiagnostics"), list) and hls["typeErrorDiagnostics"]
                and hls.get("cleanShutdown") is True):
            raise ValueError("Incomplete native HLS editor session")
        broken = output / "hls-broken"
        failed = json.loads((broken / "receipt.json").read_text())
        logs = "\n".join(p.read_text() for p in broken.iterdir() if p.suffix in (".json", ".log"))
        if failed.get("status") != "failed" or "invalid-option" not in logs:
            raise ValueError("Broken cradle was not rejected for its actual invocation error")
        if "Timeout" in failed.get("failure", ""):
            raise ValueError("Timeout cannot establish a correctly rejected cradle")
        receipt["probes"]["hls-session"] = {"status": "passed", "receipt": "hls/receipt.json"}
        receipt.setdefault("observations", {})["hlsSession"] = hls
    else:
        receipt["probes"]["hls-session"] = {"status": "not-available", "reason": policy["hlsUnavailableReason"]}
    receipt.update(context=context, nativeSystem=context["system"], compilerKey=context["compilerKey"])
    return receipt


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--context", required=True)
    parser.add_argument("--policy", required=True)
    args = parser.parse_args()
    receipt = assemble(args.output, json.loads(args.context), json.loads(args.policy))
    (args.output / "receipt.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
    print("TOOLCHAIN_SMOKE_RECEIPT=" + json.dumps(receipt, sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()

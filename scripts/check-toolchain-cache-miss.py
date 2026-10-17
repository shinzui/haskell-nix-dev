#!/usr/bin/env python3
"""Require a deliberate unpublished derivation to fail with every builder disabled."""

import argparse
import hashlib
import json
from pathlib import Path
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--capabilities", type=Path, required=True)
    parser.add_argument("--worker-identity", required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--store")
    args = parser.parse_args()
    if args.out.exists():
        raise ValueError("Use a new receipt output path")
    capabilities = json.loads(args.capabilities.read_text())
    cache = capabilities["cacheConfiguration"]
    store = ["--store", args.store] if args.store else []
    nonce = hashlib.sha256(args.worker_identity.encode()).hexdigest()[:24]
    attributes = {"name": "toolchain-deliberate-cache-miss-" + nonce,
                  "system": capabilities["system"], "builder": "/bin/sh",
                  "args": ["-c", "echo unexpected-local-build > $out"]}
    expression = "let d = builtins.derivation (builtins.fromJSON " + json.dumps(json.dumps(attributes)) + "); in { derivationPath = d.drvPath; outputPath = d.outPath; }"
    evaluate = ["nix", "eval", *store, "--json", "--expr", expression]
    result = subprocess.run(evaluate, capture_output=True, text=True, check=True, timeout=120)
    derivation = json.loads(result.stdout)
    validity = ["nix-store", *store, "--check-validity", derivation["outputPath"]]
    initial = subprocess.run(validity, capture_output=True, text=True, timeout=120)
    if initial.returncode == 0 or "is not valid" not in initial.stderr:
        raise ValueError("Cannot establish initial absence of deliberate cache miss")
    command = ["nix", "build", *store, "--no-link", "--json", "--max-jobs", "0", "--builders", "",
               "--option", "substituters", cache["url"] + " https://cache.nixos.org",
               "--option", "trusted-public-keys", cache["publicKey"] + " cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=",
               derivation["derivationPath"] + "^out"]
    result = subprocess.run(command, capture_output=True, text=True, timeout=120)
    final = subprocess.run(validity, capture_output=True, text=True, timeout=120)
    # A timeout, transport error, or unrelated evaluation failure cannot pass.
    if result.returncode == 0 or "max-jobs" not in result.stderr or final.returncode == 0 or "is not valid" not in final.stderr:
        raise ValueError("Expected disabled-builder cache miss was not observed: " + result.stderr)
    receipt = {"schemaVersion": 1, "kind": "expected-cache-miss", "status": "passed",
               "system": capabilities["system"], "workerIdentity": args.worker_identity,
               "derivation": derivation, "evaluationCommand": evaluate, "command": command,
               "exitCode": result.returncode, "stdout": result.stdout, "stderr": result.stderr,
               "initialValidity": {"exitCode": initial.returncode, "stderr": initial.stderr},
               "finalValidity": {"exitCode": final.returncode, "stderr": final.stderr},
               "collectorSha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest()}
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
    print(args.out)


if __name__ == "__main__":
    main()

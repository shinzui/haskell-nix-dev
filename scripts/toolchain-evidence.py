#!/usr/bin/env python3
"""Collect and validate toolchain observations; never infer execution from realization."""

import argparse
import hashlib
import json
from pathlib import Path
import platform
import re
import subprocess
import sys


# Cachix skips paths already published by its standard upstream. Keep this
# explicit rather than inheriting unrelated caches from a worker's configuration.
UPSTREAM_CACHE = {
    "url": "https://cache.nixos.org",
    "publicKey": "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=",
}


def read(path):
    return json.loads(Path(path).read_text())


def run(command):
    result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=3600)
    if result.returncode:
        sys.stderr.write(result.stderr)
        result.check_returncode()
    return result


def require(condition, message):
    if not condition:
        raise ValueError(message)


def matrix(policy, runners):
    require(policy.get("schemaVersion") == 1, "Unsupported policy schema")
    rows = []
    for system, data in sorted(policy["systems"].items()):
        compilers = [key for key, cell in sorted(data["compilers"].items()) if cell["ciRequired"]]
        if compilers:
            require(system in runners and isinstance(runners[system], str) and runners[system],
                    f"Required system {system} has no runner")
            require(all(data["compilers"][key]["available"] for key in compilers), "Required cell is unavailable")
            rows.append({"system": system, "runner": runners[system], "compilers": compilers})
    require(rows, "No required CI cells")
    return {"include": rows}


def verify(capabilities, key, receipt, kind):
    cell = capabilities["compilers"][key]
    require(cell["available"], "Cell is unavailable")
    require(receipt.get("schemaVersion") == 1 and receipt.get("kind") == kind, "Wrong receipt schema/kind")
    require(receipt.get("context") == cell["context"], "Receipt context is stale or has a wrong tool identity")
    require(all(isinstance(cell["context"].get(name), str) and cell["context"][name]
                for name in ("sourceRevision", "nixpkgsRevision", "toolRecipeDigest")), "Incomplete context")
    require(receipt.get("status") == "passed", "Receipt failed")
    require(receipt.get("nativeSystem") == capabilities["system"], "Wrong execution system")
    require(isinstance(receipt.get("receiptLocation"), str) and receipt["receiptLocation"], "Missing receipt location")
    if kind == "behavioral":
        required = ["ghc-direct", "cabal-offline", "custom-setup"] + (["hls-session"] if cell["hlsAvailable"] else [])
        require(all(receipt.get("probes", {}).get(name, {}).get("status") == "passed" for name in required), "Missing required probe")
        if not cell["hlsAvailable"]:
            require(receipt.get("probes", {}).get("hls-session", {}).get("status") == "not-available", "Unavailable HLS must be explicit")
        observed = receipt.get("observations", {})
        if cell["hlsAvailable"]:
            session = observed.get("hlsSession", {})
            require(session.get("status") == "passed" and session.get("initialized") is True
                    and isinstance(session.get("hover"), dict) and session["hover"].get("contents")
                    and isinstance(session.get("typeErrorDiagnostics"), list) and session["typeErrorDiagnostics"]
                    and session.get("cleanShutdown") is True
                    and session.get("compilerVersion") == cell["tools"]["compiler"]["version"],
                    "Missing or wrong native HLS session observations")
        require(isinstance(observed.get("setupCabalVersion"), str) and observed["setupCabalVersion"], "Missing boot Cabal version")
        require(observed.get("setupSupportedFormats") and "3.14" in observed["setupSupportedFormats"], "Missing required Setup format")
        require(observed.get("setupFormats", {}).get("99.0") == "unsupported-format", "Missing negative Setup format")
        require(observed.get("cabalExecutableFormats") == {"3.14": "passed", "3.16": "passed", "99.0": "unsupported-format"}, "Missing executable format observations")
        require(receipt.get("execution", {}).get("kind") in ("native", "translated"), "Missing execution qualification")
    elif kind == "cache":
        require(receipt.get("cacheConfiguration") == capabilities["cacheConfiguration"], "Wrong cache configuration")
        require(receipt.get("freshWorker") is True and receipt.get("localBuildsDisabled") is True, "Worker is not fresh or local builds are enabled")
        outputs = cell["context"]["outputs"]
        required = [outputs["bundle"]] + ([outputs["hls"]] if cell["hlsAvailable"] else [])
        require(all(path in receipt.get("initiallyAbsent", []) and path in receipt.get("substituted", []) for path in required), "Required outputs were not absent and retrieved")
        require(receipt.get("probes", {}).get("substitution", {}).get("status") == "passed", "Substitution failed")
        require(receipt.get("workerIdentity"), "Missing separate worker identity")
    else:
        raise ValueError("Unsupported receipt kind")
    return receipt


def native_system():
    machine = {"arm64": "aarch64", "AMD64": "x86_64"}.get(platform.machine(), platform.machine())
    return machine + "-" + platform.system().lower()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    discover = commands.add_parser("matrix")
    discover.add_argument("--policy", required=True)
    discover.add_argument("--runners", required=True)
    for name in ("behavior", "cache", "verify"):
        command = commands.add_parser(name)
        command.add_argument("--capabilities", required=True)
        command.add_argument("--compiler", required=True)
        if name == "verify":
            command.add_argument("--receipt", required=True)
        else:
            command.add_argument("--out", type=Path, required=True)
            command.add_argument("--receipt-location", required=True)
            command.add_argument("--worker-identity", required=True)
        if name == "behavior":
            command.add_argument("--log", required=True)
            command.add_argument("--execution-kind", choices=("native", "translated"), required=True)
        if name == "cache":
            command.add_argument("--store", help="Optional independent empty store URI")
    args = parser.parse_args()
    if args.command == "matrix":
        print(json.dumps(matrix(read(args.policy), read(args.runners)), sort_keys=True))
        return
    capabilities = read(args.capabilities)
    cell = capabilities["compilers"][args.compiler]
    if args.command == "verify":
        receipt = read(args.receipt)
        verify(capabilities, args.compiler, receipt, receipt.get("kind"))
        print("Matching complete " + receipt["kind"] + " receipt")
        return
    require(not args.out.exists(), "Use a new receipt output path")
    if args.command == "behavior":
        prefix = "TOOLCHAIN_SMOKE_RECEIPT="
        lines = [line.split(prefix, 1)[1] for line in Path(args.log).read_text().splitlines() if prefix in line]
        require(len(lines) == 1, "Expected exactly one complete smoke receipt in the original Nix build log")
        receipt = json.loads(lines[0])
        receipt.update(kind="behavioral", receiptLocation=args.receipt_location,
                       workerIdentity=args.worker_identity,
                       execution={"kind": args.execution_kind, "collectorSystem": native_system()})
        require(receipt["nativeSystem"] == native_system(), "Collector is not running on the declared system")
    else:
        require(native_system() == capabilities["system"], "Cache worker runs on the wrong system")
        cache = capabilities["cacheConfiguration"]
        outputs = cell["context"]["outputs"]
        paths = list(dict.fromkeys(value for value in outputs.values() if value is not None))
        required = [outputs["bundle"]] + ([outputs["hls"]] if cell["hlsAvailable"] else [])
        store = ["--store", args.store] if args.store else []
        absent = []
        initial_validity = []
        for path in paths:
            # New Nix path-info may return exit 0 with {path: null}. Ask the
            # local store's validity API; metadata availability is not presence.
            probe = ["nix-store", *store, "--check-validity", path]
            found = subprocess.run(probe, capture_output=True, text=True, timeout=120)
            initial_validity.append({"path": path, "command": probe, "exitCode": found.returncode,
                                     "stderr": found.stderr})
            if found.returncode:
                require(re.search(r"(?i)path .* is not valid", found.stderr),
                        "Cannot establish initial absence: " + found.stderr)
                absent.append(path)
        require(all(path in absent for path in required), "Bundle/HLS already present; this worker cannot prove fresh retrieval")
        primary_metadata = json.loads(run(["nix", "path-info", "--store", cache["url"], "--json", *required]).stdout)
        require(all(primary_metadata.get(path) is not None for path in required),
                "Required custom bundle/HLS outputs are missing from the declared primary cache")
        retrieval_caches = [cache, UPSTREAM_CACHE]
        command = ["nix", "build", *store, "--no-link", "--json", "--max-jobs", "0", "--builders", "",
                   "--option", "substituters", " ".join(item["url"] for item in retrieval_caches),
                   "--option", "trusted-public-keys", " ".join(item["publicKey"] for item in retrieval_caches), *paths]
        built = run(command)
        run(["nix-store", *store, "--check-validity", *paths])
        info = json.loads(run(["nix", "path-info", *store, "--json", *paths]).stdout)
        require(all(path in info and info[path] is not None for path in paths), "Retrieved output metadata incomplete")
        receipt = {"schemaVersion": 1, "kind": "cache", "status": "passed", "context": cell["context"],
                   "nativeSystem": capabilities["system"], "receiptLocation": args.receipt_location,
                   "workerIdentity": args.worker_identity, "freshWorker": True, "localBuildsDisabled": True,
                   "cacheConfiguration": cache, "initiallyAbsent": absent, "substituted": absent,
                   "retrievalCaches": retrieval_caches, "primaryCacheMetadata": primary_metadata,
                   "initialValidity": initial_validity,
                   "probes": {"substitution": {"status": "passed"}},
                   "command": command, "nixStdout": built.stdout, "nixStderr": built.stderr,
                   "metadata": info}
    receipt["collectorSha256"] = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
    verify(capabilities, args.compiler, receipt, receipt["kind"])
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
    print(args.out)


if __name__ == "__main__":
    main()

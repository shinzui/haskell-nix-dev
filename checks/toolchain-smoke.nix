{ pkgs, system, compilerKey, toolchain, policyCell, expectedVersion, context }:
assert policyCell.available;
pkgs.runCommand "toolchain-smoke-${compilerKey}"
{
  nativeBuildInputs = [ pkgs.python3 toolchain.compiler toolchain.cabal ];
  preferLocalBuild = true;
  allowSubstitutes = false;
}
  ''
        export LANG=C.UTF-8
        export HOME="$TMPDIR/home"
        mkdir -p "$HOME"
        python3 ${../scripts/check-toolchain-programs.py} \
          --compiler ${toolchain.compiler} --cabal ${toolchain.cabal} \
          --expected-version ${pkgs.lib.escapeShellArg expectedVersion} \
          --fixtures ${./fixtures/toolchain-smoke} --output "$out"
        ${pkgs.lib.optionalString policyCell.hlsAvailable ''
          python3 ${../scripts/check-hls-session.py} \
            --server ${toolchain.hls}/bin/haskell-language-server \
            --compiler ${toolchain.compiler} --expected-version ${pkgs.lib.escapeShellArg expectedVersion} \
            --fixtures ${./fixtures/toolchain-smoke/hls} --output "$out/hls"
          if python3 ${../scripts/check-hls-session.py} \
            --server ${toolchain.hls}/bin/haskell-language-server \
            --compiler ${toolchain.compiler} --expected-version ${pkgs.lib.escapeShellArg expectedVersion} \
            --fixtures ${./fixtures/toolchain-smoke/hls} --output "$out/hls-broken" --broken-cradle; then
            echo 'Broken HLS cradle falsely passed' >&2
            exit 1
          fi
          python3 - "$out/hls-broken" <<'PY'
      import json, pathlib, sys
      root = pathlib.Path(sys.argv[1])
      receipt = json.loads((root / "receipt.json").read_text())
      logs = "\n".join(p.read_text() for p in root.iterdir() if p.suffix in (".json", ".log"))
      assert receipt["status"] == "failed"
      assert "invalid-option" in logs, "Broken cradle did not fail for the deliberate invocation error"
      assert "TimeoutError" not in receipt.get("failure", ""), "Timeout cannot prove a correctly rejected cradle"
      PY
        ''}
    python3 - "$out" ${pkgs.lib.escapeShellArg (builtins.unsafeDiscardStringContext (builtins.toJSON context))} <<'PY'
      import json, pathlib, sys
      root = pathlib.Path(sys.argv[1])
      receipt = json.loads((root / "receipt.json").read_text())
      receipt["context"] = json.loads(sys.argv[2])
      hls_available = ${if policyCell.hlsAvailable then "True" else "False"}
      receipt["nativeSystem"] = ${builtins.toJSON system}
      receipt["compilerKey"] = ${builtins.toJSON compilerKey}
      receipt["probes"]["hls-session"] = (
          {"status": "passed", "receipt": "hls/receipt.json"} if hls_available else
          {"status": "not-available", "reason": ${builtins.toJSON policyCell.hlsUnavailableReason}}
      )
      (root / "receipt.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
      print("TOOLCHAIN_SMOKE_RECEIPT=" + json.dumps(receipt, sort_keys=True, separators=(",", ":")))
      PY
  ''

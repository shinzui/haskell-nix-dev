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
    ''}
    python3 ${../scripts/finish-toolchain-smoke.py} --output "$out" \
      --context ${pkgs.lib.escapeShellArg (builtins.unsafeDiscardStringContext (builtins.toJSON context))} \
      --policy ${pkgs.lib.escapeShellArg (builtins.toJSON policyCell)}
  ''

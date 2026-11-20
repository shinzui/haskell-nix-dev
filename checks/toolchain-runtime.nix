# Realizes and exercises one toolchain's runtimeCompiler (see `runtimeCompilerFor` in
# flake.nix). `nix flake check` builds this, so CI realizes the runtime compiler and
# cachix-action publishes it. The output links the compiler, so it stays in the check's
# closure. The check fails if the compiler's closure still contains a `-doc` output, if
# profiling interfaces were installed, or if `runghc` cannot run a program that uses a
# boot library from the compiler's own package database.
{ pkgs, compilerKey, runtimeCompiler, expectedVersion }:
let
  closure = pkgs.closureInfo { rootPaths = [ runtimeCompiler ]; };
in
pkgs.runCommand "toolchain-runtime-${compilerKey}"
{
  nativeBuildInputs = [ runtimeCompiler ];
  passthru = { inherit runtimeCompiler; };
} ''
  set -euo pipefail
  fail() { echo "toolchain-runtime-${compilerKey}: $*" >&2; exit 1; }
  export HOME="$TMPDIR/home"
  mkdir -p "$HOME" "$TMPDIR/work"
  cd "$TMPDIR/work"

  version=$(ghc --numeric-version)
  [ "$version" = ${pkgs.lib.escapeShellArg expectedVersion} ] \
    || fail "expected GHC ${expectedVersion}, found $version"

  if grep -E -- '-doc$' ${closure}/store-paths; then
    fail "the runtime compiler closure still contains a documentation output"
  fi
  profiled=$(find ${runtimeCompiler}/lib -name '*.p_hi' -print -quit)
  [ -z "$profiled" ] || fail "profiling interfaces are installed, e.g. $profiled"

  printf '%s\n' \
    'import qualified Data.Map.Strict as Map' \
    'main :: IO ()' \
    'main = print (Map.toList (Map.fromList [(2 :: Int, "b"), (1, "a")]))' > Main.hs
  result=$(runghc Main.hs)
  [ "$result" = '[(1,"a"),(2,"b")]' ] || fail "unexpected runghc output: $result"

  mkdir -p "$out"
  ln -s ${runtimeCompiler} "$out/compiler"
  {
    echo "compiler: ${runtimeCompiler}"
    echo "version: $version"
    echo "closure-paths: $(wc -l < ${closure}/store-paths)"
    echo "closure-disk-usage-kib: $(du -skc $(cat ${closure}/store-paths) | tail -n 1 | cut -f1)"
    echo "runghc: $result"
  } > "$out/summary.txt"
  cat "$out/summary.txt"
''

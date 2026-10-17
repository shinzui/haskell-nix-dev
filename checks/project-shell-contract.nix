{ pkgs }:
let
  inherit (pkgs) lib;
  drv = name: { type = "derivation"; drvPath = "${name}.drv"; outPath = name; };
  compiler = (drv "compiler") // { pname = "ghc"; };
  otherCompiler = (drv "other-compiler") // { pname = "ghc"; };
  package = (drv "owned") // { pname = "owned"; inherit compiler; };
  environment = (drv "scoped-environment") // { NIX_GHC = "scoped-ghc"; LOCALE_ARCHIVE = "scoped-locale"; otherVariable = "ignored"; };
  nativePkgs = {
    path = "pinned-nixpkgs";
    lib.version = "fixture-version";
    stdenv = (drv "stdenv") // { hostPlatform.system = "fixture-system"; };
    cabal-install = drv "cabal";
    pkg-config = drv "pkg-config";
    zlib = drv "zlib";
    mkShell = args: args // (drv "shell") // args.passthru;
  };
  tools = {
    ghc9124 = { inherit compiler; ghc = "ghc9124"; cabal = nativePkgs.cabal-install; hls = (drv "hls") // { inherit compiler; }; };
    ghc9141 = { compiler = otherCompiler; ghc = "ghc9141"; cabal = nativePkgs.cabal-install; hls = null; };
  };
  cells = {
    ghc9124 = { available = true; hlsAvailable = true; hlsUnavailableReason = null; };
    ghc9141 = { available = true; hlsAvailable = false; hlsUnavailableReason = "not shipped"; };
  };
  construct = overrides: import ../lib/mkProjectShell.nix ({
    inherit lib;
    system = "fixture-system";
    pinnedPkgs = nativePkgs;
    toolchains = tools;
    policyCells = cells;
  } // overrides);
  scope = { ghc = compiler; owned = package; shellFor = _: environment; };
  arguments = { pkgs = nativePkgs; haskellPackages = scope; packages = p: [ p.owned ]; };
  run = changes: construct { } (arguments // changes);
  reject = changes: !(builtins.tryEval (builtins.deepSeq (run changes) true)).success;
  results = {
    usesScopedEnvironment = (run { }).inputsFrom == [ environment ];
    preservesCompilerVariables = (run { }).env == { NIX_GHC = "scoped-ghc"; LOCALE_ARCHIVE = "scoped-locale"; };
    independentHls = (run { }).hlsIdentity == tools.ghc9124.hls.drvPath;
    noBareCompiler = builtins.all (input: input.drvPath != compiler.drvPath) (run { }).nativeBuildInputs;
    missingHlsIsExplicit = reject { haskellPackages = scope // { ghc = otherCompiler; owned = package // { compiler = otherCompiler; }; }; withHls = true; };
    compilerOnlyDefault = (run { haskellPackages = scope // { ghc = otherCompiler; owned = package // { compiler = otherCompiler; }; }; }).hlsIdentity == null;
    wrongSystem = reject { pkgs = nativePkgs // { stdenv = nativePkgs.stdenv // { hostPlatform.system = "wrong-system"; }; }; };
    wrongUniverse = reject { pkgs = nativePkgs // { lib.version = "other-nixpkgs-version"; }; };
    equivalentSourceAlias = (run { pkgs = nativePkgs // { path = "same-source-alias"; }; }).compilerIdentity == compiler.drvPath;
    changedNativeTools = reject { pkgs = nativePkgs // { pkg-config = drv "other-pkg-config"; }; };
    unknownCompiler = reject { haskellPackages = scope // { ghc = drv "unavailable-compiler"; }; };
    emptySelection = reject { packages = _: [ ]; };
    invalidSelection = reject { packages = [ package ]; };
    wrongScopeMember = reject { packages = _: [ (package // { drvPath = "different-owned.drv"; }) ]; };
    incompatiblePackage = reject { packages = _: [ (package // { compiler = otherCompiler; }) ]; };
    invalidHlsOption = reject { withHls = "true"; };
    invalidExtraInputs = reject { extraBuildInputs = [ null ]; };
    invalidHook = reject { shellHook = false; };
    secondCompiler = reject { extraNativeBuildInputs = [ otherCompiler ]; };
    wrappedCompiler = reject { extraNativeBuildInputs = [ ((drv "wrapper") // { name = "ghc-9.12.4-with-packages"; }) ]; };
    inheritedWrappedCompiler = reject { inputsFrom = [ ((drv "inherited") // { nativeBuildInputs = [ ((drv "wrapper") // { name = "ghc-9.12.4-with-packages"; }) ]; }) ]; };
    inheritedCompiler = reject { inputsFrom = [ ((drv "inherited") // { buildInputs = [ compiler ]; }) ]; };
    repeatedShell = reject { inputsFrom = [ (drv "inherited") (drv "inherited") ]; };
    mismatchedHls = !(builtins.tryEval (builtins.deepSeq
      (construct { toolchains = tools // { ghc9124 = tools.ghc9124 // { hls = tools.ghc9124.hls // { compiler = otherCompiler; }; }; }; } arguments)
      true)).success;
    separateNativeAndBuildInputs = let shell = run { extraNativeBuildInputs = [ (drv "extra-tool") ]; extraBuildInputs = [ (drv "extra-library") ]; }; in
      builtins.elem "extra-tool.drv" (map (input: input.drvPath) shell.nativeBuildInputs)
      && map (input: input.drvPath) shell.buildInputs == [ "extra-library.drv" ];
  };
  failures = builtins.filter (name: !results.${name}) (builtins.attrNames results);
in
assert lib.assertMsg (failures == [ ]) "project-shell contract failures: ${lib.concatStringsSep ", " failures}";
pkgs.runCommand "project-shell-contract" { passthru = { inherit results; }; } ''
  echo '${builtins.toJSON results}'
  touch "$out"
''

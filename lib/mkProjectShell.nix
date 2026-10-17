# Caller-owned Haskell scope, pinned tooling, and no second compiler on PATH.
{ lib, system, pinnedPkgs, toolchains, policyCells }:
{ pkgs
, haskellPackages
, packages
, withHls ? null
, extraNativeBuildInputs ? [ ]
, extraBuildInputs ? [ ]
, inputsFrom ? [ ]
, shellHook ? ""
}:
let
  require = condition: message: lib.assertMsg condition "mkProjectShell: ${message}";
  derivations = values: builtins.isList values && builtins.all lib.isDerivation values;
  compiler = haskellPackages.ghc;
  matching = builtins.filter
    (key: toolchains.${key}.compiler.drvPath == compiler.drvPath)
    (builtins.attrNames toolchains);
  key =
    if builtins.length matching == 1 then builtins.head matching
    else throw "mkProjectShell: supplied scope compiler has no unique available toolchain cell on ${system}";
  cell = policyCells.${key};
  tools = toolchains.${key};
  useHls = if withHls == null then cell.hlsAvailable else withHls;
  owned = packages haskellPackages;
  fromScope = package: package ? pname && package ? compiler
    && package.compiler.drvPath == compiler.drvPath
    && builtins.hasAttr package.pname haskellPackages
    && haskellPackages.${package.pname}.drvPath == package.drvPath;
  # Identical flake revisions/NARs can have different materialized path aliases.
  # Match the declared package-set version and operative native/tool identities.
  sameUniverse = pkgs.lib.version == pinnedPkgs.lib.version
    && pkgs.stdenv.drvPath == pinnedPkgs.stdenv.drvPath
    && pkgs.cabal-install.drvPath == tools.cabal.drvPath
    && pkgs.pkg-config.drvPath == pinnedPkgs.pkg-config.drvPath
    && pkgs.zlib.drvPath == pinnedPkgs.zlib.drvPath;
  inheritedInputs = lib.concatMap
    (shell: lib.concatMap (field: shell.${field} or [ ])
      [ "nativeBuildInputs" "buildInputs" "propagatedNativeBuildInputs" "propagatedBuildInputs" ])
    inputsFrom;
  bareCompilers = map (toolchain: toolchain.compiler.drvPath) (builtins.attrValues toolchains);
  anotherCompiler = input: input != null && builtins.isAttrs input
    && ((input.pname or null) == "ghc"
    || builtins.elem (input.drvPath or null) bareCompilers
    || (lib.hasPrefix "ghc-" (input.name or "")
    && lib.hasSuffix "-with-packages" (input.name or "")));
  environment = haskellPackages.shellFor {
    packages = _: owned;
    withHoogle = false;
  };
  inheritedIdentities = map (shell: shell.drvPath) inputsFrom;
in
assert require (builtins.isAttrs pkgs && pkgs ? stdenv && pkgs ? lib && pkgs.lib ? version)
  "pkgs must identify its pinned package universe";
assert require (pkgs.stdenv.hostPlatform.system == system) "pkgs has the wrong system; expected ${system}";
assert require (builtins.isAttrs haskellPackages && haskellPackages ? ghc && haskellPackages ? shellFor)
  "a Haskell scope with ghc and shellFor is required";
assert require (builtins.isFunction packages) "packages must select project packages from the supplied scope";
assert require (withHls == null || builtins.isBool withHls) "withHls must be a boolean";
assert require (derivations extraNativeBuildInputs && derivations extraBuildInputs && derivations inputsFrom)
  "extra inputs and inputsFrom must be lists of derivations";
assert require (builtins.isString shellHook) "shellHook must be a string";
assert require sameUniverse "pkgs differs from the toolchain's pinned native inputs";
assert require (cell.available && tools.ghc == key) "unknown or unavailable compiler cell ${key}";
assert require (derivations owned && owned != [ ] && builtins.all fromScope owned)
  "packages must be nonempty, compiler-compatible members of the supplied scope";
assert require (!useHls || (cell.hlsAvailable && tools.hls != null))
  "HLS unavailable for ${key} on ${system}: ${cell.hlsUnavailableReason or "no matching server"}";
assert require (tools.hls == null || tools.hls.compiler.drvPath == compiler.drvPath)
  "the independent HLS component has a different compiler identity";
assert require (lib.unique inheritedIdentities == inheritedIdentities)
  "inputsFrom contains the same shell more than once";
assert require (!(builtins.any anotherCompiler (extraNativeBuildInputs ++ extraBuildInputs ++ inheritedInputs)))
  "extra or inherited inputs introduce a second compiler; use the scoped shellFor compiler";
pkgs.mkShell {
  # mkShell merges all four dependency classes and hooks once. It does not copy
  # arbitrary variables from shellFor, so preserve its scoped compiler settings.
  env = lib.filterAttrs
    (name: _: lib.hasPrefix "NIX_GHC" name || name == "LOCALE_ARCHIVE")
    environment;
  inputsFrom = [ environment ] ++ inputsFrom;
  nativeBuildInputs = [ tools.cabal pkgs.pkg-config ]
    ++ lib.optional useHls tools.hls ++ extraNativeBuildInputs;
  buildInputs = extraBuildInputs;
  shellHook = ''
    export LANG=en_US.UTF-8
    # Haskell build tools (including HLS) can propagate bare GHC onto PATH.
    # Keep their closures unchanged while selecting this scope's wrapper.
    projectShellPath=${lib.escapeShellArg (builtins.dirOf environment.NIX_GHC)}
    projectShellRemaining=$PATH
    # Parse literal entries; word splitting would expand wildcard characters.
    while :; do
      case "$projectShellRemaining" in
        *:*)
          projectShellEntry=''${projectShellRemaining%%:*}
          projectShellRemaining=''${projectShellRemaining#*:}
          projectShellMore=yes
          ;;
        *)
          projectShellEntry=$projectShellRemaining
          projectShellMore=no
          ;;
      esac
      case "$projectShellEntry" in
        ${lib.escapeShellArg "${compiler}/bin"}|${lib.escapeShellArg (builtins.dirOf environment.NIX_GHC)}) ;;
        *) projectShellPath="$projectShellPath:$projectShellEntry" ;;
      esac
      test "$projectShellMore" = yes || break
    done
    export PATH="$projectShellPath"
    unset projectShellPath projectShellRemaining projectShellEntry projectShellMore
  '' + shellHook;
  passthru = {
    compilerKey = key;
    compilerIdentity = builtins.unsafeDiscardStringContext compiler.drvPath;
    projectPackages = owned;
    projectEnvironment = environment;
    hlsIdentity = if useHls then builtins.unsafeDiscardStringContext tools.hls.drvPath else null;
  };
}

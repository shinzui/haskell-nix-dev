{ lib }:
{ policy
, system
, toolchains
, bundles ? { }
, nixpkgsRevision ? null
, sourceRevision ? null
, cacheConfiguration ? null
, evidence ? { }
}:
let
  validated = (import ./validateToolchainPolicy.nix { inherit lib; }) policy;
  cells = validated.systems.${system}.compilers or
    (throw "toolchainCapabilities: undeclared system ${system}");
  tool = package: if package == null then null else {
    version = package.version or null;
    drvPath = package.drvPath;
    outputPath = package.outPath;
  };
  text = value: builtins.isString value && value != "";
  unknown = reason: { status = "unknown"; inherit reason; receiptLocation = null; };
  capability = key: cell:
    let
      tools =
        if cell.available then {
          compiler = tool toolchains.${key}.compiler;
          cabal = tool toolchains.${key}.cabal;
          hls = if toolchains.${key}.hls == null then null else
          (tool toolchains.${key}.hls) // { compilerIdentity = toolchains.${key}.hls.compiler.drvPath; };
          bundle = tool (bundles.${key} or null);
        } else { compiler = null; cabal = null; hls = null; bundle = null; };
      actualMatches = !cell.available || (
        tools.compiler.version == validated.compilers.${key}.expectedVersion
          && (tools.hls != null) == cell.hlsAvailable
          && (tools.hls == null || tools.hls.compilerIdentity == tools.compiler.drvPath)
      );
      derivations = lib.mapAttrs (_: value: if value == null then null else value.drvPath) tools;
      outputs = lib.mapAttrs (_: value: if value == null then null else value.outputPath) tools;
      toolRecipeDigest = builtins.hashString "sha256" (builtins.toJSON {
        inherit system key nixpkgsRevision derivations;
        policy = builtins.removeAttrs cell [ "hlsUnavailableReason" ];
      });
      context = {
        inherit system nixpkgsRevision sourceRevision toolRecipeDigest derivations outputs;
        compilerKey = key;
      };
      supplied =
        if builtins.isAttrs evidence && builtins.isAttrs (evidence.${key} or null)
        then evidence.${key} else { };
      matches = kind: receipt: builtins.isAttrs receipt
        && (receipt.schemaVersion or null) == 1 && (receipt.kind or null) == kind
        && text sourceRevision && text nixpkgsRevision
        && (receipt.context or null) == context
        && text (receipt.receiptLocation or null);
      required = [ "ghc-direct" "cabal-offline" "custom-setup" ]
        ++ lib.optional cell.hlsAvailable "hls-session";
      behavioral = supplied.behavioral or null;
      behaviorMatches = cell.available && matches "behavioral" behavioral
        && (behavioral.status or null) == "passed"
        && builtins.isAttrs (behavioral.probes or null)
        && builtins.isAttrs (behavioral.observations or null)
        && builtins.all (name: (behavioral.probes.${name}.status or null) == "passed") required
        && (behavioral.nativeSystem or null) == system
        && builtins.elem (behavioral.execution.kind or null) [ "native" "translated" ]
        && text (behavioral.observations.setupCabalVersion or null)
        && builtins.isList (behavioral.observations.setupSupportedFormats or null)
        && behavioral.observations.setupSupportedFormats != [ ]
        && builtins.all text behavioral.observations.setupSupportedFormats
        && (if cell.hlsAvailable then
        let session = behavioral.observations.hlsSession or null;
        in builtins.isAttrs session
          && (session.status or null) == "passed" && (session.initialized or false) == true
          && (session.compilerVersion or null) == tools.compiler.version
          && builtins.isAttrs (session.hover or null) && (session.hover.contents or null) != null
          && builtins.isList (session.typeErrorDiagnostics or null) && session.typeErrorDiagnostics != [ ]
          && (session.cleanShutdown or false) == true
      else (behavioral.probes.hls-session.status or null) == "not-available");
      cache = supplied.cache or null;
      requiredSubstitutions = lib.filter (value: value != null) [ outputs.bundle outputs.hls ];
      cacheMatches = matches "cache" cache
        && (cache.status or null) == "passed"
        && (cache.nativeSystem or null) == system
        && cacheConfiguration != null && (cache.cacheConfiguration or null) == cacheConfiguration
        && (cache.freshWorker or false) == true && (cache.localBuildsDisabled or false) == true
        && (cache.probes.substitution.status or null) == "passed"
        && builtins.isList (cache.initiallyAbsent or null) && builtins.isList (cache.substituted or null)
        && requiredSubstitutions != [ ]
        && builtins.all
        (path: builtins.elem path (cache.initiallyAbsent or [ ]) && builtins.elem path (cache.substituted or [ ]))
        requiredSubstitutions;
    in
    assert lib.assertMsg actualMatches "toolchainCapabilities.${system}.${key}: actual tools differ from declared versions/HLS availability";
    cell // {
      inherit tools context;
      compilerKey = key;
      setupCabalVersion = if behaviorMatches then behavioral.observations.setupCabalVersion else null;
      setupSupportedFormats = if behaviorMatches then behavioral.observations.setupSupportedFormats else null;
      behaviorEvidence =
        if behaviorMatches then {
          status = "passed";
          receiptLocation = behavioral.receiptLocation;
          inherit (behavioral) execution;
        } else unknown "No complete native behavioral receipt matches these exact inputs.";
      cacheEvidence =
        if cacheMatches then {
          status = "passed";
          receiptLocation = cache.receiptLocation;
        } else unknown "No fresh-worker substitution receipt matches these exact inputs.";
    };
in
{
  schemaVersion = 1;
  inherit system cacheConfiguration;
  defaultGhc = validated.defaultGhc;
  compilers = lib.mapAttrs capability cells;
}

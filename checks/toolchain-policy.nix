{ pkgs }:
let
  inherit (pkgs) lib;
  policy = import ../config/toolchain-policy.nix;
  validate = import ../lib/validateToolchainPolicy.nix { inherit lib; };
  capabilities = import ../lib/mkToolchainCapabilities.nix { inherit lib; };
  rejects = value: !(builtins.tryEval (builtins.deepSeq value true)).success;
  fake = name: version: { inherit version; drvPath = "/fixture/${name}.drv"; outPath = "/fixture/${name}"; };
  toolchains = {
    ghc9124 = {
      compiler = fake "ghc9124" "9.12.4";
      cabal = fake "cabal" "3.16.1.0";
      hls = (fake "hls" "2.13.0.0") // { compiler = fake "ghc9124" "9.12.4"; };
    };
    ghc9141 = {
      compiler = fake "ghc9141" "9.14.1";
      cabal = fake "cabal" "3.16.1.0";
      hls = null;
    };
  };
  arguments = {
    inherit policy toolchains;
    system = "aarch64-darwin";
    bundles = {
      ghc9124 = fake "bundle9124" "1";
      ghc9141 = fake "bundle9141" "1";
    };
    sourceRevision = "fixture-source";
    nixpkgsRevision = "fixture-nixpkgs";
    cacheConfiguration = { url = "fixture:cache"; publicKey = "fixture-key"; };
  };
  initial = capabilities arguments;
  context = initial.compilers.ghc9124.context;
  behavioral = {
    schemaVersion = 1;
    kind = "behavioral";
    status = "passed";
    inherit context;
    nativeSystem = "aarch64-darwin";
    execution.kind = "native";
    receiptLocation = "fixture:behavioral";
    probes = lib.genAttrs [ "ghc-direct" "cabal-offline" "custom-setup" "hls-session" ] (_: { status = "passed"; });
    observations = {
      setupCabalVersion = "3.14.2.0";
      setupSupportedFormats = [ "3.14" ];
      hlsSession = {
        status = "passed";
        initialized = true;
        compilerVersion = "9.12.4";
        hover.contents = "answer :: Int";
        typeErrorDiagnostics = [{ message = "expected Int; actual String"; }];
        cleanShutdown = true;
      };
    };
  };
  cache = {
    schemaVersion = 1;
    kind = "cache";
    status = "passed";
    inherit context;
    nativeSystem = "aarch64-darwin";
    receiptLocation = "fixture:cache";
    freshWorker = true;
    inherit (arguments) cacheConfiguration;
    localBuildsDisabled = true;
    probes.substitution.status = "passed";
    initiallyAbsent = [ context.outputs.bundle context.outputs.hls ];
    substituted = [ context.outputs.bundle context.outputs.hls ];
  };
  observed = extra: (capabilities (arguments // {
    evidence.ghc9124 = { inherit behavioral cache; } // extra;
  })).compilers.ghc9124;
  changeCell = update: policy // {
    systems = policy.systems // {
      aarch64-darwin.compilers = policy.systems.aarch64-darwin.compilers // {
        ghc9141 = policy.systems.aarch64-darwin.compilers.ghc9141 // update;
      };
    };
  };
  unavailableArguments = arguments // { policy = changeCell { available = false; ciRequired = false; }; };
  unavailableContext = (capabilities unavailableArguments).compilers.ghc9141.context;
  unavailableObserved = (capabilities (unavailableArguments // {
    evidence.ghc9141.behavioral = behavioral // { context = unavailableContext; };
  })).compilers.ghc9141;
  results = {
    cacheConfigurationMatchesAdvertised =
      (import ../flake.nix).nixConfig.extra-substituters == [ (import ../config/cache.nix).url ]
      && (import ../flake.nix).nixConfig.extra-trusted-public-keys == [ (import ../config/cache.nix).publicKey ];
    valid = validate policy == policy;
    invalidDefault = rejects (validate (policy // { defaultGhc = "ghc999"; }));
    missingVersion = rejects (validate (policy // { compilers.ghc9124 = { }; }));
    wrongVersion = rejects (validate (policy // { compilers.ghc9124.expectedVersion = "9.12.5"; }));
    unknownCompiler = rejects (validate (policy // { systems.aarch64-darwin.compilers.ghc999 = { }; }));
    unavailableCI = rejects (validate (changeCell { available = false; }));
    unavailableHLS = rejects (validate (changeCell { available = false; ciRequired = false; hlsAvailable = true; }));
    missingHLSReason = rejects (validate (changeCell { hlsUnavailableReason = ""; }));
    unknownSystem = rejects (capabilities (arguments // { system = "invalid-platform"; }));
    actualVersionMismatch = rejects (capabilities (arguments // {
      toolchains = toolchains // { ghc9124 = toolchains.ghc9124 // { compiler = fake "wrong" "9.12.5"; }; };
    }));
    compilerOnly = initial.compilers.ghc9141.tools.hls == null
      && !initial.compilers.ghc9141.hlsAvailable;
    unknownSetup = initial.compilers.ghc9124.setupCabalVersion == null
      && initial.compilers.ghc9124.setupSupportedFormats == null;
    unknownEvidence = initial.compilers.ghc9124.behaviorEvidence.status == "unknown"
      && initial.compilers.ghc9124.cacheEvidence.status == "unknown";
    jsonOnly = builtins.fromJSON (builtins.toJSON initial) == initial;
    matchingEvidence = (observed { }).behaviorEvidence.status == "passed"
      && (observed { }).cacheEvidence.status == "passed"
      && (observed { }).setupCabalVersion == "3.14.2.0";
    missingProbe = (observed {
      behavioral = behavioral // { probes = builtins.removeAttrs behavioral.probes [ "hls-session" ]; };
    }).behaviorEvidence.status == "unknown";
    staleEvidence = (observed {
      behavioral = behavioral // { context = context // { sourceRevision = "stale"; }; };
    }).setupCabalVersion == null;
    notFresh = (observed { cache = cache // { freshWorker = false; }; }).cacheEvidence.status == "unknown";
    noSubstitution = (observed { cache = cache // { substituted = [ ]; }; }).cacheEvidence.status == "unknown";
    wrongCache = (observed { cache = cache // { cacheConfiguration.url = "another-cache"; }; }).cacheEvidence.status == "unknown";
    malformedEvidence = (capabilities (arguments // { evidence.ghc9124 = "invalid"; })).compilers.ghc9124.behaviorEvidence.status == "unknown";
    malformedCache = (observed { cache = cache // { freshWorker = "true"; }; }).cacheEvidence.status == "unknown";
    incompleteSetup = (observed {
      behavioral = behavioral // { observations = { }; };
    }).behaviorEvidence.status == "unknown";
    missingHlsObservation = (observed {
      behavioral = behavioral // { observations = builtins.removeAttrs behavioral.observations [ "hlsSession" ]; };
    }).behaviorEvidence.status == "unknown";
    wrongHlsCompilerObservation = (observed {
      behavioral = behavioral // {
        observations = behavioral.observations // {
          hlsSession = behavioral.observations.hlsSession // { compilerVersion = "9.14.1"; };
        };
      };
    }).behaviorEvidence.status == "unknown";
    missingHlsDiagnosticObservation = (observed {
      behavioral = behavioral // {
        observations = behavioral.observations // {
          hlsSession = behavioral.observations.hlsSession // { typeErrorDiagnostics = [ ]; };
        };
      };
    }).behaviorEvidence.status == "unknown";
    missingExecutionQualification = (observed {
      behavioral = builtins.removeAttrs behavioral [ "execution" ];
    }).behaviorEvidence.status == "unknown";
    unavailableCannotClaimBehavior = unavailableObserved.behaviorEvidence.status == "unknown"
      && unavailableObserved.setupCabalVersion == null;
  };
  failures = builtins.filter (name: !results.${name}) (builtins.attrNames results);
in
assert lib.assertMsg (failures == [ ]) "toolchain-policy fixtures failed: ${lib.concatStringsSep ", " failures}";
pkgs.runCommand "toolchain-policy" { passthru = { inherit results; }; } ''
  echo '${builtins.toJSON results}'
  touch "$out"
''

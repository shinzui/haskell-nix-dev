{
  description = "Reusable multi-version GHC/HLS/cabal toolchains for Haskell projects";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/d5dfd8e6716dde34398bc14bc87c10dece9c8c68";
  inputs.flake-utils.url = "github:numtide/flake-utils";
  inputs.treefmt-nix.url = "github:numtide/treefmt-nix";

  # Inputs this flake does not use itself, carried here so that consumers can reach them
  # with `follows = "haskell-nix-dev/<name>"` instead of declaring their own `url`. A
  # consumer that follows every module-owned input has exactly ONE pin of its own — this
  # flake's rev — so its whole locked graph is a pure function of that rev and cannot drift
  # input by input. Both are pointed at this flake's nixpkgs, which is the same nixpkgs
  # consumers follow, so nothing in the graph pulls in a second one.
  inputs.flake-parts.url = "github:hercules-ci/flake-parts";
  inputs.flake-parts.inputs.nixpkgs-lib.follows = "nixpkgs";
  inputs.pre-commit-hooks.url = "github:cachix/git-hooks.nix";
  inputs.pre-commit-hooks.inputs.nixpkgs.follows = "nixpkgs";

  # The Cachix substituter and its public key, so consumers pull prebuilt toolchains
  # (notably the ghc9124 HLS, built from source) instead of compiling them. Populated by CI
  # (.github/workflows/build.yml). nixConfig is only honored for users who trust this flake;
  # see the README "Binary cache" section for the nix.conf / `cachix use shinzui` setup.
  nixConfig = {
    extra-substituters = [ "https://shinzui.cachix.org" ];
    extra-trusted-public-keys = [ "shinzui.cachix.org-1:QEmAoJrA9WwLP0uxfDgktLi2BRrcvQQWdz8NzcMg4/E=" ];
  };

  outputs = { self, nixpkgs, flake-utils, treefmt-nix, ... }:
    let
      cacheConfiguration = import ./config/cache.nix;
      toolchainPolicy = (import ./lib/validateToolchainPolicy.nix { lib = nixpkgs.lib; })
        (import ./config/toolchain-policy.nix);
      supportedGhcs = builtins.attrNames toolchainPolicy.compilers;
      inherit (toolchainPolicy) defaultGhc;
      systems = builtins.attrNames toolchainPolicy.systems;
      perSystem = flake-utils.lib.eachSystem systems (system:
        let
          pkgs = import nixpkgs { inherit system; };

          hlsSupported = ghc: toolchainPolicy.systems.${system}.compilers.${ghc}.hlsAvailable;
          availableGhcs = builtins.filter
            (ghc: toolchainPolicy.systems.${system}.compilers.${ghc}.available)
            supportedGhcs;

          # For one GHC attribute, gather the toolchain components. `hls` is null for GHCs not in
          # hlsGhcs (currently ghc9141, whose HLS is unbuildable in nixpkgs).
          #
          # HLS profiling note: GHC 9.12.4 panics compiling ghcide's *profiling* objects on
          # aarch64-darwin, and ghcide/HLS are absent from cache.nixos.org, so HLS always
          # builds from source and always panics. Profiling libraries are useless for an editor
          # backend, so we disable library profiling on ghcide and the hls-* packages (and on
          # HLS itself). This keeps the leaf dependencies profiled+cached while rebuilding only
          # a handful of derivations. See the ExecPlan Decision Log / Surprises & Discoveries.
          toolchainFor = ghc:
            let
              hl = pkgs.haskell.lib;
              hp = pkgs.haskell.packages.${ghc}.extend (hself: hsuper:
                let
                  names = builtins.filter
                    (n: n == "ghcide" || pkgs.lib.hasPrefix "hls-" n)
                    (builtins.attrNames hsuper);
                in
                builtins.listToAttrs (map
                  (n: {
                    name = n;
                    value = hl.disableLibraryProfiling hsuper.${n};
                  })
                  names));
            in
            {
              inherit ghc;
              compiler = hp.ghc;
              runtimeCompiler = runtimeCompilerFor hp.ghc;
              hls =
                if hlsSupported ghc
                then hl.disableLibraryProfiling hp.haskell-language-server
                else null;
              cabal = pkgs.cabal-install;
            };

          # A runtime-only rebuild of a toolchain compiler for consumers that only *run* Haskell
          # (for example `runghc` inside a minimal image): same source, version and pinned
          # nixpkgs as `compiler`, but without profiling libraries or any documentation, so its
          # closure no longer drags in the multi-hundred-MiB `doc` output. nixpkgs'
          # `enableDocs = false` alone only drops the sphinx manuals (hadrian
          # `--docs=no-sphinx`); library Haddocks are still built and GHC's package database
          # keeps referencing them, so hadrian's docs selection is forced to `none` as well.
          # See docs/plans/6-publish-a-docs-free-runtime-ghc-for-each-toolchain-compiler.md.
          runtimeCompilerFor = compiler:
            let
              base = compiler.override { enableDocs = false; enableProfiledLibs = false; };
              docsFlags = builtins.filter (pkgs.lib.hasPrefix "--docs=") base.hadrianFlags;
            in
            assert pkgs.lib.assertMsg (builtins.length docsFlags == 1)
              "runtimeCompiler: expected exactly one hadrian --docs= flag for ${compiler.name}, found ${builtins.toJSON docsFlags}";
            base.overrideAttrs (old: {
              hadrianFlags = map
                (flag: if pkgs.lib.hasPrefix "--docs=" flag then "--docs=none" else flag)
                old.hadrianFlags;
            });

          toolchains = pkgs.lib.genAttrs availableGhcs toolchainFor;

          # The contract EP-3 (the seihou template) consumes. Keep these parameter names exactly.
          # withHls defaults to whether that GHC actually ships HLS (see hlsGhcs); a GHC without
          # HLS yields a compiler+cabal shell. Passing withHls = true for such a GHC is a no-op
          # (there is no buildable HLS to add) rather than an error.
          mkDevShell =
            { ghc ? defaultGhc
            , extraNativeBuildInputs ? [ ]
            , withHls ? hlsSupported ghc
            , shellHook ? ""
            }:
            let t = toolchains.${ghc};
            in pkgs.mkShell {
              nativeBuildInputs =
                [ t.compiler t.cabal pkgs.pkg-config pkgs.zlib ]
                ++ pkgs.lib.optional (withHls && t.hls != null) t.hls
                ++ extraNativeBuildInputs;
              shellHook = ''
                export LANG=en_US.UTF-8
              '' + shellHook;
            };

          mkProjectShell = import ./lib/mkProjectShell.nix {
            lib = pkgs.lib;
            inherit system toolchains;
            pinnedPkgs = pkgs;
            policyCells = toolchainPolicy.systems.${system}.compilers;
          };

          mkShellForGhc = ghc: mkDevShell { inherit ghc; };

          # A single buildable derivation per GHC bundling compiler + cabal (+ HLS where shipped),
          # so a CI job (EP-2) can `nix build` one target to realize and cache the whole toolchain.
          toolchainPackage = ghc:
            let t = toolchains.${ghc};
            in pkgs.buildEnv {
              name = "haskell-toolchain-${ghc}";
              paths = [ t.compiler t.cabal ] ++ pkgs.lib.optional (t.hls != null) t.hls;
            };
          bundles = pkgs.lib.genAttrs availableGhcs toolchainPackage;
          toolchainCapabilitiesWithEvidence = evidence: (import ./lib/mkToolchainCapabilities.nix { lib = pkgs.lib; }) {
            inherit system toolchains bundles cacheConfiguration evidence;
            policy = toolchainPolicy;
            nixpkgsRevision = nixpkgs.rev;
            sourceRevision = self.rev or self.dirtyRev or null;
          };
          toolchainCapabilities = toolchainCapabilitiesWithEvidence { };

          treefmtEval = treefmt-nix.lib.evalModule pkgs {
            projectRootFile = "flake.nix";
            programs.nixpkgs-fmt.enable = true;
          };
        in
        {
          formatter = treefmtEval.config.build.wrapper;

          lib = {
            inherit mkDevShell mkProjectShell toolchainCapabilities toolchainCapabilitiesWithEvidence;
            ghcVersions = toolchains;
            inherit defaultGhc;
          };

          devShells =
            (pkgs.lib.genAttrs availableGhcs mkShellForGhc)
            // { default = mkShellForGhc defaultGhc; };

          packages =
            (pkgs.lib.mapAttrs'
              (ghc: bundle: pkgs.lib.nameValuePair "toolchain-${ghc}" bundle)
              bundles)
            // { default = bundles.${defaultGhc}; };

          checks = pkgs.lib.mapAttrs'
            (ghc: bundle: pkgs.lib.nameValuePair "toolchain-${ghc}" bundle)
            bundles // (pkgs.lib.genAttrs (map (ghc: "toolchain-smoke-${ghc}") availableGhcs)
            (name:
              let ghc = pkgs.lib.removePrefix "toolchain-smoke-" name;
              in import ./checks/toolchain-smoke.nix {
                inherit pkgs system;
                compilerKey = ghc;
                toolchain = toolchains.${ghc};
                policyCell = toolchainPolicy.systems.${system}.compilers.${ghc};
                expectedVersion = toolchainPolicy.compilers.${ghc}.expectedVersion;
                context = toolchainCapabilities.compilers.${ghc}.context;
              })) // (pkgs.lib.mapAttrs'
            (ghc: toolchain: pkgs.lib.nameValuePair "toolchain-runtime-${ghc}"
              (import ./checks/toolchain-runtime.nix {
                inherit pkgs;
                compilerKey = ghc;
                inherit (toolchain) runtimeCompiler;
                expectedVersion = toolchainPolicy.compilers.${ghc}.expectedVersion;
              }))
            toolchains) // {
            project-shell-contract = import ./checks/project-shell-contract.nix { inherit pkgs; };
            toolchain-policy = import ./checks/toolchain-policy.nix { inherit pkgs; };
            docs-adr-profile = import ./checks/docs-adr-profile.nix { inherit pkgs; };
          };
        });
    in
    perSystem // { lib = perSystem.lib // { inherit toolchainPolicy; }; };
}

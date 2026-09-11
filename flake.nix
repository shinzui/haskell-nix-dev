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
      # Canonical set of supported GHC attribute names. To add or drop a version,
      # edit this list (and keep defaultGhc pointing at a member). ghc9124 (9.12.4) is the
      # default; ghc9141 (9.14.1) is the secondary, exposed as `nix develop .#ghc9141` for
      # building/testing libraries against 9.14.
      supportedGhcs = [ "ghc9124" "ghc9141" ];
      defaultGhc = "ghc9124";

      # Subset of supportedGhcs that ship HLS (the editor language server). HLS for GHC 9.14
      # is currently unbuildable from nixpkgs: its dependency closure carries many stale
      # version bounds (base < 4.22, containers < 0.8, template-haskell < 2.24, time < 1.15,
      # hedgehog < 1.6) across ~19+ packages, and at least one (Cabal-syntax) resists
      # doJailbreak because a Hackage cabal-file revision re-imposes the bound. The GHC 9.14.1
      # *compiler* and cabal are fine and cached, so ghc9141 is provided as a compiler+cabal
      # toolchain without HLS. Add "ghc9141" here (a one-line change) once nixpkgs ships a
      # buildable 9.14 HLS. See the ExecPlan Decision Log / Surprises & Discoveries.
      hlsGhcs = [ "ghc9124" ];

      # flake-utils' defaultSystems minus x86_64-darwin, which nixpkgs 26.11 dropped
      # (evaluating any package there now throws).
      systems = [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ];
    in
    flake-utils.lib.eachSystem systems (system:
      let
        pkgs = import nixpkgs { inherit system; };

        # Whether we ship HLS for a given GHC attribute (see hlsGhcs above).
        hlsSupported = ghc: builtins.elem ghc hlsGhcs;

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
            hls =
              if hlsSupported ghc
              then hl.disableLibraryProfiling hp.haskell-language-server
              else null;
            cabal = pkgs.cabal-install;
          };

        toolchains = pkgs.lib.genAttrs supportedGhcs toolchainFor;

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

        mkShellForGhc = ghc: mkDevShell { inherit ghc; };

        # A single buildable derivation per GHC bundling compiler + cabal (+ HLS where shipped),
        # so a CI job (EP-2) can `nix build` one target to realize and cache the whole toolchain.
        toolchainPackage = ghc:
          let t = toolchains.${ghc};
          in pkgs.buildEnv {
            name = "haskell-toolchain-${ghc}";
            paths = [ t.compiler t.cabal ] ++ pkgs.lib.optional (t.hls != null) t.hls;
          };

        treefmtEval = treefmt-nix.lib.evalModule pkgs {
          projectRootFile = "flake.nix";
          programs.nixpkgs-fmt.enable = true;
        };
      in
      {
        formatter = treefmtEval.config.build.wrapper;

        lib = {
          inherit mkDevShell;
          ghcVersions = toolchains;
          inherit defaultGhc;
        };

        devShells =
          (pkgs.lib.genAttrs supportedGhcs mkShellForGhc)
          // { default = mkShellForGhc defaultGhc; };

        packages =
          (pkgs.lib.mapAttrs'
            (ghc: _: pkgs.lib.nameValuePair "toolchain-${ghc}" (toolchainPackage ghc))
            toolchains)
          // { default = toolchainPackage defaultGhc; };

        checks = pkgs.lib.mapAttrs'
          (ghc: _: pkgs.lib.nameValuePair "toolchain-${ghc}" (toolchainPackage ghc))
          toolchains;
      });
}

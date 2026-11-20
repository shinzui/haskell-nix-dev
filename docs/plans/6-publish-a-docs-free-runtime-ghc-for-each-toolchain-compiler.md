---
id: 6
slug: publish-a-docs-free-runtime-ghc-for-each-toolchain-compiler
title: "Publish a docs-free runtime GHC for each toolchain compiler"
kind: exec-plan
created_at: 2026-11-20T18:26:25Z
provenance:
  created_by:
    model: "claude-opus-5-5"
    harness: "claude-code"
    at: 2026-11-20T18:26:25Z
---

# Publish a docs-free runtime GHC for each toolchain compiler

This ExecPlan is a living document. The sections Progress, Surprises & Discoveries,
Decision Log, and Outcomes & Retrospective must be kept up to date as work proceeds.


## Purpose / Big Picture

Some consumers of this flake only need to *run* Haskell, not develop it. The first one is
Nagare (`mori://shinzui/nagare`). It plans a render-only `nagarectl-render` package that
runs a repository's untrusted `nagare/Config.hs` with `runghc` inside Kotei's
credential-free site-build images
(`mori://shinzui/kotei/plans/148-deploy-rendered-apps-and-static-sites-through-a-delegated-nagare-deployer`).
The stock GHC dominates those images. On x86_64-linux at the pinned nixpkgs, `ghc-9.12.4`
is 2.58 GiB, and the `ghc-9.12.4-doc` output that GHC's package database references adds
another 0.79 GiB. The whole closure is 3.73 GiB (measured on cache.nixos.org on 2026-11-20
by the Nagare session that asked for this change). Most of the compiler's own size comes from
profiling libraries, and most of the docs output is library Haddock HTML. A runtime needs
neither.

After this change, every available toolchain compiler on every system has a sibling
`lib.<system>.ghcVersions.<ghc>.runtimeCompiler`. It has the same GHC source, version and
pinned nixpkgs as `lib.<system>.ghcVersions.<ghc>.compiler`, but it is built with no
profiling libraries and no documentation, so its closure has no `-doc` store path. CI
builds it on the CI-required systems and publishes it to `https://shinzui.cachix.org`, so a
consumer can substitute it instead of compiling GHC. To see it working, build
`.#checks.x86_64-linux.toolchain-runtime-ghc9124`. It runs `runghc` on a small program
that uses the `containers` boot library and prints a summary of the compiler's closure.
Then query the cache for the compiler path and see a size well below 3.73 GiB.

The nixpkgs pin (`d5dfd8e6716dde34398bc14bc87c10dece9c8c68`) does not move. Nagare follows
this flake's nixpkgs, and moving the pin would rebuild Nagare's entire Haskell package set.


## Progress

- [x] (2026-11-20 18:10Z) Confirmed that `pkgs.haskell.compiler.<ghc>.override { enableDocs = false; enableProfiledLibs = false; }` evaluates for `ghc9124` and `ghc9141` on `aarch64-darwin` and `x86_64-linux`, that the stock compiler equals `lib.<system>.ghcVersions.<ghc>.compiler`, and that the override still declares outputs `out doc`.
- [x] (2026-11-20 18:15Z) Read the pinned nixpkgs `pkgs/development/compilers/ghc/common-hadrian.nix` and GHC 9.12.4 hadrian source. Found that `enableDocs = false` only selects `--docs=no-sphinx`, which still builds library Haddocks (see Surprises & Discoveries).
- [x] (2026-11-20 18:20Z) Added `runtimeCompilerFor` and `runtimeCompiler` to `flake.nix`, `checks/toolchain-runtime.nix`, and the `toolchain-runtime-<ghc>` checks. Evaluation shows hadrian flags `["--flavour=release+no_profiled_libs+split_sections","--bignum=gmp","--docs=none","--hash-unit-ids"]` and version `9.12.4`. These edits landed in commit `111ff43`, together with unrelated ADR/OKF profile work and without an `ExecPlan:` trailer. History was not rewritten.
- [x] (2026-11-20 18:26Z) Started a local `aarch64-darwin` build of `.#checks.aarch64-darwin.toolchain-runtime-ghc9124` and stopped it at the user's request while hadrian was still in stage 1. Nothing was verified.
- [ ] Milestone 1: build the runtime check locally on one system and confirm that the closure has no `-doc` path, that `runghc` works, and record the closure size. If the docs output is still referenced, apply the fallback in Plan of Work.
- [ ] Milestone 2: document `runtimeCompiler` and the `toolchain-runtime-<ghc>` checks in `README.md`, and confirm that the existing contract checks still pass.
- [ ] Milestone 3: push, let CI build and publish all `toolchain-runtime-<ghc>` checks on `aarch64-darwin` and `x86_64-linux`, and confirm with `nix path-info --store https://shinzui.cachix.org -S` that the paths are in the cache.
- [ ] Milestone 4: send Nagare the revision, the attribute path and the cache size of the `x86_64-linux` `ghc9124` runtime compiler.


## Surprises & Discoveries

- Observation: in the pinned nixpkgs, `enableDocs = false` does not stop GHC's library
  Haddocks from being built. `common-hadrian.nix` passes
  `"--docs=${if enableDocs then "no-sphinx-pdfs" else "no-sphinx"}"` to hadrian. In GHC
  9.12.4's `hadrian/src/CommandLine.hs`, `no-sphinx` removes only the Sphinx HTML, PDF, man
  and info targets, and `Haddocks` stays selected. Only `none` empties the set. The
  `ghcWithPackages.override { installDocumentation = false; }` route that Nagare tried
  can't help either, because the compiler's own `package.conf.d` names the docs output.
  Evidence:

  ```text
  $ nix eval --json .#lib.x86_64-linux.ghcVersions.ghc9124.runtimeCompiler.hadrianFlags   # before forcing none
  ["--flavour=release+no_profiled_libs+split_sections","--bignum=gmp","--docs=no-sphinx","--hash-unit-ids"]
  ```

  ```haskell
  -- hadrian/src/CommandLine.hs at ghc-9.12.4-release
  "none"           -> set (const Set.empty)
  "no-sphinx"      -> set (Set.delete SphinxHTML . Set.delete SphinxPDFs
                           . Set.delete SphinxMan . Set.delete SphinxInfo)
  ```

- Observation: nixpkgs always declares the outputs `out` and `doc` and configures the
  binary distribution with `--datadir=$doc/share/doc/ghc`. Even with `--docs=none`, the
  installed `package.conf.d` entries may still write `haddock-interfaces` and
  `haddock-html` paths under `$doc`. If they do, `out` keeps a store reference to a nearly
  empty `doc` output, and the build may fail if `$doc` is never created. This has not been
  observed yet. Milestone 1 exists to settle it.


## Decision Log

- Decision: name the attribute `runtimeCompiler` and put it in each
  `lib.<system>.ghcVersions.<ghc>` record next to `compiler`.
  Rationale: consumers already select compilers by system and key through `ghcVersions`.
  A sibling attribute reads naturally ("the compiler, runtime variant") and requires no new
  top-level output. Nagare can bind it locally under any name, for example `renderGhc`.
  Date: 2026-11-20

- Decision: force hadrian `--docs=none` with `overrideAttrs` on `hadrianFlags`, on top of
  `override { enableDocs = false; enableProfiledLibs = false; }`.
  Rationale: `enableDocs = false` alone still builds Haddocks (see Surprises &
  Discoveries). `enableProfiledLibs = false` adds the `no_profiled_libs` flavour
  transformer. An evaluation-time assertion requires exactly one `--docs=` flag, so a
  future nixpkgs bump that renames or drops the flag fails loudly instead of silently
  shipping docs.
  Date: 2026-11-20

- Decision: derive the runtime compiler from `hp.ghc`, the same value exposed as
  `compiler`, instead of from `pkgs.haskell.compiler.<ghc>` directly.
  Rationale: this makes "same source and version as `compiler`" true by construction.
  The two are currently equal, as confirmed by `nix eval`.
  Date: 2026-11-20

- Decision: build a runtime compiler for every available compiler, not only `ghc9124`, and
  realize each one through a `checks.<system>.toolchain-runtime-<ghc>` check.
  Rationale: the policy treats compilers uniformly, and `nix flake check` in CI already
  builds every check on the CI-required systems, after which cachix-action publishes new
  paths. The cost is two extra GHC source builds per CI-required system on the first run
  after a pin change. Later runs substitute them from the cache.
  Date: 2026-11-20

- Decision: keep the runtime compiler out of `lib.<system>.toolchainCapabilities` and its
  behavioral and cache receipts for now.
  Rationale: those receipts back declared support claims for development toolchains (see
  `docs/adr/1-publish-declared-toolchain-support-separately-from-evidence.md` and
  `docs/adr/2-test-toolchain-behavior-before-publishing-support-evidence.md`). The runtime
  compiler has one consumer and a narrower promise. Adding it to the receipt schema would
  change the evidence protocol and the Python verifiers. Cache presence is checked directly
  with `nix path-info --store`. Revisit this if a second consumer appears.
  Date: 2026-11-20

- Decision: do not cache `aarch64-linux` in this plan.
  Rationale: `config/toolchain-policy.nix` declares `aarch64-linux` with
  `ciRequired = false`, and `config/ci-runners.json` has no runner for it. Making it
  CI-required would also commit CI to building and verifying the full development
  toolchain there, including HLS from source, which expands the platform matrix. Until a
  separate decision makes that system CI-required, a consumer on `aarch64-linux` builds
  the runtime GHC locally.
  Date: 2026-11-20


## Outcomes & Retrospective

(To be filled during and after implementation.)


## Context and Orientation

This repository is a Nix flake. A flake is a directory with a `flake.nix` that declares
pinned inputs and named outputs that other flakes can consume. It provides GHC (the Haskell
compiler), cabal-install, and HLS (the Haskell editor language server) for several GHC
versions. The inputs are pinned in `flake.lock`. The `nixpkgs` input is pinned to
`d5dfd8e6716dde34398bc14bc87c10dece9c8c68` in `flake.nix`.

`config/toolchain-policy.nix` declares which compiler keys exist (`ghc9124` for GHC
9.12.4 and `ghc9141` for GHC 9.14.1) and, for each system (`aarch64-darwin`,
`x86_64-linux`, `aarch64-linux`), whether each compiler is `available` and `ciRequired`.
`aarch64-darwin` and `x86_64-linux` are CI-required. `aarch64-linux` is available but not
CI-required. `lib/validateToolchainPolicy.nix` validates the policy, and `flake.nix` reads
the validated result.

In `flake.nix`, the function `toolchainFor` builds one record per compiler key:
`{ ghc; compiler; runtimeCompiler; hls; cabal; }`. `compiler` is
`pkgs.haskell.packages.<ghc>.ghc`, the stock nixpkgs GHC. `runtimeCompiler` comes from
`runtimeCompilerFor`, which is defined right below `toolchainFor`. These records are exposed
as `lib.<system>.ghcVersions`. They are also passed to `lib/mkProjectShell.nix`, which
matches a caller's compiler against `compiler.drvPath` and ignores other fields, and to
`lib/mkToolchainCapabilities.nix`, which reads only `compiler`, `cabal` and `hls`.

A GHC derivation in nixpkgs is built by hadrian, GHC's build system. The nixpkgs expression
`pkgs/development/compilers/ghc/common-hadrian.nix` has two relevant arguments.
`enableProfiledLibs` adds the hadrian flavour transformer `no_profiled_libs` when false.
`enableDocs` controls the hadrian flag `--docs=`. The final flag list is the derivation
attribute `hadrianFlags`, which `buildPhase` passes to `hadrian ... binary-dist-dir`.
"Profiling libraries" are a second copy of every boot library compiled for the profiler
(`*.p_hi` and `*_p.a` files). "Haddocks" are generated HTML API documentation for the boot
libraries, which land in the derivation's `doc` output.

`checks/toolchain-runtime.nix` is a `runCommand` check. It takes
`{ pkgs, compilerKey, runtimeCompiler, expectedVersion }` and does the following. It checks
that `ghc --numeric-version` matches the policy's `expectedVersion`. It uses
`pkgs.closureInfo` to list the runtime compiler's runtime closure and fails if any store
path ends in `-doc`. It fails if any `*.p_hi` file is installed. It runs `runghc` on a
program that imports `Data.Map.Strict` and checks the output. Finally it writes
`$out/summary.txt` and links the compiler at `$out/compiler`, so the compiler stays in the
check's closure. `flake.nix` registers one check per available compiler as
`checks.<system>.toolchain-runtime-<ghc>`.

CI lives in `.github/workflows/build.yml`. A `discover` job derives a matrix of CI-required
systems from the policy and `config/ci-runners.json` (`aarch64-darwin` on `macos-26`,
`x86_64-linux` on `ubuntu-latest`). On each runner, the `build` job runs
`nix flake check --print-build-logs` with `cachix/cachix-action` configured for the
`shinzui` cache (`useDaemon: false`). After the job, the action pushes every store path the
job added. The `verify-cache` job only checks development toolchain bundles and HLS, not
the runtime compiler. `https://shinzui.cachix.org` is declared in `config/cache.nix` and in
`flake.nix` `nixConfig`.


## Plan of Work

The code for the main path already exists in commit `111ff43` (see Progress). The remaining
work is to verify it, add a fallback if verification fails, document it, publish it through
CI, and hand it off.


### Milestone 1: prove the runtime compiler has no docs in its closure

Build `.#checks.aarch64-darwin.toolchain-runtime-ghc9124` on an Apple Silicon Mac, or
`.#checks.x86_64-linux.toolchain-runtime-ghc9124` on an x86_64 Linux machine or builder.
GHC builds from source, so expect tens of minutes on a large machine and longer on a
small one. Acceptance: the check succeeds, its `summary.txt` shows version `9.12.4` and the
`runghc` output `[(1,"a"),(2,"b")]`, and `nix path-info -rS` on the compiler lists no
`-doc` path.

If the check fails with "the runtime compiler closure still contains a documentation
output", apply the fallback. In `runtimeCompilerFor` in `flake.nix`, extend the
`overrideAttrs` with a `postInstall` suffix (`old.postInstall + ''...''`). The suffix
deletes the `haddock-interfaces:` and `haddock-html:` lines from every
`$out/lib/*/lib/package.conf.d/*.conf`, runs that GHC's own `ghc-pkg recache` (at
`$out/bin/ghc-pkg`) against that directory, and ensures `$doc` exists with
`mkdir -p "$doc"` so the declared output is produced. The `doc` output stays declared,
because nixpkgs defines `outputs` and changing it would break `lib.getOutput` callers. It is
simply no longer referenced from `out`. If the build fails because `$doc` was never created,
the same `mkdir -p "$doc"` fixes it. Record whichever happened in Surprises & Discoveries
and rebuild.

Record the compiler's closure size with `nix path-info -S` in Surprises & Discoveries.


### Milestone 2: document the contract

In `README.md`, extend the `lib.${system}.ghcVersions` bullet so the record reads
`{ ghc; compiler; runtimeCompiler; hls; cabal; }`. Explain that `runtimeCompiler` is the
same GHC version and source built without profiling libraries or documentation, intended
for running code (`runghc`, `ghc -e`) in minimal closures and not for development: you
cannot profile with it and it has no Haddocks. Add a `checks.${system}.toolchain-runtime-<ghcName>`
bullet next to the existing `checks.${system}.toolchain-<ghcName>` bullet. Then build the
pure contract checks to show that nothing that consumes the toolchain records regressed:
`toolchain-policy` and `project-shell-contract`. Neither builds GHC.


### Milestone 3: publish through CI

Commit to `master` with the `ExecPlan:` trailer and push. Watch the run with
`gh run watch`. On each CI-required runner, `nix flake check` builds
`toolchain-runtime-ghc9124` and `toolchain-runtime-ghc9141`, so the first run builds four
GHCs from source. The risks are GitHub's six-hour job limit and the free disk space on
`ubuntu-latest`. If the `x86_64-linux` job runs out of disk, add a step before
`nix flake check` that removes preinstalled toolchains the job does not use (for example
`/usr/share/dotnet`, `/usr/local/lib/android` and `/opt/ghc`), and rerun. If it runs out
of time, move the runtime builds into their own matrix job that builds only
`.#checks.<system>.toolchain-runtime-<ghc>`, with the same cachix-action configuration,
and rerun. When the run succeeds, query the cache for each runtime compiler path (see
Concrete Steps). Acceptance: all four paths are present in `https://shinzui.cachix.org`
and the existing jobs still pass.


### Milestone 4: hand off to Nagare

Send the Nagare session the pushed revision, the attribute path
`lib.x86_64-linux.ghcVersions.ghc9124.runtimeCompiler`, and the output of
`nix path-info --store https://shinzui.cachix.org -S <path>` for that path. Also state that
`aarch64-linux` is not cached (see Decision Log). Record what was sent in Outcomes &
Retrospective.


## Concrete Steps

Run every command from the repository root, `haskell-nix-dev/`.

Check evaluation. This is cheap and builds nothing:

```bash
nix eval --json .#lib.x86_64-linux.ghcVersions.ghc9124.runtimeCompiler.hadrianFlags
nix eval --raw .#lib.x86_64-linux.ghcVersions.ghc9124.runtimeCompiler.version
nix eval --json .#checks.x86_64-linux --apply builtins.attrNames
```

Expected:

```text
["--flavour=release+no_profiled_libs+split_sections","--bignum=gmp","--docs=none","--hash-unit-ids"]
9.12.4
["docs-adr-profile","project-shell-contract","toolchain-ghc9124","toolchain-ghc9141","toolchain-policy","toolchain-runtime-ghc9124","toolchain-runtime-ghc9141","toolchain-smoke-ghc9124","toolchain-smoke-ghc9141"]
```

Milestone 1. This builds GHC from source:

```bash
nix build --no-link --print-out-paths -L .#checks.aarch64-darwin.toolchain-runtime-ghc9124
cat "$(nix build --no-link --print-out-paths .#checks.aarch64-darwin.toolchain-runtime-ghc9124)/summary.txt"
compiler=$(nix eval --raw .#lib.aarch64-darwin.ghcVersions.ghc9124.runtimeCompiler.outPath)
nix path-info -rS "$compiler" | grep -- '-doc' || echo "no doc paths"
nix path-info -S "$compiler"
```

Expected `summary.txt` shape (the numbers vary):

```text
compiler: /nix/store/<hash>-ghc-9.12.4
version: 9.12.4
closure-paths: <n>
closure-disk-usage-kib: <n>
runghc: [(1,"a"),(2,"b")]
```

Milestone 2:

```bash
nix build --no-link .#checks.aarch64-darwin.toolchain-policy .#checks.aarch64-darwin.project-shell-contract
nix fmt
```

Milestone 3. Push and query the cache:

```bash
git push origin master
gh run watch
for s in x86_64-linux aarch64-darwin; do for g in ghc9124 ghc9141; do
  p=$(nix eval --raw ".#lib.$s.ghcVersions.$g.runtimeCompiler.outPath")
  nix path-info --store https://shinzui.cachix.org -S "$p"
done; done
```

Each line prints the store path and its NAR size in bytes. A path that is missing from the
cache makes `nix path-info` fail with "path ... is not valid".


## Validation and Acceptance

The change is accepted when all of the following hold. First,
`nix eval .#lib.<system>.ghcVersions.<ghc>.runtimeCompiler.version` equals
`.#lib.<system>.ghcVersions.<ghc>.compiler.version` for every available compiler on every
system. Second, `nix build .#checks.<system>.toolchain-runtime-<ghc>` succeeds on both
CI-required systems for both compilers, which proves that `runghc` runs a program using a
boot library, that no profiling interfaces are installed, and that the compiler's closure
contains no `-doc` store path. Third,
`nix path-info --store https://shinzui.cachix.org -S` reports all four runtime compiler
paths after CI finishes. Fourth, the existing `toolchain-smoke-<ghc>`, `toolchain-policy`,
`project-shell-contract` and `verify-cache` CI steps still pass unchanged, because
`compiler`, the bundles and the capability records did not change. Finally, the
`x86_64-linux` `ghc9124` runtime compiler's NAR size is well below the 2.58 GiB stock
compiler. Record the exact number in Outcomes & Retrospective.


## Idempotence and Recovery

Every step can be repeated. Evaluation and builds are pure, and rebuilding a path that is
already in the store or cache is a no-op. Pushing an already-present path to Cachix is
skipped. Nothing here changes the nixpkgs pin, the existing `compiler`, the bundles or the
capability records, so existing consumers are unaffected. To back the change out, revert the
`runtimeCompiler` field, `runtimeCompilerFor`, the `toolchain-runtime-<ghc>` checks and
`checks/toolchain-runtime.nix`. Paths that were already pushed to the cache are harmless.
An interrupted local GHC build leaves no partial output. Rerun the same `nix build`.


## Interfaces and Dependencies

At the end of this plan, `flake.nix` exposes, for every system in the policy and every
available compiler key `<ghc>`:

```nix
lib.<system>.ghcVersions.<ghc> = {
  ghc = "<ghc>";
  compiler = <stock nixpkgs GHC derivation>;
  runtimeCompiler = <GHC derivation, same version, outputs [ "out" "doc" ],
                     out has no reference to doc, no profiling libraries>;
  hls = <derivation or null>;
  cabal = <derivation>;
};
checks.<system>."toolchain-runtime-<ghc>" = <derivation; passthru.runtimeCompiler>;
```

The only dependencies are the pinned nixpkgs GHC expression
(`pkgs/development/compilers/ghc/common-hadrian.nix`, through its `override` arguments
`enableDocs` and `enableProfiledLibs` and its `hadrianFlags` attribute), hadrian's
`--docs=none` option, `pkgs.closureInfo` for the closure check, and the existing
cachix-action step in `.github/workflows/build.yml`. Nagare consumes
`runtimeCompiler.version` and `runtimeCompiler.out`.

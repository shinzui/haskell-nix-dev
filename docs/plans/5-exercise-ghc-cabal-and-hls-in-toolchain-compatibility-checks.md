---
id: 5
slug: exercise-ghc-cabal-and-hls-in-toolchain-compatibility-checks
title: "Exercise GHC Cabal and HLS in toolchain compatibility checks"
kind: exec-plan
created_at: 2026-10-14T15:21:55Z
intention: "intention_01m4xg230yehq8za2t8m1zzvdt"
master_plan: "docs/masterplans/2-publish-verified-haskell-toolchain-capabilities-and-support-evidence.md"
mori_publish: true
provenance:
  created_by:
    model: "gpt-6.1-sol"
    harness: "codex-cli"
    at: 2026-10-14T15:21:55Z
  revisions:
    - model: "gpt-6.1-sol"
      harness: "codex-cli"
      at: 2026-10-14T15:34:19Z
      mode: "other"
      note: "Define offline behavioral probes, policy-derived CI coverage and fresh-worker cache receipts."
    - model: "gpt-6.1-sol"
      harness: "codex-cli"
      at: 2026-10-14T17:32:37Z
      mode: "update"
      note: "Add cross-repository umbrella coordination and scoped Mori publication without changing implementation ownership."
    - model: "gpt-6.1-sol"
      harness: "codex-cli"
      at: 2026-10-17T17:56:41Z
      mode: "implement"
      note: "Begin offline GHC/Cabal/Setup and framed HLS smoke probes, exact receipt validation and policy-derived CI; native and fresh-worker outcomes remain pending."
---

# Exercise GHC Cabal and HLS in toolchain compatibility checks

This ExecPlan is a living document. Keep Progress, Surprises & Discoveries, Decision Log, and Outcomes & Retrospective current. Record durable implementation constraints in local ADRs.

## Purpose / Big Picture


A cached toolchain should compile a program, drive a Cabal build, and answer an editor request. Today this repository's checks realize bundles but do not prove those behaviors. Add native smoke tests derived from the declared support matrix, with receipts that distinguish successful execution from successful cache retrieval. After implementation, `nix build .#checks.aarch64-darwin.toolchain-smoke-ghc9124` runs a small end-to-end toolchain exercise; the secondary compiler has the same compiler/Cabal checks and an explicitly recorded HLS omission.

This is the second child of [the toolchain evidence master plan](../masterplans/2-publish-verified-haskell-toolchain-capabilities-and-support-evidence.md). It requires [plan 4](4-publish-compiler-capabilities-and-an-explicit-platform-support-matrix.md)'s policy and capability contracts. It does not upgrade GHC, Cabal, HLS, or the nixpkgs pin.

## Progress


2026-10-17 native acceptance: both policy-derived compiler smoke checks and all 29 pure policy contracts terminate successfully on Apple Silicon and in the user-selected translated x86 Linux Apple guest at immutable revision `0d181488fafc6c4c6e03e4aef2570d1c39cc729b`. Four exact behavioral receipts, original logs, capability snapshots, evaluated evidence views and actual-receipt rejection results are retained under [the batch manifest](../evidence/toolchain-smoke/0d18148/manifest.json). Every supplied complete behavior/cache view passes. Four fresh-store retrieval receipts and disabled-builder cache misses on both systems are retained in the same batch. Fifteen Python contracts pass. The later hosted batch below closes the separate publication gate. No tool recipe or input pin changed.

- [x] (2026-10-17) Protocol/receipt foundation: bounded framed sessions and exact observation validation pass fourteen controlled positive/negative Python tests; native tool execution and separate fresh-worker acceptance remain below.
- [x] (2026-10-17) M1: Both compilers directly compile/run and build offline Cabal fixtures on both systems. The executable accepts formats 3.14/3.16; boot Cabal 3.14.2.0 supports Setup 3.14, and boot Cabal 3.16.0.0 supports 3.14/3.16. Future format 99.0 fails for the expected format reason.
- [x] (2026-10-17) M2: Real HLS 2.13.0.0 under GHC 9.12.4 initializes, returns an Int hover, diagnoses a deliberate type error and shuts down cleanly on both systems. Broken-cradle negatives fail for the intended invalid flag. GHC 9.14.1 explicitly records HLS unavailable. Linux execution retains Apple translation and guest limits.
- [x] (2026-10-18) M3: Policy-derived hosted run [39092793566](https://github.com/shinzui/haskell-nix-dev/actions/runs/39092793566) passes all five jobs at `21933607e80ec4660a28a125a6f4c0707e358caf`. Both compilers pass native behavior on Apple Silicon and physical x86 Linux. Separate dependent workers retrieve initially absent outputs with builders disabled, and deliberate cache misses fail. Actual receipt verification rejects forged identities in all four cells and omitted HLS in both default cells; the Nix evidence view accepts complete receipts and keeps tampered behavior unknown. [Immutable hosted evidence](../evidence/toolchain-smoke/2193360-hosted/manifest.json) retains all artifacts, logs, exact source contracts and rejection checks.
- [x] (2026-10-17) M4: Four receipts prove initially absent custom bundle/HLS paths were retrieved into independent fresh stores with local and remote builds disabled. Darwin copies 733 paths for the default compiler; translated Linux copies 582, with source caches recorded explicitly. Secondary bundles are separately absent before retrieval. Deliberate unpublished derivations fail specifically at max-jobs = 0 and remain invalid on both systems. README and ADR 2 document the qualifications; The later hosted batch independently satisfies the CI gate.

## Surprises & Discoveries

2026-10-17 fresh-store preflight: Nix 2.35 path-info can exit 0 with a null path record, so return status alone cannot establish local validity. The cache verifier correctly stopped without claiming retrieval, but its presence predicate needs the authoritative `nix-store --check-validity` API. Record those initial observations and recheck validity after substitution. Darwin local store roots also require canonical parents such as `/private/tmp`; `/tmp` is a symlink. These failed preflights do not satisfy the cache gate.

2026-10-17 native preflight: the first Apple Silicon and translated Linux checks stopped before Cabal because copying a store-backed fixture directory preserved read-only permissions. Stage explicit files in writable builder temporary directories. Serialized capability records also retain `allOutputs = true` string contexts for all four tools, causing diagnostic identities to request extra realizations. A direct `builtins.getContext` query confirms those contexts disappear after discarding diagnostic string context; actual tools remain explicit inputs. Neither failed attempt is accepted as a complete smoke result. Both fixes require native reruns. The later native program/Setup probes pass on both systems; Linux also completes its real positive/negative HLS sessions before a nested heredoc receipt step fails. Move receipt assembly into a standalone Python command. Pinned HLS source enables runtime options; a bounded two-capability session avoids all-core startup cost on the 36-core Mac. A direct native Mac session now passes typed hover, deliberate type error and clean shutdown. Final Nix smoke/evidence assembly still needs both-system reruns. Capability evidence now requires those actual HLS observations and exposes native versus translated execution qualification; partial labels remain unknown.


At the initial implementation checkpoint, Mori dependency lookup failed because the default database was absent. The later user-selected tunnel restores registry access. The pinned HLS 2.13.0.0 configuration documentation and Cabal 3.16.1.0 format source were fetched directly from their upstream tags into a scoped temporary directory. The direct cradle avoids a network solver and distinguishes the compiler boot Cabal library from the Cabal executable. The new artifact-upload action is pinned to the verified upstream v7.0.2 release commit after inspecting its declared inputs; existing actions are unchanged. The later local and hosted batches below supply actual format and editor observations.

## Decision Log

2026-10-17: Fresh retrieval composes the declared Shinzui cache with the explicit standard NixOS upstream and both public keys, rather than inheriting host substituters. The [Cachix upstream contract](https://blog.cachix.org/posts/2020-07-28-upstream-caches-avoiding-pushing-paths-in-cache-nixos-org/) deliberately omits upstream-provided paths. Require custom bundle/HLS metadata from Shinzui before retrieval and retain that metadata and the exact cache pair. A Shinzui-only attempt failed safely because stock compiler/Cabal dependencies were absent; it is not a passing cache receipt.

2026-10-17: Map the existing Apple Silicon CI cell to the supported `macos-26` standard Arm runner. GitHub’s [runner reference](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) identifies that architecture; its [retirement announcement](https://github.blog/changelog/2026-10-01-github-actions-macos-14-runner-image-retirement/) ends macOS 14 service on 2026-11-02. The Nix system and exact tool recipes remain the existing declarations.


2026-10-14: Publish this effort document to Mori and coordinate with `mori://shinzui/haskell-nix/masterplans/4-coordinate-horizon-inspired-haskell-nix-performance-and-reliability-improvements` through an Integration relationship. Retain this repository's local master/child hierarchy, existing intention, and implementation contract.


2026-10-14: Treat runtime checks and cache verification as separate gates. A successful local build is not evidence that a fresh worker can retrieve it. HLS version output is not an editor-protocol compatibility test.

2026-10-14: Test only declared cells. Do not interpret unavailable HLS as a passing HLS test, and do not silently expand the platform matrix or repair unrelated dependency bounds to make a probe green.

2026-10-14: Keep the tests offline inside Nix builders. Compile only tiny fixture programs; do not solve against live Hackage or rebuild a new HLS dependency scope.

## Outcomes & Retrospective


M1 and M2 are accepted with four retained exact behavioral receipts and both-system native check exit codes 0. Linux execution is explicitly translated. M4 is accepted with four qualified independent-store retrieval receipts and actual disabled-builder cache-miss negatives on both systems. M3 is accepted at immutable revision `21933607e80ec4660a28a125a6f4c0707e358caf`: all four native hosted cells, separate post-publication retrieval jobs, actual cache misses, and complete/malformed receipt views pass. The hosted manifest retains raw artifacts and original logs. All milestones are complete. The earlier Apple guest observations retain their translation qualification; they are not relabeled as physical execution. Defaults never fetch or automatically promote these saved observations.

## Context and Orientation


`flake.nix`'s `toolchainFor` returns compiler, Cabal, and optional HLS derivations. Its HLS closure extends the compiler package set to disable library profiling on `ghcide` and `hls-*`, preserving other cached inputs. `toolchainPackage` creates a `pkgs.buildEnv` bundle. Existing `checks` point at those same bundles. `.github/workflows/build.yml` realizes them using `nix flake check`, on policy-derived `macos-26` and `ubuntu-latest`, and publishes through the `shinzui` Cachix cache with `useDaemon: false`.

The support metadata delivered by `docs/plans/4-publish-compiler-capabilities-and-an-explicit-platform-support-matrix.md` declares available/CI-required cells, HLS availability, and actual tool identities. This plan adds observations keyed to those inputs, not another compiler list. A Custom Setup is a Haskell program Cabal runs to configure/build a package. The `cabal-version` field describes the package-description format; support in the Cabal executable, compiler's Setup Cabal library, and cabal2nix parser can differ. This plan tests the toolchain's executable and Setup route; the channel owns cabal2nix parser checks separately.

HLS uses the Language Server Protocol (LSP): an editor sends framed JSON messages and receives diagnostics, hover, and navigation responses. A process that prints its version can still fail to discover a project or load its compiler. The fixture must exercise that loading path.

No local ADR corpus existed before plan 4. Read `docs/adr/1-publish-declared-toolchain-support-separately-from-evidence.md` when that prerequisite has delivered it. Its governing rule is that declarations, behavior, and cache evidence have separate states and exact input identities. Add `docs/adr/2-test-toolchain-behavior-before-publishing-support-evidence.md` during implementation for probe and release-evidence policy; preserve filesystem ADR conventions because `mori.dhall` does not declare a profiled ADR bundle.

Locate HLS and Cabal dependency documentation with Mori before choosing their invocation or protocol behavior. If absent from the registry, acquire scoped official sources matching the pinned derivations. Verify authoritative registry/releases before any dependency change; none is required here. Do not traverse `/nix/store` or the filesystem root. Use build logs and Nix metadata APIs for tool and dependency identities.

## Plan of Work


### Milestone 1: Compile and build real fixture programs


Add `checks/fixtures/toolchain-smoke/` with a small program that prints `toolchain-ok`, a Simple Cabal package importing a compiler-provided library, and a Custom Setup package. Add format variants for `cabal-version: 3.14` and `3.16`; include an intentionally impossible future format as a negative fixture. Add `checks/toolchain-smoke.nix` taking `{ pkgs; system; compilerKey; toolchain; policyCell; }`. It must use the existing exact toolchain components, compile and execute the direct program, and perform an offline Cabal build using an empty writable HOME, config, cache, and package environment under the builder's temporary directory. No downloads or user Cabal store may participate.

Probe the compiler's registered Cabal library using `ghc-pkg` in the build, record its version, and build the Custom Setup variants against the declared route. Make format expectations explicit after inspecting the pinned tools: currently the channel has evidence that GHC 9.12.4's boot Setup driver rejects 3.16 even though the parser accepts it. Verify that fact here, rather than copying a format ceiling from the Cabal executable. A required supported format must build; an unsupported fixture must fail for the expected format reason, not a missing compiler, network, or permission error. M1 passes when both compilers print the expected program output, the offline Simple build runs, and format receipts distinguish executable support from Setup support.

### Milestone 2: Exercise an editor session


Add `checks/fixtures/toolchain-smoke/hls/` with an explicit cradle describing the tiny project's compiler invocation, using the pinned HLS documentation to choose a supported direct cradle. A cradle tells HLS which source files and compiler arguments form the project. Add `scripts/check-hls-session.py` using Python's standard library to start the actual HLS component, send framed initialize/initialized and document-open messages, and request hover for a known binding. Require an initialized server, a response showing the fixture's inferred type, and a diagnostic response to a deliberate type error. Shut down cleanly; capture bounded stderr and protocol transcripts on failure.

Use a bounded timeout and fail on process exit, malformed messages, loading errors, missing responses, or the wrong compiler. Derive HLS inclusion from `policyCell.hlsAvailable`. The compiler-only cell records `not-available` with the policy reason; it must not attempt to build or launch HLS. Negative fixtures deliberately point the cradle at an incompatible compiler or broken invocation and must fail rather than produce an empty successful receipt. M2 passes after native Apple Silicon and x86 Linux HLS sessions exercise the shipped default toolchain without rebuilding toolchain recipes.

### Milestone 3: Make CI coverage and observations agree


Preserve the existing bundle check names and add `toolchain-smoke-<compilerKey>` check outputs for every available cell. Derive CI-required cells from `lib.toolchainPolicy`, and add a cheap Linux discovery job to `.github/workflows/build.yml` producing the runner matrix from `config/ci-runners.json`. That map supplies runner labels for policy-required systems; fail if a required system lacks a runner. Keep `fail-fast: false` and the existing cache publication behavior. A policy addition must create a job or a clear missing-runner error, never an unchecked support claim.

Add `scripts/toolchain-evidence.py` and publish a schema-version-1 JSON receipt per cell. It records source revision, nixpkgs revision, tool-recipe digest, actual compiler/Cabal/HLS/bundle derivations, required probes, observed Setup library/formats, statuses, and CI run identity. Do not embed credentials. Use deterministic ordering; changing timestamps or receipts must not change toolchain derivations. Expose observations through plan 4's evidence view only after matching the identities; mismatch or incomplete required probes yields unknown/failure. Do not make a flake's evaluation fetch latest CI state.

M3 passes when every required cell has a job and a complete behavioral receipt, and an intentionally omitted HLS probe or doctored tool identity is rejected. Unrequired aarch64 Linux remains available with unknown verified status.

### Milestone 4: Verify retrieval on a separate fresh worker


After Cachix publication completes, schedule a dependent verification job on a fresh runner for each CI-required system. Evaluate requested bundle output paths and build them with `--max-jobs 0`, with the intended substituter explicitly configured. Record Nix metadata/build output confirming that the exact paths are valid after retrieval. An unavailable build must fail instead of compiling locally. Separate this from the earlier builder's result and receipt; never clear a user's store to simulate a fresh worker.

A hosted runner may already contain a stock compiler, so the cache claim must identify which toolchain paths were initially absent and subsequently substituted. Verify the custom bundle/HLS outputs rather than treating preinstalled stock paths as proof of publication. On an unavailable fresh runner, report that gate pending; do not mark it passed from a warm worker. Document receipt retrieval and stale-evidence behavior in `README.md`, record the ADR, and complete the parent registry only after both behavior and retrieval gates pass. M4 passes with separate fresh-worker receipts for x86 Linux and Apple Silicon and a deliberate cache-miss fixture that fails with local builds disabled.

## Concrete Steps


From the Mori-resolved checkout of `mori://shinzui/haskell-nix-dev`, after implementing the new outputs:

```bash
nix eval --json .#lib.toolchainPolicy
nix build --no-link --print-build-logs .#checks.aarch64-darwin.toolchain-smoke-ghc9124
nix build --no-link --print-build-logs .#checks.aarch64-darwin.toolchain-smoke-ghc9141
nix flake check --print-build-logs
python3 -m unittest discover -s scripts/tests -p 'test_toolchain_*.py'
nix fmt -- --ci
```

Build the same two smoke targets natively on x86 Linux or on an explicitly configured native builder; foreign evaluation alone is insufficient. Expected logs include `toolchain-ok`, successful offline Cabal execution, and a successful HLS session only for the default compiler. Receipts must show the actual observed Setup formats.

The cache verification job runs on a fresh worker after publication:

```bash
nix build --no-link --max-jobs 0 --print-build-logs .#toolchain-ghc9124 .#toolchain-ghc9141
```

This must retrieve the exact published toolchain outputs without local compilation. Configure the trusted `shinzui` cache as in `README.md`; retain the tool identities and candidate revision in the receipt. These are expected results, not results observed during planning.

## Validation and Acceptance


Each required compiler directly compiles and executes a program and builds the offline Cabal fixture. Custom Setup probing separates supported from unsupported format behavior, and unsupported cases fail for the expected reason. HLS answers a real type request and detects a deliberate error under its shipped compiler. Timeout, missing HLS, broken cradle, malformed protocol, version drift, missing runner, incomplete receipt, stale receipt, and absent cache output all have meaningful negative tests.

Run existing bundle checks too: new tests must not change compiler/Cabal/HLS derivation identities. Evidence truthfulness is part of acceptance: compiler-only HLS is unavailable, untested systems are unknown, and freshly substituted outputs are named precisely. The end-to-end workflow must complete required tests before publishing verified status. Receipt verification covers all required probes and links CI results to actual tools, rather than trusting a hand-written `verified: true` flag.

## Idempotence and Recovery


Fixtures use temporary writable directories and never user Cabal configuration or production repositories. Repeated tests are safe. Timeouts terminate only child processes started by the fixture. Rerun failed jobs at the same revision; cache publication is content-addressed and repeatable. A failed behavioral or retrieval gate leaves evidence unverified and retains the last tested toolchain pin. No broad store deletion, compiler bump, secret creation, or global consumer update is part of this plan.

## Interfaces and Dependencies


The hard prerequisite is plan 4's schema-version-1 policy, per-system toolchain records, and evidence view. `checks/toolchain-smoke.nix` returns a derivation whose output includes a JSON behavioral receipt. The Python LSP harness accepts explicit server/compiler paths and fixture paths and exits nonzero on missing or failed responses; it does not select an arbitrary HLS from PATH. The evidence verifier joins policy-required probes, identities, behavior receipts, and cache receipts, rejecting absent, duplicate, mismatched, or stale records.

This plan owns `.github/workflows/build.yml`, `config/ci-runners.json`, smoke fixtures, the protocol harness, evidence scripts, and behavioral/cache statuses. Plan 4 owns policy declarations and metadata; changes here consume rather than duplicate them. The channel's cabal2nix format checks and runtime dependency publication are owned by `mori://shinzui/haskell-nix/plans/9-generate-the-nix-package-set-from-the-cohort-freeze-and-guard-version-parity` and `mori://shinzui/haskell-nix/plans/16-create-the-keiro-runtime-package-set-and-compose-applications-on-it` respectively. This work does not replace those checks or their cache gates.

## Revision Notes


2026-10-14: Created from the Horizon comparison, reconciled existing cohort/runtime ownership, and checked native plan structure, canonical references, milestones, and intention bindings. This records planning, not implementation or independent review.

2026-10-14: Added scoped Mori publication and cross-repository umbrella coordination; local toolchain dependencies remain unchanged.

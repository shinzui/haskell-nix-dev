---
id: 4
slug: publish-compiler-capabilities-and-an-explicit-platform-support-matrix
title: "Publish compiler capabilities and an explicit platform support matrix"
kind: exec-plan
created_at: 2026-10-14T15:21:54Z
intention: "intention_01m4xg217reb6bzf3pd7xqqqy0"
master_plan: "docs/masterplans/2-publish-verified-haskell-toolchain-capabilities-and-support-evidence.md"
mori_publish: true
provenance:
  created_by:
    model: "gpt-6.1-sol"
    harness: "codex-cli"
    at: 2026-10-14T15:21:54Z
  revisions:
    - model: "gpt-6.1-sol"
      harness: "codex-cli"
      at: 2026-10-14T15:34:19Z
      mode: "other"
      note: "Define compatible toolchain policy and per-system capability contracts with honest unknown evidence."
    - model: "gpt-6.1-sol"
      harness: "codex-cli"
      at: 2026-10-14T17:32:37Z
      mode: "update"
      note: "Add cross-repository umbrella coordination and scoped Mori publication without changing implementation ownership."
    - model: "gpt-6.1-sol"
      harness: "codex-cli"
      at: 2026-10-17T05:02:30Z
      mode: "implement"
      note: "Implement pure policy and capability metadata while preserving toolchain identities."
    - model: "gpt-6.1-sol"
      harness: "codex-cli"
      at: 2026-10-17T15:25:18Z
      mode: "implement"
      note: "Accept unchanged capability identities and qualified Linux policy execution in the user-selected Apple guest; preserve unknown smoke and cache claims."
---

# Publish compiler capabilities and an explicit platform support matrix

This ExecPlan is a living document. Keep Progress, Surprises & Discoveries, Decision Log, and Outcomes & Retrospective current. Distill accepted implementation decisions into local Architecture Decision Records (ADRs), which hold project decisions that should survive this plan.

## Purpose / Big Picture


A consumer should be able to discover the supported compilers and systems without inspecting a Linux toolchain, and distinguish a toolchain that can be selected from one that CI actually tests and publishes. Add a stable, JSON-evaluable metadata contract while preserving all existing toolchain and shell outputs. After implementation, `nix eval --json .#lib.toolchainPolicy` prints the declarations and `nix eval --json .#lib.aarch64-darwin.toolchainCapabilities` prints tool versions and HLS availability for that system. Neither output claims runtime compatibility or cache availability without matching evidence.

This is the first child of [the toolchain evidence master plan](../masterplans/2-publish-verified-haskell-toolchain-capabilities-and-support-evidence.md). Behavioral tests are owned by [plan 5](5-exercise-ghc-cabal-and-hls-in-toolchain-compatibility-checks.md), which consumes the contract defined here.

## Progress


- [x] (2026-10-17 UTC) M1: Define and validate the declarative policy without changing existing toolchains.
- [x] (2026-10-17) M2: Export per-system capabilities and preserve old tool/bundle/shell identities; all 25 policy fixtures pass on Apple Silicon and in the user-selected translated x86 Linux Apple guest. [Linux evidence](../evidence/toolchain-capability-linux.json).
- [x] (2026-10-17) M3: Channel discovery, legacy consumer/shell, documentation and ADR pass without lock/pin changes. [Migration evidence](../evidence/toolchain-capability-migration.json), [current consumer/Linux evidence](../evidence/toolchain-capability-linux.json).

## Surprises & Discoveries


2026-10-17: The policy check passes 25 native Apple Silicon cases. Actual compiler, Cabal, HLS, bundle and legacy shell derivations are unchanged on all three declared systems. Both compiler bundles realize on Apple Silicon and x86 Linux through existing paths or Cachix substitution with local builds disabled. This is not fresh-worker cache evidence. The legacy consumer fixture and channel discovery both evaluate. [Migration evidence](../evidence/toolchain-capability-migration.json).

The earlier configured-builder attempt was blocked by an absent SSH identity. At the user’s request, the existing Apple guest now executes the Linux policy check: all 25 cases pass and both unchanged bundles realize. Actual compiler/Cabal/HLS/bundle identities match the migration receipt; capability behavior/cache/Setup observations remain unknown. [Linux evidence](../evidence/toolchain-capability-linux.json) records the exact archived revision, amd64 translation, independent store and guest sandbox/syscall-filter limits. This is executed target-Linux policy evidence, with no physical-x86 performance or fresh-worker cache claim.

## Decision Log

2026-10-17: Use the user-selected persistent Apple Linux guest for the remaining target-Linux policy execution, following the accepted producer precedent at `mori://shinzui/haskell-nix/plans/9-generate-the-nix-package-set-from-the-cohort-freeze-and-guard-version-parity`. Preserve host configuration and tool recipes. Record translation and guest sandbox/syscall-filter limits; reserve runtime smoke and fresh-worker claims for plan 5.

2026-10-17: Preserve the flake parser’s literal `nixConfig` and mirror its advertised cache data in `config/cache.nix`, with a fixture preventing drift. Keep receipts outside tool derivations. The channel prefers the new system-independent policy and retains an explicit legacy adapter for already pinned toolchain revisions; test the new contract through a local override without changing locks.


2026-10-14: Publish this effort document to Mori and coordinate with `mori://shinzui/haskell-nix/masterplans/4-coordinate-horizon-inspired-haskell-nix-performance-and-reliability-improvements` through an Integration relationship. Retain this repository's local master/child hierarchy, existing intention, and implementation contract.


2026-10-14: Keep declared support and observed test/cache results separate. Availability is an API declaration; a successful bundle build alone does not prove Cabal or HLS behavior, and an advertised substituter does not prove that a particular output is present.

2026-10-14: Preserve the current supported compiler and system lists and nixpkgs pin. This plan changes discovery and reporting, not compiler selection. Plan 5 owns behavioral probes and publication receipts.

2026-10-14: Use one policy contract as the source of compiler/system/HLS declarations. Per-system derivations remain lazy. Maintain `lib.<system>.ghcVersions`, `defaultGhc`, and `mkDevShell` for existing consumers.

## Outcomes & Retrospective


The additive policy/capability API, legacy compatibility fixture, channel discovery adapter, documentation and [ADR 1](../adr/1-publish-declared-toolchain-support-separately-from-evidence.md) are implemented. No compiler/tool pins or build identities changed. All three milestones are accepted. The remaining Linux check executes successfully in the user-selected Apple guest, with qualified translation/settings recorded and unchanged identities verified. Behavioral and fresh-worker cache evidence remain unknown and belong to plan 5.

## Context and Orientation


`flake.nix` currently declares `supportedGhcs = [ "ghc9124" "ghc9141" ]`, `defaultGhc = "ghc9124"`, and `hlsGhcs = [ "ghc9124" ]` inside its outputs function. It exposes systems `x86_64-linux`, `aarch64-linux`, and `aarch64-darwin`. `toolchainFor` builds a record containing the compiler, Cabal executable, and optional Haskell Language Server (HLS), which answers editor requests about Haskell programs. `toolchainPackage` bundles those programs using `pkgs.buildEnv`. An attribute such as `ghc9124` is the Nixpkgs package-set key, not evidence of compatibility with every Cabal file format.

`lib.<system>.ghcVersions` is currently the only compiler inventory. A consumer in `mori://shinzui/haskell-nix`, project-relative `flake.nix` (file-level URI pending), extracts names from `lib.x86_64-linux.ghcVersions` even though the names are system-independent. `.github/workflows/build.yml` builds the two compiler bundles on macOS and x86 Linux, while aarch64 Linux is exported without a CI worker. `README.md` describes these distinctions in prose. `scripts/update-haskell-toolchain.sh` updates consumer pins; it must retain its dry-run default.

A derivation is Nix's recipe for building a package; its `drvPath` identifies that recipe. The tools' recipes depend on the nixpkgs pin and existing HLS profiling overrides. New metadata must not enter those build inputs. A receipt is a machine-readable record of a test or cache check, tied to the exact inputs and derivations it observed.

No local `docs/adr/` corpus or profiled ADR bundle exists in `mori.dhall`. Create `docs/adr/1-publish-declared-toolchain-support-separately-from-evidence.md` during implementation using a simple filesystem ADR with Status, Date, Context, Decision, Consequences, and Validation. The existing baseline initiative is [master plan 1](../masterplans/1-reusable-multi-ghc-haskell-base-flake.md); preserve its delivered outputs and deferred GHC 9.14 HLS decision.

Use `mori registry search`, `mori registry show --full`, and `mori registry docs` before consulting dependency APIs. Nixpkgs is not registered in the inspected corpus; acquire a scoped source checkout at the exact input revision if that remains true. Never read or traverse `/nix/store` or search the filesystem root. No new dependency version or bound is selected by this plan.

## Plan of Work


### Milestone 1: Declare support in one pure policy


Add `config/toolchain-policy.nix` as a data-only declaration and `lib/validateToolchainPolicy.nix` as its validator. Export `lib.toolchainPolicy` independently of `flake-utils.lib.eachSystem`'s per-system outputs, merging it with the existing `lib` namespace rather than replacing that namespace. The policy has `schemaVersion = 1`, `defaultGhc`, `compilers`, and `systems`. Each compiler records its expected version; each system contains compiler cells with `available`, `hlsAvailable`, `hlsUnavailableReason`, and `ciRequired`. Keep the current two compilers and three systems. Both compilers are CI-required on x86 Linux and Apple Silicon; aarch64 Linux is available but not CI-required. GHC 9.14 cells have no HLS and explain that the pinned dependency set does not provide the shipped HLS build.

Derive `supportedGhcs`, the `eachSystem` list, and HLS selection from that declaration. Validate a supported default, valid system/compiler keys, nonempty reasons for unavailable HLS, and a CI-required cell being available. Add pure positive and negative fixtures in `checks/toolchain-policy.nix`. `nix eval --json .#lib.toolchainPolicy` must succeed without realizing compiler or HLS bundles. A malformed default or unsupported CI cell must fail with a field-specific error. This independently verifies M1.

### Milestone 2: Export actual tool identities without overstating capabilities


Add `lib/mkToolchainCapabilities.nix` and export `lib.<system>.toolchainCapabilities`. Its cells read actual compiler, Cabal, and HLS versions from the existing derivations and report compiler and tool `drvPath` identities together with the policy cell. Assert that actual compiler versions match policy. Preserve the null HLS behavior. Distinguish the Cabal command-line executable from the compiler's registered Cabal library used to compile Custom Setup programs; do not infer a Setup format ceiling from `pkgs.cabal-install.version`.

Report `setupCabalVersion` and `setupSupportedFormats` as null when no verified matching probe exists. Plan 5 supplies those observations through receipts; do not invent values or run external commands during Nix evaluation. Represent behavioral and cache evidence as separate optional records with explicit unknown status until matching receipts exist. Advertise the cache URL/key as configuration, not a successful substitution claim.

Record old bundle, compiler, Cabal, and HLS derivation paths before refactoring and compare them afterward on both CI systems. Pure API fixtures check that the legacy outputs still exist and that the policy view contains strings, booleans, lists, attrsets, and null rather than derivation objects. Build `checks.<system>.toolchain-policy` and the existing bundles. M2 passes when metadata agrees with actual tools and every unchanged old toolchain derivation retains its identity.

### Milestone 3: Adopt discovery and explain support limits


In `mori://shinzui/haskell-nix`, project-relative `flake.nix` (file-level URI pending), replace compiler-name extraction from `lib.x86_64-linux.ghcVersions` with the new `lib.toolchainPolicy.compilers` keys and its `defaultGhc`. Resolve that checkout with Mori. Use a local input override to test the two repositories together without advancing unrelated pins. The channel keeps its own two-system production matrix; exposing an additional development system does not expand channel support automatically.

Update `README.md` with copyable metadata queries and an explanation of available, CI-required, behavior-tested, and cache-verified states. Add `checks/fixtures/metadata-consumer/flake.nix` proving an existing per-system consumer still works. Record the new local ADR and the migration evidence. M3 passes when the channel's supported compiler names are unchanged, the old consumer fixture evaluates, and metadata discovery no longer selects a particular system.

## Concrete Steps


Run from the Mori-resolved checkout of `mori://shinzui/haskell-nix-dev` resolved with Mori. The following new check and metadata attributes are implementation deliverables, not present at plan creation.

```bash
nix eval --json .#lib.aarch64-darwin.ghcVersions --apply builtins.attrNames
nix eval --json .#lib.toolchainPolicy
nix eval --json .#lib.aarch64-darwin.toolchainCapabilities
nix build --no-link .#checks.aarch64-darwin.toolchain-policy
nix build --no-link .#packages.aarch64-darwin.toolchain-ghc9124 .#packages.aarch64-darwin.toolchain-ghc9141
nix flake check --print-build-logs
nix fmt -- --ci
```

The first and second inventory queries must both select `ghc9124` and `ghc9141`. The capabilities query must report HLS unavailable for `ghc9141`; Setup observations remain unknown until plan 5 verifies them. Capture before/after `drvPath` values with `nix eval --raw` into temporary files and compare with `diff -u`; an empty diff is required for unchanged bundles.

For the cross-repository migration, run from the Mori-resolved channel checkout:

```bash
nix eval --json .#lib.supportedGhcs --override-input haskell-nix-dev path:/Users/shinzui/Keikaku/bokuno/haskell-nix-dev --no-write-lock-file
nix eval --raw .#lib.defaultGhc --override-input haskell-nix-dev path:/Users/shinzui/Keikaku/bokuno/haskell-nix-dev --no-write-lock-file
```

The absolute override is a workstation example, not a durable source reference; substitute the path returned by `mori registry show shinzui/haskell-nix-dev --full`. Expected results are the unchanged two-element list and `ghc9124`.

## Validation and Acceptance


Policy fixtures reject unknown compiler keys, a default absent from the policy, HLS enabled for an unavailable cell, and CI enabled for an unavailable platform. Metadata evaluation does not build tools. Actual versions agree with declared versions; existing package and shell outputs retain their contracts and build identities. Neither aarch64 Linux nor untested Setup formats receive fabricated verification labels. The channel integration preserves its own production systems and does not relock other inputs. Run native Apple Silicon and x86 Linux validation; record the commands and input revisions. M1 and M2 may complete without plan 5; runtime compatibility and fresh-worker cache claims remain pending in the master plan.

## Idempotence and Recovery


Metadata queries and fixture builds are repeatable. Use `--no-write-lock-file` for local cross-repository comparisons and temporary files for evidence. Refactor declarations additively, verify old paths before removing duplicate lists, and restore the old discovery expression if consumer compatibility fails. Do not run workspace-wide toolchain updates or remove Nix outputs. A stale receipt becomes unknown, never implicitly current.

## Interfaces and Dependencies


`config/toolchain-policy.nix` owns the declaration; `lib/validateToolchainPolicy.nix` returns validated policy or throws a descriptive error; `lib/mkToolchainCapabilities.nix` takes `{ policy; system; toolchains; evidence ? {}; }` and returns a JSON-evaluable capability view. Top-level `lib.toolchainPolicy` is system-independent; existing `lib.<system>` objects are preserved. Evidence records identify system, compiler key, nixpkgs revision, tool-recipe digest, actual tool derivations, candidate source revision, result, and receipt location. Recipe digests cover implementation/policy inputs rather than unrelated docs or generated evidence. Missing or mismatched evidence stays unknown.

Plan 5 owns execution checks, CI changes, and receipt validation; it may extend the evidence view through this interface without redefining policy. The project-shell follow-on at `mori://shinzui/haskell-nix/plans/20-build-project-development-shells-from-retained-runtime-package-sets` consumes this metadata but is outside this master plan. This plan has no new dependency on the shared runtime or cohort generator.

## Revision Notes


2026-10-14: Created from the Horizon comparison, reconciled existing cohort/runtime ownership, and checked native plan structure, canonical references, milestones, and intention bindings. This records planning, not implementation or independent review.

2026-10-14: Added scoped Mori publication and cross-repository umbrella coordination; local toolchain dependencies remain unchanged.

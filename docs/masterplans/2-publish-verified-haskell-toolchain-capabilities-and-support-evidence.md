---
id: 2
slug: publish-verified-haskell-toolchain-capabilities-and-support-evidence
title: "Publish verified Haskell toolchain capabilities and support evidence"
kind: master-plan
created_at: 2026-10-14T15:21:54Z
intention: "intention_01m4xg13mwe84s9h3adshtdapx"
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
      note: "Coordinate only the capability contract and the behavioral checks that consume it."
    - model: "gpt-6.1-sol"
      harness: "codex-cli"
      at: 2026-10-14T17:32:37Z
      mode: "update"
      note: "Add cross-repository umbrella coordination and scoped Mori publication without changing implementation ownership."
    - model: "gpt-6.1-sol"
      harness: "codex-cli"
      at: 2026-10-17T05:02:30Z
      mode: "implement"
      note: "Start capability contract delivery under the cross-repository umbrella."
    - model: "gpt-6.1-sol"
      harness: "codex-cli"
      at: 2026-10-17T15:25:18Z
      mode: "implement"
      note: "Complete plan 4 after qualified Linux execution and unblock the behavioral verification child."
---

# Publish verified Haskell toolchain capabilities and support evidence

This MasterPlan is a living document. Keep the registry, Progress, Surprises & Discoveries, Decision Log, and Outcomes & Retrospective current. Record lasting implementation decisions in local ADRs.

## Vision & Scope


Consumers can discover compiler/platform/HLS availability through one JSON-evaluable contract and inspect separately whether those exact tools have passed native behavioral tests and fresh-worker cache verification. Existing `lib.<system>.mkDevShell`, compiler bundles, default compiler, nixpkgs pin, and Cachix cache remain compatible. Both CI systems exercise GHC, Cabal, Custom Setup, and HLS where shipped, and publish receipts identifying the tested and retrieved outputs.

The existing `flake.nix` exports GHC 9.12.4 and 9.14.1 for three systems. Only GHC 9.12.4 includes HLS. `.github/workflows/build.yml` builds bundles on x86 Linux and Apple Silicon; its checks are bundle realization, not behavior. aarch64 Linux is available without a CI worker. This initiative makes those distinctions explicit and verifiable. It does not upgrade tools, enable GHC 9.14 HLS, add a new CI platform, solve application dependencies, or generate a second runtime package set.

An available toolchain is an API declaration. Behavior-tested means exact tool inputs passed required native execution probes. Cache-verified means a separate fresh worker retrieved named absent outputs after publication with local builds disabled. These meanings are distinct and unknown evidence remains unknown.

## Decomposition Strategy


Plan 4 establishes the policy and capability contract; plan 5 uses that contract to choose probes, generate the CI coverage matrix, and validate receipts. The dependency is concrete: without the policy and identity schema, plan 5 would duplicate compiler/platform inventories and invent its own meaning of verified support. Policy/API migration and native test/CI publication are separately deliverable concerns with three and four milestones respectively, warranting coordination.

The first child preserves existing toolchain identities and migrates the channel's compiler-name discovery. The second proves runtime behavior and retrieval, including failure cases. Preparation of test fixtures can occur early, but integrating their outputs and declaring verified support requires the first child's completed contract.

No local ADR corpus or profiled ADR bundle existed at planning time. The children create filesystem ADRs for declared-versus-observed support and toolchain validation. [Master plan 1](1-reusable-multi-ghc-haskell-base-flake.md) supplies the delivered baseline and deferred HLS decision; this initiative preserves them.

The independent channel follow-ons are `mori://shinzui/haskell-nix/plans/19-pre-generate-complete-locked-nix-haskell-dependency-recipes` and `mori://shinzui/haskell-nix/plans/20-build-project-development-shells-from-retained-runtime-package-sets` respectively. They remain outside this sub-master's child registry. The user subsequently requested a cross-repository umbrella, which coordinates this sub-master and the channel workstreams without changing these two local child plans. Existing cohort generation, retained runtime, and dependency cache publication remain under `mori://shinzui/haskell-nix/masterplans/3-align-one-cabal-and-nix-package-set-across-the-rei-family-of-applications` in the channel repository.

## Exec-Plan Registry


| # | Title | Path | Hard Deps | Soft Deps | Status |
|---|-------|------|-----------|-----------|--------|
| 4 | Publish compiler capabilities and an explicit platform support matrix | docs/plans/4-publish-compiler-capabilities-and-an-explicit-platform-support-matrix.md | None | None | Complete |
| 5 | Exercise GHC Cabal and HLS in toolchain compatibility checks | docs/plans/5-exercise-ghc-cabal-and-hls-in-toolchain-compatibility-checks.md | EP-4 | None | Complete |

## Dependency Graph


EP-4 precedes EP-5 because it defines the policy-cell and evidence identities consumed by smoke checks and CI matrix discovery. EP-4 can complete independently using pure validation and unchanged-bundle comparisons; it makes no behavioral claim. EP-5's fixtures can be drafted before integration, but verified coverage and receipt publication wait for EP-4. There is no reverse dependency and no additional child plan dependency.

```mermaid
flowchart LR
  EP4["EP-4: policy and capability API"] --> EP5["EP-5: native behavior and cache evidence"]
```

## Integration Points


EP-4 owns `config/toolchain-policy.nix`, `lib/validateToolchainPolicy.nix`, `lib/mkToolchainCapabilities.nix`, and top-level `lib.toolchainPolicy`. It also preserves per-system legacy output objects and owns the channel discovery migration. EP-5 consumes compiler/system/HLS declarations and actual tool identities through those outputs; it does not create another list.

Both children edit `flake.nix`: EP-4 adds metadata, EP-5 adds smoke-check/evidence wiring after that contract exists. Toolchain derivations must be unchanged by either. Both edit `README.md`: EP-4 documents availability and unknown evidence; EP-5 adds receipt and verification instructions. EP-5 owns `.github/workflows/build.yml`, `config/ci-runners.json`, smoke fixtures, protocol execution, and schema-version-1 receipts.

Receipts identify source revision, nixpkgs revision, relevant tool-recipe digest, system/compiler cell, actual tool derivations, required probe results, observed Setup formats, and CI identity. A receipt is an observation, not an input to compiler builds. Neither flake evaluation nor consumer shells fetch latest CI state. Missing or mismatched observations cannot become successful support labels. CI-required cells without a runner or required result fail explicitly.

The lasting boundaries belong in the children’s ADRs. The compiler/tooling flake remains independent of the application runtime; that application scope must not redefine HLS dependencies. Retaining legacy outputs and unknown evidence states are deliberate compatibility constraints.

## Progress

- [x] (2026-10-17) Reconcile compiler policy, cross-repository ownership, scoped publication and accepted Apple Silicon evidence.
- [x] (2026-10-18) Accept native hosted behavior and separate post-publication fresh-worker retrieval for both required systems, including malformed-receipt rejection and actual disabled-builder misses; [immutable evidence](../evidence/toolchain-smoke/2193360-hosted/manifest.json).

Plan 4 is Complete. All 25 policy fixtures pass on Apple Silicon and in the user-selected translated x86 Linux Apple guest. Actual Linux tool/bundle identities match the migration record; all prior shell/consumer contracts remain valid. The qualified guest execution is retained in [Linux evidence](../evidence/toolchain-capability-linux.json). Plan 5 is Complete. Earlier local acceptance: M1 and M2 pass on both systems at immutable revision `0d181488fafc6c4c6e03e4aef2570d1c39cc729b`, with Linux translation/guest limits retained. Four complete behavioral receipts and original logs are retained in [the smoke batch](../evidence/toolchain-smoke/0d18148/manifest.json), along with exact capability views and rejected missing/forged observations. Fifteen controlled Python and 29 policy contracts pass. Policy-derived CI and separate retrieval jobs are implemented; four independent-store retrieval receipts and both-system deliberate misses now pass the qualified local fresh-worker gate. Hosted run [39092793566](https://github.com/shinzui/haskell-nix-dev/actions/runs/39092793566) subsequently passes at `21933607e80ec4660a28a125a6f4c0707e358caf`: all required native behavior cells and separate fresh-worker retrieval jobs pass. Exact Nix evidence views accept complete receipts and reject missing HLS/forged identities. Both children and this master are Complete.

## Surprises & Discoveries


The additive metadata contract preserves tool derivations. The current worker can substitute Linux bundles but cannot execute the new Linux check because the configured SSH key is missing. Substitution, native behavior and fresh-worker cache verification remain distinct claims.

## Decision Log

2026-10-17: The user selected the existing Apple Linux guest to execute the remaining policy fixtures. Record its translation and guest sandbox/syscall-filter limits explicitly, preserving host configuration and compiler recipes. This closes plan 4’s target-execution gate without claiming the separate smoke or fresh-worker outcomes owned by plan 5.


2026-10-14: Publish this effort document to Mori and coordinate with `mori://shinzui/haskell-nix/masterplans/4-coordinate-horizon-inspired-haskell-nix-performance-and-reliability-improvements` through an Integration relationship. Retain this repository's local master/child hierarchy, existing intention, and implementation contract.


2026-10-14: Bundle only the capability contract and tests that consume it. Other Horizon-inspired improvements remain independent or belong to existing cohort/runtime plans; thematic similarity alone does not justify this master plan.

2026-10-14: Keep one intention per child and a separate master-plan intention. Each was created with `mina ci --json` under the repository's existing active parent. The frontmatter fields are authoritative plan bindings; completion awaits actual delivery.

2026-10-14: Preserve the current pin, tool recipes, HLS omissions, and cache. Metadata, tests, and evidence should expose and verify current behavior before proposing dependency changes.

## Outcomes & Retrospective


The policy/capability contract, unchanged identities, legacy/channel integration and qualified Linux policy execution are accepted; plan 4 and ADR 1 are complete. Plan 5 now supplies native hosted GHC/Cabal/Setup/HLS behavior, separate post-publication retrieval and deliberate cache-miss evidence for every required cell. Both children and this master are Complete. ADR 2 records the durable publication, validity and strict receipt rules. Receipt binding prevents an old successful run from silently certifying a later source revision; unrequired platforms and default unsupplied evidence remain unknown.

## Revision Notes


2026-10-14: Created from the Horizon comparison, reconciled existing cohort/runtime ownership, and checked native plan structure, canonical references, milestones, and intention bindings. This records planning, not implementation or independent review.

2026-10-14: Added scoped Mori publication and cross-repository umbrella coordination; local toolchain dependencies remain unchanged.

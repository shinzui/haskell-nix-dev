---
id: 3
slug: upgrade-the-toolchains-to-ghc-9-12-5-and-9-14-2
title: "Upgrade the toolchains to GHC 9.12.5 and 9.14.2"
kind: master-plan
created_at: 2026-12-25T03:11:57Z
provenance:
  created_by:
    model: "claude-opus-5-6"
    harness: "claude-code"
    at: 2026-12-25T03:11:57Z
  revisions:
    - model: "claude-opus-5-6"
      harness: "claude-code"
      at: 2026-12-25T15:08:06Z
      mode: "update"
      note: "Keep 9.12.4 until projects move, ship HLS for 9.14.2, plan the return to nixpkgs-unstable"
---

# Upgrade the toolchains to GHC 9.12.5 and 9.14.2

This MasterPlan is a living document. The sections Progress, Surprises & Discoveries,
Decision Log, and Outcomes & Retrospective must be kept up to date as work proceeds.
If durable project context changes, update or create ADRs in docs/adr/ in the same change.


## Vision & Scope

When this initiative is complete, this flake ships GHC 9.12.5 (key `ghc9125`, the default) and GHC 9.14.2 (key `ghc9142`), both with cabal and HLS. `nix develop` gives a shell whose `ghc --version` reports 9.12.5, `nix develop .#ghc9142` reports 9.14.2, and both toolchains download from `https://shinzui.cachix.org` on Apple Silicon and x86 Linux. Hosted receipts show that those exact tools work. The shared Haskell package channel and the project template support them.

GHC 9.14.1 is replaced at once. GHC 9.12.4 (`ghc9124`) stays beside 9.12.5 while projects move, and is removed after the last one has. During that time the flake has two nixpkgs inputs: `nixpkgs` for the new compilers, and `nixpkgs-ghc9124`, frozen at today's revision, for the old one. The initiative ends with one input again, pinned to a `nixpkgs-unstable` revision.

`aarch64-linux` stays available without a CI worker. Editing each consumer project is that project's own work. EP-10 tracks when they have all moved.


## Decomposition Strategy

The work splits by the evidence each part produces. EP-7 changes what the flake declares and proves it on one machine. EP-8 proves it on hosted workers, publishes the binaries and records receipts, where the hard problem is a cold macOS build of several GHCs. EP-9 moves the two repositories through which almost all consumers receive this flake. EP-10 removes the temporary parts: the integration-branch pin and GHC 9.12.4. It is separate because it waits for events outside this repository.

One plan per new compiler was rejected, because both come from the same `nixpkgs` pin. Folding EP-8 into EP-7 was rejected because hosted publication can fail for capacity reasons while the local change is correct.

[EP-6](../plans/6-publish-a-docs-free-runtime-ghc-for-each-toolchain-compiler.md) is an existing standalone plan, not a child. It adds a `runtimeCompiler` to each toolchain and is unfinished. It matters here because its checks run in the same `nix flake check` and currently fail.

Two local ADRs govern the work. [ADR-1](../adr/1-publish-declared-toolchain-support-separately-from-evidence.md) keeps declared support separate from observed evidence, so changing compilers must turn all existing receipts into `unknown`. [ADR-2](../adr/2-test-toolchain-behavior-before-publishing-support-evidence.md) requires native behavior checks and separate fresh-worker cache retrieval. For EP-9, `mori://shinzui/haskell-nix`, project-relative `docs/adr/5-keep-routine-application-changes-independent-of-cohort-and-toolchain-updates.md` (artifact-level URI pending), requires toolchain refreshes in the channel to be explicit operations.


## Exec-Plan Registry

| # | Title | Path | Hard Deps | Soft Deps | Status |
|---|-------|------|-----------|-----------|--------|
| 7 | Move the pinned toolchains to GHC 9.12.5 and 9.14.2 | docs/plans/7-move-the-pinned-toolchains-to-ghc-9-12-5-and-9-14-2.md | EP-6 M1 (external), for M2 onward | EP-6 M3 (external) | Not Started |
| 8 | Publish the upgraded toolchains and retain hosted evidence | docs/plans/8-publish-the-upgraded-toolchains-and-retain-hosted-evidence.md | EP-7 | None | Not Started |
| 9 | Move the package channel and project template to the new compilers | docs/plans/9-move-the-package-channel-and-project-template-to-the-new-compilers.md | EP-8 | None | Not Started |
| 10 | Return to nixpkgs-unstable and retire GHC 9.12.4 | docs/plans/10-return-to-nixpkgs-unstable-and-retire-ghc-9-12-4.md | EP-7 for M1; EP-9 for M2 | None | Not Started |


## Dependency Graph

The preferred sequence is EP-7 M1, EP-6 M1 to M3, EP-7 M2 and M3, EP-8, EP-9, then EP-10. EP-10 M1 may run any time after EP-7, as soon as `nixpkgs-unstable` qualifies.

EP-7 M1 makes the HLS editor check reliable. It touches no pin and has no prerequisite. EP-6 needs it, because EP-6 M3 requires a green hosted run and the last run failed on that check on macOS.

EP-7 M2 moves the `nixpkgs` pin and waits for EP-6 M1, the fix that removes the documentation reference from the runtime compilers. Without it, the runtime checks fail for the new compilers too. Finishing EP-6 M3 first is preferred, because `mori://shinzui/nagare` then gets its runtime GHC 9.12.4 sooner, but it no longer blocks: that compiler stays on the same nixpkgs revision.

EP-8 needs all of EP-7: it publishes the exact derivations EP-7 selects. EP-9 needs all of EP-8, because downstream workers should substitute the compilers rather than build them.

EP-10 M1 needs EP-7, whose pin it replaces. If `nixpkgs-unstable` qualifies before EP-8 starts, do EP-10 M1 first: that channel had its compilers cached for Apple Silicon when checked, which would avoid most of EP-8's cold build. EP-10 M2 removes GHC 9.12.4 and needs EP-9, because projects cannot move before the channel and template do.


## Integration Points

`flake.nix` is edited by EP-6 (`runtimeCompilerFor`) and EP-7 (the `nixpkgs` URL and comments). EP-6 owns the runtime compiler recipe. EP-7 must keep it working at the new pin.

`config/toolchain-policy.nix` is owned by EP-7. The keys `ghc9124`, `ghc9125` and `ghc9142` set there name the CI cells in EP-8 and the attributes used in EP-9. EP-7 also adds a `nixpkgsInput` field to each compiler, which tells consumers which input to follow. EP-9 reads it, and EP-10 removes the `ghc9124` entry. `lib/validateToolchainPolicy.nix` requires each key to be `ghc` plus the version without dots, so the names are not a free choice.

`scripts/check-hls-session.py` is owned by EP-7 M1. EP-6 and EP-8 only run it.

`.github/workflows/build.yml` is owned by EP-8. EP-6 M3 may change it first (disk space, or a separate runtime job); EP-8 extends whatever EP-6 leaves.

`README.md` is edited by EP-7 (versions and commands) and EP-8 (the evidence paragraph).

The `nixpkgs` revision is chosen in EP-7, replaced once in EP-10, and inherited by consumers through `follows`. EP-7 records the rule for choosing it, and for keeping an old compiler on its own frozen input, in an ADR. EP-10 updates that ADR.


## Progress

Planned on 2026-12-24 and revised on 2026-12-25; no child has started. `master` is red at `5f87f26` for two reasons unrelated to the upgrade (see Surprises & Discoveries). The next step is EP-7 M1.

Three gates lie outside this repository: `mori://shinzui/haskell-nix` must release support for `ghc9125` before EP-9 can release the template, `nixpkgs-unstable` must carry the final 9.12.5 before EP-10 M1, and every consumer project must leave 9.12.4 before EP-10 M2.


## Surprises & Discoveries

- Observation: `ghc9125` in most of nixpkgs is a release candidate. On 2026-12-24, `master`, `nixpkgs-unstable`, `nixos-unstable`, `staging-next` and `nixos-26.11` all define it as `9.12.4.20261102` (rc4). The final 9.12.5 is only on `haskell-updates`, `staging`, `staging-26.11` and `staging-next-26.11`. All of them have the final 9.14.2.
  Evidence: `pkgs/development/compilers/ghc/9.12.5.nix` read at each branch tip.

- Observation: `cache.nixos.org` has the new compilers for x86 Linux but not for Apple Silicon. At seven `haskell-updates` commits from 2026-12-20 to 2026-12-24, cabal, both compilers and both HLS builds returned 200 for `x86_64-linux` and 404 for `aarch64-darwin`. Three commits from 2026-12-14 to 2026-12-17 were also 404 for `aarch64-darwin`. The first macOS build is therefore a source build.

- Observation: hosted run 51683238000 failed on `master` at `5f87f26` with two independent causes. On Linux, `toolchain-runtime-ghc9124` found the `-doc` output in the runtime compiler's closure, which EP-6 M1 anticipated. On macOS, `toolchain-smoke-ghc9124` failed with `HLS hover lacks inferred Int: None`, although the same tools passed at `e461b1b`.

- Observation: HLS for GHC 9.14.2 may now be buildable. At `haskell-updates` commit `cd291a7750a7`, nixpkgs' own `haskell.packages.ghc9142.haskell-language-server` 2.15.0.0 is in `cache.nixos.org` for `x86_64-linux`, and this flake's variant without profiling evaluates on both required systems. Nobody has run it here, and no macOS build has been seen.

- Observation: no checked revision has both 9.12.4 and the final 9.12.5. On 2026-12-25, `nixpkgs-unstable` (`c6886d43ba48`) had 9.12.4, 9.14.1, 9.14.2 and 9.12.5 rc4, with all four compilers cached for both required systems. `haskell-updates` (`39ace2284c09`) had only 9.12.5 and 9.14.2. When its changes reach `nixpkgs-unstable`, 9.12.4 will presumably disappear there too.

- Observation: `mori://shinzui/haskell-nix` builds its compiler list from this flake's `lib.toolchainPolicy.compilers` but takes packages from the followed `nixpkgs`. A policy that lists `ghc9124` with a `nixpkgs` that lacks it will therefore break the channel until EP-9 handles it.


## Decision Log

- Decision: keep `ghc9124` until every project has moved to 9.12.5; replace `ghc9141` at once.
  Rationale: the user decided on 2026-12-25 to drop 9.12.4 only after all projects upgrade, and Nagare still needs a 9.12.4 runtime compiler. This supersedes the original choice to remove both old keys. Nobody asked to keep 9.14.1.
  Date: 2026-12-25

- Decision: supply `ghc9124` from a second input, `nixpkgs-ghc9124`, frozen at the current revision `d5dfd8e6716dde34398bc14bc87c10dece9c8c68`.
  Rationale: no single revision has both 9.12 releases. Freezing today's revision keeps every 9.12.4 derivation unchanged, so published binaries stay valid and Nagare's package set is not rebuilt. It also means the 9.12.4 runtime compiler can be published after the pin moves, so EP-7 M2 now needs only EP-6 M1. Rebuilding 9.12.4 on the new nixpkgs was rejected because it means maintaining a compiler nixpkgs has dropped.
  Date: 2026-12-25

- Decision: take both new compilers from one unmodified nixpkgs revision that has the final 9.12.5. Prefer `nixpkgs-unstable`; until it qualifies, use a `haskell-updates` commit whose x86 Linux builds are cached, then move to `nixpkgs-unstable` in EP-10.
  Rationale: the user approved the integration branch and asked for `nixpkgs-unstable` to be bumped. Consumers import the followed nixpkgs themselves, so an override here would leave them on rc4 while the shell reports 9.12.5. `staging` also has 9.12.5 but rebuilds the standard environment. The cost is a temporary pin whose Haskell packages get less testing than a channel's.
  Date: 2026-12-25

- Decision: ship HLS for GHC 9.14.2.
  Rationale: the user asked for it on 2026-12-25, superseding the original exclusion. If it cannot be built or fails the editor check on a required system, EP-7 reports that instead of shipping an unverified claim.
  Date: 2026-12-25


## Outcomes & Retrospective

(To be filled during and after implementation.)


## Revision Notes

2026-12-25: applied the user's answers. GHC 9.12.4 now stays, on its own frozen nixpkgs input, until all projects have moved. HLS for 9.14.2 is in scope. EP-10 was added to return the pin to `nixpkgs-unstable` and remove 9.12.4. EP-7 M2 now waits for EP-6 M1 instead of M3.

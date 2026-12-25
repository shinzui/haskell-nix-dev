---
id: 9
slug: move-the-package-channel-and-project-template-to-the-new-compilers
title: "Move the package channel and project template to the new compilers"
kind: exec-plan
created_at: 2026-12-25T03:11:57Z
master_plan: "docs/masterplans/3-upgrade-the-toolchains-to-ghc-9-12-5-and-9-14-2.md"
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

# Move the package channel and project template to the new compilers

This ExecPlan is a living document. The sections Progress, Surprises & Discoveries,
Decision Log, and Outcomes & Retrospective must be kept up to date as work proceeds.
If durable project context changes, update or create ADRs in docs/adr/ in the same change.
Record friction met while implementing in the friction-log bundle as it occurs (see FRICTION.md).


## Purpose / Big Picture

Most Haskell projects in this workspace do not choose their compiler directly. They are generated from a template that pins this repository, and many share a package channel built for specific compilers. After this plan, both support GHC 9.12.5 and 9.14.2. A new project created from the template gets a GHC 9.12.5 shell, and an existing one can move by applying the new template version.

The work happens in two other repositories. Moving the individual projects is a separate rollout.


## Progress

- [ ] Milestone 1: the channel has been tried against the new compilers, and the failures are listed.
- [ ] Milestone 2: the channel has released support for the new compilers.
- [ ] Milestone 3: the template has released a version that uses them, and a generated project works.


## Surprises & Discoveries

(None yet.)


## Decision Log

- Decision: move the channel before the template.
  Rationale: the template pins the channel and this repository together, and `flake.nix` in the channel follows this repository's nixpkgs. A template on the new compilers with the old channel would pair packages with compilers they were not built for.
  Date: 2026-12-24

- Decision: plan the channel's implementation in the channel's own repository.
  Rationale: it retains package-set generations tied to `ghc9124`, with its own compatibility rules and ADRs. This plan supplies the findings and waits for the release.
  Date: 2026-12-24


## Outcomes & Retrospective

(To be filled during and after implementation.)


## Context and Orientation

This plan requires `docs/plans/8-publish-the-upgraded-toolchains-and-retain-hosted-evidence.md` to be complete. It supplies a full commit hash of this repository, called the toolchain revision below, whose binaries are published. In that revision `ghc9125` is the default, `ghc9142` replaces `ghc9141`, and `ghc9124` remains until every project has moved. Its `nixpkgs` input may not contain `ghc9124`, which comes from a second input, `nixpkgs-ghc9124`. The field `nixpkgsInput` on each compiler in `lib.toolchainPolicy.compilers` names the right one.

The channel is `mori://shinzui/haskell-nix`. It provides patched Haskell package sets. Its `flake.nix` reads the list of compilers from this repository's `lib.toolchainPolicy`, so part of it adapts by itself. That is also a trap: it takes packages from `haskell-nix-dev/nixpkgs`, so it will list `ghc9124` and fail to find it there. Other parts name `ghc9124` or `ghc9141` literally. On 2026-12-24 these included `lib/mkHaskellOverlay.nix`, `lib/mkRuntimeGeneratedRecipes.nix`, `lib/mkRuntimePackageSet.nix` and `lib/validateRuntimePackageSetLock.nix`. It also keeps retained runtimes: numbered, frozen package sets under `packages/runtimes/` recorded as built with `ghc9124`. Those describe past builds and must not be relabeled. Support for 9.12.5 needs a new generation.

The template is the `nix-haskell-flake` module in `mori://shinzui/seihou-modules`, under `modules/haskell/nix-haskell-flake/`. Seihou is the tool that generates project files from such modules. `files/flake.nix.tpl` and `files/flake.lock` pin this repository at `21933607e80ec4660a28a125a6f4c0707e358caf`. `module.dhall` (version 0.43.0 on 2026-12-24) sets `ghc.version` to `ghc9124` by default and offers it as the only choice. The sibling module `haskell-cli-app` sets `ghc.secondary` to `ghc9141`. The blueprints `upgrade-haskell-flake-parts`, `fix-nix-haskell-flake-customizations` and `upgrade-haskell-runtime` also mention the old compiler.

Locate both checkouts with `mori registry show <project> --full`, and read each repository's own instructions before editing. No ADR in this repository governs their contents. In the channel, `docs/adr/5-keep-routine-application-changes-independent-of-cohort-and-toolchain-updates.md` (project-relative in `mori://shinzui/haskell-nix`; artifact-level URI pending) requires a compiler refresh to be explicit and separate from ordinary package updates.


## Plan of Work

### Milestone 1: find out what breaks

In the channel's checkout, evaluate and build its checks with this repository overridden to the toolchain revision, without changing any file. Sort the failures into four groups: compilers listed in the policy but supplied by the other nixpkgs input, literal compiler names, patches or version limits that the newer nixpkgs packages have made wrong, and retained runtimes that need a compiler no longer present.

Record the result as an improvement request in the channel's `docs/improvement-requests/` bundle, using that repository's profile and instructions. State the toolchain revision, the wanted outcome and the grouped failures. This milestone is accepted when the request validates and cites this plan.


### Milestone 2: the channel's release

The channel's own plan does this work. It should support `ghc9125` and `ghc9142` for new package sets, either skip `ghc9124` or take it from `nixpkgs-ghc9124`, publish a runtime generation for `ghc9125`, and leave the retained generations usable by consumers that stay on their old pins. This milestone is accepted when a pushed channel commit pins the toolchain revision and its hosted checks pass. If the channel declines or postpones the work, stop here and record it: the template cannot move first.


### Milestone 3: the template's release

In the template module, change both pins, regenerate `files/flake.lock`, and set the default and the choice for `ghc.version` to `ghc9125`. Do not offer `ghc9124` there: the template follows one nixpkgs input, and a project that is not ready can stay on its present template version. Update `haskell-cli-app` to `ghc9142`, and update the documentation and the blueprints that generate new files. Leave descriptions of past migrations alone. Release it as a breaking version with a migration note: projects that write `pkgs.haskell.packages.ghc9124` in their own files must change that to `ghc9125` themselves.

Generate a project in an empty temporary directory and enter its shell. Then try the upgrade on a copy of one existing project. This milestone is accepted when both report GHC 9.12.5 and build.


## Concrete Steps

For Milestone 1, from the channel's checkout, with `<rev>` as the toolchain revision:

```bash
git status --short
nix flake show --no-write-lock-file --override-input haskell-nix-dev github:shinzui/haskell-nix-dev/<rev>
nix flake check --no-write-lock-file --keep-going \
  --override-input haskell-nix-dev github:shinzui/haskell-nix-dev/<rev>
git grep -nE 'ghc9124|ghc9141' -- ':!docs' ':!packages/runtimes' ':!cabal'
git status --short
```

The two `git status` outputs must match, which shows that the trial changed nothing. For Milestone 3, from the template's checkout:

```bash
git grep -nE 'ghc9124|ghc9141|21933607e80ec4660a28a125a6f4c0707e358caf' -- modules blueprints
```

After generating the test project, from its directory:

```bash
nix develop --command ghc --version
nix build
```

The first command should print a version ending in `9.12.5`. Follow each repository's own release steps. Its commits belong to its own plans; cite this one as `mori://shinzui/haskell-nix-dev/plans/9-move-the-package-channel-and-project-template-to-the-new-compilers`. Commits here use:

```text
MasterPlan: docs/masterplans/3-upgrade-the-toolchains-to-ghc-9-12-5-and-9-14-2.md
ExecPlan: docs/plans/9-move-the-package-channel-and-project-template-to-the-new-compilers.md
```


## Validation and Acceptance

A project generated by the released template enters a shell with GHC 9.12.5 and builds. A project still on the previous template version keeps working with GHC 9.12.4, because its pins have not moved. The channel's hosted checks pass at the commit the template pins. Running `just check-toolchain` here lists which projects still use the older revision, which is the starting point for the rollout. It scans the whole workspace and took more than two minutes on 2026-12-24.


## Idempotence and Recovery

The Milestone 1 trial writes nothing and can be repeated. Check that each other repository is clean before editing, and do not disturb changes that belong to someone else. A faulty template release is corrected by publishing another version. Projects adopt versions explicitly, so none are affected automatically. Pushing or releasing in either repository needs the user's authorization.


## Interfaces and Dependencies

From this repository, the plan consumes `lib.toolchainPolicy`, `lib.<system>.mkDevShell` and `lib.<system>.mkProjectShell`, whose shapes do not change. From the channel, it needs a released commit that supports `ghc9125`. It produces a released `nix-haskell-flake` module version whose default compiler is `ghc9125`.

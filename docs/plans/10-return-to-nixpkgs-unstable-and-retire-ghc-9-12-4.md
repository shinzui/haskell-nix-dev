---
id: 10
slug: return-to-nixpkgs-unstable-and-retire-ghc-9-12-4
title: "Return to nixpkgs-unstable and retire GHC 9.12.4"
kind: exec-plan
created_at: 2026-12-25T15:08:06Z
master_plan: "docs/masterplans/3-upgrade-the-toolchains-to-ghc-9-12-5-and-9-14-2.md"
provenance:
  created_by:
    model: "claude-opus-5-6"
    harness: "claude-code"
    at: 2026-12-25T15:08:06Z
---

# Return to nixpkgs-unstable and retire GHC 9.12.4

This ExecPlan is a living document. The sections Progress, Surprises & Discoveries,
Decision Log, and Outcomes & Retrospective must be kept up to date as work proceeds.
If durable project context changes, update or create ADRs in docs/adr/ in the same change.
Record friction met while implementing in the friction-log bundle as it occurs (see FRICTION.md).


## Purpose / Big Picture

This repository is a Nix flake that gives Haskell projects ready-made compilers. The upgrade to GHC 9.12.5 leaves two temporary arrangements behind. The main package collection (nixpkgs) may be pinned to `haskell-updates`, an integration branch, because the regular channel had no final 9.12.5. And GHC 9.12.4 is kept on a second, frozen nixpkgs so that projects can move at their own pace.

After this plan both are gone. The flake has one nixpkgs input, pinned to a `nixpkgs-unstable` revision, and ships GHC 9.12.5 and 9.14.2 only. `nix develop .#ghc9124` no longer exists, and no project needs it.


## Progress

- [ ] Milestone 1: `nixpkgs` is pinned to a `nixpkgs-unstable` revision with the final compilers, and hosted CI passes.
- [ ] Milestone 2: every consumer has left GHC 9.12.4, and the flake no longer contains it.


## Surprises & Discoveries

(None yet.)


## Decision Log

- Decision: remove GHC 9.12.4 only when no consumer uses it, not on a date.
  Rationale: the user set this condition on 2026-12-25.
  Date: 2026-12-25

- Decision: keep the two milestones independent.
  Rationale: one waits for nixpkgs and the other for our projects. Either may happen first.
  Date: 2026-12-25


## Outcomes & Retrospective

(To be filled during and after implementation.)


## Context and Orientation

`docs/plans/7-move-the-pinned-toolchains-to-ghc-9-12-5-and-9-14-2.md` must be complete before Milestone 1. It sets up what this plan removes. In `flake.nix`, the input `nixpkgs` supplies `ghc9125` and `ghc9142`, and `nixpkgs-ghc9124`, frozen at `d5dfd8e6716dde34398bc14bc87c10dece9c8c68`, supplies `ghc9124`. In `config/toolchain-policy.nix`, each compiler names its input in `nixpkgsInput`. That plan also adds an ADR under `docs/adr/` with the rule for choosing a revision. If it was able to pin `nixpkgs-unstable` directly, Milestone 1 here is already met.

`docs/plans/9-move-the-package-channel-and-project-template-to-the-new-compilers.md` must be complete before Milestone 2, because most projects receive their compiler through the template it releases.

On 2026-12-25 `nixpkgs-unstable` was at `c6886d43ba48ee635b6fdd0959ce725b4d72efd2`. Its `ghc9125` was release candidate 4, version `9.12.4.20261102`, so it did not qualify. Its compilers were cached on `cache.nixos.org` for both Apple Silicon and x86 Linux, unlike those on `haskell-updates`.

Changing a pin changes every derivation built from it. `docs/adr/1-publish-declared-toolchain-support-separately-from-evidence.md` makes earlier receipts `unknown` after such a change, and `docs/adr/2-test-toolchain-behavior-before-publishing-support-evidence.md` says how to produce new ones on hosted workers.

Consumers are the projects that pin this flake. `just check-toolchain` runs `scripts/update-haskell-toolchain.sh`, which scans the workspace and reports the revision each one pins. It does not report the compiler. It took more than two minutes on 2026-12-24.


## Plan of Work

### Milestone 1: back to the channel

Check the tip of `nixpkgs-unstable`. It qualifies when `ghc9125` is exactly `9.12.5`, `ghc9142` is `9.14.2` or a later 9.14 release the user has accepted, and both compilers are cached for both required systems. If it does not qualify, stop and check again later. Do not work around it.

Set `nixpkgs` in `flake.nix` to that full revision and lock only that input. Leave `nixpkgs-ghc9124` alone. Update the nixpkgs version mentioned in `README.md`, and update the ADR to say that the integration branch is no longer in use. Run the local checks, then get a fully passing hosted run and retain its receipts as `docs/plans/8-publish-the-upgraded-toolchains-and-retain-hosted-evidence.md` describes. If that plan has not started, make only the pin change and local checks here, and let it produce the hosted evidence.

This milestone is accepted when the pin is an ancestor of `nixpkgs-unstable` and a hosted run passes at it. Consumers pick it up with their next update. The channel and template then need a routine pin update, but no compiler change.


### Milestone 2: remove GHC 9.12.4

First show that nobody needs it. List the consumers with `just check-toolchain`, then find the compiler each uses. A project counts as moved when its shell reports 9.12.5, or when its owner has said that it is abandoned. Include `mori://shinzui/nagare`, which uses the runtime compiler from `docs/plans/6-publish-a-docs-free-runtime-ghc-for-each-toolchain-compiler.md` and may not appear as an ordinary development shell. Record the list in this plan. If any project remains, stop and give the user the list. Do not edit those projects from here.

Then remove the `ghc9124` entries from the policy, the `nixpkgs-ghc9124` input, and the 9.12.4 text in `README.md`. Keep the `nixpkgsInput` field and the per-compiler package selection: they are small, consumers read the field, and the next compiler change will need them. The fixtures that test two inputs must keep doing so with made-up names. Update the ADR to record that the phase-out ended.

This milestone is accepted when the flake evaluates with two compilers and one nixpkgs input, and a hosted run passes. Published 9.12.4 binaries are not deleted, so old pins keep working for as long as the cache retains them.


## Concrete Steps

Run from the repository root. For Milestone 1, find the tip and inspect it without building:

```bash
rev=$(git ls-remote https://github.com/NixOS/nixpkgs refs/heads/nixpkgs-unstable | cut -f1)
for s in aarch64-darwin x86_64-linux; do
  for k in ghc9125 ghc9142; do
    out=$(nix eval --raw "github:nixos/nixpkgs/$rev#legacyPackages.$s.haskell.compiler.$k.outPath")
    hash=$(basename "$out" | cut -d- -f1)
    echo "$s $(basename "$out") $(curl -s -o /dev/null -w '%{http_code}' "https://cache.nixos.org/$hash.narinfo")"
  done
done
```

The revision qualifies when every line ends in 200 and names `ghc-9.12.5` or `ghc-9.14.2`. A name ending in `9.12.4.20261102` is the release candidate. After editing the pin:

```bash
nix flake lock
git diff --stat flake.lock
nix build --no-link -L .#checks.aarch64-darwin.toolchain-smoke-ghc9125 .#checks.aarch64-darwin.toolchain-smoke-ghc9142
nix build --no-link -L .#checks.aarch64-darwin.toolchain-runtime-ghc9125 .#checks.aarch64-darwin.toolchain-runtime-ghc9142
```

For Milestone 2, list the consumers, and for each project found check its compiler from its own directory:

```bash
just check-toolchain
nix develop --command ghc --numeric-version
```

After the removal:

```bash
nix eval --json .#lib.toolchainPolicy.compilers --apply builtins.attrNames
nix flake metadata --json | jq '.locks.nodes.root.inputs | keys'
nix build --no-link -L .#checks.aarch64-darwin.toolchain-policy .#checks.aarch64-darwin.project-shell-contract
python3 -m unittest discover -s scripts/tests -p 'test_toolchain_*.py'
git grep -nE 'ghc9124|9\.12\.4' -- . ':!docs' ':!.seihou'
```

The first command should print `["ghc9125","ghc9142"]`, and the second should not list `nixpkgs-ghc9124`. Commit the removal as a breaking change. Pushing needs the user's authorization. Use these trailers:

```text
MasterPlan: docs/masterplans/3-upgrade-the-toolchains-to-ghc-9-12-5-and-9-14-2.md
ExecPlan: docs/plans/10-return-to-nixpkgs-unstable-and-retire-ghc-9-12-4.md
```


## Validation and Acceptance

`nix develop` reports GHC 9.12.5 and `nix develop .#ghc9142` reports 9.14.2, both from one `nixpkgs-unstable` revision. `nix develop .#ghc9124` fails because the attribute does not exist. The recorded consumer list has no project left on 9.12.4. A hosted run passes, including retrieval on fresh workers, and its receipts are retained. The strict `okf validate` command in `README.md` accepts the updated ADR.


## Idempotence and Recovery

The inspection steps change nothing and can be repeated at any time. Each milestone is a separate commit and can be reverted alone. If a project turns out to need 9.12.4 after the removal, it can pin the last revision that had it, or the removal can be reverted: the frozen input gives back the same derivations.


## Interfaces and Dependencies

At the end `lib.toolchainPolicy.compilers` has the keys `ghc9125` and `ghc9142`, each with `nixpkgsInput = "nixpkgs"`. The input `nixpkgs-ghc9124` is gone, so a consumer that still follows `haskell-nix-dev/nixpkgs-ghc9124` fails to lock. That is why Milestone 2 checks consumers first.

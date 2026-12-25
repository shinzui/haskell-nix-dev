---
id: 8
slug: publish-the-upgraded-toolchains-and-retain-hosted-evidence
title: "Publish the upgraded toolchains and retain hosted evidence"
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

# Publish the upgraded toolchains and retain hosted evidence

This ExecPlan is a living document. The sections Progress, Surprises & Discoveries,
Decision Log, and Outcomes & Retrospective must be kept up to date as work proceeds.
If durable project context changes, update or create ADRs in docs/adr/ in the same change.
Record friction met while implementing in the friction-log bundle as it occurs (see FRICTION.md).


## Purpose / Big Picture

This repository's flake gives Haskell projects prebuilt compilers. Changing the compilers is only useful to other machines once the binaries are in the shared cache, `https://shinzui.cachix.org`. After this plan, GHC 9.12.5 and 9.14.2, both with HLS, download on Apple Silicon and x86 Linux, and the repository holds receipts from hosted machines showing that those exact tools, and the retained GHC 9.12.4, work and can be fetched.

To see it working, run `nix build .#toolchain-ghc9125 --dry-run` on a machine that has never built it. Everything substantial is listed as fetched, not built.


## Progress

- [ ] Milestone 1: the hosted macOS build of the new compilers finishes and its results are in the cache.
- [ ] Milestone 2: one hosted run passes completely, including retrieval on fresh workers.
- [ ] Milestone 3: that run's receipts are retained and the documentation points to them.


## Surprises & Discoveries

(None yet.)


## Decision Log

- Decision: if the hosted macOS build is too slow, split the work across jobs instead of dropping a check or uploading from a personal machine.
  Rationale: ADR-2 requires every CI-required cell to pass its checks, and the receipts are meant to describe hosted builds.
  Date: 2026-12-24


## Outcomes & Retrospective

(To be filled during and after implementation.)


## Context and Orientation

This plan requires `docs/plans/7-move-the-pinned-toolchains-to-ghc-9-12-5-and-9-14-2.md` to be complete. That plan makes `config/toolchain-policy.nix` declare `ghc9125` (9.12.5, the default) and `ghc9142` (9.14.2), and shows that both work on one Apple Silicon machine. It also keeps `ghc9124` (9.12.4) on a second, frozen nixpkgs input until projects have moved. All three have HLS, unless that plan recorded an exception.

`.github/workflows/build.yml` runs on every push. The `discover` job turns the policy into one job per required system: `macos-26` for `aarch64-darwin` and `ubuntu-latest` for `x86_64-linux`, as mapped in `config/ci-runners.json`. The `build` job runs `nix flake check`, which builds the toolchains and their checks, then uploads new store paths to Cachix in a step after the job. The `verify-cache` job runs on new machines, confirms that the tools are absent, and downloads them with local building disabled. Both jobs save JSON receipts as artifacts.

A receipt is tied to the exact source revision, nixpkgs revision and derivations. `docs/adr/1-publish-declared-toolchain-support-separately-from-evidence.md` and `docs/adr/2-test-toolchain-behavior-before-publishing-support-evidence.md` define this. The receipts under `docs/evidence/toolchain-smoke/` describe GHC 9.12.4 and 9.14.1. They stay as history and say nothing about the new compilers. The retained 9.12.4 needs a new receipt too, because receipts also name the source revision.

The difficulty is the first macOS build. On 2026-12-24 `cache.nixos.org` had none of the new compilers or HLS for Apple Silicon, though it had them for x86 Linux. The macOS job may have to compile two standard GHCs, up to three runtime GHCs (from `docs/plans/6-publish-a-docs-free-runtime-ghc-for-each-toolchain-compiler.md`), cabal, and two HLS builds with their dependencies. The 9.12.4 development tools keep their old derivations and should already be in the cache. An earlier cold macOS build that included HLS took 2h16m according to `README.md`. GitHub stops hosted jobs after six hours.


## Plan of Work

### Milestone 1: fill the cache for macOS

Check again whether the pinned revision's Apple Silicon builds have reached `cache.nixos.org`. If they have, this milestone needs no workflow change. Also check whether `nixpkgs-unstable` now has the final 9.12.5. If it does, do Milestone 1 of `docs/plans/10-return-to-nixpkgs-unstable-and-retire-ghc-9-12-4.md` first, so that this work is not repeated for a second pin.

Otherwise push and watch the run. In run 51683238000 the upload step ran after a failed check, so an ordinary failure keeps finished work and a rerun continues from it. A job stopped at the time limit may never reach its upload step; treat its work as lost.

If the job approaches the limit, add a job before `build` that realizes one expensive item per matrix entry and uploads it: `toolchain-ghc9125`, `toolchain-ghc9142`, and the `toolchain-runtime-*` checks. Make `build` depend on it, and derive its entries from the policy as `discover` does. Extend the unit tests in `scripts/tests/` if `scripts/toolchain-evidence.py matrix` changes. EP-6 may already have added a separate runtime job; extend that one. `build` must still run the whole `nix flake check`.

This milestone is accepted when all three bundles and all three runtime compilers for `aarch64-darwin` are in Cachix or, for unmodified nixpkgs builds, in `cache.nixos.org`.


### Milestone 2: one complete hosted run

Get a run on `master` in which `discover`, `build` and `verify-cache` all pass for both systems. If a check fails, fix the cause. Do not relax a probe or remove a cell.

`verify-cache` needs the required paths to be absent at the start, which is true on a new hosted worker. It also needs the bundles and HLS to be in Cachix specifically.


### Milestone 3: retained evidence

Download the run's artifacts and logs. Store them under `docs/evidence/toolchain-smoke/<short-revision>-hosted/`, with the same layout as `docs/evidence/toolchain-smoke/2193360-hosted/`: a `raw.tar.gz` and a `manifest.json` with checksums and one entry per system and compiler. Verify each receipt with `scripts/toolchain-evidence.py verify` against the capabilities recorded in the same run.

Update the evidence paragraph in `README.md` to name the new batch and keep the older one as history. Update the Validation section of ADR-2 to cite the new run, following `agents/skills/exec-plan/ADR.md`. If Milestone 1 changed how the cache is filled, record that in ADR-2 as well.


## Concrete Steps

Run from the repository root. The push publishes commits, so confirm that the user has authorized it.

```bash
git push origin master
gh run list --limit 3
gh run watch <run-id> --exit-status
```

Check what the caches hold:

```bash
for s in aarch64-darwin x86_64-linux; do for k in ghc9124 ghc9125 ghc9142; do
  nix path-info --store https://shinzui.cachix.org -S \
    "$(nix eval --raw .#packages.$s.toolchain-$k.outPath)" \
    "$(nix eval --raw .#lib.$s.ghcVersions.$k.runtimeCompiler.outPath)"
done; done
```

Each path should print with a size. An error saying a path is not valid means it is missing. Collect the evidence into a new, empty directory:

```bash
gh run download <run-id> --dir <empty-directory>
python3 scripts/toolchain-evidence.py verify \
  --capabilities <empty-directory>/toolchain-behavior-aarch64-darwin/capabilities.json \
  --compiler ghc9125 \
  --receipt <empty-directory>/toolchain-behavior-aarch64-darwin/ghc9125-behavior.json
```

Repeat for each system, compiler, and behavior or cache receipt. Use these trailers on every commit:

```text
MasterPlan: docs/masterplans/3-upgrade-the-toolchains-to-ghc-9-12-5-and-9-14-2.md
ExecPlan: docs/plans/8-publish-the-upgraded-toolchains-and-retain-hosted-evidence.md
```


## Validation and Acceptance

One hosted run passes every job. The manifest lists six cells, three compilers on two systems, and all six pass behavior and cache checks, including the HLS session. A cell for which `docs/plans/7-move-the-pinned-toolchains-to-ghc-9-12-5-and-9-14-2.md` recorded an HLS exception shows `not-available` instead. Every retained receipt verifies. On a machine without the toolchain, `nix build .#toolchain-ghc9125 --dry-run` plans downloads rather than a GHC or HLS build. The strict `okf validate` command in `README.md` passes.


## Idempotence and Recovery

Reruns are safe: finished builds come from the cache, and Cachix skips paths it already has. Committing the evidence creates a new source revision that the receipts do not describe. That is expected, and the manifest names the revision it covers. Never delete store paths on a user's machine to make it look fresh; use a hosted worker or a separate empty store.


## Interfaces and Dependencies

The plan uses the existing workflow, the `shinzui` Cachix cache with its `CACHIX_AUTH_TOKEN` secret, and `scripts/toolchain-evidence.py`. It hands `docs/plans/9-move-the-package-channel-and-project-template-to-the-new-compilers.md` one full commit hash of this repository whose toolchains are published and verified.

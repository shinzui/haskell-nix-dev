---
id: 7
slug: move-the-pinned-toolchains-to-ghc-9-12-5-and-9-14-2
title: "Move the pinned toolchains to GHC 9.12.5 and 9.14.2"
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

# Move the pinned toolchains to GHC 9.12.5 and 9.14.2

This ExecPlan is a living document. The sections Progress, Surprises & Discoveries,
Decision Log, and Outcomes & Retrospective must be kept up to date as work proceeds.
If durable project context changes, update or create ADRs in docs/adr/ in the same change.
Record friction met while implementing in the friction-log bundle as it occurs (see FRICTION.md).


## Purpose / Big Picture

This repository is a Nix flake that gives Haskell projects a ready-made compiler (GHC), build tool (cabal) and editor backend (HLS, the Haskell Language Server). It ships GHC 9.12.4 and 9.14.1 today. After this plan it ships the bug-fix releases 9.12.5 and 9.14.2, both with HLS. `nix develop --command ghc --version` reports 9.12.5, and `nix develop .#ghc9142 --command ghc --version` reports 9.14.2. GHC 9.12.4 stays available as `nix develop .#ghc9124` while projects move, and its build does not change. GHC 9.14.1 is removed.

GHC 9.12.5 fixes several optimizer bugs, including compiler panics. Projects using this flake have recorded 9.12.4 panics, for example `mori://shinzui/rei/okf/friction-log/concepts/FRIC-41`. Whether 9.12.5 fixes that one is not known.

This plan proves the change on one Apple Silicon machine. Publishing binaries is `docs/plans/8-publish-the-upgraded-toolchains-and-retain-hosted-evidence.md`.


## Progress

- [ ] Milestone 1: the HLS editor check waits for a hover answer instead of failing on the first empty one.
- [ ] Milestone 2: the flake declares `ghc9125` and `ghc9142` from a new nixpkgs revision and `ghc9124` from a frozen one, and evaluation and the pure checks pass.
- [ ] Milestone 3: all three toolchains pass their behavior and runtime checks on Apple Silicon.


## Surprises & Discoveries

(None yet.)


## Decision Log

- Decision: fix the HLS check before moving the pin.
  Rationale: it failed on `master` with unchanged tools. Changing the check and the compilers together would make a new failure impossible to attribute.
  Date: 2026-12-24

- Decision: keep the override that turns off profiling for `ghcide` and the `hls-*` packages.
  Rationale: it works around a 9.12.4 panic, and profiling is useless in an editor backend. It also keeps our HLS a custom build that is published to our own cache, which `scripts/toolchain-evidence.py cache` requires. Without it, HLS on x86 Linux would be the stock nixpkgs build, which Cachix skips.
  Date: 2026-12-24

- Decision: record in the policy which nixpkgs input each compiler comes from, as `nixpkgsInput`.
  Rationale: consumers read the policy to list compilers and then look them up in the nixpkgs they follow. Without this field they cannot tell that `ghc9124` is missing from `nixpkgs`.
  Date: 2026-12-25


## Outcomes & Retrospective

(To be filled during and after implementation.)


## Context and Orientation

`flake.nix` pins `nixpkgs`, the package collection that provides the compilers, by revision in `inputs.nixpkgs.url`. The current revision is `d5dfd8e6716dde34398bc14bc87c10dece9c8c68`. Consumers use the same revision through `follows`, so the pin decides their compiler and all their Haskell packages. Several places assume this single nixpkgs: `toolchainFor`, `mkDevShell`, `toolchainPackage` and the smoke and runtime checks in `flake.nix` all use one `pkgs`; `lib/mkProjectShell.nix` compares the caller's packages with one `pinnedPkgs`; and `lib/mkToolchainCapabilities.nix` writes one `nixpkgsRevision` into every receipt context.

`config/toolchain-policy.nix` declares the compiler keys, their versions, the default, and for each system whether the compiler is available, has HLS, and is required in CI. `lib/validateToolchainPolicy.nix` requires each key to be `ghc` plus the version without dots, and versions to be three numbers. `lib/mkToolchainCapabilities.nix` fails evaluation if the real compiler's version differs from the declared one. A release candidate therefore cannot pass as 9.12.5.

`flake.nix` derives everything else from the policy: `toolchain-<key>` bundles, `toolchain-smoke-<key>` checks (compile a program, build offline with cabal, run a custom `Setup.hs`, hold an editor session with HLS), and `toolchain-runtime-<key>` checks. The runtime checks cover `runtimeCompiler`, a smaller GHC without profiling libraries or documentation, owned by `docs/plans/6-publish-a-docs-free-runtime-ghc-for-each-toolchain-compiler.md`.

The old names also appear in `checks/toolchain-policy.nix`, `checks/project-shell-contract.nix`, `scripts/tests/test_toolchain_lsp.py`, `scripts/tests/test_toolchain_evidence.py`, comments in `flake.nix`, and `README.md`. Files under `docs/evidence/` and completed plans are historical and must not change.

Two ADRs apply. `docs/adr/1-publish-declared-toolchain-support-separately-from-evidence.md` says a toolchain change invalidates old evidence, so support shows as `unknown` until new receipts exist. `docs/adr/2-test-toolchain-behavior-before-publishing-support-evidence.md` says an empty hover or a timeout must never count as a pass.

What nixpkgs offered on 2026-12-24: `nixpkgs-unstable` (`1e69be93f906`) had the final 9.14.2, but its `ghc9125` was release candidate 4, version `9.12.4.20261102`. The `haskell-updates` branch had both final releases, HLS 2.15.0.0 and cabal 3.18.2.0, and no longer had `ghc9124` or `ghc9141`. Its commit `cd291a7750a7ba249c7caabda5f3a65f61d5ba89` had the compilers, cabal and HLS cached for x86 Linux. Nothing was cached for Apple Silicon, so Milestone 3 compiles GHC locally. On 2026-12-25 `nixpkgs-unstable` (`c6886d43ba48`) still had release candidate 4. No revision checked had both 9.12.4 and the final 9.12.5, which is why this plan adds a second input.


## Plan of Work

### Milestone 1: a reliable editor check

`scripts/check-hls-session.py` opens a file and immediately sends one hover request. If HLS answers `null`, the check fails. In hosted run 51683238000 it did so on macOS while two GHC builds were running on the same machine. The likely cause is that HLS answered before it had type-checked the file; this has not been reproduced.

First reproduce it with the fake server in `scripts/tests/test_toolchain_lsp.py`: add a mode that answers the first hover with `null` and later ones correctly. That test must fail before the change. Then make `main` resend the hover with a new request id and a short pause while the answer is `null`, until the session's existing deadline. A non-null answer without `Int` still fails at once, and so does an initial type error. Add a second mode that always answers `null` and show that it still fails at the deadline. Use a request id for shutdown that cannot collide with the retries.

This milestone is accepted when the Python tests pass and the smoke check passes for the current `ghc9124`. Commit it separately, because EP-6 needs it for its own hosted run.


### Milestone 2: the new declaration

Do not start until Milestone 1 of `docs/plans/6-publish-a-docs-free-runtime-ghc-for-each-toolchain-compiler.md` is accepted. It fixes the runtime compiler recipe, which otherwise fails its closure check for every compiler.

Choose the revision. Check `nixpkgs-unstable` first. If its `ghc9125` is `9.12.5` and its `ghc9142` is `9.14.2`, use its tip. Otherwise use a `haskell-updates` commit with both versions whose x86 Linux builds are cached, starting with `cd291a7750a7ba249c7caabda5f3a65f61d5ba89`. Never use a revision reporting `9.12.4.20261102`, and do not override the version in this flake: consumers import the same nixpkgs directly and would still get the release candidate.

Before editing, save the derivation paths of the current `ghc9124` tools and bundle for all three systems (see Concrete Steps). In `flake.nix`, set `nixpkgs` to the chosen revision and add an input `nixpkgs-ghc9124` with the old revision, `d5dfd8e6716dde34398bc14bc87c10dece9c8c68`. Comment that it is temporary, is removed by `docs/plans/10-return-to-nixpkgs-unstable-and-retire-ghc-9-12-4.md`, and must never be bumped.

In the policy, declare `ghc9124`, `ghc9125` (the default) and `ghc9142`, all with HLS, and remove `ghc9141`. Give each compiler `nixpkgsInput`: `"nixpkgs-ghc9124"` for the old one and `"nixpkgs"` for the others. The validator must require a nonempty string, and `flake.nix` must fail clearly if no such input exists. Keep `schemaVersion` at 1, since the field is an addition.

Then choose packages per compiler. In `flake.nix`, select the package set from `nixpkgsInput` and use it wherever a tool, shell, bundle or check belongs to one compiler. That includes `cabal`, `pkg-config`, `zlib`, `buildEnv` and the arguments of the smoke and runtime checks. In `lib/mkProjectShell.nix`, find the matching toolchain first and compare the caller's packages with that toolchain's own package set. In `lib/mkToolchainCapabilities.nix`, take the nixpkgs revision per compiler, so that a 9.12.4 receipt never names the new revision. Add fixture cases for both files: a 9.12.4 scope with the new packages is rejected, a 9.12.4 scope with the frozen packages is accepted, and the two compilers report different revisions.

Update the fixtures and tests listed above. In `checks/toolchain-policy.nix`, two negative cases use `9.12.5` as the deliberately wrong version. Make sure they still pair a key with a version that is not its own. The cases that need a compiler without HLS can no longer rely on the real policy and must build one in the fixture. Update `README.md`, including the version table, commands, tool versions, the section on why GHC 9.14 has no HLS, and the comment naming the nixpkgs version. Explain that a project staying on 9.12.4 with this revision must follow `haskell-nix-dev/nixpkgs-ghc9124` instead of `haskell-nix-dev/nixpkgs`. Leave the evidence paragraph describing old receipts as history.

Record the revision rule in a new ADR through the workflow in `agents/skills/exec-plan/ADR.md`: one unmodified nixpkgs revision supplies all current compilers, it must contain final releases, and an integration branch is acceptable only while no channel qualifies. A compiler being phased out may keep its own frozen input until its consumers have moved.

This milestone is accepted when all systems evaluate to the right versions, the saved `ghc9124` derivation paths are unchanged, and the pure checks pass.


### Milestone 3: working tools on Apple Silicon

Build the smoke and runtime checks for `ghc9125` and `ghc9142`, then those for `ghc9124`. Neither new GHC nor its HLS was cached for this system, so expect up to four GHC builds and two HLS dependency trees. The 9.12.4 toolchain should come from the cache, since its derivations are unchanged; its runtime compiler is built here only if EP-6 has not published it. For scale, a hosted x86 Linux worker with four cores built two runtime compilers in about 50 minutes; no macOS figure is known. Build the default compiler's smoke check first, since it is the most likely to fail.

If HLS fails to build, look for a fix on newer `haskell-updates` commits before adding an override here, and record the choice. HLS for GHC 9.14.2 is the least certain part, because no macOS build of it has been seen. If no reasonable fix exists, set `hlsAvailable = false` for the failing system with the actual reason, finish the rest, and tell the user. If the runtime recipe fails its `--docs=` assertion or its closure check, repair `runtimeCompilerFor` in `flake.nix`.

This milestone is accepted when all six checks pass and the three development shells report their versions.


## Concrete Steps

Run everything from the repository root. For Milestone 1:

```bash
python3 -m unittest discover -s scripts/tests -p 'test_toolchain_*.py'
nix build --no-link -L .#checks.aarch64-darwin.toolchain-smoke-ghc9124
```

To examine a candidate revision for Milestone 2 without building anything:

```bash
rev=cd291a7750a7ba249c7caabda5f3a65f61d5ba89
for s in aarch64-darwin x86_64-linux; do
  for k in ghc9125 ghc9142; do
    out=$(nix eval --raw "github:nixos/nixpkgs/$rev#legacyPackages.$s.haskell.compiler.$k.outPath")
    hash=$(basename "$out" | cut -d- -f1)
    echo "$s $(basename "$out") $(curl -s -o /dev/null -w '%{http_code}' "https://cache.nixos.org/$hash.narinfo")"
  done
done
```

A usable revision prints names ending in `ghc-9.12.5` and `ghc-9.14.2`. Status 200 means cached. Run this before editing and again afterwards, writing to a second file; `diff` must print nothing:

```bash
for s in aarch64-darwin x86_64-linux aarch64-linux; do
  nix eval --json ".#lib.$s.toolchainCapabilities.compilers.ghc9124.context.derivations"
done > "$TMPDIR/ghc9124-before.json"
```

After editing the inputs, policy and library files:

```bash
nix flake lock
git diff --stat flake.lock
for s in aarch64-darwin x86_64-linux aarch64-linux; do
  nix eval --json ".#lib.$s.toolchainCapabilities" \
    --apply 'c: builtins.mapAttrs (_: v: { ghc = v.tools.compiler.version; hls = v.hlsAvailable; evidence = v.behaviorEvidence.status; }) c.compilers'
done
nix build --no-link -L .#checks.aarch64-darwin.toolchain-policy .#checks.aarch64-darwin.project-shell-contract
python3 -m unittest discover -s scripts/tests -p 'test_toolchain_*.py'
nix fmt
git grep -nE 'ghc9141|9\.14\.1' -- . ':!docs' ':!.seihou'
```

Each system should print:

```json
{"ghc9124":{"evidence":"unknown","ghc":"9.12.4","hls":true},"ghc9125":{"evidence":"unknown","ghc":"9.12.5","hls":true},"ghc9142":{"evidence":"unknown","ghc":"9.14.2","hls":true}}
```

The final search should list only deliberate mentions, such as history in `README.md`. For Milestone 3:

```bash
nix build --no-link -L .#checks.aarch64-darwin.toolchain-smoke-ghc9125
nix build --no-link -L .#checks.aarch64-darwin.toolchain-smoke-ghc9142
nix build --no-link -L .#checks.aarch64-darwin.toolchain-runtime-ghc9125 .#checks.aarch64-darwin.toolchain-runtime-ghc9142
nix build --no-link -L .#checks.aarch64-darwin.toolchain-smoke-ghc9124 .#checks.aarch64-darwin.toolchain-runtime-ghc9124
nix develop --command ghc --version
nix develop .#ghc9142 --command ghc --version
nix develop .#ghc9124 --command ghc --version
nix develop --command haskell-language-server --version
```

Commit the pin change as a breaking change (`feat(toolchain)!:`), with a footer naming the new default, the removed `ghc9141` key and the input that 9.12.4 consumers must follow, and these trailers:

```text
MasterPlan: docs/masterplans/3-upgrade-the-toolchains-to-ghc-9-12-5-and-9-14-2.md
ExecPlan: docs/plans/7-move-the-pinned-toolchains-to-ghc-9-12-5-and-9-14-2.md
```


## Validation and Acceptance

A developer running `nix develop` gets GHC 9.12.5, cabal and an HLS reporting GHC 9.12.5. `nix develop .#ghc9142` gives the same for GHC 9.14.2. `nix develop .#ghc9124` still gives GHC 9.12.4, with unchanged derivations. `nix develop .#ghc9141` fails because the attribute no longer exists. The six checks in Milestone 3 pass, which covers compiling, offline cabal builds, custom setup, and a live editor session for each compiler. The new Python test fails before the Milestone 1 change and passes after it. The strict `okf validate` command in `README.md` accepts the new ADR.


## Idempotence and Recovery

Evaluation and builds can be repeated safely, and an interrupted Nix build restarts only the unfinished derivations. To back out, revert the pin commit. The Milestone 1 commit stands alone and can stay. Nothing here affects consumers, which stay on their pinned revision.


## Interfaces and Dependencies

The function names and shapes in `lib.<system>` do not change. The keys do, and each compiler gains `nixpkgsInput`:

```nix
lib.toolchainPolicy.defaultGhc = "ghc9125";
lib.toolchainPolicy.compilers = {
  ghc9124 = { expectedVersion = "9.12.4"; nixpkgsInput = "nixpkgs-ghc9124"; };
  ghc9125 = { expectedVersion = "9.12.5"; nixpkgsInput = "nixpkgs"; };
  ghc9142 = { expectedVersion = "9.14.2"; nixpkgsInput = "nixpkgs"; };
};
```

Attributes named after the keys (`devShells`, `packages`, `checks`, `lib.<system>.ghcVersions`) follow. The flake gains the input `nixpkgs-ghc9124`.

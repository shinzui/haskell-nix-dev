---
type: Architecture Decision Record
title: Publish declared toolchain support separately from evidence
description: Export toolchain capability metadata as a pure policy distinct from native runtime and cache verification evidence.
timestamp: 2026-10-17T16:18:37Z
docId: ADR-1
status: Accepted
date: 2026-10-17
generated:
  by: claude-cli/claude-sonnet-5
  at: "2026-11-20T18:16:04Z"
---

# Publish declared toolchain support separately from evidence

## Context

Consumers previously discovered compiler names by inspecting a particular system's
toolchains. Exported bundles and advertised substituters did not express whether
native Cabal, Custom Setup, HLS or fresh-worker substitution had been verified.
The toolchain also has available aarch64 Linux outputs without a required CI worker.

## Decision

Keep one validated, pure policy for compiler versions, systems, availability, HLS
and CI requirements. Export it as `lib.toolchainPolicy`, retaining all existing
per-system APIs. Capability metadata reads actual tool derivations and checks
declared versions and the HLS compiler identity. It never executes tools or queries
the network during evaluation.

Native behavioral and fresh-worker cache evidence are independent claims. Accept
only complete matching receipts bound to the source and nixpkgs revisions, compiler,
system, recipe digest, derivations and outputs. Missing, malformed, incomplete or
stale evidence is unknown. The Cabal executable version cannot establish Custom
Setup's linked Cabal version or supported formats. Advertising cache configuration
does not prove substitution. Cache receipts require initially absent bundle/HLS
outputs and successful substitution with local builds disabled.

Descriptive metadata and evidence remain outside tool derivations. The effective
recipe digest includes actual tools and operative policy, excluding explanations
and observation metadata. Existing compiler, bundle and shell identities must be
preserved when introducing this reporting contract.

## Consequences

Consumers can discover compiler names without choosing a system, then check the
specific compiler identity before composing a project shell. Existing consumers
continue using `ghcVersions`, `defaultGhc` and `mkDevShell`. Availability and CI intent
can be published before runtime or fresh-worker verification without overstating
support. Toolchain changes invalidate evidence explicitly; documentation changes
do not force compiler builds.

## Validation

`checks.<system>.toolchain-policy` covers invalid declarations, JSON-only metadata,
matching and stale receipts, missing probes, incomplete Setup observations, and
nonfresh or incomplete cache claims. Before/after identity snapshots and the
legacy consumer fixture verify API compatibility. Native runtime and cache probes
belong to [plan 5](../plans/5-exercise-ghc-cabal-and-hls-in-toolchain-compatibility-checks.md);
their results are not implied by this decision.

User-selected Apple Linux guests can supply explicitly qualified target-Linux
execution evidence. Record the image, translation, independent store and guest
sandbox/syscall-filter settings rather than presenting translated execution as
physical-x86 performance. The policy fixtures exercise declarations/evidence
validation only; realizing unchanged bundles does not prove runtime smoke behavior
or fresh-worker substitution. Those separate gates remain required under plan 5.


The additive project-shell API consumes a caller-owned Haskell scope and infers
its compiler from actual derivation identity. It binds compatible existing tooling,
keeps HLS independent and preserves legacy bare shells. Matching operative native
inputs and declared version/system avoids rejecting equivalent source path aliases.
The channel owns retained-runtime selection/ownership validation and diagnostic
context removal. Its full decision is at `mori://shinzui/haskell-nix`, project-relative
`docs/adr/9-build-project-shells-from-the-checked-retained-scope.md` (artifact-level URI pending).
Project-shell identity checks do not imply toolchain smoke or fresh-worker evidence.

Real project-shell entry with HLS can inherit the selected bare compiler through
transitive tool inputs. After inherited hooks, the generic helper removes that
bare compiler bin and duplicate scoped-wrapper bin entries, prepends the supplied
scope's compiler wrapper, and then runs the caller hook. Compiler/HLS recipes stay
unchanged. The channel's HLS-enabled native regression runs on both systems under
`mori://shinzui/haskell-nix/plans/20-build-project-development-shells-from-retained-runtime-package-sets`;
its project-relative `docs/evidence/ep20/hls-enabled-shell-entry.json` has an artifact-level URI pending.

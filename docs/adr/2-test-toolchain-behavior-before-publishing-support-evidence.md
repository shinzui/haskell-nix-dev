---
type: Architecture Decision Record
title: Test toolchain behavior before publishing support evidence
description: Derive smoke checks and required CI jobs from the toolchain policy so GHC, Cabal, and HLS behavior is verified before publishing support evidence.
timestamp: 2026-10-18T03:30:25Z
docId: ADR-2
status: Accepted; native hosted behavior and separate post-publication fresh-worker retrieval verified on both required systems.
date: 2026-10-17
generated:
  by: claude-cli/claude-sonnet-5
  at: "2026-11-20T18:16:04Z"
---

# Test toolchain behavior before publishing support evidence

## Context

Bundle realization proves that outputs exist. It does not prove that GHC can link
a program, Cabal can build offline, a compiler's boot Cabal can run Custom Setup,
or HLS can load a project and answer an editor request. Cabal executable and boot
library format support are different observations. An HLS version command cannot
exercise project loading or type checking.

## Decision

Derive smoke checks and required CI jobs from the existing toolchain policy.
Preserve bundle checks and exact tool recipes. Tiny fixtures use the shipped
compiler, compiler-provided packages and Cabal executable with an empty HOME,
disabled package environment and no active repositories. Compile Custom Setup
against the compiler's registered Cabal library. Probe 3.14, 3.16 and an impossible
future format; unsupported formats must fail for their format requirement.

Use the pinned HLS direct cradle and explicit server/compiler paths. A bounded
framed LSP client initializes, opens a source document, requires an Int hover,
changes the document to an incompatible value, requires the resulting type error,
and shuts down. Run this tiny editor probe with two explicit RTS capabilities,
record that execution setting, and use the same exact compiler environment for
version discovery and the session. Broken cradles, wrong compilers, empty hover, malformed messages,
server exits and timeouts cannot pass. Compiler-only cells explicitly record HLS
as unavailable. Controlled fake-server tests validate the harness; native sessions
with actual HLS remain separate acceptance.

Behavior receipts bind exact capability contexts and retain original Nix build
logs. Discard Nix string contexts from serialized diagnostic capability records:
`drvPath` context carries `allOutputs = true` and can request unrelated build-time
outputs. The check declares its exact compiler/Cabal/HLS components directly;
diagnostic identities must not add realization dependencies. Copy fixture files
into writable temporary directories without preserving read-only store permissions.
Assemble JSON receipts in a standalone Python command; nested Nix string indentation
must not change Python heredocs. Retain the actual hover/type-error/shutdown observations
in published receipts, require them in evidence views, and expose the native versus
translated execution qualification. Collection and verification do not build tools or fetch CI state during
flake evaluation. The source revision identifies the observation; tool derivations
remain independent of tests, receipts and CI metadata. Unknown evidence stays
unknown until a complete matching receipt is supplied to the capability constructor.

CI publishes through the existing Cachix action synchronously, then starts separate
retrieval jobs. Required bundle/HLS paths must initially be absent. Retrieve exact
outputs with local builds disabled and the intended cache configured explicitly;
an actual miss fails. Never delete outputs or clear a user's store to manufacture
freshness. Retain worker identities, absence observations, the command and final
Nix metadata separately from behavior evidence. Use the local validity API for absence: path-info can exit successfully with null metadata. Recheck validity after substitution. Compose the declared Cachix cache with the explicit standard NixOS upstream and public keys because Cachix skips upstream paths; require custom bundle/HLS metadata from the primary cache and retain the exact cache pair. A warm worker cannot establish
fresh retrieval. Explicit independent empty stores may supply qualified local
retrieval observations without claiming a hosted CI run.

## Consequences

A policy addition creates a required CI cell or a missing-runner failure. Available
unrequired platforms retain unknown tested status. User-selected translated Linux
execution may provide qualified target behavior, with its translation and guest
limits recorded explicitly. No translated timing becomes physical-x86 performance.

No compiler, HLS, Cabal or nixpkgs update is required. Strict probes run in checks
and designated CI. Ordinary consumer shells continue using the existing tools.

## Validation

The Python tests cover incomplete/stale observations, absent runner coverage,
cache false passes and framed protocol failures. Native smoke checks, exact tool
identity comparisons and separate retrieval receipts are required before completing
[plan 5](../plans/5-exercise-ghc-cabal-and-hls-in-toolchain-compatibility-checks.md).

Hosted run [39092793566](https://github.com/shinzui/haskell-nix-dev/actions/runs/39092793566) at `21933607e80ec4660a28a125a6f4c0707e358caf` passes all required native cells and separate retrieval jobs. [Retained evidence](../evidence/toolchain-smoke/2193360-hosted/manifest.json) includes original artifacts/logs, actual cache misses, strict receipt rejection and accepted/rejected Nix views. Earlier translated guest observations retain their original qualification. Evidence remains bound to its observed source revision and must be supplied explicitly; a documentation commit does not inherit a verified status automatically.

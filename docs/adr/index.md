---
okf_version: "0.2"
---

# Files

- [profile.dhall](profile.dhall)

# Architecture Decision Record

- [Publish declared toolchain support separately from evidence](1-publish-declared-toolchain-support-separately-from-evidence.md) - Export toolchain capability metadata as a pure policy distinct from native runtime and cache verification evidence.
- [Test toolchain behavior before publishing support evidence](2-test-toolchain-behavior-before-publishing-support-evidence.md) - Derive smoke checks and required CI jobs from the toolchain policy so GHC, Cabal, and HLS behavior is verified before publishing support evidence.

# haskell-nix-dev

A reusable Nix **flake** providing complete Haskell toolchains — the **GHC** compiler, the
**Haskell Language Server** (HLS, the editor backend), and **cabal** (the build tool) — as
ready-to-use development shells and as buildable, cacheable packages.

It exists so individual Haskell projects do not each re-derive their own toolchain. Projects
add this flake as a single input, inherit its pinned `nixpkgs` (and therefore the exact GHC
builds) through one shared lock, and get a consistent editor + compiler setup. Upgrading the
toolchain everywhere becomes "bump this flake, then `nix flake update haskell-nix-dev` in
consumers."

## Supported toolchains

| GHC attribute | Version | Tools on `PATH`        | Notes |
|---------------|---------|------------------------|-------|
| `ghc9124`     | 9.12.4  | `ghc`, `cabal`, `haskell-language-server` | the default |
| `ghc9141`     | 9.14.1  | `ghc`, `cabal`         | secondary, via `nix develop .#ghc9141`; **no HLS** (see below) |

The canonical declaration lives in `config/toolchain-policy.nix`. It records compiler
versions, the default, and availability, HLS availability and CI requirements per system.
Both compilers are CI-required on Apple Silicon and x86 Linux. The aarch64 Linux outputs
are available but have no required CI worker.

HLS is built with library profiling disabled on `ghcide` and the `hls-*` packages (profiling
is useless for an editor backend and triggers a GHC 9.12.4 compiler panic when enabled).

**Why `ghc9141` ships without HLS.** HLS for GHC 9.14 is not currently buildable from
nixpkgs: its dependency closure carries many stale upper bounds (`base < 4.22`,
`containers < 0.8`, `template-haskell < 2.24`, `time < 1.15`, `hedgehog < 1.6`) across ~19+
packages, and at least one (`Cabal-syntax`) resists `doJailbreak` because a Hackage cabal-file
revision re-imposes the bound. The GHC 9.14.1 *compiler* and `cabal` are fine and cached, so
`ghc9141` is provided as a compiler+cabal toolchain — enough to build and test libraries
against 9.14 — without HLS. Enable HLS for `ghc9141` in the policy once the pinned
dependency set provides a verified build. See `docs/plans/1-base-flake-providing-multi-version-ghc-hls-and-cabal.md` for the full
rationale.

## Using it directly in this repo

On a machine with Nix and flakes enabled:

```bash
# Enter the default toolchain (GHC 9.12.4):
nix develop

# Or name a specific GHC:
nix develop .#ghc9124
nix develop .#ghc9141   # the secondary toolchain (GHC 9.14.1, compiler + cabal, no HLS)

# Inside the default shell:
ghc --version                     # 9.12.4
cabal --version                   # 3.16.1.0
haskell-language-server --version # 2.13.0.0 (GHC: 9.12.4)
```

Build the whole toolchain as one cacheable package (what CI builds and pushes to the binary
cache):

```bash
nix build .#toolchain-ghc9124   # -> result/bin/{ghc,cabal,haskell-language-server}
nix build .#toolchain-ghc9141   # the 9.14.1 bundle (ghc + cabal; no HLS)
nix flake check                 # builds the toolchain checks; exits 0
nix fmt                         # formats Nix files via treefmt (nixpkgs-fmt)
```

## Consuming it from another project

Add this flake as an input and build a dev shell from its library. A minimal consumer
`flake.nix`:

```nix
{
  # Pin by REVISION, not by branch. A branch ref (`github:shinzui/haskell-nix-dev`) is
  # resolved once into your flake.lock and then re-resolved to whatever `master` is on
  # the next `nix flake update` — silently moving you off the shared toolchain. With the
  # rev in the URL the pin lives in flake.nix, `nix flake update` cannot move it, and
  # your lock becomes reproducible from flake.nix alone.
  inputs.haskell-nix-dev.url = "github:shinzui/haskell-nix-dev/REV";
  # Reuse this flake's nixpkgs so you inherit the exact GHC builds and one lock:
  inputs.nixpkgs.follows = "haskell-nix-dev/nixpkgs";
  inputs.flake-utils.url = "github:numtide/flake-utils";

  outputs = { self, nixpkgs, flake-utils, haskell-nix-dev }:
    # Not eachDefaultSystem: this flake's nixpkgs (26.11) dropped x86_64-darwin.
    flake-utils.lib.eachSystem [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ] (system:
      let pkgs = import nixpkgs { inherit system; };
      in {
        devShells.default = haskell-nix-dev.lib.${system}.mkDevShell {
          # ghc = "ghc9124";                 # optional; defaults to defaultGhc
          extraNativeBuildInputs = [ pkgs.just pkgs.postgresql ];
          shellHook = ''
            echo "project shell ready"
          '';
        };
      });
}
```

Then `nix develop` in that project gives GHC + cabal + HLS plus your extra packages.

If you just want the prebuilt shell with no extras, reference it directly instead of calling
`mkDevShell`:

```nix
devShells.default = haskell-nix-dev.devShells.${system}.default;   # = the ghc9124 shell
```

## Re-exported inputs (`follows` targets)

This flake carries three inputs that consumers commonly need, so a consumer can `follows`
them instead of declaring its own `url` for each:

| Input | Consumer line |
|-------|---------------|
| `nixpkgs` | `nixpkgs.follows = "haskell-nix-dev/nixpkgs"` |
| `flake-parts` | `flake-parts.follows = "haskell-nix-dev/flake-parts"` |
| `treefmt-nix` | `treefmt-nix.follows = "haskell-nix-dev/treefmt-nix"` |
| `pre-commit-hooks` | `pre-commit-hooks.follows = "haskell-nix-dev/pre-commit-hooks"` |

`flake-parts` and `pre-commit-hooks` are not used by this flake's own outputs; they exist
purely as `follows` targets, and both have their nixpkgs pointed at the nixpkgs above so no
second nixpkgs enters the graph.

Why this matters: a consumer that follows all four has exactly **one** pin of its own — this
flake's rev. Its entire locked graph is then a pure function of that rev, taken from *this*
repo's `flake.lock`. There is no per-input drift to reconcile, and `nix flake update` in the
consumer is a no-op (verify with `git diff flake.lock` — it should be empty). Contrast that
with each consumer declaring its own `flake-parts.url`: every project then resolves that
branch on its own schedule and the locks fan out.

The corollary is that **this repo's `flake.lock` is the source of truth for the whole
consumer graph**. Bumping `flake-parts` or `pre-commit-hooks` for every consumer means
`nix flake update flake-parts` here, commit, and move consumers to the new rev.

## Consumer API

Discover the declaration without choosing a platform, and inspect actual tool identities
for a particular platform:

```bash
nix eval --json .#lib.toolchainPolicy
nix eval --json .#lib.aarch64-darwin.toolchainCapabilities
nix eval --json .#lib.x86_64-linux.toolchainCapabilities
```

`lib.toolchainPolicy` is system-independent. The other outputs are namespaced per
`system` (e.g. `aarch64-darwin`):

- `lib.${system}.toolchainCapabilities` — JSON-only declarations, actual tool versions,
  derivations and outputs, the advertised cache configuration, and separate behavioral
  and cache evidence states. Missing or mismatched evidence is `unknown`.

- `lib.${system}.defaultGhc : String` — the default GHC attribute (`"ghc9124"`).
- `lib.${system}.ghcVersions : AttrSet` — maps each supported GHC attribute to
  `{ ghc; compiler; hls; cabal; }`. `hls` is `null` where policy disables HLS (currently
  `ghc9141`).
- `lib.${system}.mkDevShell { ghc ? defaultGhc, extraNativeBuildInputs ? [], withHls ? <hls shipped for ghc>, shellHook ? "" }`
  — returns a `pkgs.mkShell` with that GHC's compiler, `cabal`, optional HLS, plus the
  caller's extra packages and shell hook. `withHls` defaults to whether that GHC ships HLS;
  for a GHC without HLS, passing `withHls = true` is a harmless no-op (there is no buildable
  HLS to add).
- `devShells.${system}.<ghcName>` and `devShells.${system}.default` — prebuilt shells; the
  `default` is the `defaultGhc` shell.
- `packages.${system}.toolchain-<ghcName>` and `packages.${system}.default` — buildable
  toolchain bundles (compiler + cabal, plus HLS for GHCs in `hlsGhcs`).
- `checks.${system}.toolchain-<ghcName>` — same derivations, so `nix flake check` builds them.
- `formatter.${system}` — a treefmt wrapper enabling `nix fmt`.

`available` means a toolchain can be selected; `ciRequired` declares the intended CI
matrix. Neither means native behavior was tested. A matching behavioral receipt must
cover direct GHC compilation, an offline Cabal build, Custom Setup, and an editor session
where HLS is shipped. The Cabal executable version does not establish the version of the
Cabal library used by Custom Setup: `setupCabalVersion` and `setupSupportedFormats`
remain null until a complete matching native receipt supplies those observations.

Cache configuration advertises a substituter and public key. `cacheEvidence` becomes
passed only with a separate matching receipt from a fresh native worker that initially
lacks the required bundle/HLS outputs and substitutes them with local builds disabled.
A warm local build or a successful upload does not establish that claim. Receipts bind
the source and nixpkgs revisions, system, compiler key, effective tool recipe digest,
derivations and outputs. Stale receipts become unknown. These records are descriptive
and never enter the tool derivations. See [the decision](docs/adr/1-publish-declared-toolchain-support-separately-from-evidence.md).

## Binary cache

Behavioral checks are available separately from the existing bundle outputs:

```bash
nix build --no-link --print-build-logs .#checks.aarch64-darwin.toolchain-smoke-ghc9124
nix build --no-link --print-build-logs .#checks.aarch64-darwin.toolchain-smoke-ghc9141
python3 -m unittest discover -s scripts/tests -p 'test_toolchain_*.py'
```

`nix flake check` also type-checks `docs/adr/profile.dhall`
(`.#checks.<system>.docs-adr-profile`), catching a corrupted or hand-forked descriptor. That
check does not enforce the profile against the ADR corpus itself; run the strict OKF gate with
the `okf` CLI before merging any `docs/adr/` change:

```bash
okf validate docs/adr --profile docs/adr/profile.dhall --profile-enforce --log-enforce
```

Each check compiles and runs a direct GHC program, builds a Simple Cabal package
offline with an empty HOME, and probes Custom Setup formats using the compiler's
registered Cabal library. The HLS-enabled cell also requires an initialized editor
session, a typed hover and a deliberate type-error diagnostic; a broken cradle
must fail. The compiler-only cell records HLS as unavailable.

CI discovers required systems and compilers from `lib.toolchainPolicy` using
`config/ci-runners.json`; an unmapped required system fails discovery. Behavior
artifacts and dependent fresh-worker cache artifacts are separate. To collect and
verify a local behavioral receipt on the selected system:

```bash
nix eval --json .#lib.aarch64-darwin.toolchainCapabilities > /tmp/toolchain-capabilities.json
nix log .#checks.aarch64-darwin.toolchain-smoke-ghc9124 > /tmp/toolchain-smoke.log 2>&1
python3 scripts/toolchain-evidence.py behavior \
  --capabilities /tmp/toolchain-capabilities.json --compiler ghc9124 \
  --log /tmp/toolchain-smoke.log --execution-kind native \
  --worker-identity local-native-check --receipt-location /tmp/toolchain-behavior.json \
  --out /tmp/toolchain-behavior.json
python3 scripts/toolchain-evidence.py verify \
  --capabilities /tmp/toolchain-capabilities.json --compiler ghc9124 \
  --receipt /tmp/toolchain-behavior.json
```

Use `--execution-kind translated` for a qualified translated Linux guest. Collection
requires the original smoke log and exact matching source/tool context; a new revision
requires a matching observation. Receipt files do not automatically change the flake's
unknown evidence view. Call `lib/mkToolchainCapabilities.nix` with matching receipts
under `evidence.<compilerKey>.behavioral` and `.cache` to inspect a supplied observation.
Alternatively call `lib.<system>.toolchainCapabilitiesWithEvidence` with the same
receipt map to use this flake's exact tools and context. Default evaluation fetches
no external evidence.

`toolchain-evidence.py cache` accepts the same capability/compiler selection plus
`--worker-identity`, `--receipt-location` and `--out`. It requires initially absent
bundle/HLS outputs, disables local builds, uses the declared cache, and records
final Nix metadata. A warm worker fails that precondition. An optional `--store`
selects an independent empty store without clearing existing outputs. Actual native
smoke receipts for both systems are retained under
[the immutable smoke batch](docs/evidence/toolchain-smoke/0d18148/manifest.json);
Linux ran under Apple amd64 translation with the documented guest limits.
Four separate independent-store cache receipts and both-system disabled-builder
cache-miss negatives also pass for that exact revision. A later
[hosted batch](docs/evidence/toolchain-smoke/2193360-hosted/manifest.json) at
`21933607e80ec4660a28a125a6f4c0707e358caf` passes all required cells on native
Apple Silicon and x86 Linux, then retrieves initially absent outputs on separate
workers after publication. Actual missing-HLS and forged-identity receipts are
rejected. The collector
requires custom bundle/HLS metadata from Shinzui and retrieves the closure using
Shinzui plus the explicit standard NixOS upstream, with local and remote builders
disabled. It records both sources and uses local validity checks before and after
retrieval. Controlled Python tests alone establish neither execution nor retrieval. See
[the probe policy](docs/adr/2-test-toolchain-behavior-before-publishing-support-evidence.md).

Toolchains are cached on **Cachix** (`shinzui.cachix.org`). CI
(`.github/workflows/build.yml`) builds every toolchain on `aarch64-darwin` and `x86_64-linux`
and pushes the results, so consumers **download** prebuilt binaries — notably the `ghc9124`
HLS, which otherwise builds from source (~hours). The win is concrete: with the cache warm, the
macOS CI build dropped from **2h16m to ~9m**.

`flake.nix` advertises the cache via `nixConfig`, but Nix only honors a flake's `nixConfig`
for users who already trust it. For a reliable pull on any machine, configure the cache once.
The easiest way:

```bash
cachix use shinzui
```

Or add these two lines to `~/.config/nix/nix.conf` (or `/etc/nix/nix.conf`) by hand:

```text
extra-substituters = https://shinzui.cachix.org
extra-trusted-public-keys = shinzui.cachix.org-1:QEmAoJrA9WwLP0uxfDgktLi2BRrcvQQWdz8NzcMg4/E=
```

To confirm a toolchain is fetched rather than built, dry-run a build on a machine that does not
already have it in its store:

```bash
nix build .#toolchain-ghc9124 --dry-run
# Expect a "these paths will be fetched" section listing HLS/ghc, and no large
# "these derivations will be built" list.
```

## Keeping consumers in lockstep

Each consumer has its own `flake.lock`. They share one toolchain derivation (and therefore the
binary cache) only while they all pin the **same** `haskell-nix-dev` revision — `nixpkgs`
follows it, so the pin decides the GHC/cabal/HLS builds. Update one project alone and it drifts
off the shared cache until the rest catch up.

Because consumers pin by rev *in `flake.nix`*, moving one means rewriting that URL and
re-locking — not `nix flake update`, which by design cannot move a rev-pinned input.

`scripts/update-haskell-toolchain.sh` does exactly that for every consumer flake under a
workspace in lockstep, and verifies they end up on one rev. It scans for `flake.nix` files
that reference this base flake, is **dry-run by default**, and never commits.

```bash
just check-toolchain                 # report each consumer's pinned rev (no writes)
just update-toolchain                # bump all consumers to the latest rev, in lockstep
just update-toolchain-rev <rev>      # pin all consumers to a specific rev
just update-toolchain-root <dir>     # scan a different workspace root

# or call the script directly:
./scripts/update-haskell-toolchain.sh [--root DIR] [--rev REV] [--apply]
```

After an update, review and commit each repo's `flake.nix` **and** `flake.lock` yourself.

Consumers generated by the `nix-haskell-flake` seihou module are a special case: their
`flake.nix` is seihou-managed, and the canonical rev ships in the module template. Move
those by releasing a new module version and running `seihou run nix-haskell-flake`, not by
editing the generated file — see that module's README.

The capability migration's executed policy evidence is retained in
`docs/evidence/toolchain-capability-migration.json` and
`docs/evidence/toolchain-capability-linux.json`. All 25 fixtures pass on Apple
Silicon and in the user-selected amd64 Apple Linux guest. The Linux receipt records
Apple translation and guest sandbox/syscall-filter limits. Unchanged tool/bundle
identities and successful policy fixtures do not establish GHC/Cabal/Setup/HLS
smoke behavior or fresh-worker cache retrieval; those observations remain unknown.


## Project shells using a caller's package scope

`lib.<system>.mkProjectShell` is an additive helper for a project-owned Haskell
scope. It infers the declared compiler cell from the scope's actual compiler and
keeps the existing Cabal/HLS components. The generic API is coordinated by
`mori://shinzui/haskell-nix/plans/20-build-project-development-shells-from-retained-runtime-package-sets`;
the toolchain has no reverse input on that channel.

```nix
let
  hs = pkgs.haskell.packages.ghc9124.override {
    overrides = final: _: {
      my-application = final.callCabal2nix "my-application" ./my-application { };
    };
  };
in inputs.haskell-nix-dev.lib.${system}.mkProjectShell {
  inherit pkgs;
  haskellPackages = hs;
  packages = selected: [ selected.my-application ];
  extraNativeBuildInputs = [ pkgs.jq ];
  extraBuildInputs = [ pkgs.zlib ];
  inputsFrom = [ (pkgs.mkShell { shellHook = "echo inherited-tools"; }) ];
  shellHook = "echo project-ready";
}
```

The helper uses `shellFor`'s compiler wrapper, forwards scoped compiler/locale
variables and preserves inherited dependency classes and hooks. `withHls` defaults
to the selected cell's availability; explicit unavailable HLS is an error. It rejects
empty or foreign package selections, mismatching native inputs, and extra/inherited
bare or wrapped compilers. Match the pinned package-set version and operative
compiler/native tool identities; equivalent source path aliases are accepted.
The existing `mkDevShell` interface and its unavailable-HLS behavior are unchanged.

HLS remains the independent shipped component when project dependencies change.
Identity checks do not establish an HLS editor session. The channel's retained
runtime wrapper adds complete selection/ownership guards and diagnostic identities;
its decision is recorded at `mori://shinzui/haskell-nix`, project-relative
`docs/adr/9-build-project-shells-from-the-checked-retained-scope.md` (artifact-level URI pending).

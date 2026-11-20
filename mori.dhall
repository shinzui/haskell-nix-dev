let Schema =
      https://raw.githubusercontent.com/shinzui/mori-schema/94bc56785e632a3b7a3f260d66dfea9570e1bef3/package.dhall
        sha256:98c63c91aa308963b92bcdd08132be1965795a13ea03e25e6638775ecaf1bdc7

in  Schema.Project::{
    , project = Schema.ProjectIdentity::{
      , name = "haskell-nix-dev"
      , namespace = "shinzui"
      , type = Schema.PackageType.Library
      , language = Schema.Language.Nix
      , lifecycle = Schema.Lifecycle.Active
      , description = Some
          "Reusable multi-version GHC/HLS/cabal toolchains for Haskell projects, packaged as a Nix flake"
      , domains = [ "Build", "Haskell", "Nix" ]
      }
    , repos =
      [ Schema.Repo::{
        , name = "haskell-nix-dev"
        , github = Some "shinzui/haskell-nix-dev"
        }
      ]
    , okfBundles =
      [ Schema.OkfBundle::{
        , name = "adrs"
        , path = "docs/adr"
        , profile = Some "docs/adr/profile.dhall"
        , okfVersion = "0.2"
        , description = Some "Durable architecture decisions"
        }
      ]
    }

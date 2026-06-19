let Schema =
      https://raw.githubusercontent.com/shinzui/mori-schema/06588f0a31e97784398f1260bc88321684219908/package.dhall
        sha256:4f9f90bd930eb8d27e8bce70e504d7d366bc302d58a139c9b6874b8c51c952e4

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
    }

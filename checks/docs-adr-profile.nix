{ pkgs }:

# Type-checks the installed OKF architecture-decision profile descriptor so a
# corrupted or hand-forked docs/adr/profile.dhall fails `nix flake check`.
#
# This only proves the descriptor is well-typed Dhall. It does not enforce the
# profile against docs/adr/*.md — that strict gate requires the `okf` CLI and
# is documented in README.md as a contributor check:
#
#   okf validate docs/adr --profile docs/adr/profile.dhall \
#     --profile-enforce --log-enforce
pkgs.runCommand "docs-adr-profile"
  { nativeBuildInputs = [ pkgs.dhall ]; }
  ''
    dhall type --file ${../docs/adr/profile.dhall} > /dev/null
    touch "$out"
  ''

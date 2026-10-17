let
  cell = hlsAvailable: ciRequired: {
    available = true;
    inherit hlsAvailable ciRequired;
    hlsUnavailableReason = if hlsAvailable then null else
    "The pinned dependency set does not provide the shipped GHC 9.14 HLS build.";
  };
  system = ciRequired: {
    compilers = {
      ghc9124 = cell true ciRequired;
      ghc9141 = cell false ciRequired;
    };
  };
in
{
  schemaVersion = 1;
  defaultGhc = "ghc9124";
  compilers = {
    ghc9124.expectedVersion = "9.12.4";
    ghc9141.expectedVersion = "9.14.1";
  };
  systems = {
    aarch64-darwin = system true;
    x86_64-linux = system true;
    aarch64-linux = system false;
  };
}

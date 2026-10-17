{
  description = "Legacy per-system toolchain consumer contract";
  inputs.toolchain.url = "github:shinzui/haskell-nix-dev";
  outputs = { toolchain, ... }: {
    lib = {
      compilerNames = builtins.attrNames toolchain.lib.aarch64-darwin.ghcVersions;
      defaultGhc = toolchain.lib.aarch64-darwin.defaultGhc;
    };
    devShells.aarch64-darwin.default = toolchain.lib.aarch64-darwin.mkDevShell {
      withHls = false;
      shellHook = "echo legacy-consumer";
      extraNativeBuildInputs = [ ];
    };
  };
}

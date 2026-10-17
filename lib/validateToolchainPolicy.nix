{ lib }:
policy:
let
  require = condition: message: value:
    assert lib.assertMsg condition "toolchainPolicy.${message}"; value;
  text = value: builtins.isString value && value != "";
  compilerNames = builtins.attrNames policy.compilers;
  validateCompiler = name: compiler:
    require (builtins.isAttrs compiler && text (compiler.expectedVersion or null))
      "compilers.${name}.expectedVersion must be a nonempty string"
      (require
        (builtins.match "[0-9]+\\.[0-9]+\\.[0-9]+" compiler.expectedVersion != null
          && name == "ghc${lib.replaceStrings [ "." ] [ "" ] compiler.expectedVersion}")
        "compilers.${name} must match its expected version"
        compiler);
  validateCell = system: name: cell:
    let path = "systems.${system}.compilers.${name}";
    in
    require
      (builtins.isAttrs cell
        && builtins.all (field: builtins.isBool (cell.${field} or null))
        [ "available" "hlsAvailable" "ciRequired" ])
      "${path} requires boolean available, hlsAvailable and ciRequired"
      (require (!(cell.hlsAvailable || cell.ciRequired) || cell.available)
        "${path} cannot require CI or HLS when unavailable"
        (require
          (if cell.hlsAvailable then (cell.hlsUnavailableReason or null) == null
          else text (cell.hlsUnavailableReason or null))
          "${path}.hlsUnavailableReason must explain unavailable HLS and be null otherwise"
          cell));
  validateSystem = system: value:
    require (builtins.match "(x86_64|aarch64)-(linux|darwin)" system != null)
      "systems.${system} is not a recognized platform key"
      (require
        (builtins.isAttrs value && builtins.isAttrs (value.compilers or null)
          && builtins.attrNames value.compilers == compilerNames)
        "systems.${system}.compilers must contain exactly the declared compiler cells"
        (
          let cells = lib.mapAttrs (validateCell system) value.compilers;
          in require cells.${policy.defaultGhc}.available
            "systems.${system} must provide the default compiler"
            (value // { compilers = cells; })
        ));
  validated = policy // {
    compilers = lib.mapAttrs validateCompiler policy.compilers;
    systems = lib.mapAttrs validateSystem policy.systems;
  };
in
require (builtins.isAttrs policy && (policy.schemaVersion or null) == 1)
  "schemaVersion must be 1"
  (require (builtins.isAttrs (policy.compilers or null) && policy.compilers != { })
    "compilers must be a nonempty attribute set"
    (require (text (policy.defaultGhc or null) && builtins.hasAttr policy.defaultGhc policy.compilers)
      "defaultGhc must name a declared compiler"
      (require (builtins.isAttrs (policy.systems or null) && policy.systems != { })
        "systems must be a nonempty attribute set"
        (builtins.deepSeq validated validated))))

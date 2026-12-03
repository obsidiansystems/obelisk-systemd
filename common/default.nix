{ lib, ... }:
{ options = {
    obelisk = lib.mkOption {
      type = lib.types.package;
      description = "The Obelisk 2 serverExe deployment directory containing the backend executable and assets. Select a driver and frontend target, such as haskell-nix.serverExe.wasm.";
      example = "(import /path/to/obeliskapp {}).haskell-nix.serverExe.wasm";
    };
    configSource = lib.mkOption {
      type = lib.types.str;
      example = "/path/to/obelisk-app/config";
      description = ''
        The path to the authoritative runtime configuration folder, including backend secrets. Configs are linked from this folder every time the configuration is rebuilt. See <link xlink:href="https://github.com/obsidiansystems/obelisk/tree/v2.0.0.0/skeleton/config"> for more information.
      '';
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 8000;
      example = 8000;
      description = "The port this service should listen on.";
    };
  };
}

{ config, lib, ... }:
with lib;
let 
  cfg = config;
  obs = cfg.obelisks;
  obeliskSubmodule = import ../common { inherit lib; };
in
{ options.obelisks = lib.mkOption {
    type = lib.types.attrsOf (lib.types.submodule obeliskSubmodule);
    default = {};
    example = lib.literalExpression ''
      obelisks."myapp" = {
        obelisk = (import /path/to/myapp {}).haskell-nix.serverExe.wasm;
        configSource = "/path/to/config";
        port = 8000;
      };
    '';
    description = "An attrset of obelisk applications to run as user systemd services.";
  };

  # Configure user systemd services for each obelisk
  config.systemd.user.services = lib.mapAttrs (k: v: {
    Unit.Description = "${k} obelisk application";
    Service.Type = "simple";
    Service.Restart = "always";
    Service.ExecStart = "%E/${k}/backend --port=${builtins.toString v.port}";
    Service.KillMode = "control-group";
    Service.WorkingDirectory = "%E/${k}";
    Install.WantedBy = [ "default.target" ];
  }) obs;


  # "Deploy" the application executables and create folders in $XDG_CONFIG_HOME
  # for the obelisks. This is where config files, symlinks to executables, and
  # symlinks to static assets, will be stored.
  config.home.activation = lib.mapAttrs'
    (k: v: {
      name = "obelisk-activation-${k}";
      value = config.lib.dag.entryAfter ["writeBoundary"] ''
        configHome=''${XDG_CONFIG_HOME:-$HOME/.config}
        mkdir -p "$configHome/${k}"
        for asset in ${v.obelisk}/*; do
          if [ "''${asset##*/}" != config ]; then
            ln -sfr "$asset" "$configHome/${k}/"
          fi
        done
        ln -sfrn ${v.configSource} "$configHome/${k}/config"
      '';
    }) obs;
}

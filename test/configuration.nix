{ config, lib, pkgs, ... }:
let
  inherit (import ./nix-thunk {}) thunkSource;
  skeleton = import (thunkSource ./obelisk + "/skeleton") {};
in
{
  imports = [
    (import ../. { inherit config lib pkgs; }).system
    (import (thunkSource ./home-manager + "/nixos"))
  ];
  obelisks."skeleton" = {
    obelisk = skeleton.haskell-nix.serverExe.wasm;
    configSource = "${./config}";
    port = 8000;
    enableNginxReverseProxy = true;
    enableHttps = false;
    virtualHostName = "skeleton.localhost";
    acmeCertAdminEmail = "admin@example.com";
  };

  users.users.testuser.isNormalUser = true;
  home-manager.users.testuser = { config, lib, ... }: {
    imports = [
      (import ../. { inherit config lib; }).user
    ];
    home.stateVersion = "21.11";
    obelisks."skeleton-user" = {
      obelisk = skeleton.haskell-nix.serverExe.wasm;
      configSource = "${./config}";
      port = 8001;
    };
  };

  users.extraUsers.root.initialPassword = "asdf";
}

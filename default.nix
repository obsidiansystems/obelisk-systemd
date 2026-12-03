{ config, lib, pkgs ? null, ... }:
{ user = import ./user { inherit config lib; };
  system = import ./system { inherit config lib pkgs; };
}

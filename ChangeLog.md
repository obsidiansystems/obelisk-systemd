# Release history of obelisk-systemd

## v0.3.0.0

* Require Obelisk 2 `serverExe` deployment bundles and test against Obelisk v2.0.0.0
* Keep bundled public config separate from authoritative runtime `configSource`
* Fix home-manager activation when `XDG_CONFIG_HOME` is unset and create application config directories
* Use systemd's `%E` configuration-directory specifier for user services
* Add VM integration coverage for both NixOS and home-manager services on release 26.05
* Change the default backend port to 8000 to match Obelisk 2

## v0.2.1.0

* Change systemd [KillMode](https://www.freedesktop.org/software/systemd/man/systemd.kill.html#KillMode=) to "control-group" so that child processes are terminated when the unit is stopped or restarted

## v0.2.0.1

* Add module docs
* Add test to verify that configs could be read

## v0.2.0.0

* Keep configs out of the nix store
* system: Make username and home directory configurable
* system: default to nginx and https off

## v0.1.0.0

* Provide a user-level systemd service via home-manager.
* Provide a system-level systemd service via NixOS.


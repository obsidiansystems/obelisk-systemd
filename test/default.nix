let inherit (import ./nix-thunk {}) thunkSource;
in
import (thunkSource ./nixpkgs + "/nixos/tests/make-test-python.nix") ({ pkgs, ... } :
{ name = "obelisk-systemd";
  nodes.machine = {
    imports = [
      ./configuration.nix
    ];
  };
  testScript = ''
    start_all()
    machine.wait_for_unit("default.target")
    machine.wait_for_unit("skeleton")
    machine.wait_for_open_port(8000)
    machine.execute('logger -t TEST "#1 Verifying that server is running..."')
    machine.execute('logger -t TEST $(systemctl status skeleton.service)')
    machine.succeed("curl localhost:8000 | grep \"Welcome to Obelisk\"")
    machine.succeed("grep \"This string comes from config/common/example\" /var/lib/skeleton/config/common/example")
    machine.execute('logger -t TEST "#1 Verified!"')

    machine.wait_for_unit("home-manager-testuser")
    machine.succeed("loginctl enable-linger testuser")
    machine.wait_for_open_port(8001)
    machine.succeed("su - testuser -c 'XDG_RUNTIME_DIR=/run/user/$(id -u) systemctl --user is-active skeleton-user'")
    machine.succeed("curl localhost:8001 | grep \"Welcome to Obelisk\"")
    machine.succeed("grep \"This string comes from config/common/example\" /home/testuser/.config/skeleton-user/config/common/example")
    machine.execute('logger -t TEST "#2 Home-manager user service verified!"')
  '';
})

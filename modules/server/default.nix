{ config, pkgs, lib, ... }:

{
  imports = [
    ./claude
    ./containers
    ./backup.nix
    ./browser.nix
    ./database.nix
    ./tailscale.nix
    ./updates.nix
  ];

  age.secrets = {
    beszel-key.file   = ../../secrets/beszel-key.age;
    beszel-token.file = ../../secrets/beszel-token.age;
  };

  # Container runtime
  virtualisation.podman = {
    enable = true;
    dockerCompat = true;
    defaultNetwork.settings.dns_enabled = true;
  };
  virtualisation.oci-containers.backend = "podman";

  documentation.doc.enable = false;   # Python's manual does not build

  # Only SSH is open to the home network (services.openssh opens it). Everything
  # else listens on 127.0.0.1 and is reached over Tailscale, see tailscale.nix.
  # A container port published on 0.0.0.0 skips this firewall, so always publish
  # as "127.0.0.1:port:port".
  networking.firewall.enable = true;

  # Local DNS, so Claude can look names up without reaching the home network.
  services.resolved.enable = true;

  # A laptop that stays on with its lid shut
  services.logind.settings.Login.HandleLidSwitch = "ignore";
  systemd.targets = lib.genAttrs [ "sleep" "suspend" "hibernate" "hybrid-sleep" ] (_: { enable = false; });
}

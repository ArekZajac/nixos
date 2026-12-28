# Keeps the server patched without anyone pushing to the repo.
{ config, pkgs, lib, ... }:

let
  containers = map (n: "podman-${n}.service") (lib.attrNames config.virtualisation.oci-containers.containers);
in
{
  # The lock file only moves when something is pushed, so each night takes the
  # newest NixOS 26.11 and Claude Code over it. The repo is what this trusts:
  # whoever can push to it is root here.
  system.autoUpgrade = {
    enable = true;
    flake = "github:ArekZajac/nixos/live#server";
    flags = [
      "--override-input" "nixpkgs-server" "github:NixOS/nixpkgs/nixos-26.11"
      "--override-input" "nixpkgs-unstable" "github:NixOS/nixpkgs/nixos-unstable"
      "--no-write-lock-file"
    ];
    operation = "switch";
    dates = "04:00";
    # A new kernel only counts after a restart. This one waits a minute first.
    allowReboot = true;
    rebootWindow = { lower = "03:55"; upper = "06:00"; };
  };

  # Containers have pull = "newer", which is only checked when they start.
  systemd.services.refresh-containers = {
    description = "Restart containers on their newest images";
    after = [ "nixos-upgrade.service" ];
    startAt = "Sun 06:30";
    serviceConfig.Type = "oneshot";
    script = ''
      for unit in ${toString containers}; do
        ${pkgs.systemd}/bin/systemctl restart "$unit" || echo "$unit did not come back"
      done
      ${config.virtualisation.podman.package}/bin/podman image prune -f
    '';
  };

  # A failed upgrade goes to Claude like any other event.
  systemd.services.nixos-upgrade.onFailure = [ "report-upgrade-failed.service" ];
  systemd.services.report-upgrade-failed = {
    serviceConfig.Type = "oneshot";
    script = ''
      new=$(${pkgs.coreutils}/bin/mktemp /var/lib/claude-jobs/.upgrade.XXXXXX)
      ${pkgs.systemd}/bin/journalctl -u nixos-upgrade.service -n 80 --no-pager -o cat \
        | ${pkgs.jq}/bin/jq -Rs '{job: "upgrade-failed", event: {log: .}}' > "$new"
      ${pkgs.coreutils}/bin/chmod 644 "$new"
      ${pkgs.coreutils}/bin/mv "$new" "/var/lib/claude-jobs/inbox/upgrade-$(${pkgs.coreutils}/bin/date +%s).json"
    '';
  };
}

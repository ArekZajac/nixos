# Private access from his own devices. Nothing here is on the public internet.
{ config, pkgs, lib, ... }:

let
  ts = "${config.services.tailscale.package}/bin/tailscale";
  # https://server.<tailnet>.ts.net:<port>
  ports = {
    beszel = 8090;
    n8n = 5678;
    uptime-kuma = 3001;
    kan = 3002;
    changedetection = 5000;
    browser = 6080;
    chats = 3180;   # what each chat is doing, for the Mac's menu bar
  };
  # Claude's test copies of apps: listen on 127.0.0.1 with one of these ports.
  testPorts = lib.range 3170 3177;
in
{
  services.tailscale = {
    enable = true;
    openFirewall = true;
  };

  systemd.services.tailscale-serve-local = {
    description = "Share the local web pages on the tailnet";
    after = [ "tailscaled.service" "network-online.target" ];
    wants = [ "network-online.target" ];
    requires = [ "tailscaled.service" ];
    wantedBy = [ "multi-user.target" ];
    # Skipped until the server is signed in to Tailscale.
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecCondition = "${pkgs.writeShellScript "tailscale-signed-in" ''
        for _ in 1 2 3 4 5 6; do ${ts} status >/dev/null 2>&1 && exit 0; sleep 5; done
        exit 1
      ''}";
      TimeoutStartSec = 90;
    };
    script = ''
      ${ts} serve reset
      ${lib.concatMapStringsSep "\n" (p: "${ts} serve --bg --https=${toString p} http://127.0.0.1:${toString p}")
        (lib.attrValues ports ++ testPorts)}
    '';
  };
}

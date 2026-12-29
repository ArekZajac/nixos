# A real Chrome on a screen of its own, for sites that need one.
#
# Claude drives it through Playwright on port 9222. The same screen is a web page
# on port 6080 over Tailscale, so a CAPTCHA or a sign-in can be done by hand from
# a phone. It has its own user and profile. Sign it in to as little as possible:
# whatever it is signed in to, Claude can use.
{ config, pkgs, lib, ... }:

let
  home = "/var/lib/browser";
  display = ":9";
  common = {
    User = "browser";
    Group = "browser";
    Restart = "always";
    RestartSec = 5;
    Slice = "claude.slice";   # same limits and network rules as Claude
    ProtectSystem = "strict";
    ProtectHome = true;
    ReadWritePaths = [ home ];
    # A /tmp shared by these services only: the screen's socket lives there.
    BindPaths = [ "${home}/tmp:/tmp" ];
    NoNewPrivileges = true;
  };
in
{
  nixpkgs.config.allowUnfree = true;

  users.users.browser = { isSystemUser = true; group = "browser"; inherit home; createHome = true; };
  users.groups.browser = { };
  # Emptied at boot only ("!"). "D" emptied it at every rebuild, which took away the
  # sockets these services keep there and left the screen's web page dead.
  systemd.tmpfiles.rules = [
    "d ${home}/tmp 0700 browser browser -"
    "R! ${home}/tmp/* - - - - -"
    "R! ${home}/tmp/.X* - - - - -"
  ];

  fonts.packages = [ pkgs.dejavu_fonts pkgs.liberation_ttf pkgs.noto-fonts-color-emoji ];

  environment.etc."opt/chrome/policies/managed/server.json".text = builtins.toJSON {
    PasswordManagerEnabled = false;
    SyncDisabled = true;
    BrowserSignin = 0;
    AutofillCreditCardEnabled = false;
    BackgroundModeEnabled = false;
    MetricsReportingEnabled = false;
  };

  systemd.services = {
    browser-screen = {
      description = "Screen for Claude's browser";
      wantedBy = [ "multi-user.target" ];
      serviceConfig = common // {
        ExecStart = "${pkgs.tigervnc}/bin/Xvnc ${display} -geometry 1366x900 -depth 24 -localhost=1 -rfbport 5909 -SecurityTypes None -AlwaysShared";
      };
    };

    browser-windows = {
      description = "Window manager for Claude's browser";
      wantedBy = [ "multi-user.target" ];
      after = [ "browser-screen.service" ];
      bindsTo = [ "browser-screen.service" ];
      environment = { DISPLAY = display; HOME = home; };
      serviceConfig = common // { ExecStart = "${pkgs.openbox}/bin/openbox"; };
    };

    browser = {
      description = "Claude's browser";
      wantedBy = [ "multi-user.target" ];
      after = [ "browser-screen.service" "browser-windows.service" "network-online.target" ];
      wants = [ "network-online.target" ];
      bindsTo = [ "browser-screen.service" ];
      environment = { DISPLAY = display; HOME = home; };
      # A lock left by a power cut would stop Chrome opening its profile.
      preStart = "rm -f ${home}/profile/Singleton*";
      serviceConfig = common // {
        ExecStart = lib.concatStringsSep " " [
          "${pkgs.google-chrome}/bin/google-chrome-stable"
          "--user-data-dir=${home}/profile"
          "--remote-debugging-port=9222"
          "--no-first-run --no-default-browser-check --password-store=basic"
          "--disable-gpu --start-maximized about:blank"
        ];
      };
    };

    browser-view = {
      description = "Web page showing Claude's browser";
      wantedBy = [ "multi-user.target" ];
      after = [ "browser-screen.service" ];
      serviceConfig = common // {
        ExecStart = "${pkgs.python3Packages.websockify}/bin/websockify --web ${pkgs.novnc}/share/webapps/novnc 127.0.0.1:6080 127.0.0.1:5909";
      };
    };
  };
}

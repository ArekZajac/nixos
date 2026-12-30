# Jobs that run with nobody watching.
#
# n8n asks for one by writing /var/lib/claude-jobs/inbox/<anything>.json:
#   { "job": "site-down", "event": { ...whatever the monitor sent... } }
# It can only name a job from the list below, never supply instructions: the
# event is handed over as data. A job looks into things and writes a report. It
# cannot deploy, send, spend or change a repo.
#
# The report goes to n8n's webhook "claude-report", which passes it on to him.
{ config, pkgs, lib, claudeServer, ... }:

let
  inherit (claudeServer) home claude tools confined;
  spool = "/var/lib/claude-jobs";

  appRepos = [ "${home}/projects/stock-manager" "${home}/projects/jg-website" ];

  # evidence: evidence.py looks at the site, Fly and the logs first, and the job is
  # given what it found. The Fly tokens can deploy, so Claude itself has no way to use
  # them here: that script runs fixed commands that only look.
  # A job that handles text from outside pages gets no vault, no web and no tools,
  # so nothing written on a page can make it leak or change anything.
  jobs = {
    site-down = {
      prompt = ./jobs/site-down.md;
      cwd = "${home}/projects/vault";
      tools = "Read,Grep,Glob";
      allow = "Read Grep Glob";
      evidence = true;
      dirs = appRepos;
    };
    backup-failed = {
      prompt = ./jobs/backup-failed.md;
      cwd = "${home}/projects/vault";
      tools = "Read,Grep,Glob";
      allow = "Read Grep Glob";
      evidence = true;
      dirs = appRepos;
    };
    page-changed = {
      prompt = ./jobs/page-changed.md;
      cwd = "${home}/empty";
      tools = "";
      allow = "";
    };
    upgrade-failed = {
      prompt = ./jobs/upgrade-failed.md;
      cwd = "${home}/empty";
      tools = "";
      allow = "";
    };
  };

  runner = pkgs.writers.writePython3Bin "claude-jobs" { flakeIgnore = [ "E501" "W503" ]; }
    (builtins.readFile ./jobs.py);
  evidence = pkgs.writers.writePython3Bin "claude-evidence" { flakeIgnore = [ "E501" "W503" ]; }
    (builtins.readFile ./evidence.py);
  jobsFile = pkgs.writeText "claude-jobs.json" (builtins.toJSON (lib.mapAttrs (_: j: j // { prompt = "${j.prompt}"; }) jobs));
in
{
  systemd.tmpfiles.rules = [
    "d ${spool} 0755 root root -"
    "d ${spool}/inbox 2770 1000 claude -"
    "d ${spool}/reports 2750 claude claude 90d"
    "d ${spool}/outbox 2750 claude claude -"
    "d ${home}/empty 0500 claude claude -"
  ];

  systemd.paths.claude-jobs = {
    wantedBy = [ "multi-user.target" ];
    pathConfig.DirectoryNotEmpty = "${spool}/inbox";
    unitConfig.ConditionPathExists = "${home}/.ready";
  };
  systemd.services.claude-jobs = {
    description = "Run the jobs waiting for Claude";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    path = tools;
    environment = {
      HOME = home;
      DISABLE_AUTOUPDATER = "1";
      CLAUDE_JOBS = jobsFile;
      CLAUDE_SPOOL = spool;
      CLAUDE_EVIDENCE = lib.getExe evidence;
    };
    startLimitIntervalSec = 0;
    serviceConfig = confined // {
      Type = "oneshot";
      ExecStart = lib.getExe runner;
      ReadWritePaths = [ home spool ];
      TimeoutStartSec = "2h";
    };
  };

  # Separate, because Claude's own services cannot reach a container.
  systemd.paths.claude-reports = {
    wantedBy = [ "multi-user.target" ];
    pathConfig.DirectoryNotEmpty = "${spool}/outbox";
  };
  systemd.services.claude-reports = {
    description = "Hand Claude's reports to n8n";
    startLimitIntervalSec = 0;
    serviceConfig = {
      Type = "oneshot";
      User = "claude";
      ProtectSystem = "strict";
      ReadWritePaths = [ spool ];
      NoNewPrivileges = true;
      IPAddressAllow = [ "localhost" "10.88.0.0/16" ];
      IPAddressDeny = "any";
    };
    script = ''
      for f in ${spool}/outbox/*.json; do
        [ -e "$f" ] || continue
        ${pkgs.curl}/bin/curl -fsS -m 20 -H 'Content-Type: application/json' --data-binary "@$f" \
          http://127.0.0.1:5678/webhook/claude-report && ${pkgs.coreutils}/bin/rm -- "$f" || missed=1
      done
      # n8n is down or has no such webhook yet: wait, and the path unit tries again.
      [ -z "''${missed:-}" ] || ${pkgs.coreutils}/bin/sleep 60
    '';
  };
}

# A nightly encrypted backup of what git does not hold, to his Google Drive.
#
# NixOS itself comes back from this repo, and the vault and apps from GitHub.
# This covers the rest: the containers' data, the "facts" and "kan" databases,
# Claude's chats and sandbox, and the server's own keys, which the .age secrets and Secure
# Boot depend on. Claude's sign-ins are left out: signing in again is easy.
#
# First-time setup, from the Mac, so the Google sign-in can open there:
#   ssh -t -L 53682:127.0.0.1:53682 192.168.0.170 sudo backup-setup
{ pkgs, lib, ... }:

let
  dir = "/var/lib/backup";
  apps = [ "n8n" "uptime-kuma" "changedetection" "beszel" ];   # container and /var/lib folder

  # The apps are stopped only while their files are copied, a few seconds, since
  # a database copied while it is being written can be broken. They come back
  # whatever happens here.
  collect = pkgs.writeShellApplication {
    name = "backup-collect";
    runtimeInputs = with pkgs; [ coreutils rsync systemd ];
    text = ''
      units=(${lib.concatMapStringsSep " " (a: "podman-${a}.service") apps})
      systemctl start postgresqlBackup-facts.service postgresqlBackup-kan.service
      mkdir -p ${dir}/data/keys
      trap 'systemctl start "''${units[@]}"' EXIT
      systemctl stop "''${units[@]}"
      for a in ${toString apps}; do
        rsync -a --delete "/var/lib/$a/" "${dir}/data/$a/"
      done
      systemctl start "''${units[@]}"
      claude=/var/lib/claude
      for d in .claude/projects projects/sandbox; do
        [ -d "$claude/$d" ] || continue
        mkdir -p "${dir}/data/claude/$d"
        # 24 is a file that went away while copying, which is normal in a live chat.
        rsync -a --delete --exclude=node_modules --exclude=target --exclude=.venv \
          "$claude/$d/" "${dir}/data/claude/$d/" || [ $? = 24 ]
      done
      rsync -a --delete /var/backup/postgresql/ ${dir}/data/postgresql/
      rsync -a --delete /var/lib/sbctl/ ${dir}/data/keys/sbctl/
      rsync -a --delete --include='ssh_host_*' --exclude='*' /etc/ssh/ ${dir}/data/keys/ssh/
    '';
  };

  setup = pkgs.writeShellApplication {
    name = "backup-setup";
    runtimeInputs = with pkgs; [ coreutils gnused rclone systemd ];
    text = ''
      [ "$(id -u)" = 0 ] || { echo "Run it with sudo."; exit 1; }
      umask 077
      mkdir -p ${dir}
      if [ ! -s ${dir}/password ]; then
        head -c 64 /dev/urandom | base64 -w0 | tr -cd 'A-Za-z0-9' | head -c 32 > ${dir}/password
      fi
      echo "The backup password. Save it in your password manager now: without it the backups cannot be opened."
      echo
      echo "    $(cat ${dir}/password)"
      echo
      read -rp "Press Enter once it is saved. "
      clean() { sed 's/\x1b\[20[01]~//g' | tr -cd 'A-Za-z0-9._-'; }
      read -rp "Google client ID: " id;          id=$(echo "$id" | clean)
      read -rsp "Google client secret: " secret; secret=$(echo "$secret" | clean); echo
      [ -n "$id" ] && [ -n "$secret" ] || { echo "Both are needed."; exit 1; }
      echo "Open the link below on this Mac and approve it."
      # drive.file: it can only see files it made itself, not the rest of his Drive.
      rm -f ${dir}/rclone.new
      RCLONE_CONFIG=${dir}/rclone.new rclone config create gdrive drive \
        client_id="$id" client_secret="$secret" scope=drive.file config_is_local=true >/dev/null
      RCLONE_CONFIG=${dir}/rclone.new rclone about gdrive: || { echo "Google Drive did not answer."; exit 1; }
      mv ${dir}/rclone.new ${dir}/rclone.conf
      echo "Making the first backup."
      systemctl start restic-backups-drive.service || { journalctl -u restic-backups-drive.service -n 20 --no-pager -o cat; exit 1; }
      restic-drive snapshots
    '';
  };
in
{
  environment.systemPackages = [ setup ];

  services.restic.backups.drive = {
    repository = "rclone:gdrive:server-backup";
    passwordFile = "${dir}/password";
    rcloneConfigFile = "${dir}/rclone.conf";
    initialize = true;
    paths = [ "${dir}/data" ];
    backupPrepareCommand = lib.getExe collect;
    extraBackupArgs = [ "--host server" "--retry-lock 10m" ];
    pruneOpts = [ "--keep-daily 7" "--keep-weekly 4" "--keep-monthly 6" ];
    runCheck = true;
    # Before the 04:00 upgrade.
    timerConfig = { OnCalendar = "03:00"; Persistent = true; };
  };

  systemd.services.restic-backups-drive = {
    unitConfig.ConditionPathExists = "${dir}/rclone.conf";
    onFailure = [ "report-server-backup-failed.service" ];
  };

  # Straight to Telegram: there is nothing here for Claude to look into.
  systemd.services.report-server-backup-failed = {
    serviceConfig.Type = "oneshot";
    path = with pkgs; [ coreutils jq systemd ];
    script = ''
      new=$(mktemp /var/lib/claude-jobs/.backup.XXXXXX)
      journalctl -u restic-backups-drive.service -n 6 --no-pager -o cat | tail -c 1200 \
        | jq -Rs '{job: "The server backup failed", status: "done", report: ("Last night'"'"'s backup to Google Drive did not finish. The last lines of its log:\n\n" + .)}' > "$new"
      chown claude:claude "$new"
      mv "$new" "/var/lib/claude-jobs/outbox/backup-$(date +%s).json"
    '';
  };

  systemd.tmpfiles.rules = [ "d ${dir} 0700 root root -" ];
}

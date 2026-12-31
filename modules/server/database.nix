# One Postgres for three things: data that builds up over time and does not suit
# the vault, Kan's boards, and throwaway databases for test copies of apps.
#
# There are no passwords: a program signs in as the system user it runs as, over
# the socket in /run/postgresql, and nothing listens on the network.
{ config, pkgs, ... }:

{
  services.postgresql = {
    enable = true;
    package = pkgs.postgresql_17;
    enableTCPIP = false;
    settings.listen_addresses = pkgs.lib.mkForce "";
    ensureDatabases = [ "claude" "facts" "kan" ];
    ensureUsers = [
      { name = "claude"; ensureDBOwnership = true; ensureClauses.createdb = true; }
      { name = "n8n"; }
      { name = "kan"; ensureDBOwnership = true; }
    ];
    # n8n's and Kan's containers run as user 1000, which is arek on this machine.
    identMap = ''
      n8n arek n8n
      kan arek kan
      own /^(.*)$ \1
    '';
    authentication = pkgs.lib.mkForce ''
      local all postgres peer
      local facts n8n peer map=n8n
      local kan kan peer map=kan
      local all all peer map=own
    '';
  };

  # facts.readings: one row each time something is looked at. A price, a page, a
  # count: anything worth comparing with last month.
  systemd.services.facts-schema = {
    after = [ "postgresql.target" ];
    requires = [ "postgresql.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = { Type = "oneshot"; User = "postgres"; RemainAfterExit = true; };
    script = ''
      ${config.services.postgresql.package}/bin/psql -v ON_ERROR_STOP=1 -d facts <<'SQL'
      CREATE TABLE IF NOT EXISTS readings (
        id     bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
        at     timestamptz NOT NULL DEFAULT now(),
        source text NOT NULL,
        item   text NOT NULL,
        value  jsonb NOT NULL
      );
      CREATE INDEX IF NOT EXISTS readings_lookup ON readings (source, item, at DESC);
      REVOKE CONNECT ON DATABASE facts FROM PUBLIC;
      GRANT CONNECT ON DATABASE facts TO claude, n8n;
      GRANT SELECT, INSERT ON readings TO claude, n8n;
      SQL
    '';
  };

  # Copied to Google Drive with the rest, see backup.nix, which runs it at 03:00.
  services.postgresqlBackup = {
    enable = true;
    databases = [ "facts" "kan" ];
    startAt = "15:00";
  };
}

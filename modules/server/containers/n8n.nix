# The glue: takes events from Uptime Kuma, changedetection.io and schedules, and
# asks for a Claude job by writing a file to /claude/inbox. See ../claude/jobs.nix.
{ ... }:

{
  virtualisation.oci-containers.containers.n8n = {
    image = "docker.io/n8nio/n8n:2";
    pull = "newer";
    ports = [ "127.0.0.1:5678:5678" ];
    # Fixed, so uptime-kuma and changedetection can reach it as http://n8n:5678.
    extraOptions = [ "--ip=10.88.200.10" ];
    volumes = [
      "/var/lib/n8n:/home/node/.n8n"
      "/var/lib/claude-jobs/inbox:/claude/inbox"
      "/run/postgresql:/run/postgresql"
    ];
    environment = {
      N8N_PROXY_HOPS = "1";
      # Its address on the tailnet, or it sends Claude to localhost to sign in.
      N8N_EDITOR_BASE_URL = "https://server.taile21fb5.ts.net:5678";
      N8N_RESTRICT_FILE_ACCESS_TO = "/claude/inbox";
      N8N_BLOCK_ENV_ACCESS_IN_NODE = "true";
      N8N_DIAGNOSTICS_ENABLED = "false";
      GENERIC_TIMEZONE = "Europe/London";
      TZ = "Europe/London";
    };
  };

  systemd.services.podman-n8n.after = [ "postgresql.target" ];
  systemd.tmpfiles.rules = [ "d /var/lib/n8n 0750 1000 1000 -" ];
}

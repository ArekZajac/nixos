# The boards for his projects, kept by him and Claude. Its data is the "kan" database.
#
# First-time setup, once: sudo -iu claude claude-connect-kan
{ pkgs, ... }:

{
  virtualisation.oci-containers.containers.kan = {
    # Pinned, unlike the others: every release so far is a pre-release and 0.9.0 broke
    # the API. Read https://github.com/kanbn/kan/releases before moving it, since it
    # changes the database when it starts and there is no going back but a backup.
    image = "ghcr.io/kanbn/kan:0.9.0";
    pull = "missing";
    ports = [ "127.0.0.1:3002:3000" ];
    # Fixed, so claude.slice can let Claude reach this one container.
    extraOptions = [ "--ip=10.88.200.13" "--memory=1g" ];
    volumes = [ "/run/postgresql:/run/postgresql" ];
    environmentFiles = [ "/var/lib/kan/env" ];
    environment = {
      NEXT_PUBLIC_BASE_URL = "https://server.taile21fb5.ts.net:3002";
      # Over the socket. Kan refuses an address with no host in it, so it is given one,
      # and the "host" at the end is the one that counts.
      POSTGRES_URL = "postgresql://kan@localhost/kan?host=/run/postgresql";
      RUN_MIGRATIONS = "true";
      NEXT_PUBLIC_ALLOW_CREDENTIALS = "true";
      NEXT_PUBLIC_DISABLE_EMAIL = "true";
      TZ = "Europe/London";
    };
  };

  systemd.services.podman-kan = {
    after = [ "postgresql.target" "kan-secret.service" ];
    requires = [ "kan-secret.service" ];
  };

  # Signs the sessions. Not in the backup: losing it only signs everyone out.
  systemd.services.kan-secret = {
    description = "Make Kan's session secret";
    serviceConfig = { Type = "oneshot"; RemainAfterExit = true; UMask = "0077"; };
    path = [ pkgs.coreutils ];
    script = ''
      mkdir -p /var/lib/kan
      [ -s /var/lib/kan/env ] || echo "BETTER_AUTH_SECRET=$(head -c 32 /dev/urandom | base64 -w0)" > /var/lib/kan/env
    '';
  };
}

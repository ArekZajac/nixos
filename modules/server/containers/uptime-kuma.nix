{ ... }:

{
  virtualisation.oci-containers.containers.uptime-kuma = {
    image = "docker.io/louislam/uptime-kuma:2";
    pull = "newer";
    ports = [ "127.0.0.1:3001:3001" ];
    extraOptions = [ "--add-host=n8n:10.88.200.10" ];
    volumes = [ "/var/lib/uptime-kuma:/app/data" ];
    environment.TZ = "Europe/London";
  };

  systemd.tmpfiles.rules = [ "d /var/lib/uptime-kuma 0750 1000 1000 -" ];
}

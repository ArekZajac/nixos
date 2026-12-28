{ ... }:

{
  virtualisation.oci-containers.containers.changedetection = {
    image = "docker.io/dgtlmoon/changedetection.io:latest";
    pull = "newer";
    ports = [ "127.0.0.1:5000:5000" ];
    extraOptions = [ "--add-host=n8n:10.88.200.10" ];
    volumes = [ "/var/lib/changedetection:/datastore" ];
    environment = {
      TZ = "Europe/London";
      # It refuses private addresses otherwise, and its alerts go to n8n.
      ALLOW_IANA_PRIVATE_HOSTS = "n8n";
    };
  };

  systemd.tmpfiles.rules = [ "d /var/lib/changedetection 0750 root root -" ];
}

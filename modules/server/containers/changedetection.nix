{ ... }:

{
  virtualisation.oci-containers.containers.changedetection = {
    image = "docker.io/dgtlmoon/changedetection.io:latest";
    pull = "newer";
    ports = [ "127.0.0.1:5000:5000" ];
    volumes = [ "/var/lib/changedetection:/datastore" ];
    environment.TZ = "Europe/London";
  };

  systemd.tmpfiles.rules = [ "d /var/lib/changedetection 0750 root root -" ];
}

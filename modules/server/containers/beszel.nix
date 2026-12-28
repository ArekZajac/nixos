{ config, ... }:

{
  virtualisation.oci-containers.containers = {

    beszel = {
      image = "docker.io/henrygd/beszel:latest";
      pull = "newer";
      autoStart = true;
      ports = [ "127.0.0.1:8090:8090" ];
      volumes = [
        "/var/lib/beszel:/beszel_data"
        "/var/lib/beszel-socket:/beszel_socket"
      ];
      environment = {
        APP_URL = "http://localhost:8090";
      };
    };

    beszel-agent = {
      image = "docker.io/henrygd/beszel-agent:latest";
      pull = "newer";
      autoStart = true;
      extraOptions = [ "--network=host" ];
      volumes = [
        # Read-only stops the file being replaced, not commands sent through it:
        # this container is trusted as much as root.
        "/run/podman/podman.sock:/var/run/docker.sock:ro"
        "/var/lib/beszel-socket:/beszel_socket"
      ];
      environmentFiles = [
        config.age.secrets.beszel-key.path
        config.age.secrets.beszel-token.path
      ];
      environment = {
        LISTEN = "/beszel_socket/beszel.sock";
      };
    };

  };

  systemd.tmpfiles.rules = [
    "d /var/lib/beszel 0750 root root -"
    "d /var/lib/beszel-socket 0750 root root -"
  ];
}

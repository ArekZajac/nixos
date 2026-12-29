{ ... }:

{
  virtualisation.oci-containers.containers.changedetection = {
    image = "docker.io/dgtlmoon/changedetection.io:latest";
    pull = "newer";
    ports = [ "127.0.0.1:5000:5000" ];
    extraOptions = [ "--ip=10.88.200.12" "--add-host=n8n:10.88.200.10" "--add-host=chrome:10.88.200.11" ];
    dependsOn = [ "changedetection-chrome" ];
    volumes = [ "/var/lib/changedetection:/datastore" ];
    environment = {
      TZ = "Europe/London";
      # It refuses private addresses otherwise, and its alerts go to n8n.
      ALLOW_IANA_PRIVATE_HOSTS = "n8n";
      PLAYWRIGHT_DRIVER_URL = "ws://chrome:3000";
    };
  };

  # A browser of its own, for pages that need one, such as Amazon's. Not the one
  # Claude drives, and not published anywhere.
  virtualisation.oci-containers.containers.changedetection-chrome = {
    image = "docker.io/dgtlmoon/sockpuppetbrowser:latest";
    pull = "newer";
    extraOptions = [ "--ip=10.88.200.11" "--memory=2g" ];
    environment.MAX_CONCURRENT_CHROME_PROCESSES = "2";
  };

  systemd.tmpfiles.rules = [ "d /var/lib/changedetection 0750 root root -" ];
}

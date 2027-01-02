# Claude Code on the server, as a user of its own.
#
# What keeps it in: the "claude" user has no sudo and no way to the podman socket,
# its services can write only to its own home, and claude.slice cuts them off from
# the home network and the tailnet. Claude Code's own sandbox is on as well, but its
# documentation says not to count on that alone.
#
# First-time setup, once: sudo -iu claude claude-setup
{ config, pkgs, lib, inputs, ... }:

let
  home = "/var/lib/claude";

  unstable = import inputs.nixpkgs-unstable {
    inherit (pkgs.stdenv.hostPlatform) system;
    config.allowUnfreePredicate = p: lib.getName p == "claude-code";
  };
  claude = unstable.claude-code;

  # The folders claude-setup makes in ~/projects, cloning those with a repo. A chat in
  # the vault can work on all of them.
  # wealth is left out on purpose: his finances stay on the Mac.
  projects = {
    vault         = "ArekZajac/AI";
    jg-website    = "ArekZajac/jg-website";
    stock-manager = "ArekZajac/stock-manager";
    sandbox       = null;   # an empty folder for trying things
  };

  # The ones with a Remote Control service, so a place to start a chat from the Claude
  # apps. Only the vault: he starts every chat there, and each service keeps an empty one.
  served = [ "vault" ];

  tools = with pkgs; [
    claude bubblewrap socat
    bash coreutils findutils gnugrep gnused gawk gnutar gzip unzip xz which file procps diffutils patch
    git gh openssh curl jq ripgrep fd tree
    (python3.withPackages (p: [ p.pillow p.websocket-client ])) nodejs
    cargo rustc clippy rustfmt gcc gnumake pkg-config openssl openssl.dev sqlite
    chromium poppler-utils fontconfig.bin flyctl   # the vault's scripts, and Fly
    config.services.postgresql.package
    config.nix.package
  ];

  # The app repos name his Mac's build folder in .cargo/config.toml. These win over it.
  buildEnv = {
    CARGO_TARGET_DIR = "${home}/projects/rust-target";
    PKG_CONFIG_PATH = "${pkgs.openssl.dev}/lib/pkgconfig";
  };

  # Shared by the sessions and the jobs.
  confined = {
    User = "claude";
    Group = "claude";
    Slice = "claude.slice";
    WorkingDirectory = home;
    ProtectSystem = "strict";
    ProtectHome = true;
    ReadWritePaths = [ home ];
    PrivateTmp = true;
    NoNewPrivileges = true;
    CapabilityBoundingSet = "";
    RestrictSUIDSGID = true;
    LockPersonality = true;
    InaccessiblePaths = [ "-/run/podman" "-/run/agenix" "-/run/agenix.d" ];
    UMask = "0077";
  };

  setup = pkgs.writeShellApplication {
    name = "claude-setup";
    runtimeInputs = tools;
    text = ''
      [ "$(id -un)" = claude ] || { echo "Run it as: sudo -iu claude claude-setup"; exit 1; }
      cd ${home}
      echo "1. GitHub. Paste a fine-grained token limited to the repos below, never this server's own config repo."
      gh auth status >/dev/null 2>&1 || gh auth login --hostname github.com --git-protocol https --with-token < <(read -rsp "Token: " t; echo "$t" | sed 's/\x1b\[20[01]~//g' | tr -cd 'A-Za-z0-9_')
      gh auth setup-git
      mkdir -p projects
      ${lib.concatStrings (lib.mapAttrsToList (name: repo:
        if repo == null then ''
          mkdir -p projects/${name}
        '' else ''
          [ -d projects/${name}/.git ] || gh repo clone ${repo} projects/${name} || echo "   skipped ${name}: the token cannot read it"
        '') projects)}
      # As the vault's version-control skill asks of each clone.
      [ ! -d projects/vault/.git ] || git -C projects/vault config core.hooksPath Scripts/hooks
      echo "2. The browser."
      claude mcp get browser >/dev/null 2>&1 || claude mcp add --scope user browser -- ${lib.getExe pkgs.playwright-mcp} --cdp-endpoint http://127.0.0.1:9222
      echo "3. Claude. Sign in if asked, then leave with /exit."
      claude auth status >/dev/null 2>&1 || claude auth login
      echo "4. Remote Control asks to trust the folder and to be turned on. Answer y, wait for the link, then press Ctrl+C."
      ${lib.concatMapStrings (name: ''
        if [ -d projects/${name} ]; then
          read -rp "   Start ${name}? [Y/n] " a
          [ "$a" = n ] || (cd projects/${name} && claude remote-control) || true
        fi
      '') served}
      touch ${home}/.ready
      echo "Done. Now, as arek: sudo systemctl start claude.target"
    '';
  };

  # Lets Claude's sessions add and change page watches. Run again to change the token.
  connectWatches = pkgs.writeShellApplication {
    name = "claude-connect-watches";
    runtimeInputs = [ claude pkgs.coreutils pkgs.gnused ];
    text = ''
      [ "$(id -un)" = claude ] || { echo "Run it as: sudo -iu claude claude-connect-watches"; exit 1; }
      cd ${home}
      echo "Paste an access token from changedetection.io: Settings, AI, MCP Server, Access tokens."
      read -rsp "Token: " t; echo
      t=$(echo "$t" | sed 's/\x1b\[20[01]~//g' | tr -cd 'A-Za-z0-9_')
      [ -n "$t" ] || { echo "Nothing was pasted."; exit 1; }
      claude mcp remove --scope user changedetection >/dev/null 2>&1 || true
      claude mcp add --scope user --transport http changedetection http://127.0.0.1:5000/mcp/v1 --header "Authorization: Bearer $t" >/dev/null
      claude mcp get changedetection | sed -n '/Status/p'
    '';
  };

  # Makes Claude's own account on Kan and the workspace, and prints the link he joins
  # with. Run again for a new link, or with "mac" for the command his Mac needs.
  connectKan = pkgs.writeShellApplication {
    name = "claude-connect-kan";
    runtimeInputs = [ claude pkgs.coreutils pkgs.curl pkgs.gnused pkgs.gawk pkgs.jq ];
    text = builtins.readFile ./connect-kan.sh;
  };
in
{
  imports = [ ./jobs.nix ./chats.nix ];

  _module.args.claudeServer = { inherit home claude tools confined; };

  users.users.claude = {
    isNormalUser = true;
    inherit home;
    homeMode = "0700";
    packages = tools ++ [ setup connectWatches connectKan ];
  };
  users.groups.claude = { };
  users.users.claude.group = "claude";

  systemd.slices.claude = {
    description = "Claude and what it runs";
    sliceConfig = {
      MemoryHigh = "12G";
      MemoryMax = "14G";
      CPUWeight = 50;
      TasksMax = 4000;
      # changedetection.io and Kan as well: their ports on 127.0.0.1 are forwarded to these
      # addresses, and the rule below sees the address it was forwarded to.
      IPAddressAllow = [ "localhost" "10.88.200.12" "10.88.200.13" ];
      # The home network, the tailnet, containers and link-local addresses.
      IPAddressDeny = [
        "10.0.0.0/8" "172.16.0.0/12" "192.168.0.0/16" "169.254.0.0/16" "100.64.0.0/10"
        "fc00::/7" "fe80::/10"
      ];
    };
  };

  systemd.targets.claude = {
    description = "Claude Code sessions";
    wantedBy = [ "multi-user.target" ];
  };

  systemd.services = lib.mapAttrs' (name: repo: lib.nameValuePair "claude-${name}" {
    description = "Claude Code Remote Control: ${name}";
    wantedBy = [ "claude.target" ];
    partOf = [ "claude.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    unitConfig = {
      ConditionPathExists = [ "${home}/.ready" "${home}/projects/${name}" ];
      StartLimitIntervalSec = 0;
    };
    path = tools;
    environment = buildEnv // {
      HOME = home;
      DISABLE_AUTOUPDATER = "1";   # the nightly upgrade does it
    };
    serviceConfig = confined // {
      WorkingDirectory = "-${home}/projects/${name}";
      ExecStart = "${lib.getExe claude} remote-control --spawn ${if repo == null then "same-dir" else "worktree"} --capacity 8 --permission-mode auto --remote-control-session-name-prefix ${name}";
      Restart = "always";
      RestartSec = 60;
    };
  }) (lib.getAttrs served projects);

  # Rules no project or session can loosen.
  environment.etc."claude-code/managed-settings.json".text = builtins.toJSON {
    permissions = {
      disableBypassPermissionsMode = "disable";
      # A chat in the vault can work on the other projects, as on the Mac. Dev is a
      # link to projects, and Claude Code checks a path by both names.
      additionalDirectories = [ "${home}/projects" "${home}/Dev" ];
      deny = [ "Read(~/.claude/.credentials.json)" ]
        # On the boards Claude archives. Only he deletes.
        ++ map (t: "mcp__kan__delete_${t}") [ "workspace" "board" "list" "card" ];
    };
    sandbox = {
      enabled = true;
      failIfUnavailable = true;
      bwrapPath = lib.getExe pkgs.bubblewrap;
      socatPath = lib.getExe pkgs.socat;
      filesystem = {
        allowWrite = [ "~/.cargo" "~/.cache" ];
        denyRead = [ "~/.claude/.credentials.json" ];
      };
      network.allowedDomains = [
        "github.com" "*.github.com" "*.githubusercontent.com"
        "crates.io" "*.crates.io" "registry.npmjs.org" "pypi.org" "files.pythonhosted.org"
        "cache.nixos.org" "channels.nixos.org"
      ];
    };
  };

  systemd.tmpfiles.rules = map (d: "d ${home}/${d} 0700 claude claude -") [ ".cargo" ".cache" "projects" ]
    # The vault's notes call the projects ~/Dev/<name>, as on the Mac.
    ++ [ "L ${home}/Dev - - - - ${home}/projects" ];
}

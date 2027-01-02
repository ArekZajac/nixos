# What each open chat is doing, for the dots in his Mac's menu bar (mac/chat-dots).
{ pkgs, claudeServer, ... }:

{
  systemd.services.claude-chats = {
    description = "What Claude's open chats are doing";
    wantedBy = [ "multi-user.target" ];
    environment.HOME = claudeServer.home;
    serviceConfig = claudeServer.confined // {
      ExecStart = "${pkgs.python3}/bin/python3 ${./chats.py} 3180";
      ReadWritePaths = [ ];   # it only reads
      MemoryMax = "300M";
      Restart = "always";
      RestartSec = 10;
    };
  };
}

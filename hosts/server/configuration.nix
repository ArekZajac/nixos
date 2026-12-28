{ config, pkgs, lib, ... }:

{
  networking.hostName = "server";

  imports = [
    ./hardware-configuration.nix
    ./secure-boot.nix
    ../../modules/server
  ];

  boot.loader.efi.canTouchEfiVariables = true;

  system.stateVersion = "26.05";
}

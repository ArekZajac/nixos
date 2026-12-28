# Boots with Secure Boot on, without the BIOS password.
#
# The firmware trusts Microsoft's keys and nothing else. Debian's shim is signed
# by Microsoft, and shim also trusts a key approved once on its blue screen.
#   firmware -> shim (BOOTX64.EFI) -> systemd-boot (grubx64.efi) -> NixOS
# Lanzaboote signs systemd-boot and each generation with the key in /var/lib/sbctl.
#
# This firmware trusts Microsoft's 2011 certificate, not the 2023 one, so keep
# this shim version unless a newer one is still signed with the 2011 certificate.
{ config, pkgs, lib, inputs, ... }:

let
  esp = config.boot.loader.efi.efiSysMountPoint;

  shimSigned = pkgs.fetchurl {
    name = "shim-signed.deb";
    urls = [
      "https://deb.debian.org/debian/pool/main/s/shim-signed/shim-signed_1.51~1+deb13u1+16.1-2~deb13u1_amd64.deb"
      "https://snapshot.debian.org/file/622376cb844d11bbb2758011f48c6572564b6375"
    ];
    hash = "sha256-PIAvowPA5r8Sat7nQCjRBC4xIDYNFZwsBRgdybL2EAU=";
  };
  shimHelpers = pkgs.fetchurl {
    name = "shim-helpers-amd64-signed.deb";
    urls = [
      "https://deb.debian.org/debian/pool/main/s/shim-helpers-amd64-signed/shim-helpers-amd64-signed_1+16.1+2~deb13u1_amd64.deb"
      "https://snapshot.debian.org/file/5f224eaa14e6a4f3f6658e98f20349225abebabf"
    ];
    hash = "sha256-fpUNddWkDswKmfcnRSzjV4C0egTZosw7H/fCuzFsAz4=";
  };
  shim = pkgs.runCommand "shim-debian-signed" { nativeBuildInputs = [ pkgs.dpkg ]; } ''
    dpkg-deb -x ${shimSigned} x
    dpkg-deb -x ${shimHelpers} x
    install -Dm444 x/usr/lib/shim/shimx64.efi.signed $out/shimx64.efi
    install -Dm444 x/usr/lib/shim/mmx64.efi.signed $out/mmx64.efi
  '';

  # Lanzaboote puts systemd-boot back at BOOTX64.EFI on every rebuild, so shim is
  # put in front of it again each time.
  placeShim = pkgs.writeShellScript "place-shim" ''
    set -euo pipefail
    esp="$1"
    put() {
      ${pkgs.coreutils}/bin/cp -- "$1" "$2.new"
      ${pkgs.coreutils}/bin/sync "$2.new"
      ${pkgs.coreutils}/bin/mv -f -- "$2.new" "$2"
    }
    ${pkgs.openssl}/bin/openssl x509 -in ${config.boot.lanzaboote.publicKeyFile} -outform der -out "$esp/NIXOS-KEY.cer"
    put "$esp/EFI/systemd/systemd-bootx64.efi" "$esp/EFI/BOOT/grubx64.efi"
    put ${shim}/mmx64.efi "$esp/EFI/BOOT/mmx64.efi"
    put ${shim}/shimx64.efi "$esp/EFI/BOOT/BOOTX64.EFI"
    ${pkgs.coreutils}/bin/sync
  '';
in
{
  imports = [ inputs.lanzaboote.nixosModules.lanzaboote ];

  boot.loader.systemd-boot.enable = lib.mkForce false;
  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
    configurationLimit = 8;
  };

  system.build.installBootLoader = lib.mkForce (pkgs.writeShellScript "install-lanzaboote-with-shim" ''
    set -euo pipefail
    ${config.boot.loader.external.installHook} "$@"
    ${placeShim} ${esp}
  '');
  system.build.placeShim = placeShim;

  environment.systemPackages = [ pkgs.sbctl pkgs.mokutil ];
}

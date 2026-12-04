{ pkgs, ... }:
{
  # Smart card daemon, needed by ykman for PIV/OpenPGP (CCID).
  services.pcscd.enable = true;

  # udev rules so the YubiKey's HID/FIDO interface is accessible without root.
  services.udev.packages = [
    pkgs.yubikey-personalization
    pkgs.libfido2
  ];

  environment.systemPackages = [ pkgs.yubikey-manager ];
}

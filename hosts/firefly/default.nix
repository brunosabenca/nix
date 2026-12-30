{
  lib,
  pkgs,
  username,
  ...
}:
let
  restoreThresholds = "--set-charging-mode=custom --set-custom-charge-interval=50 80";
in
{
  imports = [
    ./hardware-configuration.nix
  ];

  services.syncthing.settings.folders."calibre".path = "/home/${username}/Calibre";
  services.tailscale = {
    enable = true;
    # Allows using cave as an exit node (`tailscale set --exit-node=cave`).
    useRoutingFeatures = "client";
  };

  networking = {
    hostName = "firefly";
    networkmanager.enable = true;
  };

  environment.systemPackages = with pkgs; [
    distrobox
    grayjay
    libsmbios
    spotify
  ];

  # VA-API driver, without which mpv falls back to decoding on the CPU.
  hardware.graphics = {
    enable = true;
    extraPackages = [ pkgs.intel-media-driver ];
  };

  services.power-profiles-daemon.enable = true;

  systemd.services.battery-restore-thresholds = {
    description = "Restore battery charge thresholds to custom 50-80% after full charge";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.libsmbios}/bin/smbios-battery-ctl ${restoreThresholds}";
    };
  };

  services.udev = {
    extraRules = ''
      ACTION=="change", SUBSYSTEM=="power_supply", KERNEL=="BAT0", ATTR{status}=="Full", TAG+="systemd", ENV{SYSTEMD_WANTS}="battery-restore-thresholds.service"
    '';

    # Lets PlatformIO flash ESP32-based devices (e.g. CrossInk) without root.
    packages = [ pkgs.platformio-core.udev ];
  };

  home-manager.users.${username}.programs = {
    # The shared gpu-hq profile is too heavy for 4K HDR on the integrated GPU.
    mpv.config = {
      profile = lib.mkForce "fast";
      hwdec = lib.mkForce "vaapi";
      cache = true;
      demuxer-readahead-secs = 20;
    };

    fish.functions = {
      battery-full = {
        description = "Temporarily charge battery to 100%";
        body = "sudo smbios-battery-ctl --set-charging-mode=standard";
      };
      battery-save = {
        description = "Restore battery charge thresholds to firmware defaults (50-80%)";
        body = "sudo smbios-battery-ctl ${restoreThresholds}";
      };
    };
  };
}

{
  config,
  pkgs,
  username,
  ...
}:
let
  tailscale = config.services.tailscale.package;
in
{
  imports = [
    ./hardware-configuration.nix
    ./audio-configuration.nix
    ../../modules/mail-relay
  ];

  # The data disk's Ugreen enclosure (ASMedia ASM1153) times out and resets under
  # UAS, dropping /dev/sda mid-use. The ":u" quirk makes it use plain usb-storage.
  boot.kernelParams = [ "usb-storage.quirks=174c:1153:u" ];

  # Keep the data disk spinning: it is busy around the clock (torrents, Syncthing,
  # NFS), and spin-up waits are a likely trigger for the bridge's timeouts. Applied
  # on every (re)attach since the setting is lost whenever the enclosure resets.
  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="block", KERNEL=="sd[a-z]", SUBSYSTEMS=="usb", ATTRS{idVendor}=="174c", ATTRS{idProduct}=="1153", RUN+="${pkgs.hdparm}/bin/hdparm -S 0 /dev/%k"
  '';

  services.syncthing.settings.folders."calibre".path = "/mnt/data/Calibre";
  services.syncthing.settings.gui.insecureSkipHostcheck = true;

  environment.systemPackages = [
    pkgs.cfssl
    pkgs.smartmontools
  ];
  services.tailscale = {
    enable = true;
    # Exit node for the other devices, so traffic leaves from the home IP when
    # travelling: some sites (e.g. ActivoBank) break on airport/roaming IPs.
    # "server" turns on IP forwarding; the node must also be approved as an exit
    # node in the Tailscale admin console.
    useRoutingFeatures = "server";
    extraSetFlags = [ "--advertise-exit-node" ];
  };

  # Exposes qbittorrent, syncthing and navidrome (and the kindle-calendar PNG on :8443) as HTTPS at
  # https://cave.<tailnet>.ts.net, reachable only from the tailnet. One unit
  # owns all serve mappings because `tailscale serve reset` clears every
  # mapping on the node, so splitting this across services would make each
  # one's stop/restart clobber the others'.
  systemd.services.tailscale-serve = {
    description = "Configure Tailscale Serve for cave's HTTPS-only services";
    after = [
      "tailscaled.service"
      "qbit.service"
      "syncthing.service"
    ];
    wants = [ "tailscaled.service" ];
    wantedBy = [ "multi-user.target" ];

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Restart = "on-failure";
      RestartSec = 5;
      # tailscaled.service is "started" before it has logged in, and serve
      # fails with "unexpected state: NoState" if run too early at boot. That
      # left :443 unserved, so nginx's default vhost answered with the wrong cert.
      ExecStart = [
        "${tailscale}/bin/tailscale wait"
        "${tailscale}/bin/tailscale serve --bg --https=443 http://127.0.0.1:6881"
        "${tailscale}/bin/tailscale serve --bg --https=8385 http://127.0.0.1:8384"
        "${tailscale}/bin/tailscale serve --bg --https=8443 http://127.0.0.1:8088"
        "${tailscale}/bin/tailscale serve --bg --https=4533 http://127.0.0.1:4533"
      ];
      ExecStop = "${tailscale}/bin/tailscale serve reset";
    };
  };

  # NFSv4 export of the data disk for monolith (the only LAN client; remote hosts
  # use rclone over Tailscale). NFS trusts the client IP, so both the export and
  # the firewall rule are pinned to that single address.
  services.nfs.server = {
    enable = true;
    exports = ''
      /mnt/data 192.168.1.20(rw,sync,no_subtree_check,crossmnt)
    '';
  };
  services.nfs.settings.nfsd = {
    vers2 = "n";
    vers3 = "n";
    vers4 = "y";
    "vers4.0" = "y";
    "vers4.1" = "y";
    "vers4.2" = "y";
  };
  networking.firewall.extraCommands = ''
    iptables -A nixos-fw -p tcp -s 192.168.1.20 --dport 2049 -j nixos-fw-accept
  '';
  networking.firewall.extraStopCommands = ''
    iptables -D nixos-fw -p tcp -s 192.168.1.20 --dport 2049 -j nixos-fw-accept || true
  '';

  networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts = [
    443
    8385
    8443
  ];

  networking = {
    hostName = "cave";
    networkmanager = {
      enable = true;
      # Wi-Fi on the same subnet as ethernet made cave answer LAN traffic over
      # the slow wireless link (~200ms latency), so keep it off.
      unmanaged = [ "interface-name:wlp1s0" ];
      # Prefer any wired link over Wi-Fi (the saved Wi-Fi profile uses metric 100,
      # and older auto-created ethernet profiles use 300). Not matched by
      # interface name since the USB adapter's name depends on the port.
      ensureProfiles.profiles.wired = {
        connection = {
          id = "wired";
          type = "ethernet";
          autoconnect-priority = 10;
        };
        ipv4 = {
          method = "auto";
          route-metric = 50;
        };
        ipv6 = {
          method = "auto";
          route-metric = 50;
        };
      };
    };

    firewall.allowedTCPPorts = [ 38844 ];
    firewall.allowedUDPPorts = [ 38844 ];
  };

  powerManagement.cpuFreqGovernor = "performance";

  hardware.sensor.iio.enable = true;

  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      intel-media-driver
      intel-vaapi-driver
    ];
  };

  systemd.sleep.settings.Sleep = {
    AllowSuspend = false;
    AllowHibernation = false;
    AllowHybridSleep = false;
    AllowSuspendThenHibernate = false;
  };

  services = {
    smartd = {
      enable = true;
      # Schedule short self-tests daily at 02:00 and long (full-surface)
      # self-tests weekly on Sundays at 04:00.
      defaults.monitored = "-a -o on -s (S/../.././02|L/../../7/04)";
    };

    getty.autologinUser = "bruno";

    logind = {
      settings.Login = {
        HandleLidSwitch = "ignore";
        HandlePowerKey = "ignore";
      };
    };

    acpid = {
      enable = true;
      lidEventCommands = ''
        export PATH=$PATH:/run/current-system/sw/bin

        lid_state=$(cat /proc/acpi/button/lid/LID0/state | awk '{print $NF}')
        if [ $lid_state = "closed" ]; then
          # Set brightness to zero
          echo 0  > /sys/class/backlight/intel_backlight/brightness
        else
          # Reset the brightness
          echo 50  > /sys/class/backlight/intel_backlight/brightness
        fi
      '';

      powerEventCommands = ''
        systemctl suspend
      '';
    };

    openssh = {
      enable = true;
      ports = [ 22 ];
      settings = {
        PasswordAuthentication = true;
        AllowUsers = null; # Allows all users by default. Can be [ "user1" "user2" ]
        UseDns = true;
        X11Forwarding = false;
        PermitRootLogin = "prohibit-password"; # "yes", "without-password", "prohibit-password", "forced-commands-only", "no"
      };
    };

    keyd = {
      enable = true;
      keyboards = {
        default = {
          ids = [ "*" ];
          extraConfig = ''
            [main]
            f1 = back
            f2 = forward
            f3 = refresh
            f4 = f11
            f5 = scale
            f6 = brightnessdown
            f7 = brightnessup
            f8 = mute
            f9 = volumedown
            f10 = volumeup

            back = back
            forward = forward
            refresh = refresh
            zoom = f11
            scale = scale
            brightnessdown = brightnessdown
            brightnessup = brightnessup
            mute = mute
            volumedown = volumedown
            volumeup = volumeup

            f13=coffee
            sleep=coffee

            [meta]
            f1 = f1
            f2 = f2
            f3 = f3
            f4 = f4
            f5 = f5
            f6 = f6
            f7 = f7
            f8 = f8
            f9 = f9
            f10 = f10

            back = f1
            forward = f2
            refresh = f3
            zoom = f4
            scale = f5
            brightnessdown = f6
            brightnessup = f7
            mute = f8
            volumedown = f9
            volumeup = f10


            [alt]
            backspace = delete
            brightnessdown = kbdillumdown
            brightnessup = kbdillumup
            f6 = kbdillumdown
            f7 = kbdillumup

            [control]
            f5 = sysrq
            scale = sysrq

            [control+alt]
            backspace = C-A-delete

          '';
        };
      };
    };
  };
}

{ lib, config, pkgs, pkgs-unstable, pkgs-ollama, pkgs-claude, system, opencode, terminal-web, ... }:

let
  common = import ./common.nix {
    inherit pkgs;
    inherit lib;
    inherit opencode system;
    pkgs-unstable = pkgs-unstable;
  };
  common-unstable = import ./common.nix {
    inherit lib opencode system;
    pkgs = pkgs-unstable;
  };
  homeassistant = import ./home-assistant.nix {
    inherit system;
  };
  ollama = import ./ollama.nix {
    pkgs = pkgs-ollama;
    models-path = "/run/media/mauricio/12TB/models";
  };
  smartdNotify = pkgs.writeShellScript "smartd-mqtt" ''
    test -n "$SMARTD_FULLMESSAGE" || exit 0
    exec ${pkgs.mosquitto}/bin/mosquitto_pub -h 127.0.0.1 -t smartd/buchu -q 1 -m "$SMARTD_FULLMESSAGE"
  '';
in
common.recursiveMerge [
  homeassistant
  # ollama
{
  imports =
    [
      ./buchu-hardware-configuration.nix
      ./git-server.nix
    ];

  # Bootloader.
  boot.loader.grub.enable = true;
  boot.loader.grub.device = "/dev/disk/by-id/wwn-0x5002538d419341b7";
  boot.loader.grub.useOSProber = true;
  boot.supportedFilesystems = [ "ntfs" ];
  boot.kernelParams = [ "ipv6.disable=1" ];

  zramSwap = {
   enable = true;
   algorithm = "zstd";
   memoryPercent = 50;
  };


  networking.hostName = "buchu"; # Define your hostname.
  networking.enableIPv6 = false;
  networking.networkmanager.enable = true;
  networking.networkmanager.wifi.powersave = false;
  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  sops.secrets.tatiana-wifi-psk = {
    sopsFile = ./secrets/buchu.json;
    format = "json";
    key = "tatiana-wifi-psk";
  };
  sops.templates.tatiana-nmconnection = {
    content = ''
       [connection]
       id=tatiana-B5
       type=wifi
       autoconnect=true
       interface-name=wlp1s0

       [wifi]
       bssid=D8:EC:5E:85:04:B5
       mode=infrastructure
       ssid=tatiana

       [wifi-security]
       auth-alg=open
       key-mgmt=wpa-psk
       psk=${config.sops.placeholder.tatiana-wifi-psk}

       [ipv4]
       method=auto
       ignore-auto-dns=true
       dns=1.1.1.1;1.0.0.1;

       [ipv6]
       method=disabled
    '';
    path = "/etc/NetworkManager/system-connections/tatiana.nmconnection";
    mode = "0600";
    restartUnits = [ "NetworkManager.service" ];
  };

  fileSystems."/run/media/mauricio/12TB" = {
    device = "/dev/disk/by-uuid/2964ED933E295A2C";
    fsType = "ntfs3";
    options = [ "rw" "uid=1000" "gid=100" "umask=0002" "nofail" ];
  };

  services.smartd = {
    enable = true;
    defaults.autodetected = "-a -W 4,48,55 -s (S/../.././02|L/../../7/04) -m <nomailer> -M exec ${smartdNotify} -M daily";
    notifications = {
      mail.enable = false;
      wall.enable = false;
      x11.enable = false;
    };
  };

  time.timeZone = "Europe/London";

  i18n.defaultLocale = "en_GB.UTF-8";

  services.xserver.enable = true;

  services.udisks2 = {
    enable = true;
#    settings = {
#      "udisks2.conf" = {
#        udisks2 = {
#          modules = [ "*" ];
#          modules_load_preference = "ondemand";
#        };
#        defaults = {
#          encryption = "luks2";
#        };
#      };
#      "mount_options.conf" = {
#        defaults = {
#          ntfs_defaults = "uid=$UID,gid=$GID";
##          ntfs_allow = "uid=$UID,gid=$GID,nls,umask,dmask,fmask,nohidden,sys_immutable,discard,force,sparse,showmeta,prealloc,no_acs_rules,acl,noatime";
#        };
#      };
#    };
  };

   services.displayManager = {
      defaultSession = "none+i3";
  };

   services.desktopManager.gnome.enable = true;
   services.xserver.windowManager.i3 = {
          enable = true;
       configFile = "/etc/i3.conf";
       extraSessionCommands = ''
         ${pkgs.xrdb}/bin/xrdb -merge <<EOF
           UXTerm*selectToClipboard: true
           UXTerm*background: black
           UXTerm*foreground: white
           UXTerm*renderFont: true
           UXTerm*faceName: DejaVu Sans Mono
           UXTerm*faceSize: 10
         EOF
         ${pkgs.blueman}/bin/blueman-applet &
         ${pkgs.udiskie}/bin/udiskie -t &
         ${pkgs.pasystray}/bin/pasystray &
         ${pkgs.ibus}/bin/ibus-daemon -d &
       '';
      extraPackages = with pkgs; [
        dmenu
        i3status
        i3lock
        i3blocks
     ];

   };

   environment.etc."i3.conf".source = ./i3.conf;

  security.sudo = {
    enable = true;
    extraConfig = ''
      Defaults:mauricio      !authenticate
    '';
  };

    services.xserver = {
      xkb = {
        layout = "us";
        variant = "";
      };
    };

  services.earlyoom.enable = true;

  # Enable CUPS to print documents.
  # services.printing.enable = true;

   services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  users.users.mauricio = {
    isNormalUser = true;
    description = "mauricio";
    extraGroups = [ "networkmanager" "wheel" "docker" ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIA/Ji6XB4F7rnGXJsJHi+oKlK1bZcOuYvPUASsUKa75r mauricioscheffer@gmail.com"
    ];
    packages = with pkgs; [
      firefox
    ];
  };

  nix = common.nixConfig // {
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
    settings = common.nixConfig.settings // {
      max-jobs = 1;
      cores = 1;
      builders-use-substitutes = true;
    };
    buildMachines = [
      {
        hostName = "dell-tower";
        system = "x86_64-linux";
        maxJobs = 4;
        protocol = "ssh-ng";
      }
    ];
  };

  environment.systemPackages = common-unstable.packages-cli ++ [ pkgs-claude.claude-code ] ++ (with pkgs; [
    kodi
    ntfs3g
    terminal-web.packages.${system}.default
    pkgs-unstable.zed-editor
  ]);


  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = true;
      PermitRootLogin = "yes";
    };
  };
  
  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQDVvOkc+NEhOyoU//URICId3mqN4XfqPaGieyMvS9WP2I6Gv+is6g3wQ+Bvrs/yCjfh+1kgISLcHgoHmkW2b5vwe845/ULHG1+FSDu9MIW5s3fQiQ/HaOiGUnGhXidZRlc3T0hScMYgR2koU9QEmXthxGgRxlUdIBPveX/FbeVOjOAjC3LIXJxrV4O+dnZS9kQgwr5kOB0tMMOUAxPLnXNYQ+L4FaRoo63LpqCaLWviMpNe3y2zHxWp2D57V+KZFzgg/8TziVRXCdXON6qjx6h9h7w1BSq6aQXlqrTNTFkczpLQ9Qc3HOm8pxUx4W86ZmyGH3mMu2AXjCvUqsnABrxfeGg1G4QOsl1d68g6uKhvyrbL+4LIqwCFbaaA/g+GE9HZk3VfYdxwmGhsSNtxEqBgZt8y4bYdGOl5pG2XYhYciARDOzwj4pqsyCYhJ6mfLyHWtuXeHoipk04lVxCVj5o9B9DOkT4QECBhXmrXfKS6qjFGce7VruVbXI7GL8kNNrLwP88+/bKyw/30iU7W3Y7pbHnO1BV9pBsQmTR6N5yVRYlBjKrfm35Qvj5MI1V0kBaClKI12HsC2dDBugH7TuD8IxZ2+PiXQrvac/2D6ZpDVQFxb78TVPX999u0qW7k3vWsEBEh8N3sYUwcbyboDatkUxssD/nEuY6wCMp7IUxgRQ== mauricioscheffer@gmail.com"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIA/Ji6XB4F7rnGXJsJHi+oKlK1bZcOuYvPUASsUKa75r mauricioscheffer@gmail.com"
  ];

  services.plex.enable = true;
  services.jellyfin.enable = true;

  services.tailscale.enable = true;
  services.tailscale.extraSetFlags = [ "--accept-dns=false" ];
  systemd.services.terminal-web = {
    wantedBy = [ "multi-user.target" ];
    wants = [ "tailscaled.service" ];
    after = [ "tailscaled.service" ];
    path = [ pkgs.tailscale pkgs.tmux ];
    serviceConfig = {
      User = "mauricio";
      Environment = "HOST=0.0.0.0";
      ExecStart = "${terminal-web.packages.${system}.default}/bin/terminal-web";
      Restart = "on-failure";
      RestartSec = 10;
    };
  };

  networking.firewall.enable = false;


  services.synergy.client = {
    enable = true;
    screenName = "BUCHU";
    serverAddress = common.synergy-server;
    autoStart = true;
  };

  programs.nm-applet.enable = true;

  programs.nix-ld.enable = true;

  programs.ssh.extraConfig = common.sshExtraConfig;


  virtualisation.docker = {
    enable = true;
    # package = pkgs-unstable.docker_24;
    autoPrune.enable = false;
#    extraOptions = "--host tcp://0.0.0.0:2375";
    listenOptions = [
      "unix://var/run/docker.sock"
      "tcp://0.0.0.0:2375"
    ];
  };

  services.transmission = {
    enable = true;
    package = pkgs.transmission_4;
    settings = {
      download-dir = "/run/media/mauricio/12TB/downloads";
      incomplete-dir = "/run/media/mauricio/12TB/incomplete";
      rpc-bind-address = "0.0.0.0";
      rpc-host-whitelist-enabled = false;
      rpc-whitelist-enabled = false;
      umask = 0;
    };
    downloadDirPermissions = "775";
  };
  systemd.services.transmission = {
    requires = [ "run-media-mauricio-12TB.mount" ];
    after = [ "run-media-mauricio-12TB.mount" ];
    serviceConfig.Group = lib.mkForce "users";
  };
  users.users.transmission.extraGroups = [ "users" ];

  services.sonarr.enable = true;
  users.users.sonarr.extraGroups = [ "users" ];
  systemd.services.sonarr = {
    requires = [ "run-media-mauricio-12TB.mount" ];
    after = [ "run-media-mauricio-12TB.mount" ];
  };
  services.radarr = {
    enable = true;
  };
  users.users.radarr.extraGroups = [ "users" ];
  systemd.services.radarr = {
    requires = [ "run-media-mauricio-12TB.mount" ];
    after = [ "run-media-mauricio-12TB.mount" ];
  };
  services.prowlarr.enable = true;
  users.users.prowlarr.extraGroups = [ "users" ];
  users.users.prowlarr.group = "prowlarr";
  users.users.prowlarr.isSystemUser = true;
  users.groups.prowlarr = { };
  systemd.services.plex = {
    requires = [ "run-media-mauricio-12TB.mount" ];
    after = [ "run-media-mauricio-12TB.mount" ];
  };
  systemd.services.immich-server = {
    requires = [ "run-media-mauricio-12TB.mount" ];
    after = [ "run-media-mauricio-12TB.mount" ];
  };
  systemd.services.immich-machine-learning = {
    requires = [ "run-media-mauricio-12TB.mount" ];
    after = [ "run-media-mauricio-12TB.mount" ];
  };
  users.users.immich.extraGroups = [ "users" ];
  services.postgresql.package = pkgs.postgresql_18;
  services.immich = {
    enable = true;
    package = pkgs-unstable.immich;
    host = "0.0.0.0";
    mediaLocation = "/run/media/mauricio/12TB/immich";
  };

  systemd.services.opencode = common.opencodeService;

  virtualisation.oci-containers.backend = "docker";
  security.polkit.extraConfig =
  ''
    polkit.addRule(function(action, subject) {
      if (subject.user == "mauricio") return "yes";
    });
  '';


  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "22.05"; # Did you read the comment?

}
]

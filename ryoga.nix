{ lib, config, pkgs, pkgs-unstable, pkgs-ollama, pkgs-claude, opencode, opencode-cli-wrapper, system, fprintd, handy, secretspec, terminal-web, pi-web, ... }:

let
  common = import ./common.nix {
    inherit pkgs;
    inherit lib opencode system;
    pkgs-unstable = pkgs-unstable;
  };
  common-unstable = import ./common.nix {
    pkgs = pkgs-unstable;
    inherit lib opencode system;
  };
  ollama = import ./ollama.nix {
    pkgs = pkgs-ollama;
  };
  exult-snapshot = pkgs.exult.overrideAttrs (old: {
    version = "1.13.1git-20260819";
    src = pkgs.fetchFromGitHub {
      owner = "exult";
      repo = "exult";
      rev = "6baa6d252fdbc9212b09e59b95c4838b7e3e63c3";
      hash = "sha256-QQWmuEHgoEwWbdnzYnOBIwm75Bmcg5SqzOuYoD7t/B0=";
    };
    patches = [ ];
    doInstallCheck = false;
    buildInputs = (lib.filter (dep: dep != pkgs.SDL2) old.buildInputs) ++ [ pkgs.sdl3 pkgs.libpng ];
  });
  pasystray = pkgs.pasystray.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./pasystray-null-server-info.patch ];
  });
in
common.recursiveMerge [
  ollama
  (import ./jevk5-gguf.nix { inherit pkgs; })
{
  imports =
    [
      ./hardware-configuration.nix
      ./claude.nix
      # ./wifi-access-point.nix
      # ./dhcp-server.nix
    ];

  # boot.kernelPackages = pkgs.linuxPackages_5_10;
  boot.supportedFilesystems = [ "ntfs" ];
  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

  fileSystems."/mnt/windows" = {
    device = "/dev/disk/by-uuid/724AA3704AA33031";
    fsType = "ntfs3";
    options = [ "rw" "uid=1000" "gid=100" "umask=0002" "nofail" ];
  };

  # Use the GRUB 2 boot loader.
  boot.loader.grub.enable = false;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.systemd-boot.enable = true;
  boot.kernel.sysctl = {
    "kernel.sysrq" = 1;
    "net.ipv4.conf.forwarding" = true;
    "net.ipv6.conf.forwarding" = true;
    "vm.max_map_count" = 262144;
  };
  boot.kernelParams = [ "ipv6.disable=1" ];


  boot.extraModprobeConfig = ''
    options snd slots=snd-hda-intel
    options thinkpad_acpi experimental=1 fan_control=1
    options iwlmvm power_scheme=1
  '';

  services.thinkfan = {
    enable = true;
    levels = [
      [ 0 0 38 ]
      [ 1 36 42 ]
      [ 3 40 46 ]
      [ 5 44 50 ]
      [ 6 48 54 ]
      [ 7 52 32767 ]
    ];
  };

  networking.hostName = "RYOGA";
  networking.enableIPv6 = false;
  networking.networkmanager.enable = true;
  networking.networkmanager.wifi.powersave = false;
  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  sops.secrets = {
    ryoga-wifi-psk = {
      sopsFile = ./secrets/ryoga.json;
      format = "json";
      key = "ryoga-wifi-psk";
    };
    mauricio-hashed-password = {
      sopsFile = ./secrets/ryoga.json;
      format = "json";
      key = "mauricio-hashed-password";
      neededForUsers = true;
    };
    nix-modartt-username = {
      sopsFile = ./secrets/ryoga.json;
      format = "json";
      key = "nix-modartt-username";
    };
    nix-modartt-password = {
      sopsFile = ./secrets/ryoga.json;
      format = "json";
      key = "nix-modartt-password";
    };
    gemini-api-key = {
      sopsFile = ./secrets/gemini.env;
      format = "dotenv";
      key = "";
      mode = "0400";
      restartUnits = [ "opencode.service" "opencode-cli-wrapper.service" ];
    };
  };
  sops.templates.nix-env = {
    content = ''
      NIX_MODARTT_USERNAME=${config.sops.placeholder.nix-modartt-username}
      NIX_MODARTT_PASSWORD=${config.sops.placeholder.nix-modartt-password}
    '';
    restartUnits = [ "nix-daemon.service" ];
  };
  sops.templates.tatiana-nmconnection = {
    content = ''
      [connection]
      id=tatiana-B5
      type=wifi
      autoconnect=true
      interface-name=wlp0s20f3

      [wifi]
      bssid=D8:EC:5E:85:04:B5
      mode=infrastructure
      ssid=tatiana

      [wifi-security]
      auth-alg=open
      key-mgmt=wpa-psk
      psk=${config.sops.placeholder.ryoga-wifi-psk}

      [ipv4]
      method=auto

      [ipv6]
      method=auto
    '';
    path = "/etc/NetworkManager/system-connections/tatiana.nmconnection";
    mode = "0600";
    restartUnits = [ "NetworkManager.service" ];
  };

  networking.firewall.enable = false;
  programs.nm-applet.enable = true;
  programs.xss-lock.enable = true;

  programs.fuse.userAllowOther = true;

  programs.nix-ld.enable = true;

  console = {
    font = "Lat2-Terminus16";
    keyMap = "us";
  };


  i18n = {
    defaultLocale = "en_US.UTF-8";
    inputMethod = {
      type = "ibus";
      enable = true;
      ibus.engines = with pkgs.ibus-engines; [ table table-others ]; # https://github.com/NixOS/nixpkgs/issues/408662
    };
  };

  nix = common.nixConfig // {
    settings = common.nixConfig.settings // {
      accept-flake-config = true;
      extra-substituters = common.nixConfig.settings.extra-substituters ++ [ "https://mausch.github.io/secretspec/cache" ];
      extra-trusted-public-keys = [
        "mausch-secretspec-1:9RPSefpJCeOFiK0P1g28zfuG1r3p9QgNsIM4G+qU5fI="
      ];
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

  documentation = {
    enable = true;
    man.enable = true;
    dev.enable = true;
  };

  users = {
    mutableUsers = false;
    users.mauricio = {
      hashedPasswordFile = config.sops.secrets.mauricio-hashed-password.path;
      isNormalUser = true;
      home = "/home/mauricio";
      extraGroups = [ "wheel" "audio" "docker" "networkmanager" "libvirtd" "vboxusers" "video" "i2c" ];
    };
  };

fonts = {
  enableDefaultPackages = true;

  packages = with pkgs; [
    corefonts
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
    liberation_ttf
    fira-code
    fira-code-symbols
    # mplus-outline-fonts
    dina-font
    proggyfonts
    ubuntu-classic
    jetbrains-mono
    powerline-fonts
    unifont
    source-code-pro
    open-sans
    dejavu_fonts
    freefont_ttf
    # vistafonts
    weston
  ] ++ builtins.filter lib.attrsets.isDerivation (builtins.attrValues pkgs.nerd-fonts);

  fontconfig = {
    defaultFonts = {
      serif = [ "Ubuntu" ];
      sansSerif = [ "Ubuntu" ];
      monospace = [ "Ubuntu" ];
    };
  };
};

  location = {
    latitude = 51.5;
    longitude = 0.0;
  };

  environment.systemPackages = common-unstable.packages ++ [ pkgs-claude.claude-code ] ++ (with pkgs;
  [
      (handy.packages.${system}.default.overrideAttrs (old: {
        buildInputs = old.buildInputs ++ [ pkgs.sqlite ];
      }))
       terminal-web.packages.${system}.default
       secretspec.packages.${system}.default
       tailscale
       i2c-tools
      # pkgs-unstable.ollama

     # gui tools
     # gmtp
     xhost
     intel-gpu-tools
     pamixer
     pavucontrol
     pasystray
     arandr
     redshift
     qpdfview

     # https://www.reddit.com/r/NixOS/comments/6j9zlj/how_to_set_up_themes_in_nixos/djcvaco/
     arc-kde-theme
     adwaita-qt
     arc-theme
     arc-icon-theme
     kdePackages.kde-gtk-config
     kdePackages.breeze-gtk
     lxappearance

     # gui apps
     synergy
     firefox
     meld
     gimp
      exult-snapshot
     scummvm
     steam
     # aws-workspaces
     lutris
    #  (retroarch.override {
    #    cores = [
    #      libretro.dosbox
    #      libretro.mesen
    #      libretro.snes9x
    #      libretro.mupen64plus
    #      libretro.mame2003
    #    ];
    #  })
     pcmanfm

     # pianoteq.stage_6

     OVMFFull
     # pkgsPersonal.ilspy
     moonlight-qt
     keepassxc

     pkgs-unstable.antigravity-ide
     pkgs-unstable.antigravity-cli
     pkgs-unstable.zed-editor
   ]);

   environment.variables = {
     EDITOR = "gvim -f";
     MESA_LOADER_DRIVER_OVERRIDE = "iris";
   };

   environment.sessionVariables = {
     NIXPKGS_ALLOW_UNFREE = "1";
     OPENCODE_DISABLE_AUTOUPDATE = "true";
   };


   environment.etc = {
     "vimrc".text = ''
         set guifont=Ubuntu\ Mono\ 11
     '';


     "i3status-rs.toml".text = builtins.readFile ./i3status-rs.toml;
   };


  services.journald.settings.Journal.SystemMaxUse = "1G";

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = true;
    };
  };

  programs.ssh.extraConfig = common.sshExtraConfig;

  services.dbus = {
    enable = true; # https://github.com/NixOS/nixpkgs/issues/408662
    packages = [
      pkgs.dconf
    ];
  };
  services.openntpd.enable = true;
  services.fwupd.enable = true;
  services.udisks2.enable = true;

  services.tailscale.enable = true;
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
  powerManagement.resumeCommands = ''
    ${pkgs.systemd}/bin/systemctl try-restart tailscaled.service
  '';

  services.udev.extraRules =
  let
    xinput = "DISPLAY=:0 XAUTHORITY=/home/mauricio/.Xauthority ${pkgs.xinput}/bin/xinput";
    getBuiltinKeyboard = pkgs.writeScript "get-builtin-keyboard" ''
      #!/usr/bin/env ${pkgs.bash}/bin/sh
      ${xinput} | ${pkgs.ripgrep}/bin/rg 'AT Translated' | ${pkgs.ripgrep}/bin/rg keyboard | ${pkgs.gawk}/bin/awk '{print $7}' | ${pkgs.coreutils}/bin/cut -d'=' -f2
    '';
    float = pkgs.writeScript "float" ''
      #!/usr/bin/env ${pkgs.bash}/bin/sh
      set -x
      ${xinput} float $(${getBuiltinKeyboard})
    '';
    reattach = pkgs.writeScript "reattach" ''
      #!/usr/bin/env ${pkgs.bash}/bin/sh
      set -x
      ${xinput} reattach $(${getBuiltinKeyboard}) 3
    '';
    in
      ''
      # cable
      ACTION=="add", SUBSYSTEM=="input", ATTR{name}=="Keytron Keychron K2", \
        RUN+="${pkgs.bash}/bin/sh -c '${pkgs.coreutils}/bin/echo 0 | ${pkgs.coreutils}/bin/tee /sys/module/hid_apple/parameters/fnmode'"
      # bluetooth
      ACTION=="add", SUBSYSTEM=="input", ATTR{name}=="Keychron K2", \
        RUN+="${pkgs.bash}/bin/sh -c '${pkgs.coreutils}/bin/echo 0 | ${pkgs.coreutils}/bin/tee /sys/module/hid_apple/parameters/fnmode'"
      # cable
      ACTION=="add", SUBSYSTEM=="input", ATTR{name}=="Keytron Keychron K2", RUN+="${float}"
      # bluetooth
      ACTION=="add", SUBSYSTEM=="input", ATTR{name}=="Keychron K2", RUN+="${float}"
      # cable
      ACTION=="remove", SUBSYSTEM=="input", ENV{ID_SERIAL}=="Keytron_Keychron_K2", RUN+="${reattach}"
      # bluetooth
      ACTION=="remove", SUBSYSTEM=="input", ATTR{name}=="Keychron K2", RUN+="${reattach}"
      # wakeup
      ACTION=="add", SUBSYSTEM=="msr", RUN+="${reattach}"
    '';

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

  services.actkbd = {
    enable = true;
    bindings = [
      { keys = [ 225 ]; events = [ "key" ]; command = "${pkgs.brightnessctl}/bin/brightnessctl set 10%+"; }
      { keys = [ 224 ]; events = [ "key" ]; command = "${pkgs.brightnessctl}/bin/brightnessctl set 10%-"; }
      { keys = [ 29 56 106 ]; events = [ "key" ]; command = "${pkgs.xrandr}/bin/xrandr -o right"; }
      { keys = [ 29 56 103 ]; events = [ "key" ]; command = "${pkgs.xrandr}/bin/xrandr -o normal"; }
    ];
  };

  services.redshift = {
    enable = true;
  };

  services.flatpak.enable = true;
  xdg.portal.enable = true;
  # xdg.portal.extraPortals = [ pkgs.xdg-desktop-portal-gtk ];

  services.desktopManager.plasma6.enable = true;

  services.libinput = {
    enable = true;
    touchpad.naturalScrolling = false;
  };

  services.displayManager = {
    defaultSession = "none+i3";
    # defaultSession = "plasma";
  };


  services.xserver = {
    enable = true;
    xkb.layout = "us";
    synaptics.minSpeed = "2.5";

    displayManager = {
      sessionCommands = ''
        ${pkgs.xrdb}/bin/xrdb -merge <<EOF
          UXTerm*selectToClipboard: true
          UXTerm*background: black
          UXTerm*foreground: white
          UXTerm*renderFont: true
          UXTerm*faceName: DejaVu Sans Mono
          UXTerm*faceSize: 10
        EOF
      '';
    };

    windowManager.i3 = {
      enable = true;
      configFile = "/etc/i3.conf";
      extraSessionCommands = ''
        ${pkgs.dunst}/bin/dunst &
        ${pkgs.blueman}/bin/blueman-applet &
        ${pkgs.udiskie}/bin/udiskie -t &
        ${pasystray}/bin/pasystray &
        ${pkgs.ibus}/bin/ibus-daemon -d & # https://github.com/NixOS/nixpkgs/issues/408662
      '';
      extraPackages = with pkgs; [
        dmenu
        i3status-rust
        i3lock
        i3blocks
     ];
    };
  };

  services.desktopManager.gnome.enable = false;

  services.compton = {
    enable = true;
    backend = "glx";
    vSync = true;
  };

  environment.etc."i3.conf".source = ./i3.conf;

  security.sudo = {
    enable = true;
    extraConfig = ''
      Defaults:mauricio      !authenticate
    '';
  };

  services.earlyoom = {
    enable = true;
  };


  # This value determines the NixOS release with which your system is to be
  # compatible, in order to avoid breaking some software such as database
  # servers. You should change this only after NixOS release notes say you
  # should.
  services.claude-remote = {
    enable = true;
    user = "mauricio";
    projects = [
      "/home/mauricio/prg/elevate"
    ];
  };

  system.stateVersion = "19.03"; # Did you read the comment?

  virtualisation.docker = {
    enable = true;
    package = pkgs-unstable.docker;
    autoPrune.enable = false;
    listenOptions = [
      "/var/run/docker.sock"
      "0.0.0.0:2375"
    ];
  };
  environment.etc."docker/config.json".text = ''
    {"experimental": "enabled"}
  '';

  virtualisation.waydroid.enable = true;

  virtualisation.oci-containers.backend = "docker";

  programs.virt-manager.enable = true;

  # does not work, see https://gitlab.freedesktop.org/libfprint/libfprint/issues/89
  services.fprintd = {
    enable = true;
    package = fprintd.packages.${system}.default;
  };
  security.pam.services.i3lock.fprintAuth = false;
#  security.pam.services.login.fprintAuth = true;
#  security.pam.services.xscreensaver.fprintAuth = true;

  services.synergy.server = {
    enable = true;
    screenName = "RYOGA";
    autoStart = true;
  };

  environment.etc."synergy-server.conf".text = ''
    section: screens
      RYOGA:
      BUCHU:
      mauricio-Precision-Tower-5810:
    end
    section: links
      RYOGA:
        left = mauricio-Precision-Tower-5810
      mauricio-Precision-Tower-5810:
        right = RYOGA
    end
  '';

  services.autorandr.enable = true;

  networking.extraHosts = builtins.readFile ./extraHosts;

  systemd.services.nix-daemon.serviceConfig.EnvironmentFile = config.sops.templates.nix-env.path;

  # services.automatic-timezoned.enable = true;
  time.timeZone = "Europe/London";



  systemd.services.sshfs-buchu = {
    description = "SSHFS buchu";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    unitConfig = {
      StartLimitIntervalSec = 0;
    };
    serviceConfig = {
      Restart = "always";
      RestartSec = 10;
    };
    script = ''
      mkdir -p /mnt/sshfs-buchu || true
      ${pkgs.fuse}/bin/fusermount -uz /mnt/sshfs-buchu || true
      ${pkgs.util-linux}/bin/umount -f /mnt/sshfs-buchu || true
      ${pkgs.sshfs}/bin/sshfs -f -o allow_other root@buchu:/ /mnt/sshfs-buchu
    '';
  };

  systemd.services.sshfs-dell-tower = {
    description = "SSHFS dell-tower";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    unitConfig = {
      StartLimitIntervalSec = 0;
    };
    serviceConfig = {
      Restart = "always";
      RestartSec = 10;
    };
    script = ''
      mkdir -p /mnt/sshfs-dell-tower || true
      ${pkgs.fuse}/bin/fusermount -uz /mnt/sshfs-dell-tower || true
      ${pkgs.util-linux}/bin/umount -f /mnt/sshfs-dell-tower || true
      ${pkgs.sshfs}/bin/sshfs -f -o allow_other dell-tower:/ /mnt/sshfs-dell-tower
    '';
  };

  systemd.services.ssh-buchu = {
    description = "SSH buchu";
    requires = [ "tailscaled.service" ];
    after = [ "tailscaled.service" ];
    wantedBy = [ "multi-user.target" ];
    unitConfig = {
      StartLimitIntervalSec = 0;
    };
    serviceConfig = {
      Restart = "always";
    };
    script = ''
      ${pkgs.openssh}/bin/ssh -vNT \
        -L 0.0.0.0:32400:localhost:32400 \
        -i /home/mauricio/.ssh/id_rsa \
        root@buchu
    '';
  };

  systemd.services.rclone-gdrive = {
    description = "rclone google drive";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Environment = [ "PATH=/run/wrappers/bin:$PATH"];
      Type = "notify";
      Restart = "always";
      ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p /mnt/gdrive || true";
      ExecStart = ''
        ${pkgs-unstable.rclone}/bin/rclone mount \
          --config /root/.config/rclone/rclone.conf \
          --vfs-cache-mode writes \
          --umask 000 \
          --allow-other \
          gdrive:/ /mnt/gdrive
      '';
      ExecStop = "${pkgs.fuse}/bin/fusermount -uz /mnt/gdrive || true";
    };
  };

  systemd.services.rclone-gdrive-shared = {
    description = "rclone google drive shared with me";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Environment = [ "PATH=/run/wrappers/bin:$PATH"];
      Type = "notify";
      Restart = "always";
      ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p /mnt/gdrive-shared || true";
      ExecStart = ''
        ${pkgs-unstable.rclone}/bin/rclone mount \
          --config /root/.config/rclone/rclone.conf \
          --drive-shared-with-me \
          --vfs-cache-mode writes \
          --umask 000 \
          --allow-other \
          gdrive:/ /mnt/gdrive-shared
      '';
      ExecStop = "${pkgs.fuse}/bin/fusermount -uz /mnt/gdrive-shared || true";
    };
  };

  systemd.services.dropbox = {
    description = "rclone dropbox";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Environment = [ "PATH=/run/wrappers/bin:$PATH"];
      Type = "notify";
      Restart = "always";
      ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p /mnt/dropbox || true";
      ExecStart = ''
        ${pkgs-unstable.rclone}/bin/rclone mount \
          --config /root/.config/rclone/rclone.conf \
          --allow-other \
          dropbox:/ /mnt/dropbox
      '';
      ExecStop = "${pkgs.fuse}/bin/fusermount -uz /mnt/dropbox || true";
    };
  };

  systemd.services.onedrive = {
    description = "rclone onedrive";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Environment = [ "PATH=/run/wrappers/bin:$PATH"];
      Type = "notify";
      Restart = "always";
      ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p /mnt/onedrive || true";
      ExecStart = ''
        ${pkgs-unstable.rclone}/bin/rclone mount \
          --config /root/.config/rclone/rclone.conf \
          --allow-other \
          onedrive:/ /mnt/onedrive
      '';
      ExecStop = "${pkgs.fuse}/bin/fusermount -uz /mnt/onedrive || true";
    };
  };

  systemd.services.opencode = lib.recursiveUpdate common.opencodeService {
    serviceConfig.EnvironmentFile = config.sops.secrets.gemini-api-key.path;
  };

  systemd.services.pi-web = {
    description = "Pi coding agent web UI";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    environment = {
      HOME = "/home/mauricio";
      PATH = lib.mkForce "/run/current-system/sw/bin:/run/wrappers/bin";
    };
    serviceConfig = {
      User = "mauricio";
      WorkingDirectory = "/home/mauricio";
      ExecStart = "${pi-web.packages.${system}.default}/bin/pi-web --no-open --hostname 0.0.0.0 --port 30141";
      Restart = "on-failure";
      RestartSec = 5;
    };
  };

  systemd.services.opencode-cli-wrapper = {
    description = "OpenAI-compatible API for OpenCode";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    environment = {
      API_KEY = "123";
      HOST = "127.0.0.1";
      PORT = "3000";
      HOME = "/home/mauricio";
      OPENCODE_BIN = "${common.opencodePackage}/bin/opencode";
      OPENCODE_DISABLE_AUTOUPDATE = "true";
    };
    serviceConfig = {
      inherit (config.systemd.services.opencode.serviceConfig) User WorkingDirectory Environment;
      EnvironmentFile = config.sops.secrets.gemini-api-key.path;
      ExecStart = "${opencode-cli-wrapper.packages.${system}.default.overrideAttrs (old: {
        installPhase = builtins.replaceStrings
          [ "${opencode.packages.${system}.default}" ]
          [ "${common.opencodePackage}" ]
          (builtins.appendContext (builtins.unsafeDiscardStringContext old.installPhase)
            (builtins.removeAttrs (builtins.getContext old.installPhase)
              (map builtins.unsafeDiscardStringContext
                [ opencode.packages.${system}.default.drvPath (toString opencode.packages.${system}.default) ])));
      })}/bin/opencode-cli-wrapper";
      Restart = "on-failure";
      RestartSec = 5;
    };
  };

  systemd.services.codex = common-unstable.codexService;

  systemd.services.antigravity = common-unstable.antigravityService;

  services.avahi = {
    enable = true;
    settings.publish = {
      disable-publishing = false;
      publish-domain = true;
      publish-addresses = true;
    };
  };
}
]

{ config, pkgs, lib, opencode, system, hostName, pkgs-claude, pkgs-ollama, pkgs-unstable, ... }:
let common = import ./common.nix {
  inherit lib;
  inherit pkgs;
  inherit opencode system;
  pkgs-unstable = pkgs-unstable;
};
  sunshineEnsureCsrf = pkgs.writeShellApplication {
    name = "sunshine-ensure-csrf-origin";
    runtimeInputs = [ pkgs.coreutils pkgs.gnugrep ];
    text = ''
      config="$HOME/.config/sunshine/sunshine.conf"
      mkdir -p "$(dirname "$config")"
      touch "$config"
      if ! grep -q '^csrf_allowed_origins[[:space:]]*=' "$config"; then
        printf 'csrf_allowed_origins = https://192.168.1.235:47990\n' >> "$config"
      fi
    '';
  };
  mwoWine = import ./mwo/wine.nix { inherit pkgs; };
  mwoHelpers = import ./mwo/helpers.nix { inherit pkgs; };
in
{
  imports = [ ./claude-home.nix ];

  services.claude-remote = {
    enable = true;
    user = "mauricio";
    machineName = hostName;
    projects = [
      "/home/mauricio/prg/elevate"
    ];
  };

  home.packages = common.packages ++ [
    pkgs-claude.claude-code
    pkgs-unstable.zed-editor
    pkgs.sunshine
    (pkgs.writeShellApplication {
      name = "sunshine-install-udev";
      runtimeInputs = [ pkgs.coreutils pkgs.shadow ];
      text = ''
        install -m644 ${pkgs.sunshine}/lib/udev/rules.d/60-sunshine.rules /etc/udev/rules.d/60-sunshine.rules
        install -m644 ${pkgs.sunshine}/lib/modules-load.d/60-sunshine.conf /etc/modules-load.d/60-sunshine.conf
        udevadm control --reload-rules
        udevadm trigger --subsystem-match=misc
        usermod -aG input ${config.home.username}
      '';
    })
  ];

  services.ollama = {
    enable = true;
    package = pkgs-ollama.ollama;
    host = "127.0.0.1";
    port = 11434;
  };

  systemd.user.services.ollama.Service.Restart = "on-failure";

  services.redshift = {
    enable = true;
    latitude = "51.52";
    longitude = "-0.07";
  };

  home.file.".xprofile".text = ''
    ${pkgs.xset}/bin/xset s off
  '';

  home.file.".local/bin/mwo".source = pkgs.writeShellScript "mwo" ''
    export WINEPREFIX="$HOME/.local/share/mwo/prefix"
    export WINEDEBUG="''${MWO_WINE_DEBUG:--all,err+seh}"
    export DISPLAY="''${DISPLAY:-:0}"
    WINE="${mwoWine}/bin/wine"
    LOG="$HOME/.local/share/mwo/last-run.log"
    nixGL "$WINE" "${mwoHelpers}/bin/winemodes.exe" >/dev/null 2>&1
    cd "$WINEPREFIX/drive_c/Games/MWO/Bin64" || exit 1
    echo "=== mwo start $(date -Is) display=$DISPLAY ===" > "$LOG"
    nixGL "$WINE" 'C:\Games\MWO\Bin64\MWOClient.exe' "$@" >> "$LOG" 2>&1
    rc=$?
    echo "=== mwo exit code $rc at $(date -Is) ===" >> "$LOG"
    exit "$rc"
  '';

  home.file.".local/bin/mwo-portal".source = pkgs.writeShellScript "mwo-portal" ''
    export WINEPREFIX="$HOME/.local/share/mwo/prefix"
    export WINEDEBUG=-all
    export DISPLAY="''${DISPLAY:-:0}"
    WINE="${mwoWine}/bin/wine"
    nixGL "$WINE" "${mwoHelpers}/bin/winemodes.exe" >/dev/null 2>&1
    cd "$WINEPREFIX/drive_c/Program Files (x86)/Piranha Games/MWO Portal" || exit 1
    exec nixGL "$WINE" 'C:\Program Files (x86)\Piranha Games\MWO Portal\MWO Portal.exe' "$@"
  '';

  home.file.".local/bin/mwo-patch".source = pkgs.writeShellScript "mwo-patch" ''
    export WINEPREFIX="$HOME/.local/share/mwo/prefix"
    export WINEDEBUG=-all
    export DISPLAY="''${DISPLAY:-:0}"
    WINE="${mwoWine}/bin/wine"
    PORTAL="$WINEPREFIX/drive_c/Program Files (x86)/Piranha Games/MWO Portal"
    cd "$PORTAL" || exit 1
    nixGL "$WINE" PatchBot.exe production >/tmp/mwo-patch.log 2>&1 &
    PB=$!
    sleep 3
    nixGL "$WINE" "${mwoHelpers}/bin/handshake.exe" PatcherPipe 'PATCHER HANDSHAKE'
    wait "$PB"
  '';

  systemd.user.startServices = "sd-switch";

#  systemd.user.services.code-server = {
#    Unit = {
#      Description = "code-server";
#      After = [ "network-online.target" ];
#      Wants = [ "network-online.target" ];
#    };
#
#    Install = {
#      WantedBy = [ "default.target" ];
#    };
#
#    Service = {
#      Type = "simple";
#      ExecStart = "${pkgs.code-server}/bin/code-server --bind-addr 0.0.0.0:4444 --auth none";
#      Restart = "always";
#    };
#  };

  systemd.user.services.opencode =
    let svc = common.opencodeService;
    in
    {
      Unit.Description = svc.description;
      Service = {
        Type = svc.serviceConfig.Type;
        Restart = svc.serviceConfig.Restart;
        ExecStart = svc.serviceConfig.ExecStart;
        Environment = [ "PATH=/home/mauricio/.nix-profile/bin:/nix/var/nix/profiles/default/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" "OPENCODE_SERVER_PASSWORD=123456" ];
      };
      Install.WantedBy = svc.wantedBy;
    };

  systemd.user.services.synergy-client = {
    Unit.Description = "Synergy client";
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.synergy}/bin/synergyc -f -n mauricio-Precision-Tower-5810 ${common.synergy-server}";
    };
    Install.WantedBy = ["multi-user.target"];
  };

  systemd.user.services.sunshine = {
    Unit = {
      Description = "Sunshine game stream host";
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      Environment = [ "DISPLAY=:0" "XAUTHORITY=/run/user/1000/gdm/Xauthority" ];
      ExecStartPre = "${sunshineEnsureCsrf}/bin/sunshine-ensure-csrf-origin";
      ExecStart = "${pkgs.sunshine}/bin/sunshine";
      Restart = "on-failure";
      RestartSec = 10;
    };
    Install.WantedBy = ["default.target"];
  };

  # Haven't figured out how to make home-manager manage system services yet,
  # so here's a workaround:
  # sudo ln -s /home/mauricio/.config/systemd/user/zram.service /etc/systemd/system/zram.service
  # sudo systemctl enable zram

  systemd.user.services.zram =
    let script = pkgs.writeScript "start-zram" ''
#!/usr/bin/env sh
modprobe zram
echo zstd > /sys/block/zram0/comp_algorithm
echo 12G > /sys/block/zram0/disksize
mkswap /dev/zram0
swapon /dev/zram0
    '';
    in
    {
      Unit.Description = "Enable zram swap";
      Service = {
        Type = "oneshot";
        ExecStart = "${script}";
      };
      Install.WantedBy = ["multi-user.target"];
    };

  nixpkgs.config.allowUnfree = true;

  programs.home-manager.enable = true;

  home.username = "mauricio";
  home.homeDirectory = "/home/mauricio";

  # This value determines the Home Manager release that your
  # configuration is compatible with. This helps avoid breakage
  # when a new Home Manager release introduces backwards
  # incompatible changes.
  #
  # You can update Home Manager without changing this value. See
  # the Home Manager release notes for a list of state version
  # changes in each release.
  home.stateVersion = "20.09";
}

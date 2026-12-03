{ pkgs, ... }:

let
  repoRoot = "/run/media/mauricio/12TB/prg/git";
  gitConfig = pkgs.writeText "cgit-gitconfig" ''
    [safe]
    	directory = ${repoRoot}/*
    	directory = /srv/git/*
  '';
in

{
  systemd.tmpfiles.rules = [
    "d ${repoRoot} 0775 mauricio users - -"
    "L+ /srv/git - - - - ${repoRoot}"
  ];

  systemd.services.fcgiwrap-cgit-git = {
    requires = [ "run-media-mauricio-12TB.mount" ];
    after = [ "run-media-mauricio-12TB.mount" ];
    environment.GIT_CONFIG_GLOBAL = gitConfig;
  };

  services.cgit.git = {
    enable = true;
    nginx.virtualHost = "_";
    scanPath = repoRoot;
    gitHttpBackend.checkExportOkFiles = false;
    settings = {
      "enable-http-clone" = true;
      "readme" = [ "README.md" "README" ];
    };
  };
}

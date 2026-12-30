{ lib, opencode ? null, pkgs, pkgs-unstable ? pkgs, system ? pkgs.system }:
let
  opencode-web = if opencode == null || system != "x86_64-linux" then null else
    let
      p = pkgs-unstable;
      opencodeSrc = opencode.outPath;
      runeSrc = p.fetchFromGitHub {
        owner = "anomalyco";
        repo = "rune";
        rev = "591bc516d500b169855c176a50eab40f38c11dec";
        hash = "sha256-uohehumJeJS1fUV3nCdQYwJjmxa/8ZgfVw/RaGyNfJ0=";
      };
      buildWasm = { name, dir, outFile }: p.rustPlatform.buildRustPackage {
        pname = name;
        version = "0.1.0";
        src = runeSrc;
        cargoRoot = dir;
        cargoLock.lockFile = "${runeSrc}/${dir}/Cargo.lock";
        nativeBuildInputs = [ p.rustc p.cargo p.lld ];
        dontCargoInstall = true;
        doCheck = false;
        buildPhase = ''
          runHook preBuild
          export CARGO_TARGET_DIR="$TMPDIR/target"
          cd "${dir}"
          cargo build --release --locked --offline --target wasm32-unknown-unknown -j "$NIX_BUILD_CORES"
          runHook postBuild
        '';
        installPhase = ''
          runHook preInstall
          mkdir -p "$out"
          cp "$CARGO_TARGET_DIR/wasm32-unknown-unknown/release/${outFile}" "$out/"
          runHook postInstall
        '';
      };
      mermaid = buildWasm { name = "mermaid-wasm"; dir = "tools/mermaid-wasm"; outFile = "mermaid_wasm.wasm"; };
      spell = buildWasm { name = "spell-wasm"; dir = "tools/spell-wasm"; outFile = "spell_wasm.wasm"; };
      ghosttyVersion = "1.4.0-main+83fb956";
      ghosttyVtTarball = p.fetchurl {
        url = "https://tip.files.ghostty.org/83fb95624b0439ee660c2679b43b38c8b63769cd/libghostty-vt-source.tar.gz";
        hash = "sha256-7Veum5VYHIjyYU6XbB0/FGwC1EOjwmE5IA653m5kXrQ=";
      };
      zigToolchain = p.stdenvNoCC.mkDerivation {
        pname = "zig";
        version = "0.17.0";
        src = p.fetchurl {
          urls = [
            "https://ziglang.org/download/0.17.0/zig-x86_64-linux-0.17.0.tar.xz"
            "https://ziglang.freetls.fastly.net/zig-x86_64-linux-0.17.0.tar.xz"
            "https://pkg.hexops.org/zig/zig-x86_64-linux-0.17.0.tar.xz"
            "https://zigmirror.hryx.net/zig/zig-x86_64-linux-0.17.0.tar.xz"
            "https://zig.linus.dev/zig/zig-x86_64-linux-0.17.0.tar.xz"
          ];
          hash = "sha256-HL6d+fJ+a3jRTMvKQ7ZwOkBO957xxGPekB1/CI1OICY=";
        };
        nativeBuildInputs = [ p.xz ];
        dontConfigure = true;
        dontBuild = true;
        dontFixup = true;
        installPhase = ''
          mkdir -p "$out"
          cp -R ./* "$out/"
        '';
      };
      ghosttyVtZigCache = p.stdenvNoCC.mkDerivation {
        pname = "ghostty-vt-zig-cache";
        version = ghosttyVersion;
        src = ghosttyVtTarball;
        nativeBuildInputs = [ p.git p.cacert ];
        impureEnvVars = p.lib.fetchers.proxyImpureEnvVars ++ [ "GIT_PROXY_COMMAND" "SOCKS_SERVER" ];
        dontConfigure = true;
        dontFixup = true;
        buildPhase = ''
          export HOME="$TMPDIR"
          export SSL_CERT_FILE="${p.cacert}/etc/ssl/certs/ca-bundle.crt"
          export ZIG_GLOBAL_CACHE_DIR="$TMPDIR/zig-cache"
          mkdir -p "$ZIG_GLOBAL_CACHE_DIR"
          ${zigToolchain}/zig build \
            -Demit-lib-vt=true \
            -Doptimize=ReleaseFast \
            -Dsimd=true \
            -Dtarget=x86_64-linux-gnu.2.31 \
            -Dcpu=baseline \
            -Dversion-string=${ghosttyVersion} \
            -Dapp-runtime=none \
            -Demit-xcframework=false \
            -Demit-themes=false \
            --cache-dir "$TMPDIR/local-cache" \
            --prefix "$TMPDIR/prefix" \
            --help >/dev/null
        '';
        installPhase = ''
          mkdir -p "$out/p"
          cp "$TMPDIR/zig-cache"/p/*.tar.gz "$out/p/"
        '';
        outputHashAlgo = "sha256";
        outputHashMode = "recursive";
        outputHash = "sha256-uLbaDoikmVKYaTaRSqTss2QFd58h1TyeLYO51twy9AE=";
      };
      terminalWasm = p.rustPlatform.buildRustPackage {
        pname = "terminal-wasm";
        version = "0.1.0";
        src = "${opencodeSrc}/packages/desktop";
        cargoRoot = "tools/terminal-wasm";
        cargoLock.lockFile = "${opencodeSrc}/packages/desktop/tools/terminal-wasm/Cargo.lock";
        nativeBuildInputs = [ p.rustc p.cargo p.lld p.xz p.git p.cacert ];
        dontCargoInstall = true;
        doCheck = false;
        postPatch = ''
          patchShebangs apps/desktop/scripts scripts
        '';
        preBuild = ''
          mkdir -p "$TMPDIR/ghostty-src" "$TMPDIR/ghostty-vt-cache/zig-pkg-cache/p"
          tar -xzf ${ghosttyVtTarball} --strip-components=1 -C "$TMPDIR/ghostty-src"
          cp ${ghosttyVtZigCache}/p/*.tar.gz "$TMPDIR/ghostty-vt-cache/zig-pkg-cache/p/"
          chmod -R u+w "$TMPDIR/ghostty-src" "$TMPDIR/ghostty-vt-cache"
          export GHOSTTY_SOURCE_DIR="$TMPDIR/ghostty-src"
          export GHOSTTY_VT_CACHE_DIR="$TMPDIR/ghostty-vt-cache"
          export ZIG="${zigToolchain}/zig"
          export SSL_CERT_FILE="${p.cacert}/etc/ssl/certs/ca-bundle.crt"
        '';
        buildPhase = ''
          runHook preBuild
          export CARGO_TARGET_DIR="$TMPDIR/target"
          cd tools/terminal-wasm
          cargo build --release --locked --offline --target wasm32-unknown-unknown -j "$NIX_BUILD_CORES"
          runHook postBuild
        '';
        installPhase = ''
          runHook preInstall
          mkdir -p "$out"
          cp "$CARGO_TARGET_DIR/wasm32-unknown-unknown/release/terminal_wasm.wasm" "$out/"
          runHook postInstall
        '';
      };
    in
    p.rustPlatform.buildRustPackage {
      pname = "opencode-web";
      version = "2.6.7";
      src = "${opencodeSrc}/packages/desktop";
      cargoLock = {
        lockFile = "${opencodeSrc}/packages/desktop/Cargo.lock";
        outputHashes = {
          "rune-0.0.1" = "sha256-uohehumJeJS1fUV3nCdQYwJjmxa/8ZgfVw/RaGyNfJ0=";
          "psychoscript-0.9.0" = "sha256-uTNGxrulqKNyjryYfWK0Aqg3l8W+ufcFyt++iOaTYrM=";
        };
      };
      nativeBuildInputs = [ p.powershell p.nodejs p.wasm-bindgen-cli_0_2_129 p.lld p.git ];
      env = {
        OPENCODE_WEB_FAST = "1";
        OPENCODE_RUNE_VERSION = "2.6.7";
        OPENCODE_RUNE_BUILD_CHANNEL = "stable";
        WASM_BUDGET_RAW_MB = "0";
        MERMAID_WASM = "${mermaid}/mermaid_wasm.wasm";
        SPELL_WASM = "${spell}/spell_wasm.wasm";
        TERMINAL_WASM = "${terminalWasm}/terminal_wasm.wasm";
      };
      postPatch = ''
        patchShebangs apps/desktop/scripts scripts
        substituteInPlace scripts/web.ps1 \
          --replace-fail '$splitEnabled = -not $Dev' '$splitEnabled = $false'
        awk '
          /^\[\[patch\.unused\]\]/ { in_unused = 1; next }
          /^\[\[/ { in_unused = 0 }
          in_unused && /^name = "/ {
            sub(/^name = "/, ""); sub(/"$/, "");
            print
          }
        ' Cargo.lock | while IFS= read -r pkg; do
          sed -i "/^$pkg = { git = /d" Cargo.toml
        done
      '';
      dontCargoInstall = true;
      dontFixup = true;
      doCheck = false;
      buildPhase = ''
        runHook preBuild

        vendor_dir="$NIX_BUILD_TOP/cargo-vendor-dir"
        for paint_dir in "$vendor_dir"/rune-paint-*; do
          if [ -d "$paint_dir" ] && [ ! -f "$paint_dir/shaders/clip.wgsl" ]; then
            tmp_paint="$TMPDIR/$(basename "$paint_dir")"
            cp -RL "$paint_dir" "$tmp_paint"
            chmod -R u+w "$tmp_paint"
            mkdir -p "$tmp_paint/shaders"
            cp "$vendor_dir"/rune-render-*/src/shaders/*.wgsl "$tmp_paint/shaders/"
            rm -rf "$paint_dir"
            mv "$tmp_paint" "$paint_dir"
          fi
        done

        export HOME="$TMPDIR"
        pwsh -NoProfile -File scripts/web.ps1 -NoServe -Out "$NIX_BUILD_TOP/web-out"

        runHook postBuild
      '';
      installPhase = ''
        runHook preInstall
        mkdir -p "$out"
        cp -a "$NIX_BUILD_TOP/web-out"/. "$out/"
        runHook postInstall
      '';
    };
  opencode-base = if opencode == null then null else
    opencode.packages.${system}.default.overrideAttrs (old: lib.optionalAttrs (system == "x86_64-linux") {
      node_modules = old.node_modules.overrideAttrs {
        outputHash = "sha256-sEpEq1jjM71fbwWG5+zAj7if8V97k7hrPAZiTOAGBcA=";
      };
      postPatch = (old.postPatch or "") + ''
        substituteInPlace packages/cli/script/build.ts \
          --replace-fail '...(executablePath ? { executablePath } : {}),' 'executablePath: executablePath ?? process.execPath,'
        substituteInPlace packages/cli/script/build.ts \
          --replace-fail 'createWebSocketStream, extension, Receiver, Sender, subprotocol, WebSocket, WebSocketServer' 'createWebSocketStream, Receiver, Sender, WebSocket, WebSocketServer'
        # Workaround for https://github.com/anomalyco/opencode/issues/63250
        substituteInPlace packages/server/src/middleware/authorization.ts \
          --replace-fail 'return mode === undefined || mode === "navigate"' 'return mode === "navigate" || (mode === undefined && !(request.headers["user-agent"] ?? "").startsWith("Mozilla/"))'
      '';
      buildPhase = ''
        runHook preBuild
        cd ./packages/cli
        bun --bun ./script/build.ts --single --skip-install --skip-ripgrep
        runHook postBuild
      '';
      env = (old.env or { }) // {
        OPENCODE_TARGET = "linux-x64-baseline";
        OPENCODE_WEB_DIR = "${opencode-web}";
      };
    });
in
rec {

   # https://stackoverflow.com/a/54505212
  recursiveMerge = attrList:
    let f = attrPath:
      lib.zipAttrsWith (n: values:
        if builtins.tail values == []
          then builtins.head values
        else if builtins.all builtins.isList values
          then lib.unique (builtins.concatLists values)
        else if builtins.all builtins.isAttrs values
          then f (attrPath ++ [n]) values
        else builtins.last values
      );
    in f [] attrList;


   packages-cli = with pkgs; [
     xclip
     xsel
     rage
     # wol
     cifs-utils
     iptables
     killall
     # nix-du
     nix-prefetch-git
     tmux
     wget
     iotop
     linuxPackages.cpupower
     powertop
     pciutils
     usbutils
     lm_sensors
     wirelesstools
     # nmap-graphical
     pmutils
     glib
     ripgrep
     fd
     mmv
     go-mtpfs
     udiskie
     gsmartcontrol
     smartmontools
     mkpasswd
     openssl
     vim-full
     unzip
     zip
     unrar
     p7zip
     imagemagick
     mc
     screen
     ffmpeg
     docker-compose
     gitFull
     lazygit
     jq
     cpulimit
     coreutils-full
     nfs-utils
     # awscli2
      uv
     # telepresence
     nil
     rclone
      gh
      codex
     nnn
     # patch is broken
    #  ((nnn.override { withNerdIcons = true; }).overrideAttrs(oldAttrs: {
    #     nativeBuildInputs = (oldAttrs.nativeBuildInputs or [ ]) ++ [ pkgs.makeWrapper ];
    #     postInstall = ''
    #       ${oldAttrs.postInstall or ""}

    #       wrapProgram $out/bin/nnn \
    #         --prefix PATH : "${lib.makeBinPath [
    #           (coreutils.overrideAttrs (oldAttrs: rec {
    #             advcpmv-patch = fetchpatch {
    #               url = "https://raw.githubusercontent.com/jarun/advcpmv/master/advcpmv-0.9-9.6.patch";
    #               sha256 = lib.fakeSha256;
    #               # hash = "sha256-LRfb4heZlAUKiXl/hC/HgoqeGMxCt8ruBYZUrbzSH+Y=";
    #             };

    #             patches = (oldAttrs.patches or [ ]) ++ [ advcpmv-patch ];
    #           }))
    #         ]}" \
    #         --prefix NNN_COLORS : "1234" \
    #         --add-flags "-d -Q"
    #     '';
    #  }))
    ] ++ lib.optional (opencode != null) opencode-base;

  packages-gui = with pkgs; [

     remmina
     # synergy
     (chromium.override { commandLineArgs = "--enable-features=VaapiVideoDecoder"; })
     meld
     spotify
     dbeaver-bin
     # postman
     vlc
     krusader
     kdePackages.dolphin
     # plasma6Packages.kio-extras
     # peek
     # shutter
     nomacs

     (dotnetCorePackages.combinePackages [
        dotnetCorePackages.sdk_8_0
        dotnetCorePackages.sdk_9_0
        dotnetCorePackages.sdk_10_0
     ])

     # (import (fetchTarball https://github.com/nix-community/rnix-lsp/archive/23df7ab20b71896ac47da8dab6d4bcc6e8f994d5.tar.gz))

     (vscode-with-extensions.override {
       vscodeExtensions = (with vscode-extensions; [
        jnoortheen.nix-ide
        ms-vscode-remote.remote-containers
        ms-vscode-remote.remote-ssh
        vscode-extensions.ms-dotnettools.csdevkit
        # continue.continue
        # saoudrizwan.claude-dev
        # github.copilot
        # rooveterinaryinc.roo-cline
        # thenuprojectcontributors.vscode-nushell-lang
       ]
        ++ pkgs.vscode-utils.extensionsFromVscodeMarketplace [
          {
            name = "vscode-nushell-lang";
            publisher = "TheNuProjectContributors";
            version = "2.0.4";
            sha256 = "sha256-se39Zcy7WsTafe3m5QcWJkfRPXresNPLNiI8Oyx0G5I=";
          }
          {
            name = "gemini-cli-vscode-ide-companion";
            publisher = "Google";
            version = "0.20.0";
            hash = "sha256-gJ7ghOOrk4kvzReqfB6ZRhFonOdpJXcPh7voBgCwqPg=";
          }
        ]
      );
     })

  ];

  packages = packages-cli ++ packages-gui;

  sshExtraConfig = ''
      Host buchu
        HostName 192.168.1.190
        User root
        # IdentityFile /home/mauricio/.ssh/id_rsa
        IdentityFile /home/mauricio/.ssh/id_ed25519
        StrictHostKeyChecking no
        ServerAliveInterval 240

      Host buchu-tailscale
        HostName 100.70.118.82
        User mauricio
        IdentityFile /home/mauricio/.ssh/id_rsa
        StrictHostKeyChecking no
        ServerAliveInterval 240

      Host dell-tower
        HostName 192.168.1.235
        User mauricio
        IdentityFile /home/mauricio/.ssh/id_ed25519
        StrictHostKeyChecking no
        ServerAliveInterval 240
    '';

  nixConfig = {
    package = pkgs.nixVersions.nix_2_34;
    extraOptions = ''
      experimental-features = nix-command flakes
    '';
    settings = {
      cores = 0;
      max-jobs = "auto";
      trusted-users = [ "mauricio" ];
      extra-substituters = [ "https://handy-computer.cachix.org" ];
      trusted-public-keys = [
        "handy-computer.cachix.org-1:Sihzctn6DC0CJM5QeL+9nBEL3CL8c33m777C+eIv748="
        "cuda-maintainers.cachix.org-1:0dq3bujKpuEPMCX6U4WylrUDZ9JyUG0VpVZa7CNfq5E="
        "ryoga-builder:MWuu+bCxIMHHDypYJ/XndRi4c5ewCT9sacXfne2k1ls="
      ];
    };
    distributedBuilds = true;
  };

  synergy-server = "192.168.1.216";

  opencodePackage = opencode-base;

  opencodeService =
    {
      description = "opencode";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      serviceConfig = {
        Restart = "always";
        Type = "simple";
        Environment = [ "PATH=/run/current-system/sw/bin:/run/wrappers/bin:$PATH" "OPENCODE_DISABLE_AUTOUPDATE=true" "OPENCODE_SERVER_PASSWORD=123456" ];
        WorkingDirectory = "/home/mauricio/.local/share/opencode/server";
        ExecStart = ''${opencode-base}/bin/opencode serve --hostname 0.0.0.0 --port 4096'';
        User = "mauricio";
      };
    };

  codexService =
    {
      description = "Codex app-server with ChatGPT remote control";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      serviceConfig = {
        Restart = "on-failure";
        RestartSec = 10;
        Type = "simple";
        Environment = [ "PATH=/run/current-system/sw/bin:/run/wrappers/bin:$PATH" ];
        WorkingDirectory = "/home/mauricio";
        ExecStart = ''${pkgs.codex}/bin/codex app-server --remote-control --listen unix://'';
        User = "mauricio";
      };
    };

  antigravityService =
    {
      description = "Antigravity remote-control daemon";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      serviceConfig = {
        Restart = "on-failure";
        RestartSec = 10;
        Type = "simple";
        Environment = [ "HOME=/home/mauricio" "PATH=/run/current-system/sw/bin:/run/wrappers/bin" ];
        WorkingDirectory = "/home/mauricio";
        ExecStart = ''${pkgs.antigravity-cli}/bin/agy remote-control serve'';
        User = "mauricio";
      };
    };

}

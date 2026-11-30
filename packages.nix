# Dev packages for the second laptop (embedded / Zephyr / C++ / AOSP / electronics).
# Ported from the Arch list in ~/dotfiles/packages, with desktop/theme/LLM tools left out.
# Import from configuration.nix:  imports = [ ./packages.nix ];
#
# Needs ./appimages/ next to this file (~490 MB, copied from ~/Downloads/AppImages on Arch).
# If this dir ever becomes a flake + git repo, the AppImages must be `git add`ed (or use
# git-lfs), otherwise the flake can't see them.
{ pkgs, lib, ... }:

let
  user = "lyniks0611"; # change if the username differs on this laptop

  # --- AppImages from ~/Downloads/AppImages -------------------------------------------
  # nixpkgs has nrfconnect too, but at 5.3.1; this wraps the local 5.4.0 the same way.
  nrfconnect = pkgs.appimageTools.wrapType2 rec {
    pname = "nrfconnect";
    version = "5.4.0";
    src = ./appimages/nrfconnect-5.4.0-x86_64.AppImage;
    extraPkgs = p: [ p.segger-jlink-headless ];
    extraInstallCommands =
      let c = pkgs.appimageTools.extract { inherit pname version src; };
      in ''
        install -Dm444 ${c}/nrfconnect.desktop -t $out/share/applications
        install -Dm444 ${c}/nrfconnect.png -t $out/share/icons/hicolor/512x512/apps
        substituteInPlace $out/share/applications/nrfconnect.desktop \
          --replace-fail 'Exec=AppRun' 'Exec=nrfconnect'
      '';
  };

  # Not in nixpkgs.
  plotjuggler = pkgs.appimageTools.wrapType2 {
    pname = "plotjuggler";
    version = "3.999.3";
    src = ./appimages/PlotJuggler-3.999.3-x86_64.AppImage;
  };

  # Not in nixpkgs. This is an "anylinux" (uruntime + DwarFS) AppImage: appimageTools can't
  # unpack DwarFS, but the runtime is static-pie so it runs as-is.
  # ponytail: relies on FUSE (/run/wrappers/bin/fusermount3); if it won't mount, set
  # APPIMAGE_EXTRACT_AND_RUN=1 in the desktop Exec.
  pixelpulse2 = pkgs.runCommand "pixelpulse2" { } ''
    install -Dm755 ${./appimages/Pixelpulse2-anylinux-x86_64.AppImage} $out/bin/pixelpulse2
  '';

  appimageDesktopItems = [
    (pkgs.makeDesktopItem {
      name = "plotjuggler";
      desktopName = "PlotJuggler";
      exec = "plotjuggler";
      categories = [ "Development" "Science" ];
    })
    (pkgs.makeDesktopItem {
      name = "pixelpulse2";
      desktopName = "Pixelpulse2";
      comment = "ADALM1000 (M1K) SMU front-end";
      exec = "pixelpulse2";
      categories = [ "Development" "Electronics" ];
    })
  ];

  # --- Custom udev rules (from /etc/udev/rules.d on Arch, unowned there) ---------------
  # Not services.udev.extraRules: that lands in 99-local.rules, which runs AFTER
  # 73-seat-late.rules, so TAG+="uaccess" would silently do nothing.
  localUdevRules = pkgs.writeTextFile {
    name = "local-embedded-udev-rules";
    destination = "/etc/udev/rules.d/70-local-embedded.rules";
    text = ''
      # 53-adi-m1k-usb.rules: ADALM1000 (Pixelpulse2) + its SAM-BA bootloader
      SUBSYSTEM=="usb", ATTRS{idVendor}=="064b", ATTRS{idProduct}=="784c", MODE="0664", GROUP="plugdev", TAG+="uaccess"
      SUBSYSTEM=="usb", ATTRS{idVendor}=="03eb", ATTRS{idProduct}=="6124", MODE="0664", GROUP="plugdev", TAG+="uaccess"

      # 70-exg-mcxa156.rules: NXP MCU-Link (CMSIS-DAP) + Zephyr default USB VID:PID
      SUBSYSTEM=="usb", ATTR{idVendor}=="1fc9", ATTR{idProduct}=="0143", TAG+="uaccess"
      KERNEL=="hidraw*", ATTRS{idVendor}=="1fc9", ATTRS{idProduct}=="0143", TAG+="uaccess"
      SUBSYSTEM=="usb", ATTR{idVendor}=="2fe3", ATTR{idProduct}=="0ee9", TAG+="uaccess"

      # 70-uno-r4-wifi.rules: Arduino UNO R4 WiFi
      SUBSYSTEM=="usb", ATTR{idVendor}=="2341", ATTR{idProduct}=="1002", TAG+="uaccess"
      KERNEL=="hidraw*", ATTRS{idVendor}=="2341", ATTRS{idProduct}=="1002", TAG+="uaccess"
    '';
  };
in
{
  nixpkgs.config = {
    allowUnfree = true; # unrar, arduino-ide, segger-jlink, nrfutil, nrfconnect
    segger-jlink.acceptLicense = true; # also covers segger-jlink-headless (nrfutil/nrfconnect)
    # The J-Link GUI tools (JFlash, JLinkConfig...) bundle EOL Qt4, which nixpkgs marks insecure.
    # Predicate instead of permittedInsecurePackages so it survives J-Link version bumps.
    # ponytail: replaces the default predicate; if configuration.nix sets
    # permittedInsecurePackages too, fold those names in here.
    allowInsecurePredicate = p: lib.getName p == "segger-jlink-qt4";
  };

  environment.systemPackages = with pkgs; [
    # --- C / C++ (keep in step with Arch, see notes at the bottom) ---
    (lib.hiPrio gcc) # gcc and clang both ship cc/c++/ld; make cc = gcc like on Arch
    gnumake pkg-config autoconf automake libtool # base-devel
    clang clang-tools # clang-tools = clangd + clang-format + clang-tidy, wrapped with Nix include paths
    cmake ninja ccache bear # bear: compile_commands.json for plain Makefile projects
    gdb

    # --- other toolchains ---
    rustup
    jdk
    (python3.withPackages (ps: with ps; [ pip matplotlib scipy jupyterlab notebook ]))
    pipx uv

    # --- embedded / electronics ---
    arduino-cli arduino-ide platformio-core
    segger-jlink # full pack incl. GUI; /usr/bin/JLinkExe on Arch is V982, nixpkgs may lag a bit
    (nrfutil.withExtensions [ "nrfutil-device" "nrfutil-sdk-manager" "nrfutil-toolchain-manager" ])
    nrfconnect plotjuggler pixelpulse2
    openocd
    picocom putty
    qemu
    librecad octave

    # --- needed for the stated use, not on the Arch list ---
    git-repo android-tools                     # AOSP: repo, adb/fastboot
    dtc dfu-util gperf                         # Zephyr host deps (west comes from the Zephyr venv)

    # --- git / editors ---
    git gh lazygit
    neovim vim nano micro
    bash-language-server lua-language-server
    nodejs # Mason installs pyright/jsonls/yamlls/ts_ls via npm
    vscodium # VS Code without Microsoft's Copilot integration (see C/C++ note below)

    # --- CLI utils ---
    tmux ripgrep fd bat eza jq tree stow tldr glow pandoc
    htop btop ncdu gdu sysstat strace inotify-tools
    zoxide atuin
    rsync rclone sshfs wget aria2
    _7zz unzip unrar

    # --- hardware / disks (SD cards, flashing) ---
    usbutils dosfstools gptfdisk gparted exfatprogs ntfs3g mtools hdparm

    # --- network ---
    nmap tcpdump netcat-openbsd wireguard-tools openvpn

    # --- docs / misc apps ---
    zathura sioyek firefox bitwarden-desktop   # sioyek: /opt/appimages/Sioyek.AppImage on Arch
    lazydocker
  ] ++ appimageDesktopItems;

  # Things that are NixOS options instead of packages on Arch.
  programs.zsh.enable = true;
  virtualisation.docker.enable = true;
  services.locate.enable = true; # plocate

  # `appimage-run foo.AppImage` for any other AppImage. binfmt left off on purpose: it would
  # hijack the anylinux Pixelpulse2 image, which appimage-run can't unpack.
  programs.appimage.enable = true;

  # Prebuilt glibc binaries that tools download at runtime don't run on NixOS without this:
  # PlatformIO toolchains (~/.platformio), arduino-cli cores, Zephyr SDK, nRF toolchains
  # (~/ncs/toolchains), Mason LSPs in nvim, VS Code extensions (cpptools, codelldb, nRF Connect).
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [ libusb1 hidapi ncurses ]; # merged with the default set
  };

  services.udev.packages = with pkgs; [
    nrf-udev               # 71-nrf.rules + 99-mm-nrf-blacklist.rules
    platformio-core.udev   # 99-platformio-udev.rules (most Arduino/ESP/STM boards)
    segger-jlink           # 99-jlink.rules
    openocd                # 60-openocd.rules (CMSIS-DAP, ST-Link, FTDI...)
    teensy-udev-rules      # 00-teensy.rules (identical to the Arch copy)
    localUdevRules         # ADALM1000, MCU-Link, Zephyr USB, UNO R4 WiFi
  ]; # adb/fastboot covered by systemd uaccess

  users.groups.plugdev = { }; # NixOS doesn't create it; the ADALM1000 rule uses it
  users.users.${user}.extraGroups = [ "dialout" "plugdev" "docker" ];
}

# =========================================================================================
# C / C++ setup: make it the same on Arch and NixOS
# =========================================================================================
# One toolchain story on both machines:
#   compiler  cc = gcc, clang/clang++ also installed (Arch: gcc + clang; here: hiPrio gcc)
#   LSP       clangd from the SYSTEM package (Arch: `clang`, NixOS: `clang-tools`)
#   format    clang-format from the same package, driven by each project's .clang-format
#   build     cmake + ninja (+ ccache), always -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
#   debug     gdb (host), arm-zephyr-eabi-gdb from the Zephyr SDK / NCS toolchain (target)
#
# nvim (~/.config/nvim/lua/plugins/lsp.lua): `clangd = {}` is in `servers`, so
#   mason-tool-installer downloads its own clangd. On NixOS that binary only runs via
#   nix-ld and doesn't know Nix's libc/libstdc++ paths (-> "'stdio.h' not found");
#   on Arch it's a different clangd version from /usr/bin/clangd. Fix on both: keep
#   clangd out of the mason ensure_installed list and set it up with
#   require('lspconfig').clangd.setup{ capabilities = capabilities } so PATH's clangd is used.
# nvim: format_on_save is disabled for c/cpp (lua/plugins/editor.lua) while VS Code has no
#   C formatter set at all -> both effectively "format manually". Fine; just keep it that way
#   on both rather than enabling it in only one editor.
# nvim F5 (lua/core/keymaps.lua) compiles single files with clang/clang++; that works the
#   same on both machines.
#
# VS Code: Arch uses visual-studio-code-bin with ms-vscode.cpptools + nRF Connect pack.
#   cpptools is Microsoft-licensed and not on Open VSX, so VSCodium here can't get it.
#   Uniform option: use llvm-vs-code-extensions.vscode-clangd on BOTH (disable cpptools
#   IntelliSense on Arch: "C_Cpp.intelliSenseEngine": "disabled"). Check Open VSX for the
#   nRF Connect extension before relying on VSCodium for NCS work; if it's missing, switch
#   `vscodium` -> `vscode` above.
#
# Arch side, to match this file (not installed there today):
#   sudo pacman -S ccache gperf dfu-util openocd bear
#   /etc/udev/rules.d/60-openocd.rules is a 0-byte file, which MASKS
#   /usr/lib/udev/rules.d/60-openocd.rules -> openocd's rules are off. Delete it after
#   installing openocd.
#
# Skipped on purpose (Arch-only rules, not dev hardware): 60-ltt2go-udev.rules (tpm2-tss),
#   60-ddcutil-i2c.rules (ddcutil). Codex desktop (Downloads/AppImages/codex-desktop-linux,
#   has its own flake.nix) left out with the other LLM tools.

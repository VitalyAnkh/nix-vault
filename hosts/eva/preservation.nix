# hosts/muon/preservation-users.nix also calls this file as a function, to copy
# the user list: pass it any argument added here.
{
  config,
  lib,
  preservation,
  pkgs,
  myvars,
  ...
}:
let
  inherit (myvars) username;
  # KConfig replaces files atomically. Keep the link target writable from first launch.
  okularConfig = name: {
    file = ".config/${name}";
    how = "symlink";
    createLinkTarget = true;
    mode = "0600";
  };
in
{
  imports = [
    preservation.nixosModules.default
  ];

  preservation.enable = true;

  environment.systemPackages = [
    # `sudo ncdu -x /`
    pkgs.ncdu
  ];

  # There are two ways to clear the root filesystem on every boot:
  ##  1. use tmpfs for /
  ##  2. (btrfs/zfs only)take a blank snapshot of the root filesystem and revert to it on every boot via:
  ##     boot.initrd.postDeviceCommands = ''
  ##       mkdir -p /run/mymount
  ##       mount -o subvol=/ /dev/disk/by-uuid/UUID /run/mymount
  ##       btrfs subvolume delete /run/mymount
  ##       btrfs subvolume snapshot / /run/mymount
  ##     '';
  #
  #  See also https://grahamc.com/blog/erase-your-darlings/

  # NOTE: preservation only mounts the directory/file list below to /persistent
  # If the directory/file already exists in the root filesystem you should
  # move those files/directories to /persistent first!
  preservation.preserveAt."/persistent" = {
    directories = [
      "/etc/NetworkManager/system-connections"
      # Mount in initrd: NixOS copies mode-carrying /etc entries (such as
      # authorized_keys.d) during stage-2 activation, which runs before systemd
      # starts. A mount created by preservation.target comes later and would hide
      # those copies behind the previous `switch`, so key changes only applied on
      # `switch`, never on `boot` + reboot (upstream 560a6cc2).
      {
        directory = "/etc/ssh";
        inInitrd = true;
      }
      "/etc/nix/inputs"
      "/etc/secureboot" # lanzaboote - secure boot
      # my secrets
      "/etc/agenix/"

      "/var/log"
      # preserve davfs2 cache to keep WebDAV mounts from shifting load into RAM
      "/var/cache/davfs2"
      # General scratch space. It is re-creatable and can grow large, so keep it
      # off the root tmpfs and on the persistent volume. Contents only
      # accumulate between reboots: the tmpfiles rule below wipes it at boot.
      # World-writable scratch, so harden the bind mount like /tmp; the mode
      # must stay 1777 to match that `D!` rule.
      {
        directory = "/var/tmp";
        mode = "1777";
        mountOptions = [
          "nosuid"
          "nodev"
        ];
      }

      # VR_TODO: for proxy apps run with sudo
      "/root/.local"
      "/root/.config"

      # system-core
      {
        directory = "/var/lib/nixos";
        inInitrd = true;
      }
      "/var/lib/systemd"
      # upower's battery history of wireless devices
      "/var/lib/upower"
      {
        directory = "/var/lib/private";
        mode = "0700";
      }

      # containers
      "/var/lib/docker"
      "/var/lib/cni"
      "/var/lib/containers"

      # other data
      "/var/lib/flatpak"

      # virtualisation
      "/var/lib/libvirt"
      "/var/lib/lxc"
      "/var/lib/lxd"
      "/var/lib/qemu"
      # "/var/lib/waydroid"

      # network
      "/var/lib/tailscale"
      "/var/lib/bluetooth"
      "/var/lib/NetworkManager"
      "/var/lib/iwd"

      # CUPS state (the print spool lives in /var/spool/cups, not here)
      "/var/lib/cups"
      # logrotate state. Persist the directory: a single-file bind mount cannot
      # be replaced by logrotate's atomic rename() (EBUSY).
      "/var/lib/logrotate"
    ]
    # State of daemons that not every host importing this file runs (muon).
    # power-profiles-daemon keeps the power mode chosen in GNOME (state.ini).
    ++ lib.optional config.services.power-profiles-daemon.enable "/var/lib/power-profiles-daemon"
    # OpenRGB SDK server settings and profiles
    ++ lib.optional config.services.hardware.openrgb.enable "/var/lib/OpenRGB";
    files = [
      # auto-generated machine ID
      {
        file = "/etc/machine-id";
        inInitrd = true;
      }
    ];

    # the following directories will be passed to /persistent/home/$USER
    users.${username} = {
      commonMountOptions = [
        "x-gvfs-hide"
      ];
      directories = [
        # ======================================
        # XDG Directories
        # ======================================

        "Desktop"
        "Downloads"
        "Music"
        "Pictures"
        "Documents"
        "Videos"

        # NOTE: do NOT persist ~/.local/share/Trash here. The trash crate (nushell
        # `rm --trash`) picks the home trash only when the file's mount topdir equals
        # the trash dir's topdir; a bind-mounted Trash dir would make files straight
        # under $HOME fail with EACCES (it would try /.Trash-$uid). The home trash
        # persists anyway, inside the persisted ~/.local/share below; eva and muon
        # turn off the trash-empty timer (modules/nixos/base/trash.nix) for that reason.

        # ======================================
        # Codes / Work / Playground
        # ======================================
        "projects"
        "nix-vault"
        "tmp"

        # android tools
        "Android"
        # Android Studio
        ".config/Google"
        {
          directory = ".android"; # ADB host keys, also for Quest USB authorization
          mode = "0700";
        }

        # Gemini and Antigravity project data.
        ".gemini"

        "Zotero"
        ".zotero"

        # Nutstore sync folder
        "nutstore_files"
        "Nutstore Files"
        ".nutstore"

        # lean prover
        ".elan"

        # some cache, like clipboard history, sccache, and Dolphin Anty's
        # runtime caches under `.cache/dolphin_anty` / `.cache/appimage-run`
        ".cache"

        # Warp config. The packaged Linux build is the OSS channel, whose
        # runtime app id uses the `warp-oss` XDG namespace.
        ".config/warp-terminal"
        ".config/warp-oss"

        # gnome configurations
        ".config/dconf"

        # Native mihomo configuration contains subscription metadata and the
        # generated runtime config; keep it outside the Nix store.
        {
          directory = ".config/mihomo";
          mode = "0700";
        }
        {
          directory = ".config/wivrn";
          mode = "0700";
        }

        ".config/clash-nyanpasu"
        ".config/hiddify"
        ".config/flclash"
        ".local/share/io.github.clash-verge-rev.clash-verge-rev"
        ".local/share/clash-verge"

        # ======================================
        # Nix / Home Manager Profiles
        # ======================================

        ".local/state/home-manager"
        ".local/state/nix/profiles"
        ".local/state/noctalia"
        {
          directory = ".local/state/tuios";
          mode = "0700";
        }
        {
          directory = ".local/share/tuios";
          mode = "0700";
        }
        ".config/tuios"
        ".local/share/nix"
        ".cache/nix"
        ".cache/nixpkgs-review"

        # ======================================
        # IDE / Editors
        # ======================================

        # doomemacs
        ".config/emacs"
        ".local/share/doom"
        ".local/share/emacs"
        "org" # org files

        # neovim plugins(wakatime & copilot)
        ".wakatime"
        ".config/github-copilot"

        # vscode
        ".vscode"
        ".config/Code"
        ".vscode-insiders"
        ".config/Code - Insiders"

        # godot
        ".config/godot"

        # nvidia profiling tools: nsight-system and nsight-compute
        ".config/NVIDIA Corporation/"
        ".nsightsystems"
        ".nsightcompute"

        # The editor shares ~/.grok with the CLI, but keeps a private Electron profile.
        ".grok"
        {
          directory = ".config/Grok Build";
          mode = "0700";
        }

        # zed editor
        ".config/zed"
        ".local/share/zed"

        # Antigravity Hub keeps Electron data here and the active credential
        # scope in the separate, lowercase XDG directory. Projects are in .gemini.
        ".config/Antigravity"
        ".antigravity"
        {
          directory = ".config/antigravity";
          mode = "0700";
        }

        # ======================================
        # Unreal Engine / Epic Games
        # ======================================

        # Unreal/Epic store user config under `~/.config` (stateless root needs these persisted)
        ".config/Epic"
        ".config/Unreal Engine"

        # ai agents
        ".agents"
        ".config/agents"
        ".claude"
        # Grok Bot desktop app (llm-agents `grok-bot`). It keeps two trees, both
        # of which it creates 0700: the Electron user data directory, named
        # after the app's productName, holds the login session, and ~/.grokbot
        # is its own data root (marked by .grokbot-data-root-v1). Its Chromium
        # cache under ~/.cache is covered by the preserved `.cache` above.
        {
          directory = ".config/Grok Bot";
          mode = "0700";
        }
        {
          directory = ".grokbot";
          mode = "0700";
        }
        ".config/codex-desktop"
        ".config/Codex"
        ".codex"
        ".clawdbot"
        ".config/opencode"
        ".local/share/opencode"
        ".local/state/opencode"
        # ctx7 docs lookup login
        {
          directory = ".config/context7";
          mode = "0700";
        }
        ".kimi"
        ".kimi-code"
        # DeepSeek Harness (dsh) keeps sessions, credentials, profiles, and
        # cache together under DSH_HOME, which defaults to ~/.dsh.
        ".dsh"
        ".pi"
        ".local/state/codex-desktop"
        # magpie (its own release flake). ~/.config/magpie holds the providers
        # and API keys, subscription sign-ins and caller keys (0600 files),
        # the gateway's usage and routing history, and what it changed in
        # each agent's own config, which it needs to put those back. Its
        # cache and log are under the preserved .cache and .local/state.
        {
          directory = ".config/magpie";
          mode = "0700";
        }
        # Orca ADE (llm-agents), distinct from OrcaSlicer
        ".orca"
        ".config/Orca"
        ".config/orca"
        # ZCode ADE (llm-agents)
        ".zcode"
        ".config/ZCode"
        ".config/zcode"

        # nvim
        ".local/share/nvim"
        ".local/state/nvim"

        # helix & steel
        ".local/share/steel"

        # Joplin
        ".config/joplin" # tui client
        ".config/Joplin" # joplin-desktop

        # Dolphin Anty
        ".config/dolphin_anty"

        # Obsidian app-level system folder on Linux.
        # Vault-local `.obsidian` stays with the preserved vault directory itself.
        ".config/obsidian"

        # WPS stores its user data under the already preserved .local/share/Kingsoft.
        {
          directory = ".config/Kingsoft";
          how = "symlink";
          createLinkTarget = true;
          configureParent = false;
          mode = "0700";
        }

        ".local/share/jupyter"
        ".ipython"

        # qbittorrent
        ".config/qBittorrent"
        ".local/share/qBittorrent"
        ".yema"

        # vlc
        ".config/vlc/"
        # mpv
        ".config/mpv/"

        # go-musicfox: Home Manager resets config.toml on each rebuild; this keeps
        # the runtime themes/ directory and the edits between rebuilds. Its login
        # cookie, library database and logs are under the preserved .local/share
        # and .local/state.
        ".config/go-musicfox"

        # wine
        ".wine"

        # ======================================
        # Cloud Native
        # ======================================
        {
          # pulumi - infrastructure as code
          directory = ".pulumi";
          mode = "0700";
        }
        {
          directory = ".aws";
          mode = "0700";
        }
        {
          directory = ".aliyun";
          mode = "0700";
        }
        {
          directory = ".config/gcloud";
          mode = "0700";
        }
        {
          # google-colab-cli: settings.json, active runtime tokens in
          # sessions.json, history/*.jsonl, and colab.log (OAuth2 token is in
          # GNOME Keyring under .local/share/keyrings).
          directory = ".config/colab-cli";
          mode = "0700";
        }
        {
          directory = ".config/gh";
          mode = "0700";
        }
        {
          directory = ".docker";
          mode = "0700";
        }
        {
          directory = ".kube";
          mode = "0700";
        }
        {
          directory = ".config/modal";
          mode = "0700";
        }
        ".terraform.d/plugin-cache" # terraform's plugin cache

        # ======================================
        # language package managers
        # ======================================
        ".npm" # typsescript/javascript
        "go"
        ".cargo" # rust
        ".rustup"
        ".m2" # java maven
        ".gradle" # java gradle
        # python pipx
        ".local/pipx"
        ".local/bin"
        # python uv
        ".local/share/uv"
        ".cache/uv"

        # ======================================
        # Security
        # ======================================

        {
          directory = ".gnupg";
          mode = "0700";
        }
        {
          directory = ".ssh";
          mode = "0700";
        }
        {
          directory = ".pki";
          mode = "0700";
        }

        ".local/share/password-store"
        # gnmome keyrings
        ".local/share/keyrings"

        # ======================================
        # Games / Media
        # ======================================

        "Games"
        ".steam"
        ".config/MangoHud"
        ".config/blender"
        ".config/LDtk"
        ".config/heroic"
        ".local/share/umu"

        ".local/share/Steam"
        ".local/state/Heroic"

        ".local/share/tiled"
        ".local/share/GOG.com"
        ".local/share/StardewValley"
        ".local/share/feral-interactive"
        ".local/share/orca-slicer"
        ".config/OrcaSlicer"

        # Bambu Studio - 3D Printer Slicer
        ".local/share/bambu-studio"
        ".config/BambuStudio"

        # ======================================
        # Meeting / Remote Desktop / Recording
        # ======================================
        ".zoom"
        ".config/obs-studio"
        ".config/Moonlight Game Streaming Project"
        ".config/sunshine"
        ".config/freerdp"

        # Feishu (pkgs/feishu). Run in a scratch home, it keeps its settings,
        # login state and local databases in ~/.config/LarkShell and its
        # Chromium caches in ~/.cache/LarkShell, which the preserved .cache
        # above covers, as .pki covers its NSS database. Keep it private like
        # other Chromium user data directories.
        {
          directory = ".config/LarkShell";
          mode = "0700";
        }

        # Unofficial NetEase UU Remote host (modules.desktop.uuRemote). Holds
        # config.json (0600: account token plus this machine's device identity),
        # host_settings.json, env.conf and the recovery records. Keep it private
        # and strictly per host: two hosts carrying the same device identity
        # keep kicking each other out of the room.
        {
          directory = ".config/uuremote";
          mode = "0700";
        }

        ".config/remmina"
        ".local/share/remmina"

        # ======================================
        # browsers
        # ======================================
        ".mozilla"
        ".config/google-chrome"
        ".cache/google-chrome"
        ".config/chromium"
        ".cache/chromium"
        ".config/microsoft-edge"
        ".cache/microsoft-edge"
        ".config/BraveSoftware/Brave-Origin"
        ".config/RoxyBrowser"
        ".cache/RoxyBrowser"
        ".roxybrowser"

        # ======================================
        # CLI data
        # ======================================
        ".local/share/atuin"
        ".local/share/zoxide"
        ".local/share/direnv"
        ".local/share/k9s"
        ".cache/tealdeer" # tldr

        # ======================================
        # Containers
        # ======================================
        ".local/share/containers"
        ".local/share/flatpak"
        # flatpak/nixpak app's data
        ".var"

        # ======================================
        # xdg data home & state home
        # Used by:
        #  neovim, flatpak, autin, fcitx5, etc...
        # ======================================
        # XDG_DATA_HOME
        ".local/share"
        # XDG_STATE_HOME
        ".local/state"

        # ======================================
        # Misc
        # ======================================

        # Audio
        ".config/pulse"
        ".local/state/wireplumber"
        # EasyEffects 8 keeps its settings (a KConfig database) here; presets,
        # autoload profiles and impulse responses live under .local/share above.
        ".config/easyeffects"

        # flatpak app's data
        ".var"

        # Digital Painting
        ".local/share/krita"

        # Japanese IME
        ".config/mozc" # used by fcitx5-mozc

        # Vinput voice input (fcitx5-vinput): core config.json. Its sherpa-onnx
        # models (~/.local/share/vinput/models/) are under .local/share above.
        # Without both the daemon starts with "Local ASR provider model is not
        # configured" after every reboot. Setup commands:
        # home/linux/gui/base/vinput/README.md
        ".config/vinput"

        ".config/nushell"
      ]
      # OpenRGB GUI settings, profiles and plugins
      ++ lib.optional config.services.hardware.openrgb.enable ".config/OpenRGB";
      files = [
        {
          file = ".wakatime.cfg";
          how = "symlink";
        }
        {
          file = ".config/zoomus.conf";
          how = "symlink";
        }
        {
          file = ".config/zoom.conf";
          how = "symlink";
        }
        (okularConfig "okularrc") # Recent Files
        (okularConfig "okularpartrc")
        {
          file = ".claude.json";
          how = "bindmount";
        }
      ];
    };
  };

  # Create some directories with custom permissions.
  #
  # In this configuration the path `/home/<user>/.local` is not an immediate parent
  # of any persisted file so it would be created with the systemd-tmpfiles default
  # ownership `root:root` and mode `0755`. This would mean that the user
  # could not create other files or directories inside `/home/<user>/.local`.
  #
  # Therefore systemd-tmpfiles is used to prepare such directories with
  # appropriate permissions.
  #
  # Note that immediate parent directories of persisted files can also be
  # configured with ownership and permissions from the `parent` settings if
  # `configureParent = true` is set for the file.
  systemd.tmpfiles.settings.preservation =
    let
      permission = {
        user = username;
        group = "users";
        mode = "0755";
      };
      homePermission = permission // {
        mode = "0700";
      };
    in
    {
      "/home/${username}".d = homePermission;
      "/home/${username}/.config".d = permission;
      "/home/${username}/.cache".d = permission;
      "/home/${username}/.local".d = permission;
      "/home/${username}/.local/share".d = permission;
      "/home/${username}/.local/state".d = permission;
      "/home/${username}/.local/state/nix".d = permission;
      "/home/${username}/.terraform.d".d = permission;
    };

  # Keep logrotate's state inside the directory preserved above instead of the
  # default /var/lib/logrotate.status, which lives on the tmpfs root and is lost
  # at every boot.
  services.logrotate.extraArgs = [
    "--state"
    "/var/lib/logrotate/status"
  ];

  # /var/tmp is re-creatable scratch, but it must not consume RAM, so it is
  # bind-mounted onto the persistent volume above. Wipe it at boot (mirrors
  # nixpkgs `boot.tmp.cleanOnBoot` for /tmp) so contents only accumulate
  # between reboots.
  #
  # Crash dumps live in the persisted /var/lib/systemd and can contain secrets
  # copied out of process memory, so don't keep them across reboots either.
  systemd.tmpfiles.rules = [
    "D! /var/tmp 1777 root root"
    "D! /var/lib/systemd/coredump 0755 root root"
  ];

  # systemd-machine-id-commit.service would fail but it is not relevant
  # in this specific setup for a persistent machine-id so we disable it
  #
  # see the firstboot example below for an alternative approach
  systemd.suppressedSystemUnits = [ "systemd-machine-id-commit.service" ];

  # let the service commit the transient ID to the persistent volume
  systemd.services.systemd-machine-id-commit = {
    unitConfig.ConditionPathIsMountPoint = [
      ""
      "/persistent/etc/machine-id"
    ];
    serviceConfig.ExecStart = [
      ""
      "systemd-machine-id-setup --commit --root /persistent"
    ];
  };
}

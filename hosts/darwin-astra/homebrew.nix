{
  # Nix records which Homebrew packages astra needs; Homebrew installs and updates
  # them. docs/astra-macos-host.md explains the policy behind each setting.
  homebrew = {
    enable = true;

    onActivation = {
      # Activation stops before changing anything while a package that is not listed
      # here is installed, so every Homebrew package stays declared. "uninstall" and
      # "zap" would remove unlisted packages instead (zap also deletes cask data such
      # as ~/Library/Application Support/Zotero).
      cleanup = "check";
      # Versions change only on request: the casks other than godot and
      # bambu-studio update themselves; those two and formulae are upgraded
      # with `brew upgrade`.
      autoUpdate = false;
      upgrade = false;
      # Activation runs `brew bundle` through sudo, which drops the user's
      # environment. Home Manager exports the same variables for interactive use.
      extraEnv = {
        HOMEBREW_API_DOMAIN = "https://mirrors.ustc.edu.cn/homebrew-bottles/api";
        HOMEBREW_BOTTLE_DOMAIN = "https://mirrors.ustc.edu.cn/homebrew-bottles";
        HOMEBREW_BREW_GIT_REMOTE = "https://mirrors.ustc.edu.cn/brew.git";
        HOMEBREW_CORE_GIT_REMOTE = "https://mirrors.ustc.edu.cn/homebrew-core.git";
      };
    };

    # `brew bundle check` and `brew bundle cleanup` read the generated Brewfile.
    global.brewfile = true;

    # Third-party taps, only for apps missing from Homebrew's own repositories. Since
    # Homebrew 6 a tap must be trusted before its casks load.
    taps = [
      {
        name = "stablyai/orca";
        trusted = true;
      }
    ];

    # Apps that update themselves or need the vendor's installation in /Applications,
    # plus Godot's official release (pkgs.godot builds Godot's development branch).
    casks = [
      # adb and fastboot (Google's build); Nix does not install android-tools here.
      "android-platform-tools"
      # Google's IDE; its setup wizard installs the SDK in ~/Library/Android/sdk.
      "android-studio"
      # Google Antigravity, the agent desktop app (llm-agents' antigravity-hub on Linux).
      # Its CLI `agy` and the Antigravity IDE are separate.
      "antigravity"
      # Bambu Lab's slicer; nixpkgs builds it for Linux only.
      "bambu-studio"
      # Mozilla's release build; the Linux hosts install Firefox from Nix.
      "firefox"
      "firefox@developer-edition"
      "godot"
      "input-source-pro"
      "karabiner-elements"
      "microsoft-edge"
      "obsidian"
      # Orca, the editor for parallel coding agents, from its vendor's tap; the Linux
      # hosts install it from llm-agents. Homebrew's own `orca` cask is Plotly's Orca.
      "stablyai/orca/orca"
      # NetEase UU Remote (网易UU远程); its pkg installs a launch daemon and agent.
      "uuremote"
      "warp"
      "wechatwebdevtools"
      "zotero"
    ];

    # No `masApps`, not even for Xcode: with one entry, `brew bundle cleanup` starts
    # listing every App Store app that is not declared, and cleanup = "check" then
    # aborts activation. Declaring them all would also reinstall any the user later
    # removes. docs/astra-macos-host.md lists the App Store apps and Xcode's setup.

    # Only tools that Nix does not provide here: Nix precedes Homebrew on PATH.
    brews = [
      "cloudflared"
      "colima"
      "docker"
      "docker-buildx"
      "docker-compose"
      # Warp sessions start this Fish (modules.desktop.warp in
      # home/hosts/darwin/darwin-astra.nix); `fish` on PATH is from Nix.
      "fish"
      # OpenMP runtime that local builds link from /opt/homebrew/opt/libomp.
      "libomp"
      # libusb for local builds that link /opt/homebrew/opt/libusb.
      "libusb"
      "macmon"
      "modal"
      "openconnect"
      # Server run by `brew services`; its data is in /opt/homebrew/var/postgresql@17.
      "postgresql@17"
      "rtk"
      "samply"
      # Nix now provides sshpass (modules/base/packages.nix). Uninstall the brew before the next
      # activation: cleanup = "check" stops while an undeclared formula is installed.
      # "sshpass"
      "tea"
    ];
  };
}

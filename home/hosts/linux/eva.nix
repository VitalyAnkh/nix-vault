{
  config,
  pkgs,
  myvars,
  ...
}:
let
  hostName = "eva";
  mkSymlink = config.lib.file.mkOutOfStoreSymlink;
  repoRoot = myvars.repoRoot or "${config.home.homeDirectory}/nix-vault";
in
{
  imports = [ ../../linux/gui.nix ];

  modules.desktop.gaming.enable = true;
  # Voice input (fcitx5-vinput), as on upstream ai; one-time model setup in
  # home/linux/gui/base/vinput/README.md.
  modules.desktop.vinput.enable = true;
  # GNOME remains the default session; retain Niri configuration for opt-in use.
  modules.desktop.niri.enable = false;
  modules.desktop.nvidia.enable = true;

  # magpie's gateway as a user service rather than its tray app at login:
  # GNOME has no tray here, so an autostarted `magpie tray` would be an
  # invisible process. The window opened from the app grid uses this gateway.
  modules.desktop.magpie.daemon.enable = true;

  # The official Feishu client, at its current release (pkgs/feishu). Not
  # sandboxed; its data directory is preserved in hosts/eva/preservation.nix.
  home.packages = [ pkgs.feishu ];

  modules.editors.emacs.enable = true;
  # Warp OSS comes from hosts/eva/gnome.nix; ~/.config/warp-oss is preserved.
  modules.desktop.warp = {
    enable = true;
    # GNOME's Quake Apps profile owns Ctrl+Shift+E on eva.
    settings.global_hotkey.toggle_all_windows.enabled = false;
  };

  programs.fish.enable = true;

  programs.ssh.settings."github.com".IdentityFile = "${config.home.homeDirectory}/.ssh/${hostName}";

  programs.zed-editor.userSettings = {
    ui_font_size = 18.0;
    buffer_font_size = 17.0;
    agent_ui_font_size = 18.0;
    agent_buffer_font_size = 17.0;
  };

  # Desktop speakers: EBU R128 broadcast-standard target, same as upstream ai host.
  services.easyeffects.extraPresets."loudness-normalization".output."autogain#0".target = -23.0;

  xdg.configFile."niri/niri-hardware.kdl".source =
    mkSymlink "${repoRoot}/hosts/${hostName}/niri-hardware.kdl";
}

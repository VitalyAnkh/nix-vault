let
  host = {
    enable = true;
    settings = {
      appearance.text = {
        font_name = "BlexMono Nerd Font Mono";
        ai_font_name = "BlexMono Nerd Font Mono";
      };
      global_hotkey.toggle_all_windows = {
        enabled = true;
        keybinding = "ctrl-shift-E";
      };
    };
    settingsFile = "/.config/warp-oss/settings.toml";
    preserved = true;
    managesMutableConfig = false;
    syncAfterWriteBoundary = true;
    syncFailureIsWarning = true;
    warpInstalled = true;
    fontInstalled = true;
  };
in
{
  eva = host // {
    settings = host.settings // {
      global_hotkey.toggle_all_windows = host.settings.global_hotkey.toggle_all_windows // {
        enabled = false;
      };
    };
  };
  muon = host;
}

{
  pkgs,
  pkgs-master,
  ...
}:

{
  home.packages = [
    pkgs.zed-editor
    pkgs.grok-build
    (pkgs-master.antigravity-ide-fhs or pkgs-master.antigravity-fhs)
  ];
}

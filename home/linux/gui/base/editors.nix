{
  pkgs,
  pkgs-master,
  ...
}:

{
  home.packages = [
    pkgs.zed-editor
    pkgs.cursor
    (pkgs-master.antigravity-ide-fhs or pkgs-master.antigravity-fhs)
  ];
}

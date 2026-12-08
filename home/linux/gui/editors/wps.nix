{ lib, pkgs, ... }:
let
  # Nixpkgs packages the Chinese Linux edition for x86_64. Shoukei runs
  # these binaries through its existing x86-on-arm ELF handlers.
  wpsPkgs =
    if pkgs.stdenv.hostPlatform.isAarch64 then
      pkgs.x86pkgs or (import pkgs.path {
        system = "x86_64-linux";
        inherit (pkgs) config;
      })
    else
      pkgs;
  typesFor = desktop: types: lib.genAttrs types (_: [ "wps-office-${desktop}.desktop" ]);
in
{
  home.packages = [ wpsPkgs.wpsoffice-cn ];

  xdg.mimeApps.defaultApplications =
    typesFor "wps" [
      "application/msword"
      "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
      "application/vnd.openxmlformats-officedocument.wordprocessingml.template"
      "application/vnd.ms-word.document.macroEnabled.12"
      "application/vnd.ms-word.template.macroEnabled.12"
      "application/wps-office.doc"
      "application/wps-office.docx"
    ]
    // typesFor "et" [
      "application/vnd.ms-excel"
      "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
      "application/vnd.openxmlformats-officedocument.spreadsheetml.template"
      "application/vnd.ms-excel.sheet.macroEnabled.12"
      "application/vnd.ms-excel.template.macroEnabled.12"
      "application/vnd.ms-excel.sheet.binary.macroEnabled.12"
      "application/wps-office.xls"
      "application/wps-office.xlsx"
    ]
    // typesFor "wpp" [
      "application/vnd.ms-powerpoint"
      "application/vnd.openxmlformats-officedocument.presentationml.presentation"
      "application/vnd.openxmlformats-officedocument.presentationml.template"
      "application/vnd.openxmlformats-officedocument.presentationml.slideshow"
      "application/vnd.ms-powerpoint.presentation.macroEnabled.12"
      "application/vnd.ms-powerpoint.template.macroEnabled.12"
      "application/vnd.ms-powerpoint.slideshow.macroEnabled.12"
      "application/wps-office.ppt"
      "application/wps-office.pptx"
    ];
}

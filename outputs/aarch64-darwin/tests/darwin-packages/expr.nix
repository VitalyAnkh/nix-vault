{
  lib,
  outputs,
}:
lib.genAttrs (builtins.attrNames outputs.darwinConfigurations) (
  name:
  let
    inherit (outputs.darwinConfigurations.${name}) pkgs;
    upstreamPkgs = import pkgs.path {
      inherit (pkgs.stdenv.hostPlatform) system;
      inherit (pkgs) config;
      overlays = [ ];
    };
    isUpstream = package: upstreamPackage: package.drvPath == upstreamPackage.drvPath;
    # Filtering flake packages must not import the Linux apps' source flakes.
    excludedWithoutSource =
      package: source:
      !lib.meta.availableOn pkgs.stdenv.hostPlatform (
        package.override {
          ${source} = throw "Darwin evaluated ${source} while checking package availability";
        }
      );
  in
  {
    # Node is nixpkgs' own build, so it and Wrangler come from the binary cache.
    nodejsUsesUpstream = isUpstream pkgs.nodejs-slim_24 upstreamPkgs.nodejs-slim_24;
    codexDesktopExcluded = excludedWithoutSource pkgs.codex-desktop "source-codex-desktop-linux";
    warpTerminalExcluded = excludedWithoutSource pkgs.warp-terminal "source-warp-terminal";
    # pkgs/emacs builds the IGC Emacs as the NS port on Darwin.
    emacsIsNs = pkgs.emacs-master-pgtk-with-igc.pname == "emacs-master-ns-with-igc";
    # Only the native-comp patch is inherited from nixpkgs.
    emacsPatches = map (
      patch: patch.name or (baseNameOf (toString patch))
    ) pkgs.emacs-master-pgtk-with-igc.patches;
    # pkgs/android-studio-tools installs Google's macOS command-line tools archive.
    androidToolsUseMacArchive = builtins.any (lib.hasInfix "/commandlinetools-mac") pkgs.android-studio-tools.src.urls;
    # Its pin follows Google's newest build, never older than nixpkgs' Linux archive.
    androidToolsAtLeastUpstream = lib.versionAtLeast pkgs.android-studio-tools.version upstreamPkgs.android-studio-tools.version;
    # pkgs/jetbrains-toolbox follows JetBrains' newest release on Darwin.
    jetbrainsToolboxAtLeastUpstream = lib.versionAtLeast pkgs.jetbrains-toolbox.version upstreamPkgs.jetbrains-toolbox.version;
    # Packages that would otherwise build Firefox ESR, .NET or dozens of Python
    # packages from source keep their upstream (cached) builds.
    fromUpstreamCache = {
      zotero = isUpstream pkgs.zotero upstreamPkgs.zotero;
      marksman = isUpstream pkgs.marksman upstreamPkgs.marksman;
      argocdUi = isUpstream pkgs.argocd.ui upstreamPkgs.argocd.ui;
      arrowAzurite = builtins.any (
        input: (input.drvPath or null) == upstreamPkgs.azurite.drvPath
      ) pkgs.arrow-cpp.nativeBuildInputs;
      furo = isUpstream pkgs.python3Packages.furo upstreamPkgs.python3Packages.furo;
    };
    # Recent nixpkgs configures Darwin dbus with a private unix socket itself;
    # no repository-side jeepney workaround should be injected.
    jeepneyPrivateBus =
      builtins.hasAttr "preCheck" pkgs.python3Packages.jeepney
      && lib.hasInfix "jeepneyDbusDir" pkgs.python3Packages.jeepney.preCheck;
    openldapUsesUpstream = isUpstream pkgs.openldap upstreamPkgs.openldap;
  }
)

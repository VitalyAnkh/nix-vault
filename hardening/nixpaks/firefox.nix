# Refer:
# - Flatpak manifest's docs:
#   - https://docs.flatpak.org/en/latest/manifests.html
#   - https://docs.flatpak.org/en/latest/sandbox-permissions.html
# - Firefox's flatpak manifest: https://hg.mozilla.org/mozilla-central/file/tip/taskcluster/docker/firefox-flatpak/runme.sh#l151
{
  lib,
  pkgs,
  firefox,
  mkNixPak,
  buildEnv,
  makeDesktopItem,
  ...
}:

let
  appId = "org.mozilla.firefox";
  # FIDO2 security keys: the host udev rules in ./default.nix keep this
  # directory populated, and the wrapper links /dev/hidrawN into it.
  fidoDir = "/dev/fido-hidraw";
  fidoBwrap = import ./modules/fido-bwrap.nix { inherit pkgs fidoDir; };
  wrapped = mkNixPak {
    config =
      {
        config,
        sloth,
        ...
      }:
      {
        app.package = firefox;
        flatpak.appId = appId;

        imports = [
          ./modules/gui-base.nix
          ./modules/host-network.nix
          ./modules/custom-policy.nix
        ];

        bubblewrap = {
          package = fidoBwrap;
          bind.dev = [ fidoDir ];
          # To trace all the home files Firefox accesses, you can use the following nushell command:
          #   just trace-access firefox
          # See the justfile in the root of this repository for more information.
          bind.rw = [
            # given the read write permission to the following directories.
            # NOTE: sloth.mkdir is used to create the directory if it does not exist!
            (sloth.mkdir (sloth.concat' sloth.homeDir "/.mozilla"))

            # MPRIS artwork: Firefox writes covers here and advertises the same
            # path over MPRIS. Without this bind it lands under the sandboxed
            # XDG_DATA_HOME and Noctalia (outside) cannot read it.
            (sloth.mkdir (sloth.concat' sloth.homeDir "/.local/share/firefox-mpris"))

            # Files deleted from Firefox go to the real trash instead of a
            # private one under the sandboxed XDG_DATA_HOME.
            (sloth.mkdir (sloth.concat' sloth.homeDir "/.local/share/Trash"))

            sloth.xdgDocumentsDir
            sloth.xdgDownloadDir
            sloth.xdgMusicDir
            sloth.xdgVideosDir
            sloth.xdgPicturesDir
          ];
          bind.ro = [
            "/sys/bus/pci"
            [
              "${firefox}/lib/firefox-bin-${firefox.version}"
              "/app/etc/firefox"
            ]

            # ================ for browserpass extension ===============================
            "/etc/gnupg"
            (sloth.concat' sloth.homeDir "/.gnupg") # gpg's config
            (sloth.concat' sloth.homeDir "/.local/share/password-store") # my secrets
            (sloth.concat' sloth.runtimeDir "/gnupg") # for access gpg-agent socket

            # Match the host's default-app associations and XDG user dirs.
            (sloth.concat' sloth.homeDir "/.config/mimeapps.list")
            (sloth.concat' sloth.homeDir "/.config/user-dirs.dirs")

            # Shared NSS client-certificate store (imported outside Firefox).
            (sloth.concat' sloth.homeDir "/.pki/nssdb")

            # dconf settings. Not verified as needed; candidate for removal.
            (sloth.concat' sloth.xdgConfigHome "/dconf")

            # FIDO2 key enumeration and hotplug through libudev: the hidraw class
            # links (their device directories come from the GPU sysfs binds), the
            # udev database, without which the nodes count as uninitialized, and
            # the control socket whose presence enables the udev monitor.
            "/sys/class/hidraw"
            "/run/udev/data"
            "/run/udev/control"
          ];
        };
      };
  };
  exePath = lib.getExe wrapped.config.script;
in
buildEnv {
  inherit (wrapped.config.script) name passthru;
  meta = wrapped.config.script.meta // {
    mainProgram = "firefox";
  };
  paths = [
    # Leave firefox-nightly on PATH to the regular Nightly package.
    (pkgs.linkFarm "firefox-sandbox-alias" [
      {
        name = "bin/firefox";
        path = exePath;
      }
    ])
    (makeDesktopItem {
      name = appId;
      desktopName = "Firefox Nightly (Sandbox)";
      genericName = "Firefox Boxed";
      comment = "Firefox Browser";
      exec = "${exePath} %U";
      terminal = false;
      icon = "${firefox}/share/icons/hicolor/128x128/apps/firefox-nightly.png";
      startupNotify = true;
      startupWMClass = "firefox-nightly";
      type = "Application";
      categories = [
        "Network"
        "WebBrowser"
      ];
      mimeTypes = [
        "text/html"
        "text/xml"
        "application/xhtml+xml"
        "application/vnd.mozilla.xul+xml"
        "x-scheme-handler/http"
        "x-scheme-handler/https"
      ];

      actions = {
        new-private-window = {
          name = "New Private Window";
          exec = "${exePath} --private-window %U";
        };
        new-window = {
          name = "New Window";
          exec = "${exePath} --new-window %U";
        };
        profile-manager-window = {
          name = "Profile Manager";
          exec = "${exePath} --ProfileManager";
        };
      };

      extraConfig = {
        X-Flatpak = appId;
      };
    })
  ];
}

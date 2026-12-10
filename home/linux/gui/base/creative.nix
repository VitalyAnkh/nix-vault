{
  lib,
  pkgs,
  pkgs-stable,
  pkgs-master,
  pkgs-blender,
  self,
  ...
}:
let
  # The official Linux AppImage is x86_64 only. Other architectures build from source.
  bambu-studio-base =
    if pkgs.stdenv.hostPlatform.isx86_64 then pkgs.bambu-studio else pkgs-master.bambu-studio;
  # GLVND accepts multiple manifests. Prefer the active NixOS driver; standalone
  # Home Manager also has a Mesa manifest inside the Bambu environment.
  mesaManifest = "share/glvnd/egl_vendor.d/50_mesa.json";
  bambu-studio = pkgs.symlinkJoin {
    name = "bambu-studio-${bambu-studio-base.version}";
    paths = [ bambu-studio-base ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      # Work around wxWidgets HiDPI text clipping under fractional scaling.
      # https://github.com/bambulab/BambuStudio/issues/4959
      # Avoid WebKit DMA-BUF rendering failures on NVIDIA (blank embedded pages).
      # Use Mesa's Zink OpenGL-on-Vulkan renderer for the 3D viewport (WA-057).
      wrapProgram $out/bin/bambu-studio \
        --set GDK_DPI_SCALE 0.8 \
        --set WEBKIT_DISABLE_DMABUF_RENDERER 1 \
        --set __EGL_VENDOR_LIBRARY_FILENAMES /run/opengl-driver/${mesaManifest}:${pkgs.mesa}/${mesaManifest} \
        --set __GLX_VENDOR_LIBRARY_NAME mesa \
        --set MESA_LOADER_DRIVER_OVERRIDE zink \
        --set GALLIUM_DRIVER zink
    '';
  };
in
{
  home.packages =
    with pkgs-stable;
    [
      # creative
      # gimp      # image editing, I prefer using figma in browser instead of this one
      inkscape # vector graphics
      krita # digital painting
      musescore # music notation
      pkgs-master.orca-slicer # 3d printer slicer app
      bambu-studio # bambu 3d printer slicer app
      pkgs-blender.blender # 3d modeling
      # reaper # audio production
      # sonic-pi # music programming

      # 2d game design
      aseprite # Animated sprite editor & pixel art tool
      # godot_4
      pkgs.godot # use godot built from godot repository master

      # this app consumes a lot of storage, so do not install it currently
      kicad # 3d printing, electrical engineering
      pkgs.nutstore-client
      pkgs.nutstore-nautilus

      logisim-evolution

      # Astronomy
      stellarium # See what you can see with your eyes, binoculars or a small telescope.
      self.packages.${pkgs.stdenv.hostPlatform.system}.celestia

      # Spelling and hyphenation
      hunspell
      hunspellDicts.en_US # USA English
      hyphenDicts.en_GB # British English
    ]
    ++ (lib.optionals pkgs.stdenv.hostPlatform.isx86_64 [
      bottles
      wineWow64Packages.waylandFull
      # wineWow64Packages.stagingFull

      # fpga
      # python313Packages.apycula # gowin fpga
      # yosys # fpga synthesis
      # nextpnr # fpga place and route
      # openfpgaloader # fpga programming
      ldtk # A modern, versatile 2D level editor
    ]);

  programs = {
    # live streaming
    obs-studio = {
      enable = pkgs.stdenv.hostPlatform.isx86_64;
      plugins = with pkgs.obs-studio-plugins; [
        # screen capture
        wlrobs
        # obs-ndi
        # obs-nvfbc
        # obs-teleport
        # obs-hyperion
        # droidcam-obs
        # obs-vkcapture
        obs-gstreamer
        input-overlay
        obs-multi-rtmp
        obs-source-clone
        # obs-shaderfilter
        # obs-source-record
        # obs-livesplit-one
        # looking-glass-obs
        # obs-vintage-filter
        # obs-command-source
        # obs-move-transition
        # obs-backgroundremoval
        # advanced-scene-switcher
        obs-pipewire-audio-capture
        obs-vaapi
        # obs-3d-effect
      ];
    };
  };
}

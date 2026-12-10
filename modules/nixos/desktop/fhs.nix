{ lib, pkgs, ... }:
{
  # FHS environment, flatpak, etc.
  environment.systemPackages = [
    # create a fhs environment by command `fhs`, so we can run non-nixos packages in nixos!
    (
      let
        base = pkgs.appimageTools.defaultFhsEnvArgs;
      in
      pkgs.buildFHSEnv (
        base
        // {
          name = "fhs";
          targetPkgs = pkgs: (base.targetPkgs pkgs) ++ [ pkgs.pkg-config ];
          profile = "export FHS=1";
          runScript = "bash";
          extraOutputsToInstall = [ "dev" ];
        }
      )
    )
  ];

  # https://github.com/Mic92/nix-ld
  #
  # nix-ld will install itself at `/lib64/ld-linux-x86-64.so.2` so that
  # it can be used as the dynamic linker for non-NixOS binaries.
  #
  # nix-ld works like a middleware between the actual link loader located at `/nix/store/.../ld-linux-x86-64.so.2`
  # and the non-NixOS binaries. It will:
  #
  #   1. read the `NIX_LD` environment variable and use it to find the actual link loader.
  #   2. read the `NIX_LD_LIBRARY_PATH` environment variable and use it to set the `LD_LIBRARY_PATH` environment variable
  #      for the actual link loader.
  #
  # nix-ld's nixos module will set default values for `NIX_LD` and `NIX_LD_LIBRARY_PATH` environment variables, so
  # it can work out of the box:
  #
  #  - https://github.com/NixOS/nixpkgs/blob/nixos-26.11/nixos/modules/programs/nix-ld.nix#L42-L45
  #
  # You can overwrite `NIX_LD_LIBRARY_PATH` in the environment where you run the non-NixOS binaries to customize the
  # search path for shared libraries.
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      stdenv.cc.cc
      zlib
      zstd
      bzip2
      xz
      lz4
      openssl
      curl
      libssh2
      sqlite
      libffi
      libxml2
      oniguruma
      pcre2
      glib
      systemdLibs
      dbus
      alsa-lib
      numactl
      libdrm
      libGL
      vulkan-loader
      wayland
      libxkbcommon
      fontconfig
      freetype
      libx11
      libxcursor
      libxi
      libxrandr
      libxcb
    ];
  };

  # Let prebuilt Python/Rust wheels running under nix-ld (e.g. uv-managed CPython
  # with PyTorch / SGLang / Triton / FlashInfer) load host GPU driver libraries
  # such as libcuda.so.1 and libnvidia-ml.so.1 without setting global LD_LIBRARY_PATH.
  environment.sessionVariables.NIX_LD_LIBRARY_PATH = lib.mkForce "/run/current-system/sw/share/nix-ld/lib:/run/opengl-driver/lib";
}

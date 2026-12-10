# Native C/C++/Rust/CUDA/Python build SDK for Linux developer & agent hosts.
#
# Lets `rustup` (`cargo`), `uv` (building sdist wheels such as `outlines-core`,
# `sglang`, `tokenizers`, `cryptography`), CMake, and `nvcc` discover common
# system libraries, `pkg-config` metadata, `libclang` (`bindgen`), `protoc`, and
# host GPU drivers directly without entering a per-project `nix develop` shell.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  isLinux = pkgs.stdenv.hostPlatform.isLinux;
  hasCuda = isLinux && (pkgs.config.allowUnfree or false) && (pkgs.config.cudaSupport or false);
  cudaToolkit = "${pkgs.cudaPackages.cudatoolkit}";

  # Third-party libraries frequently probed by Rust `-sys` crates, Python native
  # extensions, and CMake/Meson projects. Keep glibc and compiler stdlibs out of
  # this env so CPATH never disrupts `#include_next` ordering in libstdc++/clang.
  nativeLibs = with pkgs; [
    # Crypto, TLS & HTTP (`openssl-sys`, `curl-sys`, `libssh2-sys`, `git2`)
    openssl
    curl
    libssh2

    # Compression (`libz-sys`, `zstd-sys`, `bzip2-sys`, `lzma-sys`, `lz4-sys`)
    zlib
    zstd
    bzip2
    xz
    lz4

    # Databases, regex, XML, FFI & formatting (`libsqlite3-sys`, `onig_sys`, `libffi-sys`)
    sqlite
    libffi
    libxml2
    oniguruma
    pcre2
    fmt

    # Linux system, audio, NUMA & desktop/GPU (`libudev-sys`, `alsa-sys`, `bevy`, PyTorch/SGLang)
    systemdLibs
    dbus
    glib
    alsa-lib
    numactl
    libdrm
    libGL
    vulkan-headers
    vulkan-loader
    wayland
    wayland-protocols
    libxkbcommon
    fontconfig
    freetype
    libx11
    libxcursor
    libxi
    libxrandr
    libxcb
  ];

  # Merge headers, libraries, pkg-config `.pc` files, and CMake package configs
  # without linking `/bin` into PATH.
  nativeSysroot = pkgs.buildEnv {
    name = "linux-native-dev-sysroot";
    paths = nativeLibs;
    extraOutputsToInstall = [
      "dev"
      "out"
      "lib"
    ];
    pathsToLink = [
      "/include"
      "/lib"
      "/share"
    ];
    ignoreCollisions = true;
  };

  includeDirs = lib.optionals hasCuda [ "${cudaToolkit}/include" ] ++ [
    "${nativeSysroot}/include"
  ];

  libraryDirs =
    lib.optionals hasCuda [
      "${cudaToolkit}/lib"
      "/run/opengl-driver/lib"
    ]
    ++ [
      "${nativeSysroot}/lib"
    ];

  cmakePrefixes = lib.optionals hasCuda [ cudaToolkit ] ++ [
    "${nativeSysroot}"
  ];

  bindgenClangArgs = [
    "--gcc-toolchain=${pkgs.stdenv.cc.cc}"
    "-resource-dir=${pkgs.clang}/resource-root"
  ]
  ++ lib.optionals hasCuda [ "-isystem ${cudaToolkit}/include" ]
  ++ [
    "-isystem ${nativeSysroot}/include"
    "-idirafter ${pkgs.stdenv.cc.libc.dev}/include"
  ];
in
lib.mkIf isLinux {
  home.packages =
    with pkgs;
    [
      pkg-config
      protobuf # `protoc` for `prost-build` / `tonic-build` (e.g. sglang, lance)
      ninja
      patchelf
    ]
    ++ lib.optionals stdenv.hostPlatform.isx86 [
      nasm # used by `aws-lc-sys` and codec crates on x86_64
    ];

  home.sessionVariables = {
    PKG_CONFIG_PATH = lib.concatStringsSep ":" [
      "${nativeSysroot}/lib/pkgconfig"
      "${nativeSysroot}/share/pkgconfig"
      "${config.home.profileDirectory}/lib/pkgconfig"
      "${config.home.profileDirectory}/share/pkgconfig"
      "/run/current-system/sw/lib/pkgconfig"
      "/run/current-system/sw/share/pkgconfig"
    ];
    CMAKE_PREFIX_PATH = lib.concatStringsSep ":" cmakePrefixes;
    CPATH = lib.concatStringsSep ":" includeDirs;
    LIBRARY_PATH = lib.concatStringsSep ":" libraryDirs;

    # Direct hints for crates and build scripts that bypass pkg-config
    OPENSSL_LIB_DIR = "${pkgs.openssl.out}/lib";
    OPENSSL_INCLUDE_DIR = "${pkgs.openssl.dev}/include";
    PROTOC = "${pkgs.protobuf}/bin/protoc";

    # Rust `bindgen` (`clang-sys`) uses unwrapped libclang, which needs explicit
    # clang builtin and glibc system header paths on NixOS.
    LIBCLANG_PATH = "${pkgs.llvmPackages.libclang.lib}/lib";
    BINDGEN_EXTRA_CLANG_ARGS = lib.concatStringsSep " " bindgenClangArgs;

    # Standalone Python distributions managed by `uv` do not know NixOS's CA path;
    # point at `/etc/ssl/certs` so host-trusted custom CAs remain honoured.
    SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
    NIX_SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
  }
  // lib.optionalAttrs hasCuda {
    CUDA_PATH = cudaToolkit;
    CUDA_HOME = cudaToolkit;
    CUDAToolkit_ROOT = cudaToolkit;
    CUDAARCHS = "native";
    NVCC_PREPEND_FLAGS = "-I${cudaToolkit}/include -L${cudaToolkit}/lib -Xlinker -rpath,/run/opengl-driver/lib";
    LDFLAGS = "-Wl,-rpath,/run/opengl-driver/lib";
    # Triton locates `libcuda.so` via `/sbin/ldconfig`, which does not exist on NixOS.
    TRITON_LIBCUDA_PATH = "/run/opengl-driver/lib";
  };
}

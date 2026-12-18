{
  config,
  lib,
  pkgs,
  pkgs-master,
  pkgs-stable,
  ...
}:
let
  # clangd takes the headers of the compiler in compile_commands.json, if it is installed in one
  # of these places. Otherwise nixpkgs' clangd wrapper adds its own clang's headers, which clash
  # with Xcode's SDK and differ from those of a devShell's compiler.
  # Scope CLANGD_FLAGS to the clangd launcher instead of home.sessionVariables: nixpkgs'
  # clang-tools wrapper inspects $CLANGD_FLAGS for every binary in the package, so a global
  # --query-driver suppresses C_INCLUDE_PATH/CPLUS_INCLUDE_PATH in clang-scan-deps as well.
  clangdQueryDriver =
    "--query-driver="
    + lib.concatStringsSep "," [
      "/nix/store/*/bin/*"
      "${config.home.profileDirectory}/bin/*"
      "/run/current-system/sw/bin/*"
      "/usr/bin/*" # Xcode's compilers on Darwin
    ];
  # Strip login-session CPATH / C*_INCLUDE_PATH (from linux-native-sdk.nix) when
  # clangd operates inside a project with .clangd or compile_commands.json, so
  # GUI Emacs never injects host -I headers ahead of project/devShell headers,
  # while ad-hoc scratch files in /tmp keep linux-native-sdk.nix discovery.
  clangdWrapped = lib.hiPrio (
    pkgs.writeShellScriptBin "clangd" ''
      check_roots=("$PWD")
      for arg in "$@"; do
        case "$arg" in
          --check=* | --compile-commands-dir=*)
            target_path="''${arg#*=}"
            [[ "$target_path" == /* ]] || target_path="$PWD/$target_path"
            [[ -d "$target_path" ]] || target_path="''${target_path%/*}"
            check_roots+=("$target_path")
            ;;
        esac
      done
      for dir in "''${check_roots[@]}"; do
        while [[ -n "$dir" ]]; do
          if [[ -e "$dir/.clangd" || -e "$dir/compile_commands.json" || -e "$dir/build/compile_commands.json" ]]; then
            unset CPATH C_INCLUDE_PATH CPLUS_INCLUDE_PATH OBJC_INCLUDE_PATH OBJCPLUS_INCLUDE_PATH
            break 2
          fi
          [[ "$dir" == "/" ]] && break
          dir="''${dir%/*}"
          [[ -n "$dir" ]] || dir="/"
        done
      done
      export CLANGD_FLAGS=${lib.escapeShellArg clangdQueryDriver}''${CLANGD_FLAGS:+" $CLANGD_FLAGS"}
      exec ${pkgs.clang-tools}/bin/clangd "$@"
    ''
  );
in
{
  home.packages = with pkgs; [
    #-- nix
    nil
    # rnix-lsp
    # nixd
    statix # Lints and suggestions for the nix programming language
    deadnix # Find and remove unused code in .nix source files
    alejandra # Nix Code Formatter
    nixfmt-tree
    nixfmt # Nix Code Formatter

    # android
    # android-studio-full
    android-studio-tools

    #-- nickel lang
    nickel

    #-- json like
    terraform-ls
    (if stdenv.hostPlatform.isLinux then jsonnet else emptyDirectory)
    jsonnet-language-server
    taplo # TOML language server / formatter / validator
    yaml-language-server
    actionlint # GitHub Actions linter

    #-- dockerfile
    pkgs-stable.hadolint # WA-054: unstable spdx fails to build with GHC 9.12
    dockerfile-language-server

    #-- markdown
    marksman # language server for markdown
    glow # markdown previewer
    pandoc # document converter
    hugo # static site generator

    #-- sql
    sqlfluff

    #-- protocol buffer
    buf # linting and formatting

    #-- c/c++
    cmake
    cmake-language-server
    gnumake
    checkmake
    # c/c++ compiler, required by nvim-treesitter!
    # gcc
    (if stdenv.hostPlatform.isLinux then gdb else emptyDirectory)
    # c/c++ tools with clang-tools, the unwrapped version won't
    # add alias like `cc` and `c++`, so that it won't conflict with gcc
    # llvmPackages.clang-unwrapped
    # Darwin uses Xcode's cc: outside Nix builds this wrapper's SDK lacks libiconv, zlib, etc.
    (if stdenv.hostPlatform.isLinux then clang else emptyDirectory)
    mold
    ccache
    sccache
    clangdWrapped
    clang-tools
    lldb

    deno

    #-- python
    uv # python project package manager
    (python313.withPackages (
      ps: with ps; [
        # python language server
        ty
        ruff

        # my commonly used python packages
        jupyter
        ipython
        pandas
        numpy
        requests
        pyquery
        pyyaml
        toml # TOML writing; reading uses stdlib tomllib
        protobuf # protocol buffer compiler
      ]
    ))

    #-- rust
    # we'd better use the rust-overlays for rust development
    # pkgs-master.rustc
    # pkgs-master.rust-analyzer
    # pkgs-master.cargo # rust package manager
    # pkgs-master.rustfmt
    # pkgs-master.clippy # rust linter
    rustup
    elan
    # `lake check` builds the project in a bwrap sandbox that hides /run, and with
    # it the NixOS system profile, so the toolchain's wrappers (nixpkgs' elan
    # writes them with `dirname`) find coreutils only in this per-user profile.
    (if stdenv.hostPlatform.isLinux then coreutils-full else emptyDirectory)

    #-- golang
    go
    gomodifytags
    iferr # generate error handling code for go
    impl # generate function implementation for go
    (lib.lowPrio gotools) # also ships modernize; let gopls provide that binary.
    gopls # go language server
    delve # go debugger

    # -- java
    jdk25
    gradle
    maven
    spring-boot-cli
    jdt-language-server

    #-- zig
    (if stdenv.hostPlatform.isLinux then zls else emptyDirectory)

    #-- lua
    stylua
    lua-language-server

    devenv

    #-- bash
    bash-language-server
    shellcheck
    shfmt

    #-- web development
    nodejs
    typescript
    typescript-language-server
    # HTML/CSS/JSON/ESLint language servers extracted from vscode
    vscode-langservers-extracted
    tailwindcss-language-server
    emmet-ls

    # -*- Lisp like Languages -*-#
    guile
    (if stdenv.hostPlatform.isLinux then racket-minimal else emptyDirectory)
    fnlfmt # fennel
    (
      if pkgs.stdenv.hostPlatform.isLinux && pkgs.stdenv.hostPlatform.isx86 then
        pkgs-master.akkuPackages.scheme-langserver
      else
        pkgs.emptyDirectory
    )

    proselint # English prose linter
    typst
    tinymist

    #-- verilog / systemverilog
    (if stdenv.hostPlatform.isLinux then verible else emptyDirectory)

    #-- Optional Requirements:
    prettier # common code formatter
    gdu # disk usage analyzer, required by AstroNvim
    (ripgrep.override { withPCRE2 = true; }) # recursively searches directories for a regex pattern
  ];
}

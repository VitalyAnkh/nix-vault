{
  description = "Shared C++ & CUDA development shells and composable shell builders for nix-vault";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { nixpkgs, ... }:
    let
      inherit (nixpkgs) lib;

      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];

      forAllSystems = lib.genAttrs supportedSystems;

      perSystem = forAllSystems (
        system:
        let
          isLinux = lib.hasSuffix "-linux" system;
          hasCuda = system == "x86_64-linux";

          pkgs = import nixpkgs {
            inherit system;
            config = {
              allowUnfree = true;
            }
            // lib.optionalAttrs hasCuda {
              cudaSupport = true;
            };
          };

          baseNativeTools =
            (with pkgs; [
              cmake
              ninja
              ccache
              pkg-config
              python312
              uv
              git
              which
            ])
            ++ lib.optionals isLinux (
              with pkgs;
              [
                patchelf
                binutils
              ]
            );

          # Minimal low-collision runtime/compression/TLS/NUMA libraries safe for
          # all C++ and monorepo shells (#pytorch, #tilelang).
          coreCppLibs =
            (with pkgs; [
              zlib
              zstd
              lz4
              openssl
            ])
            ++ lib.optionals isLinux [
              pkgs.numactl
            ];

          # General-purpose C++ libraries enabled by default (withCommonLibs = true)
          # for #cpp and #cuda, and omitted for monorepos (#pytorch, #tilelang) that
          # vendor protobuf/fmt/gtest/abseil/cutlass/tvm. Exposed exclusively via
          # mkShell's NIX_CFLAGS_COMPILE (-isystem), NIX_LDFLAGS, PKG_CONFIG_PATH,
          # and NIXPKGS_CMAKE_PREFIX_PATH (never CPATH or CMAKE_PREFIX_PATH).
          commonCppLibs = with pkgs; [
            bzip2
            xz
            curl
            fmt
            spdlog
            gtest
            abseil-cpp
            protobuf
            yaml-cpp
            tomlplusplus
            nlohmann_json
            eigen
            libxml2
            sqlite
            gflags
            glog
            pcre2
            icu
            utf8proc
            libffi
            openblas
            onetbb
          ];

          withDevOutputs =
            pkgList:
            lib.concatMap (pkg: [ pkg ] ++ lib.optional (builtins.isAttrs pkg && pkg ? dev) pkg.dev) pkgList;

          mkCppShell =
            {
              name ? "cpp-dev",
              stdenv ? pkgs.stdenv,
              withCommonLibs ? true,
              extraPackages ? [ ],
              extraNativePackages ? [ ],
              extraCFlags ? [ "-Wno-error" ],
              isolateCudaHostEnv ? true,
              extraShellHook ? "",
              env ? { },
            }:
            let
              mkShellWith = pkgs.mkShell.override { inherit stdenv; };
              inherit (stdenv) cc;
              ccBin = if cc.isClang then "clang" else "gcc";
              cxxBin = if cc.isClang then "clang++" else "g++";
              runtimeLibPath = lib.makeLibraryPath (
                [ pkgs.zlib ] ++ lib.optional (cc ? cc && cc.cc ? lib) cc.cc.lib
              );
              extraCFlagsStr = lib.concatStringsSep " " extraCFlags;
            in
            mkShellWith (
              env
              // {
                inherit name;

                # Prevent cc-wrapper's default -D_FORTIFY_SOURCE=3 from clashing with
                # projects or submodules setting _FORTIFY_SOURCE=2 or compiling at -O0.
                hardeningDisable = [
                  "fortify"
                  "fortify3"
                ];

                packages = extraNativePackages ++ baseNativeTools;

                # Prepend extraPackages ahead of shared libs so caller overrides win in
                # header, linker, pkg-config, and CMake prefix search order.
                buildInputs = extraPackages ++ coreCppLibs ++ lib.optionals withCommonLibs commonCppLibs;

                shellHook = ''
                  unset CPATH C_INCLUDE_PATH CPLUS_INCLUDE_PATH OBJC_INCLUDE_PATH OBJCPLUS_INCLUDE_PATH
                  unset LIBRARY_PATH LDFLAGS PROTOC CMAKE_PREFIX_PATH CUDAARCHS NVCC_PREPEND_FLAGS NVCC_APPEND_FLAGS
                  unset OPENSSL_LIB_DIR OPENSSL_INCLUDE_DIR
                  ${lib.optionalString isolateCudaHostEnv ''
                    unset CUDA_HOME CUDA_PATH CUDAToolkit_ROOT
                  ''}
                  if [[ -n "''${out:-}" && -n "''${NIX_LDFLAGS:-}" ]]; then
                    export NIX_LDFLAGS="''${NIX_LDFLAGS//-rpath $out\/lib/}"
                  fi

                  export CC="${cc}/bin/${ccBin}"
                  export CXX="${cc}/bin/${cxxBin}"
                  export CMAKE_GENERATOR="''${CMAKE_GENERATOR:-Ninja}"
                  export CMAKE_EXPORT_COMPILE_COMMANDS="''${CMAKE_EXPORT_COMPILE_COMMANDS:-1}"
                  ${lib.optionalString (extraCFlags != [ ]) ''
                    export NIX_CFLAGS_COMPILE="''${NIX_CFLAGS_COMPILE:-} ${extraCFlagsStr}"
                  ''}
                  ${lib.optionalString isLinux ''
                    export LD_LIBRARY_PATH="${runtimeLibPath}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
                  ''}
                  ${extraShellHook}
                '';
              }
            );

          mkCudaCppShell =
            if !hasCuda then
              (_: throw "mkCudaCppShell is only supported on x86_64-linux (requested on ${system})")
            else
              {
                name ? "cuda-cpp-dev",
                cudaPackages ? pkgs.cudaPackages,
                withCommonLibs ? true,
                withCudnn ? false,
                withCufile ? false,
                withCusparseLt ? false,
                extraCudaPaths ? [ ],
                cudaArchs ? "8.9",
                clangdCudaArch ? null,
                maxJobs ? 8,
                extraPackages ? [ ],
                extraNativePackages ? [ ],
                extraCFlags ? [ "-Wno-error" ],
                extraShellHook ? "",
                env ? { },
              }:
              let
                inherit (cudaPackages.backendStdenv) cc;
                firstArch = lib.head (lib.splitString ";" (lib.head (lib.splitString " " cudaArchs)));
                resolvedClangdArch =
                  if clangdCudaArch != null then
                    clangdCudaArch
                  else
                    "sm_${lib.replaceStrings [ "." "+PTX" ] [ "" "" ] firstArch}";

                cudaToolkit = pkgs.symlinkJoin {
                  name = "cpp-dev-cuda-toolkit-${cudaPackages.cudaMajorMinorVersion}";
                  paths = [
                    cudaPackages.cudatoolkit
                  ]
                  ++ withDevOutputs (
                    [ cudaPackages.nccl ]
                    ++ lib.optional withCudnn cudaPackages.cudnn
                    ++ lib.optional withCufile cudaPackages.libcufile
                    ++ lib.optional withCusparseLt cudaPackages.libcusparse_lt
                  )
                  ++ extraCudaPaths;
                };
              in
              mkCppShell {
                inherit
                  name
                  withCommonLibs
                  extraNativePackages
                  extraCFlags
                  env
                  ;
                stdenv = cudaPackages.backendStdenv;
                isolateCudaHostEnv = false;
                extraPackages = extraPackages ++ [ cudaToolkit ];
                extraShellHook = ''
                  export CUDAHOSTCXX="${cc}/bin/g++"
                  export CUDA_HOME="${cudaToolkit}"
                  export CUDA_PATH="${cudaToolkit}"
                  export CUDAToolkit_ROOT="${cudaToolkit}"
                  export NCCL_ROOT="${cudaToolkit}"
                  export NCCL_INCLUDE_DIR="${cudaToolkit}/include"
                  export NCCL_LIB_DIR="${cudaToolkit}/lib"

                  export LDFLAGS="-Wl,-rpath,/run/opengl-driver/lib -Wl,-rpath,${cudaToolkit}/lib''${LDFLAGS:+ $LDFLAGS}"
                  export LD_LIBRARY_PATH="/run/opengl-driver/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
                  export TRITON_LIBCUDA_PATH="/run/opengl-driver/lib"

                  export TORCH_CUDA_ARCH_LIST="''${TORCH_CUDA_ARCH_LIST:-${cudaArchs}}"
                  export CPP_DEV_CUDA_ARCH="''${CPP_DEV_CUDA_ARCH:-${resolvedClangdArch}}"
                  export MAX_JOBS="''${MAX_JOBS:-${toString maxJobs}}"
                  export CMAKE_BUILD_PARALLEL_LEVEL="''${CMAKE_BUILD_PARALLEL_LEVEL:-$MAX_JOBS}"
                  ${extraShellHook}
                '';
              };

          pytorchShadowGuardPy = ./support/_pytorch_repo_shadow_guard.py;
          pytorchDebugCmake = ./support/pytorch-debug.cmake;

          pytorchInstallShadowGuard = pkgs.writeShellScriptBin "pytorch-install-shadow-guard" ''
            set -euo pipefail
            venv_dir="''${1:-''${VIRTUAL_ENV:-$PWD/.venv}}"
            if [[ ! -x "$venv_dir/bin/python" ]]; then
              echo "pytorch-install-shadow-guard: python not found in $venv_dir/bin/python" >&2
              exit 1
            fi
            site_dir="$("$venv_dir/bin/python" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
            install -m 0644 ${pytorchShadowGuardPy} "$site_dir/_pytorch_repo_shadow_guard.py"
            printf '%s\n' 'import _pytorch_repo_shadow_guard; _pytorch_repo_shadow_guard.install()' \
              >"$site_dir/_pytorch_repo_shadow_guard.pth"
            chmod 0644 "$site_dir/_pytorch_repo_shadow_guard.pth"
            echo "Installed PyTorch repo shadow guard into $site_dir"
          '';

          cppShell = mkCppShell { name = "cpp-dev"; };
        in
        {
          lib = {
            inherit pkgs mkCppShell;
          }
          // lib.optionalAttrs hasCuda {
            inherit mkCudaCppShell;
          };

          devShells = {
            default = cppShell;
            cpp = cppShell;
          }
          // lib.optionalAttrs hasCuda {
            cuda = mkCudaCppShell {
              name = "cuda-cpp-dev";
            };

            pytorch = mkCudaCppShell {
              name = "pytorch-cuda-dev";
              withCommonLibs = false;
              extraNativePackages = [ pytorchInstallShadowGuard ];
              extraPackages = [
                pkgs.openblas
                pkgs.rdma-core
              ];
              extraShellHook = ''
                export PYTORCH_DEBUG_CMAKE="${pytorchDebugCmake}"
                export USE_CCACHE="''${USE_CCACHE:-1}"

                export USE_CUDA="''${USE_CUDA:-1}"
                export USE_ROCM="''${USE_ROCM:-0}"
                export USE_XPU="''${USE_XPU:-0}"
                export USE_DISTRIBUTED="''${USE_DISTRIBUTED:-1}"
                export USE_NCCL="''${USE_NCCL:-1}"
                export USE_SYSTEM_NCCL="''${USE_SYSTEM_NCCL:-1}"
                export USE_STATIC_NCCL="''${USE_STATIC_NCCL:-0}"
                export USE_KINETO="''${USE_KINETO:-1}"
                export USE_GLOG="''${USE_GLOG:-0}"
                export USE_GFLAGS="''${USE_GFLAGS:-0}"
                export USE_MPI="''${USE_MPI:-0}"
                export USE_NVSHMEM="''${USE_NVSHMEM:-0}"
                export USE_CUDSS="''${USE_CUDSS:-0}"
                export USE_CUFILE="''${USE_CUFILE:-0}"
                export USE_CUSPARSELT="''${USE_CUSPARSELT:-0}"
                export USE_MAGMA="''${USE_MAGMA:-0}"
                export USE_CUDNN="''${USE_CUDNN:-0}"
                export USE_FLASH_ATTENTION="''${USE_FLASH_ATTENTION:-0}"
                export USE_MEM_EFF_ATTENTION="''${USE_MEM_EFF_ATTENTION:-0}"
                export USE_FBGEMM="''${USE_FBGEMM:-0}"
                export USE_MKLDNN="''${USE_MKLDNN:-0}"
                export USE_XNNPACK="''${USE_XNNPACK:-0}"
                export USE_PYTORCH_QNNPACK="''${USE_PYTORCH_QNNPACK:-0}"
                export BUILD_TEST="''${BUILD_TEST:-0}"
                export BLAS="''${BLAS:-OpenBLAS}"
              '';
            };

            tilelang = mkCudaCppShell {
              name = "tilelang-cuda-dev";
              withCommonLibs = false;
              extraPackages = [ ];
              extraCFlags = [
                "-Wno-error"
                "-Wno-dangling-reference"
              ];
              extraShellHook = ''
                export TILELANG_CACHE_DIR="''${TILELANG_CACHE_DIR:-''${XDG_CACHE_HOME:-$HOME/.cache}/tilelang}"
                export CPP_DEV_CLANGD_EXTRA_CUDA_MATCH="''${CPP_DEV_CLANGD_EXTRA_CUDA_MATCH:-(^|.*/)(src/tl_templates/cuda|3rdparty/cutlass)/.*}"
                export CPP_DEV_CLANGD_EXTRA_CUDA_INCLUDES="''${CPP_DEV_CLANGD_EXTRA_CUDA_INCLUDES:-src:3rdparty/cutlass/include}"
              '';
            };
          };
        }
      );
    in
    {
      lib = builtins.mapAttrs (_: v: v.lib) perSystem;
      devShells = builtins.mapAttrs (_: v: v.devShells) perSystem;
    };
}

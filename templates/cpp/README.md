# C++ / CUDA 统一开发环境中心（`templates/cpp`）

本目录是 `nix-vault` 的单输入（仅依赖 `nixpkgs`）C++ / CUDA 共享开发环境中心，配合 Home
Manager 生成的 `~/.config/direnv/lib/cpp-dev.sh`、`cpp-dev-init`、`clangd` 包装器及全局
`~/.config/git/ignore`（已忽略
`.envrc`、`.direnv/`、`.clangd`、`.cache/clangd/`、`compile_commands.json`、`.venv/`、`agent_space/`），为本地 C++、CUDA、PyTorch、TileLang 仓库及
`git worktree` 提供零上游污染、100% `/nix/store` 复用的开发环境。

## 一、三步走环境激活流水线（`~/.config/direnv/lib/cpp-dev.sh`）

1. **`cpp_dev_isolate_host_sdk`（隔离宿主机登录态 SDK）**：清空 `linux-native-sdk.nix` 注入的
   `CPATH`、`C*_INCLUDE_PATH`、`LIBRARY_PATH`、`LDFLAGS`、`PROTOC`、`CMAKE_PREFIX_PATH`、`PKG_CONFIG_PATH`、`CUDA_*`
   等变量，保留全局 `PATH` 工具链与 CA 证书。全局 `clangd` 启动器在检测到项目存在 `.clangd` 或
   `compile_commands.json` 时同样自动剥离 `CPATH`，彻底杜绝 GUI Emacs 下的宿主机头文件劫持。
2. **加载目标环境（`use flake ...` / `use nix`）**：依赖仅通过 `mkShell` 的
   `NIX_CFLAGS_COMPILE`（尾部 `-isystem`）、`NIX_LDFLAGS`（已剔除无效的
   `-rpath $out/lib`）、`PKG_CONFIG_PATH` 与 Nixpkgs 原生补丁读取的 `NIXPKGS_CMAKE_PREFIX_PATH`
   暴露，既不设置 `CPATH`，也不污染 `CMAKE_PREFIX_PATH`（避免抢占 `.venv/bin` 的 `find_program`
   顺序）。
3. **`cpp_dev_finalize`（缓存加速与自愈 `.clangd` 同步）**：配置跨 `git worktree` 共享的
   `ccache`（`CCACHE_BASEDIR="$PWD"`、`CCACHE_NOHASHDIR=1`），自动激活 `$PWD/.venv` 并按需建立
   `compile_commands.json -> build/compile_commands.json` 软链；通过 `.direnv/cpp-clangd.state`
   纯 Bash 指纹缓存实现零子进程跳过无变化的重载（`< 0.2 ms`）。首次生成或环境变化时，`cpp-clangd-sync`
   动态内省 `$CXX`（支持多词包装器），将编译器标准库与 `mkShell` 的 `-isystem` 头文件目录写入
   `.clangd`（补齐 CMake 因识别为编译器隐式路径而从 `compile_commands.json`
   中省略的依赖头，同时保持优先级低于项目自身的 `-I` 与 `-isystem`）；仅在缺失
   `texture_fetch_functions.h`（CUDA 13+）时注入兼容垫片，且绝不覆盖受 Git 跟踪或移除了
   `# Managed by cpp-dev` 标记的 `.clangd`。

## 二、内置共享开发 Profile（`devShells`）

| Profile              | 适用平台                                          | 说明                                                                                                                                                                                                                                                                                                                   |
| :------------------- | :------------------------------------------------ | :--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `#cpp`（`#default`） | `x86_64-linux`、`aarch64-linux`、`aarch64-darwin` | 标准 C++ 环境（禁用 `fortify`/`fortify3` 冲突），内置 `cmake`、`ninja`、`ccache`、`pkg-config`、`python312`、`uv`、`patchelf`（Linux）及 `coreCppLibs`（`zlib`、`zstd`、`lz4`、`openssl`、Linux `numactl`）+ `commonCppLibs`（共 27 个常用库，默认 `withCommonLibs = true`）。                                         |
| `#cuda`              | `x86_64-linux`                                    | 继承 `#cpp`，切换至 `cudaPackages.backendStdenv`，通过 `symlinkJoin` 合并 CUDA Toolkit 与 NCCL，配置 `/run/opengl-driver/lib` 驱动链接路径、默认 `TORCH_CUDA_ARCH_LIST="8.9"` 与 `MAX_JOBS=8`。                                                                                                                        |
| `#pytorch`           | `x86_64-linux`                                    | 设 `withCommonLibs = false`（仅保留 `coreCppLibs` + `openblas` + `rdma-core` + CUDA Toolkit，消除与源码内置 `protobuf`/`fmt`/`gtest` 的 ABI/ODR 冲突并削减 ~85% 包装器参数开销），提供可覆盖的 `USE_*` 增量构建默认开关（含 `USE_GLOG=0`、`USE_GFLAGS=0`）、`$PYTORCH_DEBUG_CMAKE` 与 `pytorch-install-shadow-guard`。 |
| `#tilelang`          | `x86_64-linux`                                    | 设 `withCommonLibs = false`，追加 `-Wno-dangling-reference` 兼容 GCC 16 下 TVM 编译，持久化 `TILELANG_CACHE_DIR`，并通过 `CPP_DEV_CLANGD_EXTRA_CUDA_*` 为 `src/tl_templates/cuda` 与 `3rdparty/cutlass` 提供零报错 CUDA/CuTe 导航。                                                                                    |

## 三、快速初始化、固定依赖共存与工具示例

```bash
# 初始化共享或自有环境（已有不同内容的 .envrc 默认拒绝覆盖，需显式传 --force）
cpp-dev-init [cpp|cuda|pytorch|tilelang|custom] [--force]
cpp-dev-init --extend [cpp|cuda] [--force]   # 在 agent_space/flake.nix 生成单输入本地扩展环境
cpp-dev-init --refresh-clangd                # 忽略缓存强制刷新未受 Git 跟踪的 .clangd

# PyTorch 辅助：安装源码遮蔽保护钩子（兼容 ninja -C build 代码生成与共享 .venv worktree）及单文件 -O0 -g3 定点调试
pytorch-install-shadow-guard
PYTORCH_DEBUG_FILES="c10/cuda/CUDACachingAllocator.cpp:aten/src/ATen/native/cuda/Dropout.cu" \
  CMAKE_PROJECT_INCLUDE="$PYTORCH_DEBUG_CMAKE" pip install -e . -v --no-build-isolation

# 同步锁文件（just up 与 just override-pkgs 已自动串联调用）
just sync-cpp-template
```

- **模式 A（项目自带固定 `flake.nix` / `shell.nix`）**：运行
  `cpp-dev-init custom`（或无参自动探测），生成单行
  `use_cpp_custom`，隔离宿主机 SDK 后动态提取项目自有编译器与 CUDA 版本（CUDA <= 12 自动跳过 CUDA
  13 垫片）生成 `.clangd`。
- **模式 B（Submodule / `CMake FetchContent` / `vcpkg` / `Conan` 固定部分三方库）**：直接使用
  `cpp-dev-init cpp` 或 `cuda`，头文件优先级严格满足 **项目 `-I` > 构建系统命令行 `-isystem` >
  `mkShell` `NIX_CFLAGS_COMPILE`**。
- **模式 C（复用共享缓存并本地开启 `cuDNN` 或追加少量 Nix 包）**：运行
  `cpp-dev-init --extend cuda`（或 `cpp`），`agent_space/flake.nix` 仅声明单一输入 `cpp-hub`
  并直接复用 `cpp-hub.lib.<system>.pkgs` 与 `mkCudaCppShell` / `mkCppShell`（避免二次
  `import nixpkgs` 求值），`extraPackages` 自动排在基础库之前。

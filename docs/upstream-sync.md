# 吸收上游改进

本仓库 fork 自 [ryan4yin/nix-config](https://github.com/ryan4yin/nix-config)。`vr`
是唯一的长期分支，所有主机都从它构建：eva（NixOS，上游 `idols-ai`
的继任主机）、muon（eva 的多用户变体）和 astra（macOS）。本文是吸收上游改进的固定流程。Darwin 的审查进度记录在
[`upstream-sync.toml`](./upstream-sync.toml)。

上游远程名为 `ryan`：

```bash
git remote add ryan git@github.com:ryan4yin/nix-config.git
git remote set-url --push ryan no_push # 防止误推
git fetch ryan main
```

## 原则

- **一次合并处理全部文件。**
  Git 按提交合并：合并之后，这些提交在 Git 看来都已合入，即使解决冲突时保留了本地版本，以后的合并也不会再带来被丢掉的改动。所以 Linux 和 Darwin 的文件要在同一次合并中处理，不能留给另一台机器“以后再合”。可以在 astra 上合并、在 eva 上验证 Linux 主机（见下文），也可以直接在 eva 上合并。
- **拿不准是否跟随的上游改动，由用户拍板。**
  这类改动包括：删除或替换用户在用的工具与功能，改变默认行为或界面，用便利换安全，以及用另一套方案取代本地方案。不要自行决定，也不要只按“本地没改过就跟上游”的合并规则带过。先查清三点：
  - 上游的理由（提交说明、PR、`WORKAROUNDS.md` 等）；
  - 有没有替代；
  - 在主机上的实际影响（实测现状，例如 sysctl 的当前值，不要只看配置）。

  然后列给用户讨论。定下结果后再改，并记入下文本次合并的表格。2026-10 的合并就是这样定下了 trusted-users、内核加固、Neovim、tuios、opencode2 和恢复哪些被删工具。

- **吸收上游的重构，前提是功能相当或更强。**
  共享模块跟随上游。主机相关的改进迁移到本地对应的主机：`idols-ai`/`ai`
  迁到 eva（再按需带到 muon），macOS 的改进迁到 astra。本地新增的主机都保留。
- **替代方案暂时不能工作时，放到本地开关后面。** 例如 mihomo 需要私有的订阅文件，eva 和 muon 就用
  `vr.proxy.backend` 暂时保留 Clash Verge，并写明切换步骤。
- **本地的定制要保留：**
  - fcitx5 与 `pkgs/` 中的 Rime 包。
  - `pkgs/` 中的 Emacs PGTK 构建和 Doom Emacs。
  - `pkgs/` 的包流水线（Nutstore 等）。
  - eva 和 muon 的启动、磁盘、文件系统与 preservation 设置。
  - eva 只用 NetworkManager。
  - Codex 用 pnpm 安装。

  Doom 配置中不再需要的设置注释掉，不要删除；其他随上游删除的工具和功能（例如 herdr、NetBird、nixvim）直接删除，不留注释。

- **逐文件三方合并。** 不要因为一侧有本地定制就整个文件取这一侧：另一侧不冲突的改动会一起丢失。
- **flake input 尽量用新的。** 冲突时逐个 input 取较新的一侧，合并后再
  `nix flake update`。某个 input 破坏了必须保留的本地构建时，只回退这个 input，并写明原因。
- **提交要清楚。** 保留 merge
  commit，不要 squash。对合并结果的修正按领域分成几个提交，提交说明写明原因。

## 日常纪律

- 每台机器开始工作前 `git pull --ff-only`，完成一组提交就推送。快进本地的 `vr`：在检出 `vr`
  的工作区运行 `git merge --ff-only <分支>`。`vr` 被任何工作区检出时，`git fetch . <分支>:vr`
  会被拒绝。
- 不在长期分支上积压改动。长期分支合入 `vr` 之前，先把最新的 `vr`
  合入该分支并验证：2026-10 合入的 astra 分支基于九月同步之前的
  `vr`，合并时多个文件整个取了一侧，事后才逐个补回。

## 合并流程

1. **准备。** 各机器先推送自己的提交，然后 `git fetch ryan main`，阅读双方自 merge
   base 以来的提交说明：

   ```bash
   git log --format='%h %ad %s%n%b' $(git merge-base vr ryan/main)..ryan/main
   git log --format='%h %ad %s%n%b' $(git merge-base vr ryan/main)..vr
   ```

2. **合并。** 在单独的 worktree 中执行 `git merge ryan/main`，逐处解决冲突：
   - `flake.lock` 按 input 取较新的一侧，不要整个文件取一侧。
   - 上游的 `Justfile` 对应本地的 `justfile`。用
     `git merge-file justfile <merge base 的 Justfile> <ryan 的 Justfile>` 三方合并，不留下
     `Justfile`。macOS 的文件系统不区分大小写，不要检出同时跟踪两者的提交。
   - `pkgs/_sources/generated.{json,nix}`
     只会在本地分支之间冲突。按源取较新的 pin，或者合并后重新运行 nvfetcher（见
     [pkgs/README.md](../pkgs/README.md)）。
   - 上游删除的模块：先用 `git grep 'modules\.<名字>\.'`
     找出主机中的设置，再决定迁移、删除还是保留。
3. **审计合并结果。**
   - `just merge-audit HEAD` 把合并结果与两个父提交的干净三方合并逐文件比较。
   - 合并之后又有修正提交时，审计最终的树：
     `just merge-audit --ours <合并前的 vr> --theirs ryan/main HEAD`。
   - 每个列出的文件都要看过：
     - `drops ... non-conflicting hunks`：解决冲突时取了一侧，同时丢掉了另一侧不冲突的改动，几乎总是错误。
     - `--diff`
       对需要三方合并的文件，显示从干净的三方合并到实际结果的差异；整个文件取一侧的情况不输出 diff。
     - 上游删除的文件不应再出现：
       `git diff --name-only --diff-filter=D $(git merge-base <合并前的 vr> ryan/main) ryan/main`
       列出的路径应不在 `HEAD` 中，有意保留的除外。
4. **对比主机。** `just host-diff <合并前的 vr> eva muon`（在 eva 上运行）和
   `just host-diff <合并前的 vr> astra`（在 astra 上运行）。它对比：
   - 启动、文件系统和 swap；
   - preservation；
   - 网络；
   - secrets 及 `/etc/agenix`；
   - 系统服务与软件包；
   - 各用户的 Home Manager 文件和环境变量。

   每处差异都要能用合并中的提交解释。预期之外的差异就是需要修正的地方。

   - 列出要用户决定的上游改动（见“原则”），每一项都附上上游理由、替代方案和实测影响，讨论出结果再改。
   - 逐个核对上游中涉及 ai 主机的提交：`git log --format='%h %s' <merge base>..ryan/main -- hosts/idols-ai home/hosts/linux/idols-ai.nix outputs/x86_64-linux/src/idols-ai.nix`。每个提交要么已在 eva 上生效（迁移过来，或经共享模块自动生效），要么不适用于 eva，要么在下文的合并表格中记录了用户的决定；其余的都要问用户。只看冲突和主机差异会漏掉 eva 从未跟随的改动。

5. **验证。**
   - `just test`（`evalTests`
     也包含 Darwin 主机的测试）。合并中的每次修改之后都要重跑，包括为修复构建失败而改的 pin 和补丁列表。`evalTests`
     遇到第一个失败的系统就报错退出，Linux 的测试失败时看不到 Darwin 的测试结果。
   - 先给下方构建命令加
     `--dry-run`，**联网**核对下载和本地构建清单。未定制的包优先用已信任的二进制缓存。如果 DSH、Grok
     Bot、Orca 等被列为本地构建，先核对输出路径和 Numtide 缓存。下载中断按下文续传，用
     `nix store verify --sigs-needed 1 <输出路径>...` 验签后重查计划，不用 `--fallback` 绕过。
   - 构建 eva 和 muon：`nix build --max-jobs 8 --cores 8 --no-link .#nixosConfigurations.<主机>.config.system.build.toplevel`。
   - 构建 astra：
     `nix build --no-write-lock-file --max-jobs 8 --cores 8 --out-link result-astra .#darwinConfigurations.astra.system`。
   - nixpkgs 更新后，检查 `pkgs/` 中覆盖 nixpkgs 的包和手动固定的包（见
     [pkgs/README.md](../pkgs/README.md#手动固定的包)）。
   - 确认 Emacs、fcitx5/Rime、Nutstore 等本地包能求值和构建。
   - 新文件要先 `git add`，flake 才看得到。
6. **审查 Darwin 路径。** 见下文“审查 Darwin 改动”，然后更新 `darwin.reviewed`。
7. **提交和推送。** 快进 `vr` 并推送，其它机器 `git pull --ff-only`。
8. **激活。** 激活另行决定，只在用户明确要求时进行：
   - eva、muon：`nixos-rebuild boot` 后重启；内核、驱动、防火墙或挂载有变化时不要在线 `switch`；
   - astra：按 [astra 文档](./astra-macos-host.md)操作。

## 在 astra 上合并，在 eva 上验证

astra 能拉取两个远程、求值 Darwin 主机，适合做合并。eva 的配置依赖 IFD 和 x86_64-linux 构建，在 astra 上求值很慢，还常常失败，所以 Linux 主机的求值和构建都放到 eva 上，经 Tailscale
SSH 完成。

1. **建立复用的 SSH 连接。** 只需认证一次：

   ```bash
   mkdir -p /tmp/nv-ssh && chmod 700 /tmp/nv-ssh
   ssh -o ControlMaster=yes -o ControlPath=/tmp/nv-ssh/eva -o ControlPersist=yes -fN <用户>@eva
   eva() { ssh -o ControlPath=/tmp/nv-ssh/eva -o BatchMode=yes <用户>@eva "$@"; }
   eva-git() { GIT_SSH_COMMAND='ssh -o ControlPath=/tmp/nv-ssh/eva -o BatchMode=yes' git "$@"; }
   ```

   只让访问 eva 的 git 命令用 `eva-git`：ControlPath 里没有主机名，导出 `GIT_SSH_COMMAND`
   会把推送到 GitHub 的操作也送到 eva 上。

   主机名用 Tailscale 的名字（`tailscale status`
   可查）。不要把密码写进任何文件。需要密码登录时，通过环境变量交给 `sshpass -e`，只用一次。

2. **取回 eva 上进行中的工作（如果有）：**

   ```bash
   eva-git fetch ssh://<用户>@eva/~/nix-vault vr:refs/remotes/eva/vr
   ```

   eva 上已有别人（或其他 agent）做的合并时，把它当作待审计的输入：先读会话中用户的原话，那里写着这次合并要达成什么；再按“审计合并结果”逐个文件检查。

3. **在 astra 的独立 worktree 中合并：**

   ```bash
   git worktree add /tmp/nv-merge -b merge/ryan vr
   cd /tmp/nv-merge && git merge ryan/main
   ```

   不要只根据 `core.hooksPath` 判断钩子是否启用。`prek`
   也能通过 Git 配置注册钩子，链接的 worktree 同样会运行。若提示缺少
   `.pre-commit-config.yaml`，在该工作区进入开发环境生成配置，或在检查规则未变化时链接主工作区已生成的配置。未安装钩子时，提交前手动对改动的文件运行 nixfmt、prettier 和 typos。

4. **推到 eva 的独立分支，在 eva 上用单独的 worktree 验证。** 不要动 eva 自己的
   `~/nix-vault`：那里可能有未提交的改动，或者正在运行的 agent 会话。被检出的分支不能被推送覆盖，所以推到
   `merge-incoming`，验证 worktree 检出自己的分支 `merge-verify`，每轮重置到推送的提交：

   ```bash
   eva-git push --force ssh://<用户>@eva/~/nix-vault merge/ryan:refs/heads/merge-incoming
   eva 'git -C ~/nix-vault worktree add -b merge-verify ~/nix-vault-merge-verify merge-incoming' # 第一次
   eva 'cd ~/nix-vault-merge-verify && git reset --hard merge-incoming'                       # 之后每轮
   eva 'cd ~/nix-vault-merge-verify && just test && just host-diff <合并前的 vr> eva muon'
   ```

5. **构建。** 构建在 eva 上后台运行，日志写到 `/tmp`，限制为
   `--max-jobs 8 --cores 8`。构建期间不要在 eva 上再启动其它求值或构建：

   ```bash
   eva 'cd ~/nix-vault-merge-verify && nohup nix build --max-jobs 8 --cores 8 --no-link --keep-going \
     .#nixosConfigurations.eva.config.system.build.toplevel > /tmp/eva-build.log 2>&1 &'
   ```

   - `nix flake update` 在哪台机器上运行都可以。在 eva 上运行时，把 `flake.lock` 拷回 astra 再提交。
   - 经 SSH 在 eva 上更新时，私有的 `mysecrets`
     无法非交互地拉取：git 会改用 HTTPS，并在 eva 的桌面上弹出凭据对话框。所以更新时排除它，并禁止弹窗。
   - eva 直连时 `github.com` 经常连不上，`api.github.com` 和 `codeload.github.com`
     却正常。Nix 配了 GitHub token 后，`github:`
     input 改从 API 的 tarball 地址下载。token 只放在环境变量里，不要写进文件：

     ```bash
     inputs=$(nix flake metadata --json | jq -r '.locks.nodes.root.inputs | keys[]' | grep -v -x mysecrets)
     export NIX_CONFIG="access-tokens = github.com=$(gh auth token)"
     GIT_TERMINAL_PROMPT=0 SSH_ASKPASS_REQUIRE=never nix flake update $inputs
     ```

     `mysecrets` 在 astra 上用 `just upp mysecrets` 单独更新。

   - 有些源码只能经代理下载，例如 nixpkgs 的 WeChat 来自 web.archive.org。构建前在 eva 上打开 Clash
     Verge（TUN 模式），换成 mihomo 后则由 mihomo 负责。Go 包的依赖来自 proxy.golang.org，也要代理，另见“常见问题”。
   - eva 上的 Clash
     Verge 没有开启 IPv6：TUN 模式下 DNS 只返回 IPv4 地址，只能经 IPv6 访问的替代源每次查询都要重试到超时，构建明显变慢。2026-10 时的 SUSTech 镜像就是这样，eva 上 2026-08 的旧系统还在
     `substituters` 中列着它（新配置已经没有）。这时用 `--option substituters '…'`
     把它去掉再构建；eva 的用户在 `trusted-users` 中，可以这样覆盖。
   - astra 上对 astra 做同样的验证。

6. **收尾。** 构建都通过后，在 astra 上快进 `vr` 并推送。eva 的 `~/nix-vault` 在没人使用时再
   `git pull --ff-only`。然后清理：

   ```bash
   eva 'git -C ~/nix-vault worktree remove ~/nix-vault-merge-verify && git -C ~/nix-vault branch -D merge-verify merge-incoming'
   git worktree remove /tmp/nv-merge && git branch -D merge/ryan
   ssh -O exit -o ControlPath=/tmp/nv-ssh/eva <用户>@eva
   ```

## 审查 Darwin 改动

合并时 Darwin 文件也已三方合并。这一步按路径复查，确认没有遗漏上游的改动，或者把取舍写下来。

1. `just upstream-darwin` 列出 `darwin.reviewed` 之后、已合入 `HEAD` 的上游提交中修改了
   `darwin.paths` 的部分。加参数 `ryan/main` 还会列出尚未合并的提交。逐条用 `git show <提交>`
   阅读改动和提交说明。
2. 对 `darwin.paths` 中的路径运行 `git diff ryan/main HEAD -- <路径>`，把每处差异归为三类：
   - (a) 上游的改动没有被采纳：移植。
   - (b) 本地有意的定制：保留。
   - (c) 上游的改进但与本地约定冲突：不移植，在代码注释或下文“有意保留的差异”中写明原因。

   只看提交列表不够：merge base 过旧时，文件可能整个停留在旧版本。2026-04 的 61aed7c6 合并的 merge
   base 是 2023 年的提交，合并时原样保留了 vr 一侧的
   `modules/darwin/apps.nix`。上游 2025-11 到 2026-04 间对它的修改都没有进来，之后的合并也不会再带来。

3. Homebrew 条目先核对是否已删除、改名或停用，可以查 formulae.brew.sh 的 API（`https://formulae.brew.sh/api/formula/<名字>.json`、`.../api/cask/<名字>.json`）和 homebrew-cask 的提交历史。注意：
   - Homebrew 6 默认要求信任 tap，nix-darwin 对全限定名（`<用户>/<tap>/<名字>`）的条目默认信任。
   - fern/frieren 使用 `cleanup = "zap"`：清单中删除或注释掉的条目，会在下次激活时被卸载并清除数据。
   - astra 使用 `cleanup = "check"`：有未声明的包时，激活中止。
4. 验证 astra、fern、frieren 的 `system.drvPath` 并构建 astra，然后把 `darwin.reviewed`
   改为审查到的上游提交，在提交说明中写明。

## 2026-10 的合并

Codex 先在 eva 上合并了 ryan/main
f32d67a5（93700824）。之后在 astra 上把它与 vr 合并（78d4ade4），再合入 9c388195（dfa4a0b1），审计、修正，并在 eva 上验证。最后合入的 bac43e0e（3bb8cf81）只改了上游 mihomo 的 README 和网关脚本，主机配置不变。审计发现的问题，以后的合并要注意：

- 36 个冲突文件整个取了一侧，其中 23 个因此丢掉了另一侧不冲突的改动，例如编辑器环境变量和终端设置。`just merge-audit`
  现在会标出这种情况。
- 主机配置中出现双方都没有的改动：
  - eva 改用 systemd-networkd；
  - swapfile 写成 96 GiB 并带 `size`：激活时 NixOS 会删掉 eva 现有的 64 GiB swapfile，再按 96
    GiB 重建，而磁盘只剩约 80 GiB；
  - disko 布局使用默认分区标签，与 eva 的磁盘对不上；
  - 本地 `hosts/{eva,muon}/mihomo.nix` 被删除；
  - mihomo 的 README 写成在 eva 上启用。
- 13 个 flake input 比上游旧。
- 换 mihomo 时，上游删掉了 `clash-verge.desktop`
  登录自启项。用选项保留被替换的功能时，上游一并删掉的配套设置也要保留。
- 第一轮审查只看了冲突和主机差异，漏掉了 eva 本应跟随或需要用户决定的 ai 改动：vinput、上游删除的 agent
  CLI、Lutris/umu、Steam 的 gamescope 会话、#348 的其余部分、ctx7 的旧目录，以及更早的 binfmt 静态模拟器。按提交逐个核对（见合并流程第 4 步）之后才找出来。

### 2026-10-15：合入 b4dae701

在 astra 上合并（0006492d），在 eva 上验证。上游这一段主要是 Ryan 自己的主机：aquamarine 作为双 GPU 推理主机重新启用，ai 换回 MSI
B760M 主板、只剩 RTX 4090，并改为按 `en*`
前缀匹配网卡。共享部分有 mihomo 的 DNS 与网关修复、colmena 改为在目标主机上构建（已并入
`justfile`），以及 vinput 从 v2.4.0 升到 v2.4.2（eva、muon 使用）。逐个核对 ai 的提交后，没有需要迁到 eva 的改动：eva 早已使用 ai 现在改用的 NVENC
Sunshine 设置，只有一块 GPU，用 NetworkManager 而不是 networkd；ai 把用户加入 render 组是为 Intel
NPU 上的语音识别，eva 的 vinput 经 `/dev/nvidia*`
使用 GPU。上游没有改 Darwin 路径，`darwin.reviewed` 推进到 b4dae701。上游新增的 `idols-ai-net`
测试求值 `ai-niri`，本地不构建 ai，因此删除。

### 2026-10-26：合入 b334336c

在 astra 上合并（6463d716），在 eva 上验证。上游这一段有 73 个提交。共享部分：TuneD 改为内核自己的 CPU 调频（#461），vinput 的配置放进仓库（#445），dsh 改为只用 Nushell（#473、#475、#476），colmena 节点改从
`nixosConfigurations` 重建（WA-042），k3s 的 MicroVM 客体直接运行 `nixosConfigurations`
中的系统（#483），新测试要求 exporter 绑定局域网地址，根证书黑名单（WA-040，合并后随 input 更新删除），yazi 插件（#469），以及 hypridle 检测手柄和媒体播放。其余是 Ryan 自己的主机：aquamarine 在 NPU 上运行 Whisper（只有它用新增的
`nixpkgs-npu` input），ai 新增 DDC/CI、OpenRGB 和主板传感器。

合并之前，astra 主检出中有 10-16 到 10-19 的未提交改动：nvfetcher 源更新、astra 改用 Xcode 的编译器、Bevy 模板。astra 第 13 代和 eva 第 283 代就是用这些改动构建的。按用户决定，把它们拆成三个提交，接在合并之后。

需要用户决定的改动，结果都记在下表中（2026-10-26）。逐个核对 ai 的提交后，以下改动不适用于 eva：

- `neighbour-probe.nix`（WA-035）：针对 ai 的 Mesh WiFi 回程；
- `modules.remote-builders.enable`：经 aquamarine 构建；
- `~/models` 的持久化；
- swapfile 从 96G 改为 32G；
- niri 的显示器模式；
- nvidia-gpu exporter 绑定局域网地址：eva 没有这个 exporter；
- ai 的 OpenRGB 持久化：eva 有自己的条目。

上游测试中的主机按本地情况改写：`cpu-power` 用 eva、muon 代替 `ai-niri`；`cpu-power` 和
`microvm-guest-parity` 在 youko 不存在时跳过它（youko 需要私有 secrets）；aarch64 的 `cpu-power`
中，shoukei 没有 `my-asahi-firmware` 时 Asahi 模块关闭，调频器是 `powersave` 而不是
`schedutil`。上游修改的 Darwin 路径只有 conda 的删除和文档，`darwin.reviewed` 推进到 b334336c。

在 eva 上验证时发现并修正：

- muon 的 `preservation-users.nix` 把 eva 的 `preservation.nix` 当作函数调用，后者新增
  `config`、`lib` 参数后 muon 无法求值。迁移提交中一并修正，并在 eva 的文件开头注明这个调用。
- 关闭 exporter 后，`monitoring.nix`
  仍让两个单元排在 network-online.target 之后，留下没有命令的单元，所以合并提交把它们屏蔽。
- tuios v0.10.1 的 Go 依赖要从 proxy.golang.org 下载，eva 直连不通，见“常见问题”。

合并之后单独更新了 flake
input（11a307ac）：nixpkgs 到 2026-10-23（3ec63636），nixpkgs-darwin 到 2026-10-24（674a2028），nixpkgs-stable、nixpkgs-master、home-manager、nix-darwin、preservation 等到 10 月下旬。nix-darwin 没有改动 Homebrew 和激活。新的 nixpkgs 删除了
`boot.initrd.systemd.enable`：systemd
initrd 已是唯一的 initrd，仍设置这个选项的配置在构建时断言失败（eval 测试不检查断言，所以测试仍然通过）。同一提交删掉了 eva（muon 共用）、ai、aquamarine 和 shoryu 的 preservation 中的这一行，它们的 initrd 不变；preservation 也随之去掉了对应的断言。`scripts/host-facts.nix`
用 `tryEval`
读取这个选项，host-diff 因而仍能比较更新之前的版本。同一提交还删除了上游的 WA-040（`modules/base/security.nix`
的根证书黑名单）：更新后 nixpkgs 的 `nixos/modules/security/ca.nix` 和 nix-darwin 的 `security.pki`
已自行把“Comodo AAA Services root”列入黑名单，NSS
3.131.1 也直接删除了三个 emSign 根证书；黑名单中写着证书包里已不存在的证书时，cacert 的构建会失败，所以保留本地的列表会让所有主机的 nss-cacert 构建失败。删除后被拒绝信任的根证书与之前相同，WA-040 已满足它自己写明的删除条件。本地的 udisks
overlay（3d7ce5b5）也一并删除：它因为 udisks
2.11.1 在本地构建 gtk-doc 和检查失败而关掉了这两项；现在 nixpkgs 的 2.11.2 已由 Hydra 带着这两项构建并缓存，保留 overlay 只会让 udisks 和依赖它的包（包括 udiskie，它的 keyring 测试在 eva 的构建沙箱中失败）都在本地重新构建。随后检查手动固定的包（7d97d1e8、68f6ac23、3d9c7194、2010e0d9）：

- unstable 的 contour 已在缓存中，改回 unstable。
- unstable 的 Zotero 10.0.4 改用二进制的 Firefox ESR 140.17.0，比固定的 10.0.2 新。ESR
  140 已于 2026-10-13 停止安全更新，nixpkgs 因此把这个 Firefox 标为不安全，拒绝求值。固定的 10.0.2 内置 Gecko
  140.16.0，同样停止支持，而且少一版安全修复；Zotero 10 本身面向 ESR
  140，目前没有基于受支持内核的 Zotero。用户决定（2026-10-26）改用 10.0.4：`vars/default.nix` 的
  `permittedInsecurePackages` 只放行
  `firefox-esr-140-bin-unwrapped-140.17.0esr`，NixOS、nix-darwin 和独立 Home
  Manager 的 nixpkgs 配置都读取它（fern、frieren 和独立配置也装 Zotero），并删除 `nixpkgs-zotero`
  input。这个 Firefox 不在缓存中，Zotero 在本地构建，不编译 Firefox。
- Warzone 2100 和 Cataclysm DDA 在 unstable 中仍没有缓存，继续用 26.05。
- zed-editor-bin 从 1.23.2 升到 Zed 最新的稳定版 1.25.3：更新后 nixpkgs-darwin 的 zed-editor 是 1.25.3，astra 的 eval 测试要求本地固定的官方版本不旧于它。
- 按用户决定，其余手动固定的包也升到最新版：computer-use-linux 0.7.27 和 cua-driver
  0.38.0（只有 kana、ruby 使用），Darwin 上的 JetBrains Toolbox 3.9.0.88839，以及 Godot 用的 OpenXR
  loader（OpenXR-SDK-Source 1.1.65）。Android cmdline-tools 已是最新版。
- astra 构建打了补丁的 Node 24.21.0 时，inspector 测试因 127.0.0.1:9444 被一个带
  `--remote-debugging-port=9444`
  的 Chrome 占用而失败（Darwin 的构建与本机共用网络）。这个 Node 只因 f5d50079 的 V8 补丁才需要本地构建，上游的构建已在缓存中。按用户决定（2026-10-27）删除
  `pkgs/nodejs` 和只为它服务的
  `modules/darwin/overlays.nix`，改用 nixpkgs 的 Node（2010e0d9）。nixpkgs-darwin 现已缓存 Wrangler
  4.151.1，当初需要这个补丁的 Wrangler 构建也不再在本地进行。Node 24.21.0 自带的 V8 仍有这个问题，见
  [astra 文档](./astra-macos-host.md)。

### 2026-10-30：合入 def7d8f7

在 astra 上合并（eef0d345），在 eva 上验证。上游这一段有 12 个提交：nixpkgs 和 nixpkgs-darwin 更新到 e62746b（2026-10-28），Avahi 的发布设置随之改为
`settings.publish`（eva 生成的 `avahi-daemon.conf` 与之前完全相同），gitea 改用
`ROOT_URL`；删除 WA-002（helm 不再取自 nixpkgs 25.05）和 WA-003（lanzaboote
v1.2.0 不再需要让它的 rust-overlay 跟随本仓库）；tuios 升到 v0.11.1、ponytail 升到 v5.3.3，pyclipsync 改跟 main；Nushell 开启
`loadSessionVariables`；重新加入 gitleaks；nvidia
exporter 排到 network-online.target 之后；agents 规则的补充；niri 的 Steam 窗口规则（还没设标题的 Proton 窗口也全屏，ai 的输出按需开启 VRR）；删除 VS
Code；私有 secrets 仓库的规则文件改名为
`agenix-rules.nix`。需要用户决定的改动，结果记在下表中（2026-10-30）。

逐个核对 ai 的提交：preservation 中 `boot.initrd.systemd.enable` 一行，eva 已在 11a307ac 中删除；VS
Code 按用户决定保留；按需 VRR 不迁移：eva 的桌面是 GNOME，它的 niri 输出配置只设缩放和位置，而共享的窗口规则只在输出设置了
`variable-refresh-rate on-demand=true` 时起作用，是否开启 VRR 取决于 eva 的显示器。

其余的处理：

- 根证书黑名单：上游 e8e9691f 只保留 "Comodo AAA Services
  root"，理由是 nix-darwin 只把列表原样传下去。锁定的 nix-darwin（bb0b90db）其实会自己加上这一项，NixOS 的
  `ca.nix` 也一样，astra 的证书包中这个根证书被标为不受信任。本地仍不设黑名单，见“有意保留的差异”。
- shoryu 的 preservation 改用上游的版本：vr 中的是上游 1222bb25（2026-02，收紧家目录权限）之前的旧版，是早先的合并留下的。
- 私有 secrets 仓库仍用 `secrets.nix`：agenix
  0.18 还能找到它，但会提示这种用法已弃用，见“待处理”。`secrets/README.md` 保留本地的写法。

在 eva 上验证时发现并修正：合并最初跟随上游删除了 `rust-overlay` input，eva 上的 `just test`
因此求值失败。本地的 `pkgs/warp-terminal`
调用 Warp 上游的 flake，要把 crane 和 rust-overlay 传给它（经
`modules/base/overlays.nix`），所以合并提交保留这个 input。

合并之后更新了 flake input（57e96049）。astra 从 GitHub 下载太慢，改在 eva 上运行，再把 `flake.lock`
拷回 astra。两台机器下载 nixpkgs 的 tarball 时都偶尔报
`Truncated tar archive`，原因是下载中途超时，重试即可。

- nixpkgs 保持上游锁定的 e62746b0（2026-10-28），与 nixpkgs-darwin 相同。`flake.nix`
  中它跟随 nixos-unstable，而这个分支还停在 31ecbaca（2026-10-27），直接更新反而会退回旧版本。
- llm-agents 更新到 2026-10-30：按用户决定，dsh 从 0.2.1-rc.4 升到 rc.5，codex 升到 0.166.0，opencode2 升到 2.2.2。
- 其余更新的有 firefox（nightly）、microvm、nixpkgs-master、nur-ryan4yin、rust-overlay、winapps 和 xremap-flake。

### 2026-11-04：合入 432de267

在 astra 上合并（5075a4b1），在 eva 上验证。上游这一段有 84 个提交，大部分是 Ryan 自己的主机：youko、aquamarine、shoryu、shushou 加上 auditd 和服务的 systemd 加固，多个开机时运行一次的服务改为 udev 规则，Wake-on-LAN，youko 上的 Nix 缓存代理，ruby、kana 改用新的 agent 主机配置。共享部分：

- SSH 关闭 keyboard-interactive 认证，只认 Nix 中声明的公钥（`authorizedKeysInHomedir = false`）。eva、muon 仍强制允许密码登录；eva 上 vitalyr 没有
  `~/.ssh/authorized_keys`，60 天内的登录都来自 astra 的密码登录，因此没有影响。muon 见“待处理”。
- 终端（kitty、Ghostty、Zed）直接启动 Nushell，不再经过 `bash --login`。原来 `config.nu` 中
  `path add` 的目录改由 `home.sessionPath`
  提供，本地的 pnpm 和 npm 前缀目录一并放入；Bash 中这些目录因此从 PATH 末尾移到前面，与 Nushell 一致。astra 的 PATH 顺序仍由
  `home/hosts/darwin/darwin-astra.nix` 的 `mkBefore` 列表保证，Nix 的目录在 Homebrew 之前。
- tuios 改用 nixpkgs 的包；删除 nix-gaming（osu-lazer-bin 在 nixpkgs 中是同一版本 2026.1005.0，本地对 osu-mime 的覆盖随之删除）和 pyclipsync（上游的理由是 WeChat、QQ 已是原生 Wayland）。
- CanoKey 改用 systemd 自带的 uaccess 规则，用户不再加入 plugdev。
- 字体：Source Han 改为安装同一套字形的 Noto CJK（`Noto Sans CJK SC`
  等），并加日文、韩文的回退。Doom 的中文字体（`config.el`）和 `AGENTS.md` 的字体排查规则随之改名。
- 文档移到 `docs/`（`WORKAROUNDS.md`、`SECURITY.md`、`BACKUP.md` 等），`docs/README.md`
  是索引，本地加了本 fork 的文档。
- Darwin：agenix 的 secret 用 `path` 直接放到
  `/etc/agenix`（astra 没有这些 secret，不受影响）；Homebrew 镜像改经 `onActivation.extraEnv` 传给
  `brew bundle`（astra 早已这样做，只影响 fern、frieren）。
- 上游也删除了根证书黑名单（WA-040），与本地一致。

需要用户决定的改动，结果记在下表中（2026-11-04）。逐个核对 ai 的提交：

- c732f3b9：WiVRn 的音频改由 WirePlumber 脚本在头显连接时设为默认设备，迁到 eva（`hosts/eva/ai/vr.nix`）。`just vr`
  不再运行 `scripts/wivrn-audio.nu`，`just vr-audio` 删除。
- bc0df6a8、c3840734：OpenRGB 开机和唤醒后关灯，按用户决定迁到 eva（`hosts/eva/openrgb/`）。
- 7ea9fd31（IPython）、ccffddc8（WeChat）、432de267（Qwen Code）：见下表。
- b5c57359：去掉 `nvidia-drm.fbdev=1`
  内核参数。不迁移：NVIDIA 模块经 modprobe 设置相同的值，eva、muon 保留这个参数不改变行为，也就不必改动它们的内核参数。
- 8d32297d：Insta360 Link 的 usbcore quirk。不适用，eva 没有这台摄像头。
- f7a92ac7：NVMe APST（原 WA-008），eva 本来就没有迁移。

在 astra、eva 上验证时发现并修正：

- 上游把 `nixpkgs.config` 设在共享的 `modules/base/nix.nix` 中，而 Darwin 已用 `nixpkgs.pkgs`
  传入外部创建的实例，nix-darwin 的断言因此失败。本地只在 `modules/nixos/base/nix.nix`
  中设置；Darwin 用同一份
  `nixpkgsConfig`（`outputs/default.nix`）创建实例（`lib/macosSystem.nix`）。`permittedInsecurePackages`
  也并入了 `nixpkgsConfig`。
- 上游删掉了不再使用的函数参数，合并时 `home/base/core/git.nix` 的 `config` 和 shoukei 的
  `apple-silicon.nix` 的 `lib` 也被删掉，而本地的版本仍在使用，补回。
- Git 把上游 `idols-ai` 的输出和测试文件按改名对应到 eva 的文件：`outputs/x86_64-linux/src/eva.nix`
  因此删掉了 `hardening/bwraps`（正是需要的），`eva-vr` 测试多出一行重复的
  `qwenStatePreserved`（已删除）。
- 上游的新测试按 Ryan 的主机编写，改为检查 eva，并跳过需要私有 secrets 的主机：`cpu-power`、`remote-builders`
  （eva 不经 aquamarine 构建）、`nixpak-policy`（只检查 WeChat）、`security-service-hardening` 和
  `youko-*`（没有 youko 时跳过）、`security-ssh-auth`（eva、muon 有意允许密码登录）、`agent-profile`（本地的 Codex 用 pnpm 安装，改查 pi）。
- ruby、kana 用的 `modules/nixos/server/qemu-guest-hardware-configuration.nix`
  还是上游重构（改为导入
  `./qemu-guest.nix`）之前的旧版，是早先的合并留下的。这两台虚拟机因此没有关掉
  `modules.hardwareTools`，带上了新的 RAPL udev 规则，`cpu-power` 测试失败。改用上游的版本。
- 上游在 `modules/nixos/desktop/xdg.nix` 中加入固定为 0.8.2 的
  `xdg-desktop-portal-wlr`（WA-046：0.8.4 下 niri 上 Zoom 的屏幕共享失效）。本地
  `modules/nixos/desktop.nix`
  的 Wayland 部分还保留着上游早已删除的 portal 设置，启用了 nixpkgs 的 0.8.4，两个包提供同名的用户单元，eva 的
  `user-units` 构建失败。删掉本地的这一份。
- nixpkgs 的 osu-lazer-bin 与 nix-gaming 的源码路径不同，缓存中没有，eva 直连 GitHub 下载很慢。在 astra 上经代理用
  `nix store prefetch-file --name osu.AppImage --expected-hash <哈希> <URL>`
  取回（存储路径相同），再 `nix copy` 到 eva。
- astra 的 `nixBeforeHomebrew` 测试：`home/darwin/shell.nix`
  又列了一次 Homebrew 的目录，测试改为按每个目录第一次出现的位置比较。

合并之后更新了 flake input（fa42e6b7），在 eva 上运行，再把 `flake.lock` 拷回 astra：

- nixpkgs 和 nixpkgs-darwin 都保持上游也锁定的 e62746b0（2026-10-28）：
  - nixos-unstable 的 0bb2eedc（2026-11-01）带来 xdg-desktop-portal-wlr
    0.8.5，`modules/nixos/desktop/xdg.nix`
    中 WA-046 的断言就会让所有桌面主机求值失败。上游要求先在 niri 上用新版本重新测试 Zoom 的屏幕共享，再去掉 0.8.2 的固定；eva 用 GNOME，这里没有测试的条件，等上游处理。
  - nixpkgs-unstable 的 ea9e3ef3（2026-11-03）在 Darwin 上构建 mold
    3.0.0 失败（安装步骤要移动 Darwin 上不会生成的
    `lib/mold-wrapper.so`），helix、neovim、nix-index、mycli 也还没有 aarch64-darwin 的缓存。
- nix-darwin 从 bb0b90db 更新到 ff0e21a4，只有选项说明的拼写和测试的改动，Homebrew 和激活不变。
- 其余更新的有 nixpkgs-master、nixpkgs-stable、llm-agents、firefox（nightly）、crane、rust-overlay、catppuccin、doomemacs、nu_scripts 等。
- 手动固定的 Zed 顺带升到最新的稳定版 1.26.2（8c98a92a）。

切换 eva、muon 时要用 `switch-to-configuration boot` 加重启，不能在线 `switch`：`/etc/ssh`
改在 initrd 中挂载后，新系统里没有 `etc-ssh.mount`
单元，dry-activate 显示在线切换会停掉它，把持久化的 `/etc/ssh`
卸载掉，sshd 随后会看不到原来的主机密钥。

### 2026-11-07：合入 2b8274de

在 astra 上合并（e074266e），在 eva 上验证。上游这一段有 21 个提交：CanoKey 用于 sudo、SSH 登录和 shoukei 的 LUKS 解锁（#516、7cfda39c），沙箱中的浏览器使用 FIDO2 安全密钥（#515），Steam、Heroic 和 umu 进 nixpak 沙箱（#519、#520），youko 的缓存代理加入 ustc 和 cachix。共享部分：

- QQ 的窗口用 Wayland，复制却走 X11 剪贴板，沙箱中没有 X11 时一复制就退出（34e984fb），上游给 QQ 的沙箱开了 X11；niri 上为此恢复 pyclipsync（ba149b5e）。
- nixpak 沙箱经 `TZ` 拿到时区名（c4a00e50）：`/etc/localtime`
  绑定进沙箱后成了普通文件，ICU 只能读到含糊的缩写
  `CST`，把它当成美国中部时间。`environment.sessionVariables.TZ` 取
  `time.timeZone`，所有 NixOS 主机的会话因此多一个 `TZ`。
- CanoKey 模块（eva 开启）：sudo 可以用触摸密钥代替密码（pam_u2f），只在 `myvars.canokeyU2fKeys`
  非空时启用。本地的 `canokeyU2fKeys`、`canokeySshKeys`
  都为空，sudo 和 SSH 登录不变；注册方法见上游新增的
  [security-keys.md](./security-keys.md)。需要触摸时弹出通知（yubikey-touch-detector，#518）。GnuPG 的 scdaemon 改经 pcscd 访问智能卡（`disable-ccid`）：astra 上改用 macOS 的 PC/SC，这是 astra 的闭包中唯一的变化；Linux 上只有开启 CanoKey 模块的 eva 运行 pcscd，muon 的 GnuPG 因此看不到智能卡，muon 上有人用的话要开启 pcscd。
- IPython 的历史改为只存在内存中（9f29b48b）。本地按 2026-11-04 的决定关掉了上游的
  `ipython_config.py`，历史照旧写入 `~/.ipython`，不受影响。
- 沙箱应用的“打开方式”列表中，PDF 加入 Firefox（0704ba5e）；默认仍用 Okular。
- dsh-nu 的文档删除（d7c493f5），本地本来就不用它。

需要用户决定的改动，结果记在下表中（2026-11-07）。逐个核对 ai 的提交：

- 1d7b06d1：唤醒后改为重启 OpenRGB 服务，迁到 eva（`hosts/eva/openrgb/default.nix`）。原来的做法是向运行中的服务加载 profile，而服务的控制器列表已经过期，报告成功，灯却不会灭。
- 08d2ff75、b726c28c：ai 的 Steam、Heroic、umu 数据移到 `~/Gaming`。按用户决定不迁移，见下表。
- 71fa9282：ai 的 GitHub 密钥改为先用 CanoKey 上的
  `~/.ssh/id_ed25519_sk`。不适用，eva 没有注册这样的密钥。
- 9f29b48b：只改 ai preservation 中的注释，见上文 IPython 一项。

在 astra、eva 上验证时发现并修正：

- 本地的 `gui-base.nix` 在沙箱的 `/tmp` 上挂载 tmpfs。nixpak 先处理所有绑定、最后挂载 tmpfs，QQ 的
  `/tmp/.X11-unix` 绑定因此会被盖住，开 X11 不起作用。开了 X11 的应用改为把
  `$XDG_RUNTIME_DIR/nixpak-<appId>-tmp` 绑定到 `/tmp`，与上游的 `desktop-base.nix`
  相同；Firefox、Telegram 仍用 tmpfs。新的 `eva-sandboxes` 测试检查这一点和 Firefox 的 FIDO2 绑定。

合并之后在 astra 上更新了 flake
input：nixpkgs 和 nixpkgs-darwin 仍停在上游也锁定的 e62746b0（原因见“待处理”）；更新的有 llm-agents（各 agent
CLI 的小版本）、nixpkgs-master、nixpkgs-stable、home-manager、firefox（nightly）、doomemacs、catppuccin、crane、rust-overlay、nicpkgs 和 nixos-apple-silicon。doomemacs 更新后，astra 激活后要在干净的登录 shell 中运行一次
`doom sync`。经本机代理访问 github.com 时约三分之一的连接被断开，一次 `nix flake update`
中任何一次下载失败都会整体失败，所以逐个 input 更新并重试。

验证期间上游又有两个提交，一并合入（085c91c0，ryan/main ad3923df）：

- a7787198：没有 Home
  Manager 的服务器主机（`modules/nixos/server`）启用 NixOS 的 nushell 模块，关掉每次开机都会出现的欢迎横幅。
- ad3923df：上游的 agent 主机（`home/linux/tui.nix`：aquamarine、ruby、kana）改用各自的 `gh`
  登录，经 HTTPS 访问 GitHub。本地的 `home/base/core/git.nix` 保留
  `modules.git.personalIdentity`，加上上游的 `modules.git.githubSsh`，两者都开启时才把
  `https://github.com/VitalyAnkh` 改写为 SSH。eva、muon、astra 不导入 `tui.nix`，不受影响。

同一轮中按用户要求（2026-11-08）改变了 eva 的代理：`outputs/x86_64-linux/src/eva.nix` 在私有 secrets
input 中有 `hosts/eva/nixos.nix` 时导入它。这个私有模块提供 eva 的代理，并把 `vr.proxy.backend`
设为新增的 `none`，`hosts/eva/proxy.nix` 因此不再安装 Clash
Verge 的服务和登录自启。两套代理都有 TUN，同时运行会争抢路由、DNS 和 GNOME 的系统代理设置。`hosts/eva/preservation.nix`
中 Clash Verge 的数据目录保留，需要时把私有模块中的 backend 改回 `clash-verge` 即可。muon 不变。

### 2026-11-10：合入 96fc0e35

在 astra 上合并（9fd8b7f2），在 eva 上验证。上游这一段只有 3 个提交，合并没有冲突，也没有修改 Darwin 的路径和 ai 主机的文件：

- abda12c0（#522）：CanoKey 模块让 polkit 的认证弹窗也接受触摸密钥，并新增 WA-050：nixpkgs 只在全局开启
  `security.pam.u2f.enable` 时为 pam_u2f 放开 `polkit-agent-helper@`
  的设备沙箱，而这里只对 sudo 和 polkit 单独开启。两项都只在 `myvars.canokeyU2fKeys`
  非空时生效；本地的列表为空，eva 的 polkit 仍只用密码，`just host-diff`
  中 eva、muon 没有变化。以后注册了密钥，sudo 和 polkit 都会接受触摸，登录和锁屏仍用密码。
- 7c2f52c9：mihomo 的策略让 `services.googleapis.cn` 走代理，避免 Google
  Play 选到大陆的 CDN 再经境外代理下载。eva 用私有模块提供的代理，muon 用 Clash
  Verge，都不运行 mihomo，换成 mihomo 后才生效。
- 96fc0e35（#523）：agents 的全局规则、评测和 skill 文档。本地默认不把它们装到主机上（`modules.agents.globalRules.enable`、`modules.agents.skills.enable`
  关闭），只是仓库中的文档。

没有需要用户决定的改动。`darwin.reviewed` 推进到 96fc0e35。

合并之后在 astra 上更新了 flake
input。nixpkgs 和 nixpkgs-darwin 仍停在上游也锁定的 e62746b0：WA-046 的断言没有变，Hydra 上 aarch64-darwin 的 mold 最近一次成功构建仍是 10-21 的（见“待处理”）。更新的有 home-manager、llm-agents（dsh 仍是 0.2.2-rc.1，web
profile 的插件不受影响；qwen-code、pi、antigravity-cli 是小版本）、nixpkgs-master、nixpkgs-stable、firefox（nightly）、nicpkgs、nixos-apple-silicon、nur-ryan4yin、rust-overlay 和 xremap-flake。这天 astra 和 eva 从 GitHub 下载都只有约 40–110
KB/s，nixpkgs-master 直连下载三次都中途断开，改用“常见问题”中固定修订预取的办法。

在 eva 上验证：`just test` 通过；`just host-diff da123f4f eva muon` 中 muon 没有变化，eva 只有
`NAUTILUS_4_EXTENSION_DIR` 指向的 `system-path` 换了哈希。eva、muon 的闭包与之前相比：

- llm-agents 的 CLI 是小版本：antigravity-cli、antigravity-hub、antigravity-ide（2.5.5 →
  2.6.0）、orca、pi、qwen-code。
- firefox nightly，xremap 0.15.18。
- `home/linux/gui/base/creative.nix`
  取自 nixpkgs-stable（26.05）的程序版本不变，依赖有变化：wine 新依赖 samba，kicad 新依赖 wxwidgets，ldtk 的 appimage-run 新依赖 libmikmod。
- 内核、initrd 和内核参数不变，可以在线切换。

eva 第一次构建时，cache.numtide.com 上的 orca、qwen-code、antigravity-hub 下载反复中途断开，这天 eva 访问境外的 TLS 握手约一半失败；astra 上的 qwen-code 也是这样。改用“常见问题”中断点续传的办法取回。

### 2026-11-12：合入 1bef53bf

在 astra 上合并（a18fa900），在 eva 上验证。上游这一段有 9 个提交，其中两个只更新 `flake.lock`：

- c05181f9：删除 Qwen Code。用户决定跟随（2026-11-12）：agents 模块不再安装它，eva 不再持久化
  `~/.qwen`。eva 的 `~/.qwen`
  是空的，astra 上没有这个目录，shell 历史中也没有用过它；muon 一直没有切换到持久化 `~/.qwen`
  的generation。
- 093f3ad8、a6fd893c、c703b590：aquamarine 的 NPU 改用 NixOS 自带的模块，软件包取自新增的
  `nixpkgs-small` input（nixos-unstable-small），替代
  `nixpkgs-npu`（WA-037）。只有 aquamarine 用到它。
- 0dcbbb02、c909b134、d5ee0b16（#524–#526）：Ryan 注册了两把新的 CanoKey，各主机的 SSH 只认其中的常驻 FIDO2 密钥，各主机自己的 SSH 密钥和旧的 GPG 子密钥退役，pass 改用 CanoKey 上的 OpenPGP 密钥。这些是 Ryan 自己的密钥，本地不跟随（见下表）。跟随的部分：
  - 删除部署旧 GPG 子密钥的 secret。私有仓库没有这个文件，原本就被跳过，没有变化。
  - `home/base/tui/gpg/README.md` 采用上游的重写，换成本仓库的路径、邮箱和密钥说明。
  - 上游不再在 `modules/base/nix.nix` 中设置 `nixpkgs.config`（本地原本就只在
    `modules/nixos/base/nix.nix` 中设置），新增的 Darwin 测试 `nixpkgs-config` 在本地通过。
  - frieren、shoukei、ai 的 GitHub `IdentityFile`
    删除只涉及上游的主机，eva、muon 各用自己的 GitHub 密钥，不变。

需要用户决定的只有 Qwen Code。`darwin.reviewed`
推进到 1bef53bf：Darwin 路径上的 d5ee0b16（GPG 子密钥的 secret）已跟随，0dcbbb02 中 frieren 的
`IdentityFile` 不适用于 astra。

合并之后的改动：

- flake input：firefox、llm-agents（dsh 0.2.2-rc.1 →
  rc.2，见“待处理”）、nixos-apple-silicon、nixpkgs-master、nu_scripts、nur-ryan4yin、rust-overlay 更新到最新。nixpkgs 和 nixpkgs-darwin 仍停在上游也锁定的 e62746b0。doomemacs 已是 master 的最新提交 7ccac7f6。GitHub 把
  `doomemacs/doomemacs` 改名为
  `doomemacs/core`，input 和文档中的链接改为新名字；锁定的修订和 narHash 不变，从新地址重新拉取得到同一个 store 路径。
- 用户要求更新 Emacs：IGC 的 pin 从 974872b2（2026-10-16）更新到 cd6e1d54（2026-11-12）。用户同时要求尽量不给 Emacs 打补丁（2026-11-13），现在只应用 nixpkgs 的
  `native-comp-driver-options-30.patch`：它把 libgccjit、binutils 和 Darwin SDK 的 store 路径写进
  `native-comp-driver-options`，没有它原生编译无法运行。去掉的补丁：
  - 本地回移的 bug#81906 修复：新源码已包含（008a667120）。
  - nixpkgs 的
    `CVE-2024-53920.patch`、`CVE-2026-108976.patch`：新源码已包含（abc802ee、044b0203）；后者原来没有过滤，构建在 patchPhase 失败。
  - nixpkgs 的 early-default 补丁：只为 nixpkgs 的 `emacsWithPackages` 加载 `early-default`
    库，本仓库和 Doom 都不用。
  - astra 上读取辅助功能文本的本地补丁（`ns-accessibility-buffer-text.patch`）：上游没有对应的修复，也不是为具体需求加的，Emacs 回到上游的行为（VoiceOver 等辅助功能客户端读取
    `AXValue`、`AXSelectedText` 时取选中的 frame）。

  nixpkgs 以后新增 Emacs 补丁时求值会失败，确认后再归入应用或跳过的列表。astra 激活后要在新的登录 shell 中运行
  `doom sync`。

- 用户要求所有主机安装 Bambu
  Studio（3D 打印切片软件）。eva、muon 原来用 nixpkgs-master 的源码构建（02.08.00.50），它缺少
  `device_page` 网页资源，耗材管理打不开（见 `hardening/README.md`）。按用户决定，x86_64 改用
  `pkgs/bambu-studio` 打包的官方 AppImage（02.09.01.70，Ubuntu
  24.04 版），由 nvfetcher 跟踪 GitHub 的最新发布，其中带有
  `resources/web/device_page`。AppImage 链接 WebKitGTK
  4.1 却没有附带，FHS 环境补上它，以及 glib-networking 和 GStreamer 插件（与 nixpkgs 的构建相同）；原来的
  `GDK_DPI_SCALE=0.8` 保留。astra 用 Homebrew 的 `bambu-studio`
  cask（同一版本），它不会自行更新，与 godot 一样用 `brew upgrade`
  升级。astra 上 nvfetcher 读 GitHub
  API 时遇到 403（未认证请求的额度用完），改在 eva 上运行 nvfetcher，再把结果合入 `pkgs/_sources`。

在 eva 上验证：`just test` 通过；`just host-diff 248ac728 eva muon`
中 eva、muon 只少了 qwen-code 和各用户 `~/.qwen` 的持久化，eva 另有 `NAUTILUS_4_EXTENSION_DIR`
指向的 `system-path` 换了哈希。eva、muon 都构建通过，与 eva 正在运行的 gen 290 相比：

- Bambu Studio 02.08.00.50 →
  02.09.01.70（AppImage 与 FHS 环境）。源码构建带来的 wxwidgets、boost、assimp、nanum 字体随之离开闭包。`bambu-studio --help`
  在 eva 上能运行，动态库都能加载；图形界面没有在 eva 的桌面上启动测试。
- Emacs 974872b2 → cd6e1d54；dsh 0.2.2-rc.1 →
  rc.2，antigravity、grok、kimi-code、pi、opencode 是小版本；qwen-code 和 `~/.qwen` 的挂载删除。
- 内核、initrd 和内核参数不变，可以在线切换。Emacs 的 store 路径变了，切换后要在新的登录 shell 中运行
  `doom sync`。

在 astra 上构建 astra 通过，astra、fern、frieren 的 `system.drvPath`
都能求值。与 astra 正在运行的 gen 19 相比：Emacs 974872b2 → cd6e1d54，dsh 和 agent
CLI 同上，qwen-code 删除；Brewfile 多了 `bambu-studio`
cask，它的 DMG 已提前下载到 Homebrew 的缓存。Emacs 构建日志中的
`loaddefs-gen: load error for tramp-adb`（`void-variable tramp-local-host-names`）只在 Darwin 上出现，旧 pin 的构建也有：上游的
`tramp-integration.el` 在 Darwin 上加载时就读取这个变量，不影响构建。激活 astra 前照常检查
`brew bundle cleanup` 和 `check`；激活后运行 `doom sync`，并把 dsh web
profile 的插件固定到rc.2（见“待处理”）。

### 2026-11-18：合入 2c3db10b

在 astra 上合并（2757c78c），在 eva 上验证。上游这一段有 16 个提交，没有修改 Darwin 的路径和 ai 主机的文件：

- bd2b8594（#528）：桌面主机和物理服务器在内核 panic 20 秒后重启（默认的 `kernel.panic=0`
  会一直停住），journald 每 5 秒落盘，并用 `RuntimeWatchdogSec=30s`
  启用主板的硬件看门狗。上游还没有验证看门狗在休眠时会不会暂停计时（WA-052）。用户决定（2026-11-18）跟随前两项，eva、muon 暂不启用看门狗（`hosts/eva/watchdog.nix`，见“待处理”）：eva 的 SP5100
  TCO 看门狗现在没有启用（`state=inactive`），eva 曾深度休眠 9.5 小时（2026-10-27），休眠时若继续计时，30 秒后主机就会被重置。
- 667fd76c（#532）中的 Nix
  store 维护：物理主机（`modules.hardwareTools.enable`）构建时剩余空间低于 20 GiB 就 GC 到 50
  GiB，每周的 GC 失败后重试，开机清空中断的构建留在 `/nix/var/nix/builds`
  的目录。用户决定跟随（2026-11-18）。eva 的 `/nix` 剩 494
  GB，阈值目前不会触发；GC 只删除没有被引用的路径。同一提交的 PostgreSQL 备份和备份配额只涉及 Ryan 的服务器。
- ac3f775e：删除 `nix.package = pkgs.nixVersions.latest`（WA-023）。新 nixpkgs 的
  `nixVersions.stable` 已是 2.35.6，Nix 的版本不降低。
- 6ca74dcd：xdg-desktop-portal-wlr 不再固定为 0.8.2，WA-046 的断言删除；只影响 niri 下 Zoom 的屏幕共享。
- f02b0656（#533）、7e28766a（#534）：删除 `nixpkgs-small`
  input；microvm 和 nixos-apple-silicon 固定到上游审查过的提交。
- 9b1a716a（#529）、6b425fe0（#530）、6bd97ddf、480c486e、2c3db10b：Ryan 服务器的 panic 设置、监控和 youko 的缓存代理。共享的
  `modules/nixos/base/monitoring.nix`
  只在运行 rasdaemon 的主机上加 rasdaemon 的 exporter，只在开启 node
  exporter 的主机上发布部署状态；eva、muon 两者都没有（见上文 `exportersBoundToLan` 一行）。
- 0d32ba60、41c6e490：Steam 的 nixpak 修复（WA-051）。本地的 Steam 不进沙箱（用户 2026-11-07 的决定），`hardening/nixpaks/steam.nix`
  及其策略测试保持删除。
- 0ee47985：mihomo 的 LinkedIn 规则，eva、muon 换成 mihomo 后生效。

需要用户决定的是看门狗和 Nix store 维护。`darwin.reviewed`
推进到 2c3db10b（这一段没有 Darwin 路径的改动）。

合并之后的改动：

- flake
  input 全部更新到最新（f13aa22d）。nixpkgs（nixos-unstable，04906337，11-17）和 nixpkgs-darwin（nixpkgs-unstable，e21fec32，11-16）不再停在 e62746b0：WA-046 的断言随上游删除；nixpkgs-unstable 的 mold
  3.0.0 以及 helix、neovim、nix-index、mycli 都已有 aarch64-darwin 的缓存。上游的 nixpkgs-darwin 仍是 e62746b0。doomemacs 从 7ccac7f6 更新到 759fb66e（11-17）。
- 用户要求更新 Emacs（652e905b）：IGC 的 pin 从 cd6e1d54 更新到 f0c53b81（2026-11-17）。nvfetcher 在提取 emacs-lsp-booster 的
  `Cargo.lock` 时失败（旧的提取结果已被 GC），没有写入改动；改为 `nix flake prefetch`
  新修订，把修订和哈希写入
  `pkgs/_sources`，结果相同。新 nixpkgs 加入了 emacs-31 分支的 205ae0b0（bug#82213：`.dir-locals.el`
  处理中的任意代码执行）和它的回归修复 5bf385da。master 和 igc3 都还没有这两个提交，补丁能直接打上，所以与 native-comp 的补丁一起应用；IGC 源码包含它们之后 patchPhase 会失败，届时移到
  `skippedPatches`。
- 新 nixpkgs 的 Zed 和 JetBrains Toolbox 比手动固定的版本新，astra 的 eval 测试因此失败：Zed 1.26.2
  → 1.28.1，JetBrains Toolbox 3.9.0.88839 → 3.9.1.89198（6b9d1f9a）。
- 新 nixpkgs 把 GTK 2 标为 broken（将在 NixOS 27.05 之前删除），eva、muon 因为
  `pkgs/nutstore-nautilus` 依赖它而求值失败。坚果云的 Nautilus 插件源码只在 Nautilus
  3 及以前才包含 GTK 的头文件，并不调用 GTK、GDK、ATK 的函数，只是 `configure.ac` 要求有 GDK
  2 和 ATK。去掉这两项检查后（3684c05e），插件只链接 libnautilus-extension、GIO、GObject 和 GLib，导出的符号与原来相同，在 eva 上能用 dlopen 加载；GTK
  2 的 GDK 也不再被载入 Nautilus（GTK 4）的进程。切换后在 Nautilus 中确认坚果云的右键菜单仍在。
- nixpkgs 删除了 0
  A.D.（`zeroad-unwrapped`，依赖已停止支持的 SpiderMonkey）。它是本地加的游戏，用户决定删除（2026-11-18，141a51af）：eva 上没有它的配置和存档，shell 历史中的几次运行都在排查崩溃。
- 新 nixpkgs 的 `cargoSetupHook` 默认让 crate 链接 Nixpkgs 的 aws-lc、OpenSSL、zstd 等 C 库（设置
  `AWS_LC_SYS_USE_SYSTEM`
  等变量）。Warp 上游的 flake 没有提供 AWS-LC，aws-lc-sys 的构建脚本因此失败；`pkgs/warp-terminal`
  设置 `dontCargoUseSystemLibs`，与之前一样编译 vendored 的副本（2e1baee8）。
- RoxyBrowser 原来的阿里云 OSS 地址现在对任何版本都返回同一个不是 `.deb`
  的文件，与记录的哈希不符，eva、muon 的构建失败。厂商的最新版链接重定向到它在 Vultr 的对象存储，`pkgs/nvfetcher.toml`
  改用那里，并跟随到最新的 4.1.2（fa8944cb、8c2281eb）。那里从 eva 下载很慢，在 astra 上经代理下载、核对（`Version: 4.1.2`，数据段通过
  `xz -t`）后加入 eva 的 store。
- 新 nixpkgs 对 `stdenv.isLinux`、`stdenv.isDarwin` 给出弃用警告，本地的写法改为
  `stdenv.hostPlatform.*`（7cb08ecb），与上游一致；求值结果不变。
- 用户要求装好 Android 开发环境（2026-11-18）：Android SDK 装在 `~/Library/Android/sdk`，HM 把它设为
  `ANDROID_HOME`（9d593a13）。装了哪些包、怎样建模拟器见
  [astra 文档](./astra-macos-host.md)的 Homebrew 一节；模拟器 `Medium_Phone_API_37.2`
  无窗口启动后 37 秒开机完成（Android 17，API 37，16 KB 页）。
- 用户也要求装好 iOS 开发环境。App Store 的 Xcode 27.2 要求 macOS
  26.6 以上，astra 是 26.5.1；用户自己在系统设置中升级到 macOS 26.7.3，见“待处理”。

在 eva 上验证：eva、muon、eva-niri、muon-niri 都能求值，`just test`
通过；`just host-diff 66c1ee58 eva muon` 中两台的内核从 7.2.11 升到 7.3.4，新增
`kernel.panic=20`，各用户少了 0 A.D. 和 Home Manager 的 GTK 2 输入法缓存（HM 在 GTK
2 被标为 broken 时不再生成它），eva 多了 GNOME 51 的核心应用
`gnome-extensions-app`，muon 多了 colord（新 nixpkgs 开启打印时默认启用它，eva 原来就由 GNOME 启用）；其余是 store 路径的哈希变化。Nix 为 2.35.6，物理主机的 store 维护、journald 每 5 秒落盘和关闭的看门狗都按预期生效。eva 构建通过，与正在运行的 gen
292 相比：内核和 initrd 7.2.11 → 7.3.4，NVIDIA open
615.78.08 为新内核重新编译，内核参数和 fstab 不变；GNOME 50 → 51（gnome-shell、mutter 51.1），mesa
26.2.5 → 26.3.0，Emacs cd6e1d54 → f0c53b81，Firefox 开发者版 161.0b2 →
161.0b4。内核变了，所以按用户决定（2026-11-19）只写入启动项（gen
293），由用户在 eva 的计算任务结束后重启；重启后在新的登录 shell 中运行 `doom sync`，并检查 GNOME
51 下用户自己安装的 Shell 扩展是否仍可用。

在 astra 上构建 astra 通过（qvsshscp），Darwin 的 eval 测试通过；Warp、RoxyBrowser 的修正不改变 astra 的输出路径。astra 没有激活。

### 2026-11-22：合入 9fbed400

在 astra 上合并（af4a64ae），在 eva 上验证。上游这一段有 5 个提交，没有修改 Darwin 的路径和 ai 主机的文件：

- a9d38491（#535）：新增共享的
  `home/base/gui/git-signing.nix`，用 CanoKey 上的 OpenPGP 密钥签名所有提交（`~/work/`
  下的仓库除外）；`home/base/tui/ssh.nix` 的 `Host *` 从 `ControlMaster=no`、`ControlPersist=no`
  改为 `auto`、`30s`，30 秒内的重复连接不必再摸一次密钥。两项都由用户拍板（2026-11-22）：
  - 不采用 `git-signing.nix`。`home/base/gui` 由 `mylib.scanPaths`
    整个目录导入，这个文件一进来，eva、muon、astra 都会用上游作者自己的指纹 BB8DFBAC… 签名提交，而 astra 上
    `gpg -K` 没有任何私钥、`gpg --card-status` 也没有 OpenPGP 卡，每次提交都会失败。本地的
    `home/base/core/git.nix` 继续 `signing.format = null`，`home/base/README.md`
    中对应的条目也不要。以后要用自己的密钥签名时见 [security-keys.md](./security-keys.md)。
  - 跟随 SSH 的改动。本地的局域网主机早就是 `ControlPersist=30m`（WA-035 的 `lanHost`），`Host *`
    的 30 秒与之一致；代价是这 30 秒内本账号的其它进程可以复用已认证的连接。本地不用 CanoKey 的 FIDO2
    SSH 密钥，所以同一文件中上游的 `IdentityFile`
    和 macOS 改用 nixpkgs 的 openssh 仍不采用（见“有意保留的差异”）。
- 1bc8d252（#536）、8cb31f44（#537）：aquamarine 加入朋友的 tailnet（新增
  `hosts/idols-aquamarine/tailscale.nix`），以及 llama-swap 改为 systemd 用户单元的说明。只涉及 Ryan 的主机。
- 7576a30c：youko 的 blackbox
  exporter 改用 TCP 探测 transmission，避免触发它的暴力破解锁定。只涉及 Ryan 的服务器。
- 9fbed400：dsh 的 agent 文档补充了 patch 行按名字匹配、以及缺少服务层级的说明。本地的 `dsh.md`
  有自己的改动，三方合并后两边都在。

4 处冲突：`flake.lock` 的 `mysecrets`
取本地（指向本仓库自己的 secrets 仓库），`home/base/tui/ssh.nix` 保留本地的
`modules.ssh.personalConfig` 选项和 `~/.ssh/config.d` 的 include，`home/base/README.md`
去掉 git-signing 的条目，`home/base/tui/gpg/README.md` 两边都保留。`just merge-audit`
只列出这 4 个文件和不采用的 `git-signing.nix`，没有 drops non-conflicting hunks。`darwin.reviewed`
推进到 9fbed400（这一段没有 Darwin 路径的改动）。

合并之后的改动：

- 用户要求 doomemacs 和 Emacs 都更新到最新（334ad4ea）：doomemacs 759fb66e →
  eab52d2f（2026-11-20），Emacs 的 IGC pin f0c53b81 → 4e5a6458（2026-11-21）。新源码的
  `configure.ac` 仍是
  `AC_INIT 32.0.50`；igc3 也仍然没有 emacs-31 的 205ae0b0 和 5bf385da（GitHub 的 compare 对两者都是 diverged），所以
  `.dir-locals.el` 的两个补丁继续应用，`skippedPatches` 不动。nvfetcher 的 `-f` 要用不带 `source-`
  前缀的名字（`-f emacs-master-igc`）：写成 `source-emacs-master-igc`
  时它不匹配任何包，静默地什么都不更新，`_sources` 没有任何改动。
- 用户要求装好 iOS 和 Android 开发环境（7dab9035）：
  - 用户自己把 macOS 升到 27.2.1（不是上一轮计划的 26.7.3），并从 App Store 装了 Xcode
    27.2。升级后 Nix 完好：`/nix` 已挂载、nix-daemon 在运行、`/etc/zshrc`
    仍是 nix-darwin 的、`/run/current-system` 仍是 gen 21。装好后执行了
    `xcode-select -s /Applications/Xcode.app`、`xcodebuild -license accept`、`xcodebuild -runFirstLaunch`。iOS
    27.2 的 SDK 和模拟器运行时随 Xcode 一起装好，`xcodebuild -downloadPlatform iOS`
    不再需要；`xcrun --sdk iphoneos clang` 和 `xcrun --sdk iphonesimulator swiftc`
    都能编译，`iPhone 18 Pro` 模拟器无窗口启动到 `Booted`。
  - Xcode 不写进 `homebrew.masApps`。先写成 `masApps.Xcode = 497799835` 时，`brew bundle cleanup`
    把 7 个未声明的 App Store 应用（QQ、Telegram、MarginNote
    5、Shadowrocket、iMovie、库乐队、Developer）列为“待卸载”并以 1 退出，激活会在 Homebrew 这步中止；去掉清单里的
    `mas` 行后退出码为 0。全部声明则会在用户删掉其中任一个之后、于下次激活 `mas install`
    重装它，还要把个人应用清单写进公开仓库。按用户决定（2026-11-22）一个都不声明，eval测试改为检查
    `masApps` 为空，安装与配置步骤写在 [astra 文档](./astra-macos-host.md)。
  - Android 的 SDK 和模拟器是上一轮装的，这一轮补上 `JAVA_HOME`：macOS 自带的 `java`
    只是提示去安装运行时的占位程序，Android Studio 的 JBR 25 在它自己的应用包里，而
    `sdkmanager`、`avdmanager` 和 Gradle 都需要一个 JDK，`JAVA_HOME`
    原来是空的。按用户决定（2026-11-22）用最新的 JDK，也就是共享的
    `home/base/tui/editors/packages.nix` 里已有的 `jdk25`，不另外装一个：先写成 `jdk21` 时
    `home-manager-path` 构建失败，buildEnv 报两份
    `demo/nbproject/jfc/FileChooserDemo/build.properties` 冲突（zulu
    21.0.11 与 25.0.3）。`gradle --version` 在 jdk25 上是 Gradle 8.14.6、Launcher JVM
    25.0.3，没有报错。
- `glab`（GitLab
  CLI）改由 Nix 提供（d22b81ec）：它原来是用户 2026-11-21 用 Homebrew 装的，不在 astra 的清单中，激活会因为
  `cleanup = "check"` 中止。按用户决定（2026-11-22）加到共享的 `home/base/core/git.nix` 中 `pkgs.gh`
  旁边（nixpkgs 1.130.0），并卸掉 Homebrew 的 1.131.0；`~/.config/glab-cli`
  仍由用户自己管理，没有动。
- astra 的 eval 测试增加 `masApps` 和 `javaHome` 两项，详见 [astra 文档](./astra-macos-host.md)。

### 2026-11-26：合入 4b0db015

在 astra 上合并（a734e1de），在 eva 上验证。上游这一段有 2 个提交，没有修改 ai 主机的文件：

- 19883924（#538）：youko 的局域网缓存代理（`nix-cache.writefor.fun`）改由
  `modules.nix.lanCache.enable` 控制，shoukei 和 macOS 笔记本（新增的
  `modules/darwin/nix-lan-cache.nix`）关掉它，这些笔记本离开 Ryan 家里的网络后不再依赖它。本地从未使用这个缓存（见下表 58d1af8f 一行），所以
  `modules/base/nix.nix` 保留本地的 substituters 和
  `trusted-users`，只声明这个选项。它在本地不起作用，声明它只是为了让上游的 shoukei 和 Darwin 设置能够求值。astra 的模块清单是手写白名单（`outputs/aarch64-darwin/src/astra.nix`），并不包含
  `modules/darwin/nix-lan-cache.nix`，所以 astra 上这个选项取声明的默认值
  `true`，而上游自己的 Darwin 主机（fern、frieren，通过 `scanPaths` 导入整个 `modules/darwin`）取
  `false`。两者没有实际区别，因为本地的 `modules/base/nix.nix` 不读这个选项：astra 合并前后系统里的
  `substituters` 和 `trusted-public-keys` 逐字相同（2026-11-26 实测）。
- 4b0db015（#539）：`just dsh-web lan` 改为监听 `vars/networking.nix`
  中本机的静态地址（明文HTTP），三方合并进小写的 `justfile`。不带参数的 `just dsh-web`
  不变。`vars/networking.nix` 中 eva 的地址属于有线网卡 `enp15s0`，而 eva 现在用无线网卡
  `wlp14s0`，那个地址不在 eva 上（2026-11-26 实测），所以在 eva 上 `lan`
  模式会绑定失败。用户决定不用 `lan`
  模式（2026-11-26），这一段按上游原样保留，eva 的条目也不改：eva 的无线地址由 DHCP 分配，租约记录里先后有过三个网段，写进 vars 也会过期；本地其他地方只用
  `hostsAddr` 的主机名（`home/base/tui/ssh.nix`），不用其中的 IP。
- 同一个 recipe 里，上游给 dsh 设的代理是 `127.0.0.1:7897`，这是 mihomo（以及 Clash
  Verge）的混合端口。eva 和 astra 的代理在 7911，7897 在两台上都不通（2026-11-26 实测）。设了代理变量后，dsh 的所有外部请求都走这个代理，包括模型 API（见
  `@deepseek-ai/dsh-http-proxy` 的说明），所以 `just dsh-web`
  在这两台上原来连模型都连不上。本地改为 7911，见下面“有意保留的差异”。
- 上游设代理的理由已经过时。它的注释说 dsh 的网页抓取拒绝非公网的 DNS 结果，而 fake-ip 返回 198.18.0.0/15；dsh
  0.2.1-rc.2 删掉了这项检查（dsh 的升级指南
  `v0.2.1-rc.2/web-fetch-private-destinations`），TUN 代理之后的抓取不用配置就能工作。这些变量仍然需要，是因为 dsh 只从
  `http(s)_proxy`、`all_proxy`、`no_proxy` 环境变量（或
  `$DSH_HOME/.env`）读代理，不读 macOS 和 GNOME 的系统代理。eva 的代理是 TUN（DNS 返回 fake-ip，`api.github.com`
  解析为 198.18.0.12），不设变量请求也经过代理；astra 的代理是系统代理（DNS 返回真实地址），不设变量时 dsh 只能访问不需要代理的网站：astra 直连 Google 失败，经 7911 成功（2026-11-26 实测）。所以这些变量对 astra 是必需的，对 eva 可有可无。上游的那段注释保持原样，justfile 中紧随其后的本地注释写明了这一点。

唯一的冲突是 `modules/base/nix.nix`。`just merge-audit` 只列出它和 `justfile`（上游改的是大写的
`Justfile`，审计把小写的文件算作只有本地改过；结果正是本地版本加上上游这一段），没有 drops
non-conflicting hunks，上游也没有删除文件。`darwin.reviewed`
推进到 4b0db015：这一段的 Darwin 改动只有 `modules/darwin/nix-lan-cache.nix`，与上游相同。

合并之后，按用户要求把 llm-agents、antigravity、doomemacs 和 Emacs 更新到最新：

- llm-agents d70dfebd → a8e2ca87（2026-11-26），其中 `antigravity-cli` 1.5.16 →
  1.5.17、`antigravity-hub` 2.34.0 → 2.35.2；随它更新的还有它自己的 `treefmt-nix`。
- nixpkgs-master 856327e3 → e9917741（2026-11-26），Antigravity IDE（`antigravity-ide-fhs`）2.7.0 →
  2.9.0。nixpkgs 的 #589441（修复 Linux 上 agent 无法启动）还没有合并，而且依赖另一个未合并的 PR，暂不移植。
- doomemacs 已是最新：`doomemacs/core` 的 HEAD 仍是锁定的 8b9b1ea1。
- Emacs 的 IGC pin 8dc2fb9f → aae371b6。新源码的 `configure.ac` 仍是
  `AC_INIT 32.0.50`，`lisp/files.el` 中仍没有 `set-auto-mode--from-matching-alist-entry`，所以
  `.dir-locals.el` 的两个补丁继续应用。
- astra 到 GitHub 的 TLS 连接这天仍然断续，`nix flake update` 在 astra 上因 “Truncated tar
  archive” 失败，改在 eva 上运行（见上文“在 astra 上合并，在 eva 上验证”），再把 `flake.lock`
  拷回 astra。astra 的构建也因此先取不到 Emacs 的源码 FOD 和 numtide 缓存里的三个路径——nix-daemon 不走本机的代理，而客户端走。解法是在客户端带
  `https_proxy` 取：源码用
  `nix-prefetch-url --unpack --name source --print-path <归档 URL> <base32>`，它会复现出同一个 FOD 路径；缓存路径用
  `nix copy --from <cache> <path>`（签名照常校验）。取完之后构建一次通过。

### 2026-11-29：合入 fa6cded1

在 astra 上合并（8078a3c3），在 eva 上验证。上游这一段有 3 个提交，没有修改 ai 主机的文件：

- fa6cded1：`just dsh-web tailnet` 监听本机的 Tailscale
  IPv4 地址（`tailscale ip -4`），三方合并进小写的 `justfile`，本地的代理和 `no_proxy`
  改动不变。eva 上可用；astra 只装了 Tailscale.app，`PATH` 中没有 `tailscale`
  命令（2026-11-29 实测），在 astra 上这个模式会失败。
- 9b114f5e：上游只在 Linux 上安装 dsh，Mac 改用 dsh 的桌面版。本地的 dsh 来自 llm-agents，不是上游的 nur-ryan4yin 构建。astra 在用它的命令行，`just dsh-web`
  也调用它，`/Applications`
  中没有桌面版（2026-11-29 实测）。用户决定 astra 保留命令行版（2026-11-29），`home/base/tui/agents/packages.nix`
  取本地版本，并在注释中写明原因。
- 359c05c7：上游在 macOS 上用 launchd 运行 OpenSSH 的 ssh-agent（`services.ssh-agent`），各个 shell 的
  `SSH_AUTH_SOCK` 改为指向它，理由是 Apple 的 ssh-agent 不接收 `AddKeysToAgent`
  交给它的 FIDO 密钥。这个提交重新加入了
  `home/darwin/ssh.nix`，本地一直保留着这个文件，所以是 add/add 冲突。astra 上实测（2026-11-29）：`~/.ssh`
  中只有一个没有密码的 ED25519 私钥，没有 FIDO（`-sk`）密钥；Apple 的 agent 中没有密钥；`~/.ssh/config`
  不由 Home Manager 管理，其中没有 `AddKeysToAgent` 和
  `UseKeychain`。所以 agent 在 astra 上不带来便利：ssh 直接读私钥文件，也不用输入密码。改用之后反而有两处不便：Home
  Manager 只在各个 shell 的初始化中设置
  `SSH_AUTH_SOCK`，由 launchd 启动的图形应用仍连 Apple 的 agent，两边 `ssh-add`
  的密钥不共享；以后给私钥加密码时，也用不上 Apple 钥匙串的
  `UseKeychain`。用户先选择采用，讨论后撤回，决定不采用（2026-11-29），`home/darwin/ssh.nix`
  保持本地版本。以后在 astra 上用安全密钥做 SSH 登录、需要把它加进 agent 时，再加
  `services.ssh-agent.enable = true`。

冲突只有 `home/base/tui/agents/packages.nix` 和
`home/darwin/ssh.nix`，都按上面的决定取本地版本。`just merge-audit`
列出这两个文件、`justfile`（理由同上次）和本次更新的 `flake.lock`、`pkgs/_sources`；`packages.nix`
的 drops non-conflicting
hunks 正是上游只在 Linux 上安装 dsh 的那部分。上游没有删除文件。`darwin.reviewed`
推进到 fa6cded1：这一段的 Darwin 改动只有 359c05c7。

合并之后，按用户要求把 llm-agents、antigravity、doomemacs 和 Emacs 更新到最新：

- llm-agents a8e2ca87 → e9d37d94（2026-11-28）：`antigravity-cli` 1.5.17 → 1.5.19，`antigravity-hub`
  2.35.2 → 2.36.0（只在 Linux 上安装），orca 1.4.277 → 1.4.281，kimi-code 2.8.0 → 2.8.1，pi 1.6.1 →
  1.7.0；dsh 仍是 0.2.2-rc.5。
- nixpkgs-master e9917741 → 1d93d4fc（2026-11-28）。Antigravity
  IDE 仍是 2.9.0，它的更新服务返回的最新稳定版也是 2.9.0（2026-11-29 查询）；eva 和 muon 用到的 pkgs-master 应用路径都没有变化。
- astra 的 Antigravity 改为来自 cask 之后（70a6c20a），用 `brew upgrade --cask antigravity`
  升级到 2.36.0。Orca 的 cask 仍是 1.4.279：没有运行
  `brew update`，它的 tap 没有刷新；Orca 会自行更新。
- doomemacs（`doomemacs/core`）8b9b1ea1 → 6d989840（2026-11-26）。
- Emacs 的 IGC pin aae371b6 → 0673a078（多 154 个提交）。`configure.ac` 仍是
  `AC_INIT 32.0.50`。igc3 已经包含 `.dir-locals.el` 的两个修复：`lisp/files.el` 中有
  `set-auto-mode--dir-local-valid-p`，`set-auto-mode--from-matching-alist-entry`
  与打过两个补丁后的版本逐字相同，再应用 nixpkgs 的这两个补丁时 patchPhase 失败。所以两个补丁移到
  `skippedPatches`，nixpkgs 的 Emacs 补丁只应用原生编译的那一个。
- 同一个 pin 在 astra 上第一次构建失败：上游 master 的 feab5fe2（igc3 也有）新增的
  `ffap--darwin-bypass-xcode-p` 对 `(ignore-errors (call-process "xcode-select" ...))` 的结果调用
  `zerop`。构建沙箱的 `exec-path` 中没有 `xcode-select`，`call-process` 报错，`zerop` 拿到
  `nil`，加载 ffap 失败，导出 Org 手册时整个构建中止。上游 master 到 2026-11-29 还没修复。8dfd65af 在 Darwin 的
  `postPatch` 中把它改为 `eql 0`，用
  `--replace-fail`，上游改动这一行后构建会失败，届时删除。eva 和 muon 的 Emacs 不受影响：非 Darwin 上这个函数不调用
  `xcode-select`，加入修复后两台重新求值，结果仍是已构建的系统。
- 网络（2026-11-29）：eva 直连 GitHub 不通，经 7911 的代理可以，所以 `nix flake update`
  和 nvfetcher 都带 `https_proxy`
  在 eva 上运行。doomemacs 用 git 取源，经代理也一再因 TLS 中断失败；在 astra 上用
  `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.version GIT_CONFIG_VALUE_0=HTTP/1.1`
  让 git 改用 HTTP/1.1 后一次成功。nvfetcher 下载 RoxyBrowser 失败后，把 `source-roxy-browser`
  从生成文件中删掉了，所以只手动替换了 Emacs 的 rev 和哈希。nix-daemon 不走代理，下载 Emacs 源码的 FOD 会失败，在客户端用
  `nix-prefetch-url --unpack --name source --print-path <归档 URL> <base32>` 经代理取回。

验证（2026-11-29）：eva 上 `just test` 通过，`just host-diff 70a6c20a eva muon`
两台都为空；aarch64-darwin 的 eval 测试通过。更正（2026-11-30）：这两项测试是在 e4041130 把两个
`.dir-locals.el` 补丁移到 `skippedPatches`
之前跑的，之后没有重跑。e4041130之后测试的期望值已经过时，`just test`
实际会失败，见下一节。构建结果：

- eva `dxaqrbdi…`、muon `jhx35b1q…`，在 eva 上构建，GC root 为
  `~/.cache/nix-vault-roots/{eva,muon}-merge-fa6c`。eva 的内核、initrd、内核参数和 fstab 与正在运行的第 299 代相同；两台的闭包只有上面这些包的版本变化。
- astra `23aqwmj8…`，GC root 为
  `~/.cache/nix-vault-roots/astra-merge-fa6c`。与第 24 代相比，闭包少了
  `antigravity-hub`（改由 cask 安装），其余是上面这些包的版本变化；Brewfile 只多了
  `cask "antigravity"`。

这一轮只构建，没有激活。

### 2026-11-30：上游没有新提交，只更新依赖

`ryan/main` 仍是 fa6cded1，没有要合并的提交，`darwin.reviewed`
不变。这一轮在 astra 上更新依赖，在 eva 上验证 eva 和 muon：

- llm-agents e9d37d94 → 541bbe73：antigravity-cli 1.5.19 → 1.5.20，orca 1.4.281 → 1.4.282，opencode2
  2.4.2 → 2.4.3。
- nixpkgs-master 1d93d4fc → 6997c1d6：Linux 主机上取自 `pkgs-master` 的 OrcaSlicer 2.4.2 →
  2.5.3。Antigravity IDE 仍是 2.9.0，与它的更新服务返回的最新稳定版相同。astra 上的 Antigravity
  cask 已是最新的 2.36.0；Orca 的 cask 有 1.4.283，Orca.app 自己更新，没有用 brew 升级。
- doomemacs 6d989840 之后没有新提交，不变。
- Emacs 的 IGC pin 0673a078 → 3b21fef2，手动修改 `pkgs/_sources/generated.{json,nix}`
  中的 rev 和哈希。`configure.ac` 仍是 32.0.50；`lisp/files.el` 没有变化，所以两个 `.dir-locals.el`
  补丁仍在 `skippedPatches` 中；ffap 中对 `xcode-select` 结果调用 `zerop` 的那一行仍在，Darwin 上的
  `--replace-fail` 修复仍然需要。
- fe069549 修正测试：e4041130 把两个 `.dir-locals.el` 补丁移到了 `skippedPatches`，但
  `emacs-package`（Linux）和
  `darwin-packages`（Darwin）两个测试的期望值仍列着它们，所以从 e4041130 起 `just test`
  就会失败。现在两个期望值都只有 `native-comp-driver-options-30.patch`。`evalTests`
  遇到第一个失败的系统就报错退出，所以 eva 上只报了 Linux 的那一个，Darwin 的同类错误是查看代码时发现的。
- 这一轮从 astra 用 SSH 密码认证登录 eva（`-o PreferredAuthentications=password`），所有命令复用同一个 ControlMaster 连接。

验证（2026-11-30）：

- eva 上，`just test`
  在 fe069549 上通过（包括 Darwin 主机的测试）。`just host-diff ca8c3e6c eva muon`
  两台都为空。astra 上，aarch64-darwin 的 eval 测试通过。
- eva `0lazw2yb…`、muon `f48srgv4…`，在 eva 上构建，GC root 为
  `~/.cache/nix-vault-roots/{eva,muon}-update-1130`。eva 的内核、initrd、内核参数和 fstab 与正在运行的第 299 代相同。与上一轮的构建相比，两台的闭包有两类变化：
  - 上面这些包的版本变化；
  - orca 1.4.282 和 OrcaSlicer
    2.5.3 带来的第二份 git、openssh、python3、uv、xvfb、opencascade 等依赖。orca 用的是 llm-agents 自带的 nixpkgs。
- astra `frfg16hx…`，GC root 为 `~/.cache/nix-vault-roots/astra-update-1130`。与上一轮的 `23aqwmj8…`
  相比，只有 antigravity-cli、Emacs、opencode2 和它们的依赖变化；Brewfile、launchd 的 plist 和 Home
  Manager 的 LaunchAgents 都相同。
- fe069549 只改测试文件。在它上面重新求值，三台主机都得到上面已构建的系统。

eva 和 muon 只构建，没有激活。astra 于 2026-11-30 17:47 激活为第 25 代：激活前退出了 Home
Manager 那份 Antigravity（新系统不再安装它），Homebrew 和 Home Manager 的检查都通过；激活后
`/etc/static` 与当前系统一致。Emacs 换了版本，随后从干净的登录 shell 运行了
`doom sync -e -b`（9 分钟，没有错误）。

### 2026-12-01：上游没有新提交，只更新依赖

`ryan/main` 仍是 fa6cded1，没有要合并的提交，`darwin.reviewed`
不变。astra 和 eva 上都没有未推送的本地提交。同一天上午，ad91ef25 更新了
`mysecrets`，08ab4772 把 uu-remote-linux 从 0.2.64 更新到 0.2.71，eva 先后在线切换为第 302 代和第 303 代。这一轮在 astra 上更新依赖，在 eva 上验证 eva 和 muon：

- llm-agents 541bbe73 → 31fa4e3b：antigravity-cli 1.5.20 → 1.5.21，orca 1.4.282 →
  1.4.283。主机用到的其他包（antigravity-hub、codex、dsh、grok、grok-bot、kimi-code、opencode2、pi、zcode）版本不变。
- nixpkgs-master 6997c1d6 → b29df482：取自 `pkgs-master` 的应用版本都不变。Antigravity
  IDE 仍是 2.9.0，与它的更新服务返回的最新稳定版相同；astra 上的 Antigravity
  cask 已是最新的 2.36.0。
- uu-remote-linux 0.2.71 →
  0.2.72：上游有两个提交，把报告给网易服务器的客户端版本改为 4.49.0.6162，以修复登录错误 2007。上游没有修改 Nix 文件和模块。
- doomemacs 6d989840 之后没有新提交，`mysecrets` 也没有新提交，两者不变。
- Emacs 的 IGC pin 3b21fef2 → 88ad7acd（13 个提交，只改 C 源码和
  `admin/notes/igc.changelog`），手动修改 `pkgs/_sources/generated.{json,nix}`
  中的 rev 和哈希。`configure.ac`、`lisp/files.el` 和 `lisp/ffap.el` 都没有变化，两个
  `.dir-locals.el` 补丁仍在 `skippedPatches` 中，Darwin 上的 ffap 修复仍然需要。

验证（2026-12-01）：

- eva 上 `just test` 通过（`evalTests` 为 `true`）。`just host-diff 08ab4772 eva muon`：eva 只有
  `NAUTILUS_4_EXTENSION_DIR`
  指向新的 system-path（uu-remote-linux 是 eva 的系统包），muon 为空。astra 上 aarch64-darwin 的 eval 测试通过。
- eva `niivf6lf…`、muon `k3qcdgjl…`，在 eva 上构建，GC root 为
  `~/.cache/nix-vault-roots/{eva,muon}-update-1201`。eva 的内核、initrd、内核参数、init 和 fstab 与正在运行的第 303 代相同。eva 与第 303 代相比、muon 与上午构建的
  `jwa8ddwr…`
  相比，闭包变化相同：上面这些包的版本变化，以及 nixpkgs-master 中的 OrcaSlicer 改用的 uv 0.13.9 →
  0.13.10。
- astra `lyilycf3…`，GC root 为
  `~/.cache/nix-vault-roots/astra-update-1201`。与正在运行的第 25 代相比，只有 antigravity-cli 和 Emacs 变化；Brewfile 和 launchd 的 plist 都相同。

这一轮只构建，没有激活。Emacs 换了版本，各主机切换后要运行 `doom sync`。

### 2026-12-04：合入 b49a1dc3

这一轮只有
[#540](https://github.com/ryan4yin/nix-config/pull/540)。上游将普通主机的 30 秒 SSH 复用缩小到 GitHub 和局域网，避免复用已有的连接时忽略后续的
`ssh -A`。EVA 当前对普通地址使用 30 秒、局域网使用 30 分钟。本地保留 11 月 22 日已确认的复用策略，也不扩大
`hostsAddr` 别名的代理转发范围。需要转发又不想复用已有连接时，可用
`ssh -A -S none <host>`；用法已补入 [security-keys.md](./security-keys.md)。

保留 `modules.ssh.personalConfig`、私有 `~/.ssh/config.d/*`、Linux 的用户自有 `~/.ssh/config`
和 GitHub 的 IPv4 设置。上游未改 ai 主机、Darwin 专用路径或
`Justfile`。EVA/MUON 的磁盘、网络、preservation 和本地包流水线未改。

本轮依赖更新：`llm-agents` 31fa4e3b → 6a857f7c，提供 Kimi Code 2.9.0、Grok 1.0.100、Grok Bot
1.7.0、Orca 1.4.287、Antigravity CLI 1.5.23 和 Hub 2.37.0，并新增 MiniMax Code
0.8.2（`mcode`）。Orca 和 Antigravity 直接使用上游包，没有本地版本覆盖。Antigravity
IDE 仍是 Google 稳定版 2.9.0，原有 nixpkgs 来源不变；astra 的桌面应用仍由 Homebrew 管理。Doom
Emacs 更新至 348189fb，Emacs IGC 更新至 f45c9b5c，Magpie 更新至 0.1.5594。

验证：EVA 与 MUON 均以 `--max-jobs 8 --cores 8` 完成构建；离线 `evalTests` 返回
`true`。`just host-diff a1a8eca8 eva muon` 只报告两台主机各新增 MiniMax
Code。合并审计的差异均为本文所列的取舍和依赖更新。更广的 `nix flake check --no-build` 在
`packages.x86_64-linux.aquamarine` 安装 ISO 的 `boot.initrd.systemd.emergencyAccess`
处失败，合并前的 a1a8eca8 可复现。不在 EVA 上构建 astra，也没有激活任何主机。

### 吸收的上游重构

| 上游改动                                                                                              | 本地结果                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| ----------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| zellij 改为 tuios（#349）                                                                             | 删除 zellij。tuios 不自动启动，与原来 zellij 的用法一致；leader 键改为 Ctrl+Z（原 zellij 的解锁键），避开 Emacs 的 C-b                                                                                                                                                                                                                                                                                                                                                                                                                 |
| Clash Verge 改为原生 mihomo                                                                           | 新增 `vr.proxy.backend`（`hosts/eva/proxy.nix`），默认仍为 `clash-verge`，此时保留 Clash Verge 的登录自启；切换步骤见下文                                                                                                                                                                                                                                                                                                                                                                                                              |
| 删除 NetBird                                                                                          | 删除，由 Tailscale 覆盖；preservation 中的状态目录和 muon 的单元覆盖一并删除；eva 上留在 `/persistent` 的状态数据已按用户要求删除（2026-10-13）                                                                                                                                                                                                                                                                                                                                                                                        |
| ai 主机的 disko                                                                                       | `hosts/eva/disko-fs.nix` 只供重装使用（`disko.enableConfig = false`），与 eva 的磁盘一致：by-id 路径、分区标签 ESP/primary、ESP 大小和子卷都相同                                                                                                                                                                                                                                                                                                                                                                                       |
| ai 主机的 swap（磁盘 swapfile + zswap，不用 zram）                                                    | eva 使用 `@swap` 上已有的 64 GiB swapfile；muon 的 swapfile 未核实，仍用 zram                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| ai 主机的 NVMe APST 参数                                                                              | 不迁移：上游 `WORKAROUNDS.md` 的 WA-008 只针对它自己那块硬盘                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| ai 主机的 networkd 与 resolvectl DNS 接管                                                             | 不迁移：eva 只用 NetworkManager，没有 systemd-resolved；mihomo 的 TUN 自己劫持 DNS                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| ai 主机的 smartd、CanoKey、WiVRn                                                                      | 迁到 eva；WiVRn 不自动启动（`just vr`）                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| ai 主机的静态 binfmt 模拟器（e3a33fdf）                                                               | 采用：eva 和 muon 设置 `boot.binfmt.preferStaticEmulators`，podman/docker 容器和 chroot 中也能运行 aarch64、riscv64 程序。上游 2025-09 就有这项，此前一直没有迁到 eva；eva 的合并搬过来后，恢复 `hardware-configuration.nix` 时又被去掉                                                                                                                                                                                                                                                                                                |
| fcitx5-vinput 本地语音输入（a695a3ce、#381、#384）                                                    | 采用：eva 和 muon 启用（`modules.desktop.vinput.enable`），按住右 Alt 说话，右 Ctrl 打开命令面板。持久化 `~/.config/vinput`，模型在已持久化的 `~/.local/share` 中；首次使用前运行一次 `vinput model add/use`（见 `home/linux/gui/base/vinput/README.md`）                                                                                                                                                                                                                                                                              |
| 删除 omp 和 kimi-code CLI（349fe7f5、bf193e40）                                                       | omp 跟随删除：它是 pi 的超集，两者重复。kimi-code 按用户决定保留（仍在使用），`.kimi`、`.kimi-code` 的持久化随之保留                                                                                                                                                                                                                                                                                                                                                                                                                   |
| 删除 ctx7 的旧目录 `~/.context7`（0041afc2）                                                          | 采用：eva 上这个目录是空的，muon 未核实（见“待处理”）；ctx7 的登录写入已持久化的 `~/.config/context7`                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| 持久化 pi 的 `~/.pi`                                                                                  | 补上：上游 ai 引入 pi 时（23258a06）就持久化了它，九月同步时漏掉                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| ai 主机针对 tmpfs 根的状态修复（#348、d9208f49）                                                      | 采用：持久化 `/var/lib/cups`、`/var/lib/logrotate`（logrotate 的状态写在其中）、`/var/lib/upower` 和 `/var/tmp`（`nosuid,nodev`，开机清空），开机清空 coredump；另按上游持久化 `.config/go-musicfox` 和 `.config/MangoHud`（后者来自 #393），`~/.android` 改为 0700。muon 导入 eva 的 preservation，同样生效。不采用 journald 的上限：`SystemMaxUse=10G` 高于 eva 默认的 4G，`RuntimeMaxUse=256M` 只限制开机早期 `/run` 中的日志。eva 和 muon 不运行 btrbk                                                                             |
| tmpfs 根、`/tmp` 和 `/snapshots` 的挂载选项（#348）                                                   | 采用：加 `nosuid,nodev`，`/tmp` 另加 `noatime`。只改 eva 的 `hardware-configuration.nix` 和只供重装的 `disko-fs.nix`，muon 不变。setuid 程序在 `/run/wrappers`，`/nix`、`/dev`、`/run` 和 preservation 的绑定挂载都是单独的挂载点，不受影响                                                                                                                                                                                                                                                                                            |
| 内核加固（#365，`hardening/kernel-hardening.nix`）                                                    | 采用。eva 上实际变化的只有 `fs.protected_fifos`/`fs.protected_regular`（1→2）、`kernel.kptr_restrict`（1→2）和 `net.core.bpf_jit_harden`（0→1）；`ptrace_scope=1`、`dmesg_restrict=1` 等原本就是内核默认值                                                                                                                                                                                                                                                                                                                             |
| 用户不再属于 libvirtd 等等价于 root 的组（#335）                                                      | 采用；eva 没有启用 libvirtd，这个组成员关系原本就不起作用                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| 入站默认拒绝，只信任上游的局域网 `192.168.5.0/24`（#325）                                             | 用户决定（2026-10-14）：eva 只对自己的局域网 `192.168.1.0/24` 放行 SSH、Sunshine 和 mDNS（`hosts/eva/default.nix`），其余局域网入站仍然拒绝；muon 见“待处理”                                                                                                                                                                                                                                                                                                                                                                           |
| AppArmor（#266）                                                                                      | 用户决定保留：只以 complain 模式加载 sudo 的规则                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| 每天清理 30 天前放入回收站的文件（#265）                                                              | 用户决定 eva 和 muon 关闭：家目录的回收站在持久化的 `~/.local/share` 中，清理会删掉真实文件                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| 每周清理用户的 podman（6a026ecf）                                                                     | 用户决定 eva 关闭，保留已停止的容器；muon 用 Docker，本来就关闭；root 的清理保留                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| 用户退出 docker、podman 组（13436c0c）                                                                | 用户确认接受：只是不能访问 root 的 podman socket，用户态容器不受影响                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| 9 月合并删掉的工具（OBS 插件、blueman、nm-applet、virtctl、modelscope、ltrace、iftop、alsa-utils 等） | 用户事后确认接受（2026-10-14）；shell 历史中没有使用记录                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| 去掉 virtualisation 模块（VFIO、QEMU，#332）                                                          | 采用；eva 没有用到 VFIO。Flatpak 由本地的 `modules/nixos/desktop/misc.nix` 保留                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| agents 模块（#367）                                                                                   | 采用，但 rules 和 skills 默认关闭（`modules.agents.globalRules.enable`、`modules.agents.skills.enable`）：这些主机的 `~/.codex/AGENTS.md` 和 `~/.agents/skills` 由用户和 oh-my-codex 管理                                                                                                                                                                                                                                                                                                                                              |
| 编辑器环境变量统一在 `modules/base/packages.nix`（`SUDO_EDITOR = hx`）                                | 采用                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| Neovim 从 nixvim 改为 `programs.neovim`（#336）                                                       | 采用；去掉 nixvim input 和 astra 的 26.05 包集设置。Catppuccin 只为 Neovim 开启（`theme.nix` 中 `autoEnable = false`，Zed 不受影响）                                                                                                                                                                                                                                                                                                                                                                                                   |
| opencode 改为 opencode2（01ed0aa5）                                                                   | 采用                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| #332 删除"用不到"的工具                                                                               | 本地没改过的行跟随上游删除。本地改过的列表（`home/base/core/core.nix`、`home/base/tui/dev-tools.nix`、`home/base/tui/editors/packages.nix`、`home/linux/gui/base/creative.nix`、`modules/base/packages.nix`）在冲突中保留了本地条目，hydra-check、nix-init、cowsay、tokei、inkscape、procs、wget 等因此仍在。按用户决定保留容器/K8s/云工具：lazydocker、kubebuilder、clusterctl、kubectl-tree、go-containerregistry、ko、eksctl、ssm-session-manager-plugin、google-cloud-sql-proxy                                                    |
| #332 删除的 mongosh、gitleaks                                                                         | 用户事后确认跟随上游删除（2026-10-13）。合并时按上一行处理，当时没有单独询问                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| 删除 OpenLDAP 测试覆盖（e8f80990）                                                                    | 采用：删除 `modules/base/overlays.nix` 和独立 HM 中的覆盖，以及随之多余的 `modules.darwin.upstreamOpenldap` 选项                                                                                                                                                                                                                                                                                                                                                                                                                       |
| 删除 foot 和 Alacritty，终端只留 ghostty 和 kitty（#349）                                             | 采用；eva 登录时自启 ghostty 和 kitty                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| Qt 平台主题改为 `xdgdesktopportal`（9cc5d924）                                                        | 采用：Qt 应用跟随系统深浅色；字体仍是 Qt 内置的 Sans Serif 9                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| plocate 全盘文件名搜索（#333、#356）                                                                  | 采用；eva 和 muon 不持久化 `/var/cache`，数据库在内存里，重启后要等下一次定时扫描                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| 删除 PipeWire 的 JACK 支持（#357）                                                                    | 采用；eva 上没有只能用 JACK 的程序                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| 删除 herdr（#374）                                                                                    | 采用；eva preservation 中的 herdr 目录一并删除                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| WeChat 改用 nixpkgs-master 的包（a1ec97d3，WA-007）                                                   | 采用。nixpkgs 从 web.archive.org 下载 AppImage，eva 直连时连不上，构建前要打开代理                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| 用 umu 取代 Lutris 和 ProtonPlus（#411）                                                              | 采用：删除 Lutris、ProtonPlus，以及只为 Lutris 保留的 `pkgs-x64` 包集（上游 13fe3245）和 Lutris 的持久化条目；eva 上的数据已按用户要求删除（2026-10-13）                                                                                                                                                                                                                                                                                                                                                                               |
| Steam 不再提供 gamescope 会话（#393）                                                                 | 采用：GDM 中不再有 Steam 会话；Proton 由 `extraCompatPackages` 声明，gamescope 带 `capSysNice`，可在游戏启动参数中使用                                                                                                                                                                                                                                                                                                                                                                                                                 |
| 去掉 TuneD，CPU 调频交给内核的 P-state 驱动（#461）                                                   | 用户决定跟随（2026-10-26）。eva 原来运行 TuneD 的 balanced；配置中的 `performance` 默认值从未生效，上游 #458 查明原因是 tuned-ppd 先恢复保存的 profile。现在 GNOME 启用 power-profiles-daemon，由它提供电源模式菜单；`hosts/eva/preservation.nix` 持久化 `/var/lib/power-profiles-daemon`（muon 共用）。`/persistent` 中 2025-06 的 state.ini 选的是 performance，切换后沿用                                                                                                                                                           |
| 去掉 TuneD 的附带变化：TuneD 模块会开启 setuid 的 pkexec                                              | 用户决定跟随（2026-10-26）。eva 和 muon-niri 仍由 GNOME 开启它；muon 的默认配置没有图形会话，不再有 pkexec，需要 root 时用 sudo。polkit 本身仍开启（NetworkManager、udisks2 需要它）                                                                                                                                                                                                                                                                                                                                                   |
| vinput 的配置放进仓库，daemon 读取 `~/.secrets/nushell-secrets.env`（#445）                           | 用户决定不采用，见“有意保留的差异”                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| exporter 必须绑定 vars 中的局域网地址（新测试 `exportersBoundToLan`）                                 | 用户决定在 eva、muon 上关闭 node 和 smartctl exporter：这两台的地址由 NetworkManager 分配，与 vars 中的不同；防火墙只对 youko 放行这些端口，没有主机抓取它们                                                                                                                                                                                                                                                                                                                                                                           |
| ai 的内存回收参数（swappiness 20、watermark_scale_factor 100、watermark_boost_factor 0）              | 用户决定迁到 eva，取代原来的 watermark_scale_factor 50。eva 与 ai 一样用 swapfile 加 zswap；muon 用 zram，不变                                                                                                                                                                                                                                                                                                                                                                                                                         |
| dsh 改用 nur-ryan4yin 的构建和只用 Nushell 的插件（#473、#475、#476）                                 | 用户决定保留 llm-agents 的普通 dsh，删除用不到的 `dsh-nu` input                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| 删除 conda（789b2307）                                                                                | 用户决定跟随。eva、muon 去掉 conda 和 `.conda` 的持久化（eva 的 `~/.conda` 是空的）；astra 没有装 miniforge，它的 conda 初始化代码随之删除；fern、frieren 的 miniforge cask 跟随删除                                                                                                                                                                                                                                                                                                                                                   |
| EasyEffects 的响度预设不处理 mpv、Zoom 和腾讯会议的声音（11569839）                                   | 用户决定跟随；eva 另持久化 `~/.config/easyeffects`（设置数据库），预设所在的 `~/.local/share` 本来就已持久化                                                                                                                                                                                                                                                                                                                                                                                                                           |
| SSH 的局域网设置（#446、#463，WA-035）                                                                | 用户决定跟随：`192.168.*` 和 vars 中的主机名连接超时 1 秒、重试 3 次、连接复用 30 分钟；`192.168.*` 不再固定使用 `/etc/agenix/ssh-key-romantic`。这些设置仍由 `modules.ssh.personalConfig` 开关控制                                                                                                                                                                                                                                                                                                                                    |
| yazi 的 4 个插件和按键（#469）                                                                        | 用户决定跟随；`-` 从创建符号链接改为缩小预览                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| ai 的 DDC/CI（ddcutil、`hardware.i2c`）和 OpenRGB                                                     | 用户决定迁到 eva。OpenRGB 管理主板的 RGB Fusion（ITE 048d:5711），持久化 `/var/lib/OpenRGB` 和 `~/.config/OpenRGB`；muon 不变                                                                                                                                                                                                                                                                                                                                                                                                          |
| ai 的主板传感器驱动 nct6683                                                                           | 不迁移：eva 的技嘉主板需要树外的 it87 驱动                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| niri 的 NVIDIA 显存池上限（WA-039）                                                                   | 迁到 eva 和 muon，只在 `-niri` 变体中生效（`hosts/eva/nvidia-niri.nix`）                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| 删除 VS Code（add8ad97）                                                                              | 用户决定 eva 和 muon 保留（2026-10-30）。上游没有写理由，它 2026-08 曾为 build123d 加回 VS Code。eva 上 `~/.vscode` 和 `~/.config/Code` 共 6.9 GB、174 个扩展，最近一次使用在 2026-08。fern/frieren 的 cask 跟随删除；astra 的 VS Code 是手动安装的，不受影响                                                                                                                                                                                                                                                                          |
| helm 改用当前 nixpkgs（WA-002，e8e9691f）                                                             | 用户决定跟随（2026-10-30）：helm 从 3.17.3 升到 4.3.1（大版本变化，与用 Nix 之前 astra 上 Homebrew 的 4.3 一致），删除 `nixpkgs-2505` input                                                                                                                                                                                                                                                                                                                                                                                            |
| 重新加入 gitleaks（38d1d85e）                                                                         | 跟随：2026-10-13 用户确认跟随上游删除它，上游现在又加回                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| Nushell 开启 `loadSessionVariables`（e8e9691f）                                                       | 跟随：Home Manager 26.11 的默认值，各主机的 HM 多出 `~/.config/nushell/env.nu`                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| ai 的输出按需开启 VRR（def7d8f7）                                                                     | 不迁移：eva 的桌面是 GNOME，niri 只是备用；是否开启 VRR 取决于 eva 的显示器                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| 桌面应用的 nixpak 沙箱（#490、#491、#493–#497）                                                       | 用户决定不跟随（2026-11-04），只有 WeChat 改用上游的框架（下一行）。Firefox、QQ、Telegram 保留本地的模块（主机网络、PipeWire、摄像头），Chrome、Edge、Brave、Chromium、Blender、OBS、Krita、MuseScore、两个切片软件、mpv、imv、Zoom、Foliate、Remmina 不进沙箱。在 eva 上实测：Chrome 进沙箱后访问不了 127.0.0.1，Codex 扩展的本机程序会失效，保存的密码可能解不开；走 XWayland 的应用丢失 fcitx（`XMODIFIERS` 被清掉）；mpv 的独立 `/tmp` 使 go-musicfox 连不上它；Blender 看不到 `~/projects`；pasta 给沙箱的网段与 eva 的局域网重叠 |
| WeChat 改用 nixpkgs 的原生包和 nixpak（#492）                                                         | 用户决定跟随（2026-11-04）。原来的 bwrap 包装依赖 nixpkgs 的 AppImage，nixpkgs 11-01 起 WeChat 改为 .deb 包后无法构建。数据从 `~/Documents/WeChat_Data/home` 改到 `~/.var/app/com.tencent.WeChat/data/wechat`（`~/.var` 已持久化），切换前要迁移，见“待处理”。上游只在 niri 上验证过，GNOME 下的输入法要在切换后确认                                                                                                                                                                                                                   |
| npm 镜像（af084f1e、c4c75a2d）                                                                        | 用户决定只在 Nix 构建中使用（华为镜像，只在缓存未命中、需要下载时起作用，输出路径不变）；`~/.npmrc` 仍用 npm 官方源                                                                                                                                                                                                                                                                                                                                                                                                                    |
| Qwen Code，opencode2 改名为 opencode（432de267）                                                      | 用户决定跟随：只保留 `opencode` 命令。上游随后删除 Qwen Code（c05181f9），用户决定跟随（2026-11-12），eva 不再持久化 `~/.qwen`                                                                                                                                                                                                                                                                                                                                                                                                         |
| IPython 的帮助函数，关闭历史并不再持久化 `~/.ipython`（#510）                                         | 用户决定只加帮助函数、保留历史（`home/base/tui/editors/default.nix` 关掉上游的 `ipython_config.py`）；eva 继续持久化 `~/.ipython`                                                                                                                                                                                                                                                                                                                                                                                                      |
| OpenRGB 开机和唤醒后关灯（#502、#508）                                                                | 用户决定 eva 跟随（`hosts/eva/openrgb/`）；eva 原来没有 profile，灯效是主板固件的默认值                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| `/etc/ssh` 在 initrd 中挂载（560a6cc2）                                                               | 用户决定 eva、muon 跟随（muon 共用 eva 的 preservation）。原来 `/etc/ssh` 在激活脚本写入 `authorized_keys.d` 之后才挂载，用 boot + 重启切换时 Nix 中公钥的改动不生效                                                                                                                                                                                                                                                                                                                                                                   |
| SSH 关闭 keyboard-interactive、不读家目录的公钥（#489）                                               | 跟随；eva、muon 仍强制允许密码登录，密码登录不受影响                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| substituters 改为国内镜像优先并加入 youko 的缓存代理（58d1af8f）                                      | 不跟随：`nix-cache.writefor.fun` 是 Ryan 家中 youko 上的 nginx 透明回源缓存。这不是信任问题——Nix 仍按原始缓存的签名校验，代理无法塞进伪造路径；真正的原因是离开 Ryan 的局域网后它没有加速作用、会把本机拉取了哪些路径暴露给他、且它下线时会拖慢甚至卡住构建。上游同时去掉了 nix-community，而 eva 的 CUDA 包依赖它                                                                                                                                                                                                                     |
| 沙箱中的浏览器使用 FIDO2 安全密钥（#515）                                                             | 用户决定移植到本地的 Firefox 沙箱（2026-11-07）。eva、muon 的 udev 规则把 FIDO 接口的 hidraw 节点硬链接到 `/dev/fido-hidraw`（开机时创建），Firefox 只看到这个目录、`/sys/class/hidraw` 和 udev 数据库，密钥的键盘接口和其他 HID 设备都看不到。Firefox Nightly、Chrome、Edge 不在沙箱中，本来就能用安全密钥                                                                                                                                                                                                                            |
| QQ 的沙箱开 X11（34e984fb）                                                                           | 用户决定跟随（2026-11-07）。QQ 因此能连接 Xwayland，读取其他 X11 窗口的内容和键盘输入，与 WeChat 相同                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| niri 恢复 pyclipsync（ba149b5e、2b8274de）                                                            | 跟随：2026-11-04 随上游删除，上游随后发现 QQ 在 niri 上复制仍需要它                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| Steam、Heroic、umu 进 nixpak 沙箱，共用 `~/Gaming` 作为 HOME（#519、#520）                            | 用户决定不跟随（2026-11-07），见“有意保留的差异”。跟随的话要把现有的游戏数据搬进 `~/Gaming`，并失去 extest（Wayland 下的 Steam Input）、gamemoderun、宿主的 protontricks 和 Remote Play，旧的 umu 启动器要重新生成                                                                                                                                                                                                                                                                                                                     |
| go-musicfox 关掉切歌的桌面通知（fd0af4c0）                                                            | 用户决定跟随（2026-11-07）；TUI 内的提示不受影响                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| CanoKey 用于 sudo 和 SSH 登录（#516、7cfda39c）                                                       | 模块跟随；`vars` 中的密钥列表为空，sudo 和 SSH 登录不变，注册密钥后再填入                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| 桌面主机对 `hostsAddr` 的别名都转发 SSH agent（7cfda39c）                                             | 不跟随：它服务于服务器上的 pam_rssh，而这些主机没有 CanoKey 的 SSH 密钥；转发到 muon 等多用户主机时，那里的 root 能用 astra 的 agent 签名                                                                                                                                                                                                                                                                                                                                                                                              |
| substituters 加入 ryan4yin.cachix.org 及其公钥（dfa53c71、35155906）                                  | 不跟随：本地不用 NUR 中依赖它的包（dsh 来自 llm-agents，computer-use-linux、cua-driver 来自 `pkgs/`），而信任它的公钥等于信任它签名的任何路径                                                                                                                                                                                                                                                                                                                                                                                          |
| Ryan 的新 CanoKey，各主机 SSH 密钥和旧 GPG 子密钥退役（#524–#526）                                    | 不跟随：这些是 Ryan 自己的密钥。`vars`、GnuPG、pass 和 SSH 保留本仓库的密钥；`"*"` 不加 `~/.ssh/canokey-*` 的 `IdentityFile`；macOS 不为 FIDO2 密钥改用 nixpkgs 的 openssh，astra 本地没有注册 CanoKey                                                                                                                                                                                                                                                                                                                                 |
| panic 后重启、journald 落盘和硬件看门狗（#528）                                                       | 用户决定（2026-11-18）跟随前两项；eva、muon 暂不启用硬件看门狗（`hosts/eva/watchdog.nix`），等休眠测试，见“待处理”                                                                                                                                                                                                                                                                                                                                                                                                                     |
| 物理主机的 Nix store 维护（#532）                                                                     | 用户决定跟随（2026-11-18）：构建时剩余空间低于 20 GiB 就 GC 到 50 GiB，GC 失败重试，开机清空 `/nix/var/nix/builds`                                                                                                                                                                                                                                                                                                                                                                                                                     |

### 有意保留的差异

| 路径                                                                                                                                                | 类别 | 原因                                                                                                                                                                                     |
| --------------------------------------------------------------------------------------------------------------------------------------------------- | ---- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `home/linux/gui/base/fcitx5`、`pkgs/fcitx5`                                                                                                         | b    | 本地的 fcitx5 与 Rime 包；不采用上游共享的 `home/base/gui/rime`（5e5707dd）                                                                                                              |
| `home/darwin/rime-squirrel.nix`                                                                                                                     | c    | 上游 5e5707dd 删除了它，改用共享的 Rime 模块；本地保留自己的方案                                                                                                                         |
| `home/base/core/theme.nix`                                                                                                                          | b    | Catppuccin 只用于 Neovim（`autoEnable = false`），其余程序保持各自的主题                                                                                                                 |
| `modules/base/nix.nix`                                                                                                                              | b    | 用户决定保留 `trusted-users`；上游 #335 出于安全考虑删除了它。substituters 保留本地的列表，不用上游 youko 的缓存代理（58d1af8f）和 ryan4yin.cachix.org（dfa53c71）                       |
| `home/base/tui/agents/{packages.nix,README.md,dsh.md}`、`flake.nix`                                                                                 | b    | 本地的 agent CLI 列表；dsh 用 llm-agents 的普通构建，不用上游的 nur-ryan4yin 构建及其 Nushell 插件，因此没有 `dsh-nu` input；astra 也装，不跟随 9b114f5e；Codex 用 pnpm 安装             |
| `home/linux/gui/base/vinput`                                                                                                                        | b    | 配置由用户自己管理，不采用上游 #445 的 `config.json`（Ryan 局域网的 ASR 服务和 DeepSeek 场景）、`aqua-provider.py` 和必需的 `EnvironmentFile`；eva 和 muon 继续持久化 `~/.config/vinput` |
| `hosts/{eva,muon}/default.nix` 中的 exporter                                                                                                        | b    | 关闭 node 和 smartctl exporter，原因见上表                                                                                                                                               |
| `outputs/x86_64-linux/tests/{cpu-power,microvm-guest-parity}`、`outputs/aarch64-linux/tests/cpu-power`                                              | b    | 主机列表按本地主机改写，原因见上文“2026-10-26：合入 b334336c”                                                                                                                            |
| `vars/default.nix` 的 `permittedInsecurePackages`，经 `outputs/default.nix` 的 `nixpkgsConfig` 和 `lib/homeManagerConfiguration.nix` 生效           | b    | 放行 Zotero 所用的、已停止支持的 Firefox ESR 140，见上文“2026-10-26：合入 b334336c”                                                                                                      |
| `home/base/tui/container.nix`、`home/base/tui/cloud`                                                                                                | b    | 按用户决定保留上游 #332 删除或注释掉的容器、K8s 与云工具                                                                                                                                 |
| `home/linux/gui/base/{vscode.nix,README.md,xdg/mime.nix}`、`README.md`、`hosts/eva/preservation.nix` 中的 VS Code                                   | b    | 用户决定保留 VS Code，上游 add8ad97 删除了它                                                                                                                                             |
| `flake.nix` 的 `rust-overlay` input                                                                                                                 | b    | `pkgs/warp-terminal` 把它传给 Warp 上游的 flake；上游删除它，是因为 lanzaboote 不再需要跟随它                                                                                            |
| `secrets/README.md`                                                                                                                                 | b    | 私有 secrets 仓库仍用 `secrets.nix`；上游 01d2e764 把它的私有仓库改为 `agenix-rules.nix`，并去掉了规则键的 `./` 前缀                                                                     |
| `home/base/tui/tuios/config.toml`                                                                                                                   | b    | leader 键为 Ctrl+Z                                                                                                                                                                       |
| `justfile` 的 `clean`                                                                                                                               | b    | 保留 `--older-than 7d`，不像上游 59f194f0 那样清除全部历史 generation                                                                                                                    |
| `justfile` 的 `dsh-web`                                                                                                                             | b    | EVA、MUON 用 7897，Astra 保留 7911；合并已有的 `no_proxy` 和 `NO_PROXY`，不带入 Ryan 局域网的地址                                                                                        |
| `home/darwin/ssh.nix`                                                                                                                               | c    | 上游 b44d2770 改用系统级 SSH 配置并删除此文件；独立 HM 输出 `vitalyr@aarch64-darwin` 不经过 nix-darwin，主机别名只能来自这里；不采用 359c05c7 的 ssh-agent（见 2026-11-29 合并）         |
| `home/darwin/default.nix`                                                                                                                           | b    | Home Manager 26.05 在 Darwin 上默认 `programs.man.package = null`，因此关闭 man 缓存                                                                                                     |
| `home/darwin/proxy`                                                                                                                                 | b    | 加了启用开关；proxychains 的链接指向 `repoRoot` 下的仓库，而不是上游的 `~/nix-config`                                                                                                    |
| `home/darwin/karabiner`、`home/darwin/input-source-pro`、`home/darwin/README.md`                                                                    | b    | astra 的键位与输入法                                                                                                                                                                     |
| `modules/darwin/{nix-daemon,system-paths}.nix`                                                                                                      | b    | 所有 Darwin 主机共用的本地模块                                                                                                                                                           |
| `modules/darwin/README.md`                                                                                                                          | b    | 文案                                                                                                                                                                                     |
| `secrets/darwin.nix`、`secrets/nixos.nix`                                                                                                           | b    | 私有 secrets 仓库的布局与上游不同（1a10e652 等）；secret 文件不存在时跳过，astra、eva 和 muon 的 secrets 合并前后相同                                                                    |
| `AGENTS.md`                                                                                                                                         | b    | 本地的 agent 指南（oh-my-codex 与本仓库的规则），与上游的 `AGENTS.md` 无关；每次合并都保留本地版本                                                                                       |
| `hardening/nixpaks`、`hardening/tests/policy-lib.nix`、`home/linux/gui/base/{browsers,creative,media,misc}.nix`、`xdg/autostart.nix`                | b    | 用户决定不扩大沙箱：只有 WeChat 用上游的框架，Firefox、QQ、Telegram 用本地的模块（`gui-base.nix`、`host-network.nix`、`custom-policy.nix`），策略测试只检查 WeChat，原因见上表           |
| `home/linux/gui/base/gaming.nix`、`modules/nixos/desktop/gaming.nix`、`.agents/skills/nix-config-umu-game`、`hosts/eva/preservation.nix` 的游戏目录 | b    | 用户决定不把 Steam、Heroic、umu 放进沙箱（2026-11-07）：保留 `programs.steam`（extest、protontricks）、现有的数据目录和 2026-11-04 时的 umu 启动器 skill                                 |
| `hardening/nixpaks/modules/gui-base.nix` 的 `/tmp`                                                                                                  | b    | 开 X11 的应用（QQ）用每个应用自己的目录，其余仍用 tmpfs，原因见上文“2026-11-07：合入 2b8274de”                                                                                           |
| `home/base/tui/ssh.nix`                                                                                                                             | b    | `hostsAddr` 的别名不转发 SSH agent（上游 7cfda39c），`"*"` 不加 CanoKey 的 `IdentityFile`，macOS 不改用 nixpkgs 的 openssh（上游 0dcbbb02），原因见上表                                  |
| `home/base/gui/git-signing.nix`                                                                                                                     | c    | 上游 a9d38491 用 CanoKey 上的 OpenPGP 密钥签名所有提交，密钥指纹写死为上游作者自己的；本地没有 OpenPGP 私钥和卡，照搬会让每次提交失败（2026-11-22 用户决定）                             |
| `home/base/core/git.nix` 的 `glab`                                                                                                                  | b    | 用户要求命令行的 GitLab CLI 由 Nix 提供（2026-11-22），上游只装 `gh`                                                                                                                     |
| `home/linux/gui/base/creative.nix` 的 `bambu-studio`、`pkgs/bambu-studio`                                                                           | b    | x86_64 用官方 AppImage（带 `device_page`），不用 nixpkgs 的源码构建，见上文“2026-11-12：合入 1bef53bf”；另设 `WEBKIT_DISABLE_DMABUF_RENDERER=1`，NVIDIA 上内嵌网页不再空白               |
| `home/linux/gui/base/browsers.nix`、`hosts/darwin-astra/homebrew.nix`、`modules/darwin/apps.nix` 的 Firefox Developer Edition                       | b    | 用户要求所有主机安装它（2026-11-14）：Linux 用 Nightly 所在的 `firefox` input 提供的 `firefox-devedition-bin`，macOS 用 Mozilla 的 cask `firefox@developer-edition`                      |
| `hosts/darwin-astra/homebrew.nix`、`modules/darwin/apps.nix` 的 `uuremote`                                                                          | b    | 用户要求 macOS 主机安装网易UU远程（2026-11-20），用 Homebrew 的 cask                                                                                                                     |
| `modules/nixos/base/nix.nix` 的 `nixpkgs.config`                                                                                                    | c    | 上游设在共享的 `modules/base/nix.nix` 中，nix-darwin 拒绝它与 `nixpkgs.pkgs` 同时出现                                                                                                    |
| `home/base/tui/editors/default.nix`                                                                                                                 | b    | 保留 IPython 的历史，关掉上游的 `ipython_config.py`                                                                                                                                      |
| `home/base/tui/shell/default.nix` 的 `modules.shell.secrets.enable`                                                                                 | c    | 上游用它控制是否读取 `~/.secrets/nushell-secrets.nu`；本地没有这个文件，这个选项改为控制工作 alias（`/etc/agenix/alias-for-work.nushell`），agent 主机关闭                               |
| `outputs/x86_64-linux/tests/{cpu-power,remote-builders,nixpak-policy}`                                                                              | b    | 上游的主机改为 eva，跳过需要私有 secrets 的主机                                                                                                                                          |
| 上游 ai 主机的 eval 测试（`idols-ai-gpu`、`idols-ai-voice-input`、`idols-ai-net`）                                                                  | b    | 本地不构建 ai，eva 是它的继任者：前两个已改写为 `eva-vr`、`eva-input-method`，`idols-ai-net` 只适用于 ai 的 networkd                                                                     |
| `home/hosts/darwin`、`hosts/darwin-astra`、`outputs/aarch64-darwin`                                                                                 | b    | astra 主机、fern 的 Emacs、独立 HM 输出与 eval 测试                                                                                                                                      |

### 其他修正

- 按用户决定删除未导入的 `hosts/{eva,muon}/mihomo.nix`（2025 年的 mihomo 开关）和
  `hosts/muon/preservation.nix`（已被 eva 的 preservation 取代）。
- muon 的 `disabledModules` 原来写成字符串，按 nixpkgs 的模块目录解析，从未禁用共享的
  `modules/nixos/base/user-group.nix`。改为路径后，muon 的用户和组只来自
  `hosts/muon/users.nix`：fish 照旧开启，muon 用不到的 `fileshare`
  组随之去掉，root 的 SSH 公钥不再重复列出。
- 安装器 flake 只导入 `modules/base`
  中它能求值的文件（overlays 需要安装器没有的 input），shoukei 补上 `mylib` 和
  `myvars`。muon 的安装配置改用 `hosts/muon/users.nix`，与 muon 本身一致：`preservation-users.nix`
  保留的用户都有定义，主用户也用 muon 固定的 UID，首次部署完整配置后文件属主不变。shoukei 没有
  `my-asahi-firmware` input，`apple-silicon.nix`
  因此关闭 Asahi 支持（主 flake 中也是这样），这个目标能求值，但装不出可启动的 shoukei。

### 切换到 mihomo

1. 写好私有的订阅文件：

   ```bash
   mkdir -p ~/.config/mihomo
   cp modules/nixos/desktop/networking/mihomo/sources.example.yaml ~/.config/mihomo/sources.yaml
   chmod 600 ~/.config/mihomo/sources.yaml
   $EDITOR ~/.config/mihomo/sources.yaml   # secret、private_domains、providers
   ```

2. 在 `hosts/eva/default.nix`（muon 同理）中设置 `vr.proxy.backend = "mihomo";`，构建并切换。Clash
   Verge 停止；mihomo 服务此时因为还没有配置而无法启动，这段时间没有代理。
3. `just mihomo-gen` 生成并校验 `~/.config/mihomo/config.yaml`，然后
   `sudo systemctl restart mihomo.service`。控制面板在 `http://127.0.0.1:9090/ui`。
4. 确认 `curl -I https://github.com` 和 `git ls-remote` 都正常。不行就把 backend 改回
   `clash-verge`，再切换一次。

不要在 eva 和 muon 上开启
`modules.networking.mihomo.resolvedIntegration`（上游 b24f30c3）：它会启用 systemd-resolved 并让 NetworkManager 改用它，而这两台主机只用 NetworkManager 管理 DNS。

### 待处理

- muon 的防火墙：muon 的局域网是 10.7.220.x，不在 `lanCidr`
  中，而且它开着密码登录的 SSH。切换 muon 前先决定局域网能访问哪些服务（eva 的做法见上文 #325 一行）。
- 工作 alias：本地仍用
  `/etc/agenix/alias-for-work.nushell`（`secrets/nixos.nix`）。上游 0e124401 改为不经 agenix 的
  `~/.secrets/nushell-secrets.nu`，未采用；私有仓库目前没有这两个文件。
- fern/frieren 的 `codex-app` cask 已被 Homebrew 停用（替代品为 `chatgpt` cask），上游仍在使用。
- 切换到 mihomo（见上文），需要先准备 `sources.yaml`。
- Cataclysm DDA 和 Warzone 2100 暂用 nixpkgs
  26.05 的包（`home/base/gui/games.nix`）：unstable 改用 GCC
  16 后编译不了它们，缓存里也没有，2026-10-26 时仍是这样。unstable 能构建后改回。contour 已改回 unstable。
- 切换 muon 前：若它的 `/var/lib/cups/printers.conf`
  存在，先停掉 CUPS（`sudo systemctl stop cups.socket cups.service`），再把整个目录复制到持久卷：`sudo cp -a /var/lib/cups/. /persistent/var/lib/cups/`。各队列的 PPD（`ppd/`）和
  `classes.conf` 也在这个目录里，只复制 `printers.conf`
  的话，重启后队列没有 PPD，会变成 raw 队列；目录中指向 Nix
  store 的符号链接由 cups 的 preStart 重建。eva 的 `/var/lib/cups` 里没有打印机配置。
- 切换 muon 前：对每个用户检查
  `/persistent/home/<用户>/.context7/credentials.json`，存在就移到同一用户的
  `/persistent/home/<用户>/.config/context7/`（目录 0700，属主为该用户）。`~/.context7`
  不再持久化，ctx7 又不能跨绑定挂载自己移动旧的登录，不移的话登录会被遮住。eva 的 `~/.context7`
  是空的。
- Zotero 换到受支持的 ESR 后，删掉 `vars/default.nix` 中 `permittedInsecurePackages`
  的条目。在此之前，Zotero 所用的 Firefox ESR 140 不再有安全更新。
- 切换 muon 前：对每个用户检查
  `/persistent/home/<用户>/.conda`。b334336c 的合并删除了 conda，不再持久化
  `~/.conda`（eva 的是空的）；里面有 conda 环境的用户切换后在家目录中看不到它们。数据仍在
  `/persistent` 中；有人在用的话，切换前把它们移到别处，或者恢复这一项持久化。
- 私有 secrets 仓库的规则文件：agenix 0.18 已把 `RULES` 和自动查找 `secrets.nix`
  标为弃用，以后的版本会删除。私有仓库改名为 `agenix-rules.nix`、规则键去掉 `./`
  前缀之后，`secrets/README.md` 再改用上游的写法（上游 01d2e764）。
- astra 激活 dsh 0.2.2-rc.2（2026-11-12 的 input 更新）之后，web
  profile 中精确依赖 0.2.2-rc.1 的插件（六个 `@deepseek-ai/dsh-*`
  和本地的 dsh-bridge-browser）要重新固定到 rc.2，并在下次启动的错误输出中检查有没有
  `disabling profile plugin`；按版本范围依赖的插件不受影响。eva 的 web profile 没有安装插件。
- 切换 eva 前，在 WeChat 没有运行时迁移它的数据（2026-11-04 的合并改用 nixpak 的 WeChat）。旧的数据在
  `~/Documents/WeChat_Data`：`home/.xwechat`（登录和设置）和
  `xwechat_files`（聊天文件，`home/xwechat_files` 是指向它的绝对链接）。新的 HOME 是
  `~/.var/app/com.tencent.WeChat/data/wechat`；`~/Documents`
  在沙箱中以同一路径可写，所以聊天文件可以留在原处：

  ```bash
  new=~/.var/app/com.tencent.WeChat/data/wechat
  mkdir -p "$new"
  cp -a ~/Documents/WeChat_Data/home/.xwechat "$new/"
  ln -s ~/Documents/WeChat_Data/xwechat_files "$new/xwechat_files"
  ```

  切换后启动 WeChat，确认仍是登录状态、聊天记录在，以及 GNOME 下能用 fcitx 输入中文（上游只在 niri 上验证过）。

- eva、muon 的硬件看门狗（`hosts/eva/watchdog.nix`，2026-11-18）：方便时在 eva 上休眠几分钟（超过 30 秒），确认唤醒后没有被重置；然后删除这个模块，切换后确认
  `cat /sys/class/watchdog/watchdog0/state` 为 `active`，再休眠一次。被重置的话就保留这个模块。
- astra 的 iOS 开发环境已完成（2026-11-22，见上文“2026-11-22：合入 9fbed400”）。剩下的是实际写一个 iOS 应用时才会遇到的事：签名用的开发者账号和
  `xcodebuild -allowProvisioningUpdates` 还没试过。
- 切换 muon 前：对每个用户检查
  `~/.ssh/authorized_keys`。2026-11-04 的合并后 sshd 不再读取家目录中的公钥，只认 Nix 中声明的（`users.users.<用户>.openssh.authorizedKeys`）；muon 仍允许密码登录。
- 切换 eva 后，按 [runtime-validation.md](../hardening/tests/runtime-validation.md) 的“FIDO2
  passthrough”一节检查沙箱中的 Firefox（`org.mozilla.firefox`）能否用安全密钥登录：`ls -l /dev/fido-hidraw/`
  只列出 FIDO 接口，<https://webauthn.io> 上能注册和登录，拔插后无须重启 Firefox。`/dev/fido-hidraw`
  在开机时创建，用 boot 加重启切换就不用另外处理。同时确认 QQ 复制文字后不退出，粘贴到其他应用正常。
- 切换 eva 后，确认私有模块提供的代理能开启 TUN，`curl -I https://github.com` 和 `git ls-remote`
  都正常。GNOME 的系统代理原来指向 Clash Verge 的 7897 端口，要由新的客户端改写。
- 要用安全密钥代替 sudo 的密码或登录 SSH 时，按 [security-keys.md](./security-keys.md)
  注册，把结果填入 `vars/default.nix` 的 `canokeyU2fKeys`、`canokeySshKeys`。

### 2026-12-05：移除本地 OMX 集成

本仓库不再使用 oh-my-codex（OMX）编排 Codex。移除通用流程、运行时标记和配套的指导文档；保留
`AGENTS.md` 中的主机约束、构建限制，以及合并 `ryan/main`
的仓库专用 skill。这是本地维护决定，不改变此前合并记录中的取舍，也不启用 Home
Manager 的全局 rules 或 skills。

### 2026-12-05：刷新编辑器和代理工具

重新拉取后，`ryan/main` 仍是已合入的
`b49a1dc3`，本轮没有新的 Linux、Darwin 或 AI 主机改动，也没有另建合并提交。

- `llm-agents` 更新到 `1d0d27de`：Kimi Code 2.9.0、Grok CLI 1.0.100、Grok Bot 1.7.0、Orca
  1.4.290、Antigravity CLI 1.5.24，Hub 仍是 2.37.0。
- Emacs、Doom、Magpie 不在此输入中，继续沿用各自的来源：Emacs PGTK 的 IGC 分支更新至
  `b423114f`（32.0.50），Doom 至 `8f3d0d4b`，Magpie 至 0.1.5721。
- [Grok Build 桌面版](https://grok.com/product/download#build)（原 Cursor）更新至 3.33.23。Linux 继续使用官方 AppImage，保留原桌面 ID 和配置目录；Grok 和 Cursor
  Agent CLI 分别由 `llm-agents` 提供，旧脚本仍可调用 `cursor-agent`（2026.12.04-3564be9）。Grok
  Bot 是单独的应用。

Antigravity 的小写账号目录已声明持久化，但 EVA 的当前账号标记和持久副本不一致。两份均已有备份，用户决定暂不覆盖；启用新挂载前仍须确认要保留的账号。

验证：更新前后的 `just test` 均通过；`just host-diff 8a35a43b eva muon`
没有报告主机配置差异。EVA（`1c9qd5hm`）和 MUON（`1k1qv7l6`）均以 `--max-jobs 8 --cores 8`
构建通过，没有激活。全仓 `nix flake check --no-build --impure` 仍在 Aquamarine 安装 ISO 的
`boot.initrd.systemd.emergencyAccess` 类型冲突处失败，见 12 月 4 日记录。未在 astra 上构建。

### 2026-12-06：桌面包更新及 Firefox 频道选择

重新拉取后，`ryan/main` 仍是已合入的 `b49a1dc3`，没有新的 Linux 或 Darwin 提交。

- EVA、MUON 同时安装 Nightly 和 Developer Edition。HTTP/HTTPS 默认交给普通 Nightly；沙箱的 `firefox`
  命令和 `org.mozilla.firefox.desktop`
  也使用 Nightly。之前沙箱误把整个 flake 的源码目录当成可执行包。macOS 保留 Homebrew 的 Stable 和 Developer
  Edition。
- Firefox 输入更新至 `7ee13c35`，提供 Nightly 164.0a1、Developer Edition
  162.0b5；在 EVA 上分别执行了候选沙箱和开发者版的 `--version`，均返回相应版本。
- `llm-agents` 更新至 `b424884f`：Grok CLI 1.0.104、Orca 1.4.291、Antigravity CLI 1.5.25、Hub
  2.38.0；Kimi Code 仍是 2.9.0。Magpie 不在该输入中，独立更新至 0.1.5760。Doom
  Emacs 的上游 HEAD 和本地锁均为 `8f3d0d4b`，Emacs IGC 仍是 `b423114f`。
- nvfetcher 更新了 Bambu Studio 02.09.02.62、RoxyBrowser 4.1.5、Codex Desktop `2af0cb79`、Godot
  `5ba7e0ac`、Warp `2bc200cb`。Grok
  Build 桌面版仍为 3.33.23。修正本地包发现路径后，EVA 使用的 cua-driver 0.73.1 和 computer-use-linux
  0.7.67 均构建通过。
- Darwin 的 Zed、JetBrains
  Toolbox 和 Android 工具更新至 1.31.0、3.10.0.90010 和构建号 17093898；未在 macOS 实机构建。

最终 `just test` 通过。`just host-diff 395f52b1 eva muon`
只报告 Firefox 沙箱的包名变化及 EVA 的 Nautilus 扩展目录随系统路径更新。全仓 flake 检查仍阻塞在此前记录的 Aquamarine
ISO 的 `boot.initrd.systemd.emergencyAccess` 类型冲突。

EVA（`ff8cqlyq`）和 MUON（`k93pkmmy`）均以 `--max-jobs 8 --cores 8`
构建通过，未激活。EVA 首次构建查询二进制缓存超时；重试时仅在命令行指定中科大、清华和 Numtide 缓存。

### 2026-12-07：上游未变，刷新包及 Rust 工具链

重新拉取的 `ryan/main` 仍是 `b49a1dc3`，已包含在 `vr` 中，本轮无新的合并提交或主机配置差异。

- `llm-agents` 更新至 `3d1aa295`，Orca 为 1.4.293，MiniMax Code 为 0.8.4。该修订提供的 Kimi Code
  2.9.0、Grok CLI 1.0.104、Grok Bot 1.7.0、Antigravity CLI 1.5.25 和 Hub
  2.38.0 沿用现有安装方式。Grok
  Build 桌面版继续使用官方稳定版 AppImage（3.33.23）；Magpie 的独立输入更新至 0.1.5870。
- Firefox 输入更新至 `bf111821`，Linux 继续使用 Nightly 164.0a1 和 Developer Edition
  162.0b5；macOS 频道不变。Bambu Studio 的最新正式版仍是 02.09.02.62，Doom core 的 HEAD 仍是
  `8f3d0d4b`。
- 本地包更新了飞书（8.4.13）、Emacs
  IGC（`b7f6bac1`）、Warp（`46ce2b20`）和 cua-driver（0.73.3）。Warp 的 `rust-toolchain.toml`
  指定 Rust 1.100.1，因此同步更新 `rust-overlay` 至 `3634862b`，不更改全局 nixpkgs。

更新前后的 `just test` 均通过。EVA 上修复了 straight 的 Dirvish 工作仓库后，实际运行 `doom sync`
成功更新 6 个包并生成 Emacs 32 的 profile；未修改 Doom 的 pin。

EVA 在 `a745b3a5` 上以 `--max-jobs 8 --cores 8`
完成整机构建（`amhlk5px`），未激活。直接运行新系统用户环境中的 Emacs，版本为 32.0.50。仓库级
`nix flake check --no-build --impure` 仍在 `aquamarine` 安装 ISO 的
`boot.initrd.systemd.emergencyAccess` 类型冲突处失败。

### 2026-12-08：合并 9bd0c57e，刷新桌面包

合入上游两个提交：稳定输入迁移到 26.11，hadolint 改由 stable 提供，保留本地编辑器工具；AI 主机的 nvtop 包名迁移也应用到 EVA、MUON。保留本地 secrets、Doom、输入法和 Firefox 双频道。Darwin 路径没有待迁移的改动。

UPS exporter 参数修复仅用于 youko。分别求值 EVA、MUON：`power.ups.enable` 和
`services.prometheus.exporters.nut.enable`
均为 false，无 UPS 服务单元。主机对比中磁盘、swap、持久化和网络配置未变；内核从 7.3.4 升到 7.3.6，systemd 从 262 升到 262.2。

刷新 Firefox、llm-agents 和 Magpie。Bambu Studio 02.09.02.65 改用新的 Ubuntu 24
AppImage 文件名，已核对官方 SHA-256。更新了 Emacs IGC、Godot、Warp、Codex
Desktop 和 cua-driver；Doom core 的 HEAD 未变，飞书接口返回旧版，保留 8.4.13。更新前后的 `just test`
均通过。

### 2026-12-09：上游未变，刷新桌面包

`ryan/main` 仍为已合入的
`9bd0c57e`，Darwin 没有新增改动。EVA、MUON 保留各自的持久分区、WPS 配置及禁用的 UPS 服务。

- Firefox Nightly 更新到 12 月 8 日的 164.0a1 构建，Developer
  Edition 仍是 163.0b1。Magpie 的独立输入更新到 0.1.5954。
- `llm-agents` 更新至 `658b3c0a`。本轮上游新增 Claude
  History、修正 Ovis，已有工具的版本未随这个提交变化：Kimi 2.9.1、Grok CLI 1.0.106、Grok Bot
  1.9.0、Orca 1.4.297、Antigravity CLI 1.5.26、Hub 2.38.0。Grok Build 桌面版仍用官方 3.33.23
  AppImage。
- 检查了 nvfetcher 的 12 个来源及单独固定的包。Emacs IGC 更新至
  `b6ed91fa`（32.0.50），cua-driver 更新至 0.73.7。飞书接口仍返回 7.72.23，保留 8.4.13。Bambu Studio
  02.09.02.65 和 Doom core `8f3d0d4b` 已是各自来源的最新版本。

更新前后的 `just test` 以及 cua-driver 的构建均通过。全仓 `nix flake check --no-build --impure`
仍受 Aquamarine 安装 ISO 的 `boot.initrd.systemd.emergencyAccess` 类型冲突阻塞。

### 2026-12-10：合并 7159e0b1，统一 Linux 桌面的 Bambu Studio 渲染器

从本地 `7a476aaf` 合入两个上游提交，Darwin 路径没有变化：

- [Bambu Studio 视口修复](https://github.com/ryan4yin/nix-config/pull/542)原来写在上游的 Nixpak 中。本地把它移到所有 Linux 桌面共用的启动器（WA-057）：EVA、MUON、Shoukei 和独立 Home
  Manager 都用 Mesa
  Zink，不按主机或显卡区分。保留 WebKit 白屏修复和缩放设置。GLVND 可从系统驱动目录或 Nix 包读取 Mesa，即使没有
  `/run/opengl-driver` 也能找到它。Astra 的原生 macOS 应用不使用 Linux GLVND。
- [mihomo 站点选择组](https://github.com/ryan4yin/nix-config/pull/543)跟随上游：规则引用的站点组首次默认选
  `PROXY`，已有选择继续生效。用隔离的订阅样例验证了被引用的组、未被引用的组和显式的 `REJECT`
  规则。EVA 和 MUON 的代理后端没有变化。

四个输入分别更新到 Doom `412f6a9d`、Firefox `5db5d619`、llm-agents `e641f80b` 和 Magpie
`bd58d3c4`。Linux 保留 Firefox Nightly（12 月 10 日的 164.0a1）和 Developer
Edition（163.0b2），Magpie 为 0.1.6120。直接取 llm-agents 的 Kimi 2.9.1、Grok CLI 1.0.106、Grok Bot
1.10.2、Orca 1.4.304、Antigravity CLI 1.5.27 / Hub 2.39.0、MiniMax 0.8.7。Grok
Build 桌面版未由 llm-agents 提供，继续用官方 3.33.38 AppImage。

检查了 nvfetcher 的 12 个来源和手动固定的包。除 Grok Build 外，更新了 Emacs
IGC（`f0fa0ca0`）、Godot、Warp、Codex Desktop、Zed 1.32.0 和 computer-use-linux
0.7.68。飞书的两个官方 Linux 查询仍返回 7.72.23，保留 8.4.13。Bambu Studio 的 x86_64
AppImage 已与[最新稳定发行](https://github.com/bambulab/BambuStudio/releases/tag/v02.09.02.65)及其 SHA-256 一致；官方没有 Linux
ARM64
AppImage。ARM64 继续使用 nixpkgs 的 02.08.00.50：对新版源码试用其现有补丁时，CMake 和设备页的离线构建补丁均无法直接应用。

合并前后的 `just test` 均通过；EVA、MUON 均以 `--max-jobs 8 --cores 8`
完成整机构建。两台主机的启动、磁盘、持久化和网络没有变化。新的 Emacs 可实际启动（32.0.50），computer-use-linux 的 Linux 包也已单独构建。两个架构的 Bambu 启动器均已构建，桌面菜单都调用它；在 EVA 的 AMD 核显上，模拟系统 Mesa 路径不存在时仍能创建 Zink
OpenGL 上下文。EVA 当时的 NVIDIA 内核模块为 615.78.08、用户态为 620.73.04，未据此认定 NVIDIA 视口正常。Astra 离线，未在实机上构建；全仓 flake 检查仍受上述 Aquamarine 安装 ISO 的既有类型冲突阻塞。

### 2026-12-11：上游未变，更新 Firefox、代理工具和桌面包

本地基线为 `a6ccca9e`。重新拉取后，`ryan/main` 仍是已合入的
`7159e0b1`，没有新的 Linux 或 Darwin 改动，也没有创建空合并。

- Firefox 输入更新到 `280ee8c7`。Linux 的 Nightly 164.0a1 取 12 月 10 日 21:33 UTC 的构建，Developer
  Edition 仍为 163.0b2；只有 Firefox 自己的 nixpkgs 随之更新。Doom core 的远端 HEAD 仍为
  `412f6a9d`，保留其模块子仓库。
- `llm-agents` 更新到 `2bc8d3a1`：Kimi 2.10.0、Grok Bot 1.11.0、Antigravity CLI 1.5.29、MiniMax
  0.8.8、Pi 1.9.1 和 cursor-agent `2026.12.10-bbb5732`。Grok CLI 1.0.106、Orca 1.4.304、Antigravity
  Hub 2.39.0 在该修订中没有新版。Grok
  Build 桌面版仍由本地包取官方 AppImage，两个架构均升至 3.34.8；`grok-build agent --version`
  实测返回 llm-agents 的 Grok 1.0.106。Magpie 从独立发行源升至 0.1.6227（`f08e9baf`）。
- 核对了 12 个 nvfetcher 来源及手动固定的包。除两个 Grok Build 安装包外，更新了飞书 8.4.23、Emacs
  IGC `2d5c1ad0`、Godot `ce36686b`、Warp `efb58921`、Codex Desktop
  `57bc183c`。飞书 DEB 与官网的校验值一致。Bambu Studio 的 x86_64
  AppImage 与[官方最新稳定版 02.09.02.65](https://github.com/bambulab/BambuStudio/releases/tag/v02.09.02.65)及其 SHA-256 一致；Linux
  ARM64 的 nixpkgs 仍为 02.08.00.50，两者沿用同一 Zink 启动器。

更新前后的 `just test` 均通过。最终的 EVA 和 MUON 配置均以 `--max-jobs 8 --cores 8`
构建成功；主机对比只有 EVA 的 Nautilus 扩展目录随系统路径换了哈希，启动、存储、持久化和网络配置未变。实际运行了新 Emacs（32.0.50，PGTK）、Kimi、Antigravity
CLI、Firefox Nightly 和 Magpie 的版本检查。Astra 当时离线，仅通过求值测试。更新前后全仓
`nix flake check --no-build --impure` 均在 Aquamarine 安装 ISO 的
`boot.initrd.systemd.emergencyAccess` 类型冲突处失败。

### 2026-12-12：复核 Aquamarine 救援设置，刷新桌面包

从本地 `909c18cd` 核对了 `ryan/main` 和 Darwin 审查标记：两者仍在
`7159e0b1`，没有新的上游提交。Aquamarine 已安装系统的 initrd 救援终端继续要求原密码；仅安装 ISO 采用 NixOS 的免密本地救援策略，LUKS 解锁独立于这项设置。EVA 和 MUON 不导入该模块。

- Doom 更新到 `c5b45bdc`，保留模块子仓库和本地 straight 补丁。Linux Firefox Nightly
  164.0a1 更新至 12 月 11 日 21:46 UTC 构建，Developer
  Edition 升至 163.0b3；macOS 仍用 Stable 和 Developer Edition，系统 nixpkgs 未变。
- `llm-agents` 更新到 `a56d4f6e`，这次只有 Pi 从 1.9.1 升至 1.10.0。Kimi 2.10.0、Grok CLI
  1.0.106、Grok Bot 1.11.0、Orca 1.4.304、Antigravity CLI 1.5.29 和 Hub
  2.39.0 已是该输入所提供的版本。Grok
  Build 桌面版仍来自官方 AppImage，两个架构均升到 3.34.14；Magpie 的独立输入升到 0.1.6293（`a2d172c4`）。
- 核对 12 个 nvfetcher 来源，除两个 Grok Build 安装包外，更新了 Emacs IGC `a1b8fc58`、Godot
  `f2547cfe`、Warp `36f2de55` 和 Codex Desktop `ced5b577`。Bambu Studio
  x86_64 的[官方稳定版](https://github.com/bambulab/BambuStudio/releases/tag/v02.09.02.65)仍为 02.09.02.65，安装包 SHA-256 与仓库一致；ARM64 的 nixpkgs 包仍为 02.08.00.50，统一保留 Zink。
- 修复了基线上 `nix flake check` 将仅支持 macOS 的 Zed
  DMG 当作 Linux 包求值的问题。flake 现在按本地包声明的平台导出；Linux 主机仍用原来的 Zed，Astra 仍用 DMG。

分别对比 `fa40cd71` 和 `909c18cd`：EVA、MUON 和已安装的 Aquamarine 的 initrd
store 路径、救援策略、root 登录密码哈希和 LUKS 设备映射均相同。安装 ISO 已构建，测试也单独验证了它采用自己的救援策略；没有在物理机上从 ISO 启动。

更新前后 `just test` 均通过。最终的 EVA、MUON 都以 `--max-jobs 8 --cores 8` 实际构建成功，未激活。
`just host-diff` 仅报告 EVA 的 Nautilus 扩展目录随系统路径变化。x86_64-linux 的
`nix flake check --no-build --impure`
通过；Astra 离线，仅验证了 Darwin 求值。实际运行了新 Firefox 两个频道、Emacs
PGTK、Godot、Magpie、Pi 和 Grok Build 的 CLI 转发。

### 2026-12-13：更新 Firefox、AI 工具和编辑器

从 `64d034bb` 复核 `ryan/main`：仍为 `7159e0b1`，已在 `vr`
历史中。没有新的主机改动或待审 Darwin 提交，不创建空合并，`darwin.reviewed` 保持不变。

- Firefox Nightly 164.0a1 更新至 12 月 12 日 09:16 UTC 构建（`61208e0b`），Developer
  Edition 保持 163.0b3。只跟进 Firefox 自带的 nixpkgs，不改系统 nixpkgs，也不改 Linux 和 macOS 各自的频道。
- `llm-agents` 更新到 `58a16a31`。对比已安装的 12 个包，版本变化的是 Grok Bot 1.11.1、Antigravity
  CLI 1.5.30 和 Hub 2.40.0。Kimi 2.10.0、Grok CLI 1.0.106、Orca 1.4.304 均已是该输入提供的版本。Grok
  Build 桌面版仍来自官方 AppImage，两个架构均为 3.34.14；Magpie 使用独立输入，升至 0.1.6343（`d43dc901`）。
- 核对 12 个 nvfetcher 来源，更新 Emacs IGC（`a6a94504`）和 Codex
  Desktop（`fbe4d205`，26.1209.32027）。Doom core 仍在 `c5b45bdc`，保留本地 straight 补丁。Bambu
  Studio
  [官方稳定版](https://github.com/bambulab/BambuStudio/releases/tag/v02.09.02.65)仍为 02.09.02.65，Ubuntu
  24 AppImage 摘要与锁定值一致，保留通用 Zink 设置。

更新前后的 `just test`、x86_64-linux 的 `nix flake check --no-build --impure`
均通过。EVA 和 MUON 均以 `--max-jobs 8 --cores 8` 构建成功，未激活。两台主机的 initrd、`/persistent`
挂载、保留路径和对应的 tmpfiles 规则均未变；`just host-diff`
仅报告 EVA 的 Nautilus 扩展目录随系统路径变化。实测两个 Firefox 频道、Emacs
PGTK、Magpie、Antigravity CLI、Kimi 和 Grok Build 的 CLI 转发。Astra 离线，仅验证 Darwin 求值。

### 2026-12-13 晚：更新 UU Remote、Doom 和桌面工具

从 `af56b074` 复核，`ryan/main` 仍是已合入的
`7159e0b1`，没有新提交或待审 Darwin 改动。不创建空合并，`darwin.reviewed`
不变。此前的本地修复单独提交为 `e6b7143b`：Codex Window
Control 改由 GNOME 登录后的用户服务启用，超时 5 秒，避免阻塞 Home Manager 激活。

- [UU Remote Linux](https://github.com/VallierDev/uu-remote-linux/releases/tag/v0.2.83)
  从 0.2.72 升至 0.2.83（`c8b04996`）。上游打包补入 x264，服务模块未变。EVA 启用用户服务，MUON 仍只安装。
- Doom core 更新至 `49213b43`，改动集中在 CLI，保留 straight 补丁。Firefox Nightly
  164.0a1 更新至 12 月 12 日 21:48 UTC 构建（`d03aba4b`），Developer
  Edition 仍为 163.0b3。只有 Firefox 自带的 nixpkgs 跟进，系统 nixpkgs 和各主机的频道不变。
- `llm-agents` 更新至 `74eb5047`，12 个已安装包中 Grok
  CLI 升至 1.0.112、Orca 升至 1.4.308、dsh 升至 0.3.0-rc.1。Kimi、Grok
  Bot 和 Antigravity 版本未变。Grok Build 桌面版仍用官方 3.34.14 AppImage，`grok-build agent`
  转发至 Grok CLI。独立输入 Magpie 升至 0.1.6357（`b48ef72f`）。
- 复核 12 个 nvfetcher 来源，更新 Emacs IGC（`0ce5e0db`）、Codex
  Desktop（`27f764cc`，26.1209.41427）和 Warp（`8bf2b554`，上游改动已撤回，源码摘要不变）。Bambu
  Studio 稳定版仍为 02.09.02.65，官方 AppImage 摘要未变，保留通用 Zink 设置。

`just test` 和 x86_64-linux 的 `nix flake check --no-build --impure` 通过。EVA 和 MUON 均以
`--max-jobs 8 --cores 8`
构建成功，未激活。两边的 initrd、`/persistent`、保留路径和 tmpfiles 规则均未变。`just host-diff`
只显示上述 Codex 用户服务及其文件和 EVA 的 Nautilus 扩展目录变化。核对两个系统的构建产物，均包含上述 UU
Remote、Magpie 和全部 12 个 AI 工具。Astra 离线，仅验证 Darwin 求值。

### 2026-12-15：更新 UU Remote、Firefox 和开发工具

从 `9f6b230e` 复核，`ryan/main` 仍为已合入的
`7159e0b1`。没有新增 AI 主机、Darwin 或 Justfile 改动，不创建空合并，`darwin.reviewed`
不变。软件版本以北京时间 12 月 15 日 01:45 的复核为准。

- [UU Remote Linux](https://github.com/VallierDev/uu-remote-linux/releases/tag/v0.2.85)
  从 0.2.83 升至 0.2.85（`cea37f4b`），包括 Wayland 显示器热插拔和可选的会话、锁屏命令。上游 NixOS 服务模块未变，本地不配置这些命令。EVA 启用用户服务，MUON 仍只安装。
- Firefox Nightly 164.0a1 更新至 12 月 13 日 21:44:48 UTC 构建（`c31ad4fd`），Developer
  Edition 保持 163.0b3。只更新 Firefox 自带的依赖，不改系统 nixpkgs 和各主机的浏览器频道。
- `llm-agents` 更新至 `92ed3c3f`，12 个已安装包中仅 Orca 从 1.4.308 升至 1.4.309。Kimi、Grok
  Bot、Grok CLI 和 Antigravity 均已与该输入一致。Grok
  Build 桌面版两个架构的官方 AppImage 仍为 3.34.14。独立输入 Magpie 从 0.1.6357 升至 0.1.6465（`fd5e4460`）。
- 复核 12 个 nvfetcher 来源和 6 个手动固定的包。更新 Emacs
  IGC（`69796ee1`）、Godot（`1c0ed854`）和 Warp（`517d1146`），用官方归档核对解包摘要。Doom
  core 仍在 `49213b43`，保留 straight 补丁。Bambu
  Studio 官方稳定版仍为 02.09.02.65，保留通用 Zink 设置。

`just test` 和 x86_64-linux 的 `nix flake check --no-build --impure --offline` 通过。EVA、MUON 均以
`--max-jobs 8 --cores 8`
构建成功，未激活。两边均核对全部 12 个 AI 工具的实际 store 路径。启动参数、initrd、文件系统、持久化路径及 tmpfiles、网络和用户列表未变；
`just host-diff` 只报告 EVA 的 Nautilus 扩展目录随系统路径变化。Astra 离线，仅验证 Darwin 求值。

### 2026-12-15 晚：合并 243438c4，更新 Firefox、Magpie 和桌面工具

从 `94029580` 合入 `ryan/main`
的一个提交。上游记录的 tuios 守护进程在 macOS 上的本地网络权限问题改记为 WA-058，避免占用 EVA 无线网卡的 WA-056。本地拼写词典已覆盖
`zink` 和 `Zink`，不重复添加正则。没有 AI 主机、Darwin 模块或 Justfile 改动，`darwin.reviewed`
推进至 `243438c4`。

- Firefox Nightly 164.0a1 更新至 12 月 14 日 21:56:36 UTC 构建，Developer
  Edition 从 163.0b3 升至 163.0b4。只更新 Firefox 自带的 nixpkgs，不改系统 nixpkgs 或各主机的浏览器频道。
- 北京时间 20:45 复核、20:50 刷新锁文件：Magpie 从 0.1.6465 升至 0.1.6562（`d16ffeb8`）。UU Remote
  0.2.85、Doom core（`49213b43`）、Bambu Studio 02.09.02.65 和
  `llm-agents`（`92ed3c3f`）均已是上游版本。保留所有 Linux 桌面的 Bambu Zink 启动设置。
- 复核 12 个 nvfetcher 来源和 6 个手动固定的包。Grok
  Build 桌面版两个架构的官方 AppImage 升至 3.34.23，Codex
  Desktop 升至 26.1212.32238。Warp（`0a086655`）和 Godot（`2940f795`）的归档下载中断，用上游差异重建源码，完整 Git 树哈希均与目标提交一致。
- 更新 computer-use-linux 0.7.71、cua-driver 0.76.3 和 macOS 的 JetBrains Toolbox
  3.10.1.90348。为 cua-driver 主程序和 SDK 补上新增的 libXtst 依赖。两个独立 Linux 包均在 x86_64 上构建通过。

`just test` 和 `nix flake check --no-build --impure --offline` 通过。EVA、MUON 均以
`--max-jobs 8 --cores 8`
构建成功，未激活。两边均按实际 store 路径核对 12 个 AI 工具、Firefox 双频道和 Magpie。EVA 启用 UU 用户服务，MUON 只安装。内核、initrd、文件系统、持久化、网络和用户列表未变；
`just host-diff`
只报告 EVA 的 Nautilus 扩展目录随系统路径变化。Astra 离线，三个 Darwin 配置仅验证求值。

### 2026-12-18：合并 eff961d6，更新 Firefox、AI 工具和桌面包

从 `919f8221` 合入
[上游 #545](https://github.com/ryan4yin/nix-config/pull/545)。仅 Aquamarine 的空闲挂起阈值从 60 分钟延长到 150 分钟，新增每天 08:30 从 S3 唤醒的定时器，不能从关机状态开机。EVA、MUON 都没有启用这两个单元。上游 AI 主机、Darwin 和 Justfile 无改动，`darwin.reviewed`
推进至 `eff961d6`。

- Firefox Nightly 164.0a1 更新至 12 月 17 日 21:51:34 UTC 构建，Developer
  Edition 升至 163.0b5。只更新 Firefox 自带的 nixpkgs，不改系统 nixpkgs 或浏览器频道。
- 北京时间 15:00 复核，`llm-agents` 更新至 `3d6255d7`。Kimi Code 2.10.1、grok-bot 1.11.3、Orca
  1.4.312、Antigravity Hub 2.41.1、CLI 1.5.32、Cursor Agent 2026.12.15-99da7c2、dsh
  0.3.0-rc.2 和 zcode 4.2.1 均已验证缓存签名。独立输入 Magpie 升至 0.1.6651。
- Grok Build 桌面版两个架构的官方 AppImage 升至 3.35.4。实测 `grok-build agent` 和 `grokbuild agent`
  仍调用 llm-agents 的 Grok 1.0.112，`cursor agent` 则调用 Cursor Agent。
- 复核 12 个 nvfetcher 来源和 6 个手动固定的包。Codex
  Desktop 升至 26.1215.22330。Warp（`6d363ca2`）和 Godot（`a7f39f70`）归档下载中断，用上游差异重建的源码均与目标提交的完整 Git 树哈希一致。保留 Warp 分平台快捷键策略。更新 computer-use-linux
  0.7.72、cua-driver 0.76.7 和 macOS 的 Zed 1.33.0。
- Bambu Studio 稳定版仍为 02.09.02.65，保留 Linux 通用 Zink 设置。Doom core 仍为
  `49213b43`，保留本地 Emacs PGTK 和 straight 配置。

`just test`、19 项 Warp 测试和 x86_64-linux 的 `nix flake check --no-build --impure --offline`
通过。EVA、MUON 均以 `--max-jobs 8 --cores 8`
构建成功，未激活。两边均按实际 store 路径核对 12 个 AI 工具、Firefox 双频道和 Magpie。启动、持久化、网络和用户列表未变；`just host-diff`
只报告 EVA 的 Nautilus 扩展目录随系统路径变化。Astra 离线，三个 Darwin 配置仅验证求值。

### 2026-12-18 晚：更新 Emacs、AI 工具和 Magpie

从 `8d699a5c` 开始，`ryan/main` 仍为已合入的 `eff961d6`，没有新的 AI 主机、Darwin 或 Justfile 改动。

- 北京时间 20:20 复核，`llm-agents` 更新至 `4a0d67e0`：DSH 0.3.0-rc.4、Grok Bot 1.12.1、Orca
  1.4.313、Antigravity Hub 2.41.3、CLI 1.6.0、MiniMax Code 0.8.9 和 OpenCode 2.6.3。Kimi Code
  2.10.1、Grok Build CLI 1.0.112 不变。独立输入 Magpie 升至 0.1.6653。
- 复核 12 个 nvfetcher 来源和 6 个手动固定的包。Emacs IGC 更新至
  `2aca6433`，PGTK 原生编译和加载测试通过；cua-driver 升至 0.76.8。Doom core、Bambu
  Studio 稳定版、Firefox Nightly 和 Developer Edition 均无新版。

EVA、MUON 实际引用的 12 个 `llm-agents` 包均通过 Numtide 签名校验，没有在本机编译。两台主机均以
`--max-jobs 8 --cores 8` 构建成功，未激活。`just test` 和 x86_64-linux 的
`nix flake check --no-build --impure --offline` 通过；`just host-diff`
无差异，内核、initrd、内核参数和 fstab 与上一轮一致。Astra 离线，三个 Darwin 配置仅验证求值。

### 2026-12-20：合并 01b6016c，更新桌面包和 AI 工具

从 `8aaa08a4` 合入 `ryan/main` 的唯一新提交
[`01b6016c`](https://github.com/ryan4yin/nix-config/pull/546)。Youko 的四条 nginx 缓存路由改用 16
MiB 分片，缓存键包含分片范围。完整保留上游代理实现和新增断言；本地没有导出 Youko 时仍跳过这组测试。另用四个测试地址求值代理模块，核对分片、Range 和缓存键。EVA、MUON 不使用这台代理，未改缓存源或信任密钥。上游没有 AI 主机、Darwin 或 Justfile 改动。

- 北京时间 03:22 复核上游，随后锁定 `llm-agents` 的 `bd39e83a` 和 Magpie 的 `fddb1575`
  （0.1.6821）。Grok Build CLI 升至 1.0.116，Grok Bot 1.13.1、Orca 1.4.314、Antigravity Hub
  2.42.0、CLI 1.6.1、OpenCode 2.6.4。ZCode 4.2.1、Kimi Code 2.10.1 等已是该输入提供的版本。
  `llm-agents`
  的私有 nixpkgs 更新后，12 个包的输出路径全部改变；按最终路径重新从 Numtide 取回并验签，未在本机编译。
- Linux 保持 Firefox Nightly（164.0a1，构建号 `20261219085230`）和 Developer
  Edition（163.0b6）。未改 macOS 频道。系统和 C++ 模板仍共用 `c5553051`。
- 复核 12 个 nvfetcher 来源和 6 个手动固定的包。升级两个架构的 Grok Build 桌面版至 3.35.11、Codex
  Desktop 至 26.1215.41732、Roxy 至 4.1.6、cua-driver 至 0.78.0；更新 Emacs
  IGC（`272b1daf`）、Godot（`1c20993e`）和 Warp（`ba966749`）。Bambu
  Studio 稳定版仍为 02.09.02.65，保留共享 Zink 设置；Doom core 仍为 `49213b43`。
- Roxy 的预编译 DEB 只取运行库，不再为缺失的 `zlib.dev`
  编译 zlib。为坚果云和 Nautilus 扩展补上 Linux 平台声明，避免 Darwin 求值不支持的 GTK 依赖。两种 Linux 架构的坚果云输出及 Shoukei 安装镜像路径均未变。

`just test`、`nix flake check --all-systems --no-build --impure --offline`、19 项 Warp 测试、Emacs 原生编译和加载测试、7 项 LSP
Booster 测试通过。EVA、MUON 均以 `--max-jobs 8 --cores 8`
构建成功，未激活。两台主机的内核、initrd、内核参数、fstab 和持久化设置与合并前一致；`just host-diff`
只报告 EVA 的 Nautilus 扩展目录随系统路径变化。Astra 离线，Darwin 仅验证求值。

### 2026-12-21：更新 AI 工具、Firefox Nightly 和 Emacs IGC

从 `9ebe5133` 复核 `ryan/main`，远端仍是已合入的
`01b6016c`。没有新的 AI 主机、Darwin 或 Justfile 改动，不重复合并。以下是本地包更新，不改变主机策略。

- `llm-agents` 锁到 `d00da780`：Grok Bot 1.14.0、Orca 1.4.316、OpenCode
  2.6.6。其余 9 个已安装包的输出路径不变，包括 ZCode 4.2.1、Kimi Code 2.10.1、Grok Build CLI
  1.0.116 和 Antigravity Hub 2.42.0、CLI
  1.6.1。两台主机均引用这 12 个 Numtide 签名缓存包，无本地覆盖或编译。Magpie 单独更新到 0.1.6973。
- Firefox Nightly 的 Build ID 更新到 `20261220094423`，Developer
  Edition 仍为 163.0b6。只更新 Firefox 自带的 nixpkgs，不动系统 nixpkgs。Bambu
  Studio 稳定版仍为 02.09.02.65，保留共享 Zink 设置。Doom core 仍为 `49213b43`。
- 更新 Emacs IGC 到 `f58a9eea`、cua-driver 到 0.81.1、独立的 computer-use-linux 到 0.7.73。Codex
  Desktop 内置后端仍跟随其源码的 0.7.72，不替换成独立包。

`just test`、全平台 flake 求值检查、19 项 Warp 测试、7 项 LSP
Booster 测试和 Emacs 原生编译加载测试通过。EVA、MUON 均以 `--max-jobs 8 --cores 8`
离线构建成功，未激活。两台主机的内核、initrd、fstab、交换空间和持久化配置均不变。`just host-diff`
只报告 EVA 的 Nautilus 扩展目录随系统路径变化。Astra 离线，Darwin 仅验证求值。

### 2026-12-22：合并 43ff25c7，更新桌面包并修复 Emacs IGC

从 `fe738028` 合入
[上游 #547](https://github.com/ryan4yin/nix-config/pull/547)。Aquamarine 仍以 suzi 为默认网关。只有 tailscaled 标记的 UDP 先查主表的非默认路由，再走表 100 的双栈主路由，让 STUN 和 WireGuard 不再经过代理；TCP 和 DERP 不变。networkd 重新配置时保留外部策略规则。已核对规则、主机 initrd 和安装 ISO 的救援设置，未实机测试直连。EVA 和 MUON 用 NetworkManager，不移植这套双网关规则。上游没有 AI 主机、Darwin 或 Justfile 改动。

- 发布前复核，将 `llm-agents` 更新到 `68bc7c50`：Kimi Code 2.10.2、MiniMax Code 0.9.1、Orca
  1.4.317。其余 9 个包的输出路径不变，包括 ZCode 4.2.1、Grok Bot 1.14.0、Grok Build CLI
  1.0.116、Antigravity Hub 2.42.0 和 CLI
  1.6.1。两台主机的 12 个包均通过 Numtide 签名验证，无本地编译。Magpie 独立更新到 0.1.7042。
- Firefox Nightly 更新到 `20261221095020`，Developer
  Edition 更新到 163.0b7。只变更 Firefox 自带的 nixpkgs，不换系统 nixpkgs。Bambu
  Studio 稳定版仍为 02.09.02.65，保留共享 Zink 设置。Doom core 仍为 `49213b43`。
- Emacs IGC 更新到 `77ee8c67`。上游 `86cbce1f`
  漏改了两个图形事件队列的重分配调用，为 PGTK 和 NS 补上必选的根标签。Linux 验证了原生编译、队列扩容后 96 次按键的顺序和 7 项 LSP
  Booster 测试。
- 更新 Godot 到 `b5853be9`、Warp 到 `44784ab2`、Codex
  Desktop 到 26.1215.61830、cua-driver 到 0.82.1。Warp 和 Codex
  Desktop 在不支持的平台先判断可用性，不再为枚举包而读取 Linux 源码。新增 Darwin 回归测试，支持平台上的构建路径与该修复前相同。

`just test`、全平台 flake 求值检查和 19 项 Warp 测试通过。EVA、MUON 均以 `--max-jobs 8 --cores 8`
离线构建成功，未激活。内核、initrd、fstab、交换空间和持久化配置均不变。`just host-diff`
仅报告 EVA 的 Nautilus 扩展目录随系统路径变化。Astra 离线，Darwin 仅验证求值。

### 2026-12-23：更新桌面包、AI 工具和 Computer Use 依赖

复核 `ryan/main` 时，`vr` 的 HEAD 已包含上游最新提交
`43ff25c7`，没有新的上游提交，因此不创建空 merge
commit。`justfile`、Darwin 路径、EVA/MUON 的启动、磁盘、网络和持久化配置均不变。本轮只更新本地依赖，不改变 ChatGPT 的社区版方案。当前
`llm-agents` 上游已将 Cursor Agent 移除并统一为 Grok；本地也只保留 Grok
Build，不提供旧命令或旧包名兼容层。

- `llm-agents` 更新到 `e5e483bb`，实际已安装包为 Antigravity CLI 1.6.2、Antigravity Hub 2.43.0、DSH
  0.3.0-rc.4、Grok 2.0.15、Grok Bot 1.15.0、Kimi Code 2.10.2、MiniMax Code 0.9.2、OpenCode
  2.6.7、Orca 1.4.320、Pi 1.11.0 和 ZCode 4.2.1。旧的独立 Cursor
  Agent 不再安装。已验证的包从 Numtide binary cache 取回并通过 `niks3.numtide.com-1`
  签名验证，没有本地编译。
- Magpie 更新到 0.1.7194。Firefox Nightly 保持 Nightly + Developer
  Edition 双频道，分别为 164.0a1 和 163.0b7；只更新 Firefox 专用 flake 及其 nixpkgs，不更新系统 nixpkgs。
- Bambu Studio 稳定版仍为 02.09.02.65，Doom core 仍为 `49213b43`，Feishu 仍为 8.4.23，Grok
  Build 桌面版从 3.35.11 更新到 3.35.19，Roxy 仍为 4.1.6，Nutstore 仍为 6.4.3；这些来源已复核，没有强行制造无意义变更。
- 更新 Godot master 到 `1d0a6fe9`、Warp 到 `576c20c7`、Emacs IGC 到 `6bcc6a15`，并将 `cua-driver`
  更新到 0.84.1。IGC 源码已经包含 PGTK/NS 事件队列根标签和 Darwin `ffap` 修复，删除本地已过期的
  `--replace-fail` 补丁，保留版本断言。
- 社区 ChatGPT/Codex Desktop 的源码 pin 更新到 `e66af8d9`；保留社区包注入的 Linux Computer Use
  UI、GNOME Window Control 扩展、`ydotoold`/uinput 和持久化配置，不切换到官方客户端 + 独立 MCP。
- Modal 只使用 `${XDG_CONFIG_HOME}/modal/modal.toml`，持久化 `.config/modal`；不再声明或迁移旧的
  `~/.modal.toml` 路径。

基线 `just test` 通过。完成本轮变更后重新运行 `just test`、`just merge-audit`、`just host-diff`
和 EVA 的受限构建；不执行 `switch`、`boot` 或重启。

### 2026-12-24：刷新 pkgs、Firefox、llm-agents 和 Magpie

复核 `ryan/main` 时，`vr` 的基线 `de90799f` 已包含上游最新提交
`43ff25c7`，本轮仍没有新的上游提交，因此不创建空 merge
commit。`justfile`、Darwin 路径以及 EVA/MUON 的启动、磁盘、网络和持久化配置没有变化；不执行
`switch`、`boot` 或重启。

- `llm-agents` 更新到 `5f15717c`。实际安装的版本为 Antigravity CLI 1.6.3、Antigravity Hub
  2.43.0、DSH 0.3.0-rc.5、Grok 2.0.25、Grok Bot 1.15.0、Kimi Code 2.11.0、MiniMax Code
  0.9.2、OpenCode 2.6.7、Orca 1.4.321、Pi 1.11.0 和 ZCode 4.2.1。点名的 6 个包均从 Numtide binary
  cache 获取，并通过 `niks3.numtide.com-1` 签名验证，没有本地编译。
- Firefox Nightly flake 更新到 `15936cf0`，Nightly + Developer
  Edition 双频道仍为 164.0a1 和 163.0b7；其专用 nixpkgs 随 flake 更新，系统 nixpkgs 未更新。Doom
  core 没有新 revision，仍为 `49213b43`。
- Magpie 更新到 `0.1.7257`。Bambu Studio 没有新上游 release，仍为 `02.09.02.65`。
- `pkgs/` 的 nvfetcher 来源更新了 Grok Build 3.36.4、Emacs IGC `0b0cbeac` 和社区Codex Desktop
  `c5f581ef`；Bambu、Godot、Warp、Feishu、Roxy 和 Nutstore 的当前来源没有新版本。

基线 `just test` 已通过；完成本轮变更后重新运行 `just test`、`just merge-audit`、`just host-diff`
和 EVA 的受限构建。

### 2026-12-24 晚：合并 125673ae，核对桌面包与持久化

合并提交 `cb778f13` 以 `476bd1b5` 为本地基线，吸收
`43ff25c7..125673ae`。这次快进还包含此前未推送的 Modal、Colab、Grok 替换和桌面更新。

- 按用户决定跟随
  [#548](https://github.com/ryan4yin/nix-config/pull/548)：原生 mihomo 先匹配私有域名和手写规则，再直连 ModelScope、两个 HF 镜像及精确的
  `cas-bridge.xethub.hf.co`，最后才匹配订阅和兜底规则。不是整个 Hugging
  Face 直连。EVA 和 MUON 继续使用 Clash Verge。
- 合入云账号隔离、GKE 上下文账号固定脚本和 PAM/JIT 指引，不修改本机云配置。上游没有 AI 主机、Darwin 或 Justfile 改动，推进 Darwin 审查标记。
- 接受 NUR `04d8811f`。上游名为 `nixpkgs`
  的锁节点属于代理包，在本地同名节点属于 daeuniverse，不能照搬。保留系统 nixpkgs
  `c5553051`，单独更新 Firefox 的 nixpkgs。Nightly 构建号 `20261223212655`，Developer Edition
  163.0b7，Linux 默认仍为 Nightly。
- `llm-agents` 更新到 `ba4eb6dc`。相对本轮基线，11 个输出中只有 Antigravity
  Hub 升到 2.43.1，全部通过 Numtide 签名校验。Magpie 独立更新到 0.1.7463。Doom core 仍为
  `49213b43`，Bambu Studio 稳定版仍为 02.09.02.65，保留共享 Zink 设置。
- Warp OSS 更新到 `8d8c6aaa`，社区桌面包更新到 `afd0c389`。内置和独立的 Computer
  Use 后端均为 0.7.75。cua-driver 采用有 Linux 发布包的 0.85.0；Godot 使用新版 OpenXR loader
  `b9f4d0e4`。
- Grok Build 桌面版 3.36.4 仍走官方 AppImage，终端版走
  `llm-agents.grok`。修复启动器经符号链接运行时退出 127 的问题。隔离启动验证窗口类和实际配置路径，EVA 和 MUON 将
  `.config/Grok Build` 按应用自身的 `0700` 持久化。旧 Cursor 目录不再挂载，不复制或删除旧数据。

`just test`、全平台 flake 求值、GKE 和 Warp 测试、mihomo 离线规则检查通过。EVA 和 MUON 以 8 jobs、8
cores 构建，未激活。主机对比未发现启动、磁盘、交换空间或网络变动。Astra 离线，仅验证求值。

### 2026-12-25：更新 Firefox、AI 工具、UU Remote 和本地包

本轮以包含 Okular 持久化修复的 `48098cfe` 为基线。`ryan/main` 仍是已合入的
`125673ae`，没有遗漏的 AI 主机、Darwin 或 Justfile 改动，不创建空合并。

- Firefox 更新到 `51b44c2b`，只推进它自己的 nixpkgs。EVA 和 MUON 默认仍为 Nightly（构建号
  `20261224190353`），保留 Developer Edition 163.0b7。Astra 的频道不变。
- `llm-agents` 更新到 `5e4913b7`。11 个 Linux 输出均通过 Numtide 签名验证，只有 Antigravity CLI
  1.6.4、Grok Bot 1.15.1 和 Orca 1.4.322 有变化。Grok 终端版仍取 `llm-agents.grok`
  2.0.25，桌面版仍取官方 AppImage 3.36.4。独立的 Magpie 更新到 0.1.7582。
- 复核 12 项 nvfetcher 来源，Bambu Studio 稳定版仍为 02.09.02.65，保留共享 Zink 封装。Doom core 仍为
  `49213b43`。手动固定的 Computer Use
  Linux 更新到 0.7.76，cua-driver 更新到 0.86.0，不替换社区桌面客户端内置的后端。仅 Darwin 的 JetBrains
  Toolbox 升到 3.10.2.90612。
- 按用户决定将 UU
  Remote 从 0.2.85 升到 0.2.87，包含 Wayland 快捷键和分辨率跟随修复。该版本没有二进制替代，使用签名缓存中的 FFmpeg 构建，851 项测试通过、17 项忽略。EVA 仍启用服务，MUON 仍只安装，不重启运行中的服务。

### 2026-12-26：修复 Telegram 桌面启动，更新本地包和独立输入

基线 `816d9fc6` 已包含 `ryan/main` 的
`125673ae`。AI 主机、Darwin 和 Justfile 没有新的改动，不创建空合并，不移动 `darwin.reviewed`。

- 本地 Nixpak 的 Telegram 启动项声明了 D-Bus 激活，却没有为沙箱导出激活服务。移除该声明，让 GNOME 执行原有的沙箱命令，保留链接处理、自动启动和退出动作。补充启动项回归测试；在独立的 D-Bus 和 Wayland 会话验证冷启动及再次启动时唤起同一实例。
- 复核 12 项 nvfetcher 来源，更新 Warp 到 `1ee63fe1`、社区版 Codex Desktop 到
  `55f34518`。独立 Computer Use Linux 升到 0.7.77，不替换客户端内置的 0.7.76。Bambu
  Studio 稳定版仍为 02.09.02.65，保留共享 Zink 封装；Doom core 仍为 `49213b43`。
- Firefox 更新到 `4fe09a23`，只推进它自己的 nixpkgs。EVA 和 MUON 默认仍为 Nightly（构建号
  `20261225213827`），保留 Developer Edition 163.0b7。Astra 的频道不变。
- `llm-agents` 更新到 `45e671b5`，11 个 Linux 输出均通过 Numtide 签名验证。只有 Orca 1.4.323 和 Pi
  1.12.0 的输出发生变化。Grok CLI 仍取 `llm-agents.grok` 2.0.25，桌面版仍取官方 AppImage
  3.36.4。独立的 Magpie 升到 0.1.7746。
- UU
  Remote 升到 0.2.88，包含控制端多组端口转发、Portal 和键盘连发改进。864 项测试通过、17 项忽略。EVA 仍启用服务，MUON 仍只安装，不重启现有服务。

### 2026-12-27：更新 Emacs IGC、桌面工具和独立输入

基线 `b94ca545` 已包含 `ryan/main` 的
`125673ae`，没有新的 AI 主机、Darwin 或 Justfile 改动。不创建空合并，不移动 `darwin.reviewed`。

- 复核 12 项 nvfetcher 来源。Emacs IGC 更新到 `b290fa8f`，仍为 32.0.50。社区版 Codex Desktop 更新到
  `52c01e85`，内置和独立 Computer Use
  Linux 均为 0.7.77。cua-driver 升到 0.87.0；上游 #10539 移除了独立的
  `cua-cursor-theme`，打包时不再安装。Doom core 仍为 `49213b43`，Bambu
  Studio 稳定版仍为 02.09.02.65，保留共享 Zink 封装。
- Firefox 更新到 `1194b20d`。EVA 和 MUON 默认仍为 Nightly（构建号 `20261226210855`），保留 Developer
  Edition 163.0b7。Astra 频道和系统 nixpkgs 不变。
- `llm-agents` 更新到
  `75f416d8`。11 个 Linux 输出均通过 Numtide 签名验证，只有 DSH 从 0.3.0-rc.5 升到 0.4.0-rc.1。Grok
  CLI 仍用 `llm-agents.grok` 2.0.25，Grok Build 桌面版仍用官方 AppImage
  3.36.4。独立的 Magpie 升到 0.1.7841。
- UU
  Remote 升到 0.2.89，控制端新增快捷键例外配置界面，支持会话中重载。871 项测试通过、17 项忽略。EVA 仍启用服务，MUON 仍只安装。

Emacs 上游新增的 `igc-tests-finalization-2`
在新旧构建上均未在首次回收时触发终结器。新版 IGC 默认测试通过 11/12。改在独立线程创建弱引用值、线程退出后再回收，旧版读取终结器时中止，新版连续 32 次正确返回已用终结器并在下一次回收时清除条目。保留上游修复，不改测试或关闭 IGC。

### 2026-12-29：合并桌面模块与构建策略

从 `99c8ff58` 合并 `ryan/main` 的 `125673ae..5d55f426`。本轮没有 Darwin 专属路径变更。

- `55298b4a`、`8fcc4044` 保留在上游 AI 主机。其 32 GiB 内存和 24
  GiB 显存对应的限制不直接套到 EVA：本机约 60 GiB 可用物理内存、64 GiB swap、16
  GiB 显存，已启用显存保存，`/tmp` 与 `/var/tmp`
  都在 Btrfs 上。不改启动参数或 nix-daemon 内存上限，验证仍用 8 jobs、8 cores。
- `e70fabc3` 合到小写
  `justfile`。在 Nushell 折叠大小写前读取两种代理例外变量并去重。EVA 实测只有 7897 可用，Linux 跟随上游，Astra 保留 7911。按
  `8ae08113` 移除 Youko 的 USTC 反代，保留本机直连缓存和验签。按 `5d55f426`
  更新 gcloud 的浏览器登录指引。
- 按输入依赖关系同步上游锁，保留可独立更新的 `llm-agents` URL，具体修订只锁在
  `flake.lock`。Linux 的 Ghostty 使用 Home Manager 默认包，Darwin 继续用 Homebrew。改用 Home
  Manager 的 tuios 模块，配置仍可写。Vinput 3 切换到
  `org.vinput.Daemon`，不替换本地输入法。显式关闭 Nixpak 新增的系统总线代理。
- 新 unstable 移除了 Clash
  Verge 包和模块、GNOME 截图后备程序。复用现有 26.11 输入的包和模块，不切换 EVA、MUON 的代理后端，保留 TUN、桌面自启和 NetworkManager。腾讯已下架 QQ
  3.2.35，沙箱版暂用 3.2.36 的源信息（nixpkgs #604027），上游追平后直接返回原包。

本轮同时复核 12 项 nvfetcher 来源、手动固定的包和独立输入：

- Godot 更新到 `b729a56c`。nixpkgs 已提供 1.1.65 的 OpenXR loader，包含 Godot 需要的
  `XR_EXT_spatial_container`，移除额外的主分支固定。Warp 更新到
  `7df5de9a`，保留本地快捷键补丁。Linux 两种架构的 JetBrains
  Toolbox 跟进 3.10.2.90612，nixpkgs 追平后用原包。
- Bambu Studio 稳定版仍为 02.09.02.65，保留共享 Zink 封装。Doom core 仍为
  `49213b43`，保留子模块和本地补丁。Firefox 更新到 `4e0c2ba3`。EVA 和 MUON 默认用 Nightly
  164.0a1（构建号 `20261227215031`），保留 Developer Edition 163.0b7。Astra 频道不变。
- `llm-agents` 更新到 `62d69db4`。11 个 Linux 输出均通过 Numtide 签名验证，其中 Grok
  CLI、Kimi、MiniMax Code 和 Orca 分别升至 2.0.30、2.11.1、0.9.3 和 1.4.325。Grok
  Build 桌面版单独更新官方 AppImage 到 3.36.17；独立的 Magpie 升至 0.1.7929。
- UU Remote 升至 0.2.93，含 `3f137d9c`
  的关机指令解析修复。账号模式下可从设备列表发起远程重启或关机，无需进入远控桌面，权限仍由 polkit 决定。884 项测试通过、18 项忽略。EVA 仍启用服务，MUON 仍只安装，未重启服务。

### 2026-12-29：复核上游并更新桌面软件和 AI 工具

基线 `0d32d7e4` 已包含 `ryan/main` 的
`5d55f426`，没有新增的 AI 主机、Darwin 或 Justfile 改动，不创建空合并。

- 复核 12 项 nvfetcher 来源和手动固定的包。Warp 更新到 `37ef90c8`，保留本地快捷键补丁。社区版 Codex
  Desktop 更新到 `807bc884`（26.1218.102019），内置 Computer Use
  Linux 仍为 0.7.77。cua-driver 升至 0.88.0。
- Bambu Studio 稳定版仍为 02.09.02.65，保留共享 Zink 封装。Doom core 仍为
  `49213b43`，保留子模块。Firefox 更新到
  `0c48680c`，只推进它自己的 nixpkgs。EVA、MUON 默认用 Nightly 164.0a1（构建号
  `20261228214803`），保留 Developer Edition 163.0b7。Astra 频道不变。
- `llm-agents` 更新到 `22ff4c18`，11 个 Linux 输出均通过 Numtide 签名验证。Antigravity CLI、Grok
  CLI、Grok Bot 和 Orca 分别升至 1.6.5、2.0.31、1.16.0 和 1.4.326，其余 7 个输出未变。Grok
  Build 桌面版单独更新两种架构的官方 AppImage 至 3.36.19；独立的 Magpie 升至 0.1.7976。
- UU
  Remote 升至 0.2.96，改进多屏切换、解码和 Windows 剪贴板。907 项测试通过、18 项忽略。EVA 仍启用服务，MUON 仍只安装，不重启服务。

### 2026-12-29 晚：更新 Nightly、Magpie 和 cua-driver

`0c16404f` 已包含上游 `5d55f426`，没有新的主机或命令改动。复核 12 项 nvfetcher 来源，生成文件不变。

- Firefox 更新到 `728189a0`，只推进它自己的 nixpkgs。Linux 默认仍为 Nightly 164.0a1（构建号
  `20261229094315`），保留 Developer Edition 163.0b7。用临时配置验证了 Nightly 无头渲染。
- Magpie 单独升至 0.1.7988。cua-driver 按 `cua-driver-rs-v0.88.1`
  的 Linux 发行包更新，保留原有服务命令，不切换到同版本号的 Nightly。
- `llm-agents` 仍为 `22ff4c18`，11 个 Linux 输出未变，均通过 Numtide 签名验证。Grok
  Build 桌面版仍为官方 3.36.19，UU Remote 仍为 0.2.96，Bambu Studio 稳定版仍为 02.09.02.65，Doom
  core 仍为 `49213b43`。

### 2026-12-30：更新 Warp、UU Remote、Doom 和桌面工具

`610270b9` 已包含 `ryan/main` 的
`5d55f426`。没有新的 AI 主机、Darwin 或 Justfile 改动，不创建空合并。

- 复核 12 项 nvfetcher 来源，只有 Warp 更新到 `4636c671`，保留本地快捷键补丁。Bambu Studio
  稳定版仍为 02.09.02.65，沿用共享 Zink 封装。手动固定的独立 Computer Use Linux 和 cua-driver
  分别升至 0.7.78 和 0.88.2，均通过 MCP 握手。社区版 Codex Desktop 内置的后端仍随其源码，为 0.7.77。
- UU Remote 升至 0.2.97，修复 Windows 控制端下载停在 0% 的问题，支持通过文本通道切换到桌面。
  909 项测试通过，18 项忽略。EVA 仍启用服务，MUON 仍只安装。
- Doom core 更新到 `e7852306`，保留子模块和 straight 依赖补丁。用 Emacs IGC 在临时目录验证了
  `doom help sync`、钩子顺序、版本比较和上下文恢复。
- Firefox 更新到 `4d2e8014`，只推进它自己的 nixpkgs。Linux 默认 Nightly 164.0a1（构建号
  `20261229222836`）通过无头渲染验证，保留 Developer Edition 163.0b7。Astra 频道不变。
- `llm-agents` 更新到 `db0755f1`。ZCode 4.2.3、Grok Bot 1.16.1、Orca 1.4.327、DSH 0.4.0-rc.2、
  MiniMax Code 0.9.4 和 OpenCode
  2.7.0 来自 Numtide 缓存，其余 5 个 Linux 输出未变，全部 11 个通过验签。
  Grok Build 桌面版仍为官方 3.36.19，独立的 Magpie 升至 0.1.8045。

### 2026-12-31：合并 Aquamarine 运行时电源管理修复，更新桌面与 AI 工具

从 `78439a1c` 合入 `ryan/main` 的 `5d55f426..0df8d80c`。#554 在双 R9700 上试用 BACO，#555
因系统休眠卡死恢复 `amdgpu.runpm=0`，回归测试改为要求只有这一项。保留两次提交、测量记录及本地安装
ISO 测试。没有 AI 主机、Darwin 或 Justfile 改动，不把 Aquamarine 的硬件参数移到 EVA 或 MUON。

- 12 项 nvfetcher 来源中更新 5 项：Emacs IGC `180bfd64`、Warp `9a7a2114`、社区版 Codex Desktop
  `4a882755` 和两种架构的 Grok Build 3.37.9。桌面版仍来自官方 AppImage，不是 `llm-agents.grok`。
  Codex 内置 Computer Use 为 0.7.78；独立的 Computer Use Linux、cua-driver 分别为 0.7.81、0.91.0。
- `llm-agents` 更新到 `7fd9a79b`，11 个 Linux 输出均通过验签。Numtide 缓存提供了 5 个更新：
  Antigravity CLI 1.6.7、Grok Bot 1.17.0、Kimi 2.12.0、Orca 1.4.328 和 ZCode 4.2.4。
  Grok CLI 仍为 2.0.31，Antigravity Hub 仍为 2.43.1。Magpie 独立升至 0.1.8112。
- Firefox 更新到 `a3563e8c`，只推进其私有 nixpkgs。Linux 默认 Nightly 164.0a1（构建号
  `20261230204114`），保留 Developer Edition 163.0b7。Astra 频道不变。Bambu Studio 稳定版仍为
  02.09.02.65，沿用共享 Zink 封装。Doom core 仍为 `e7852306`。
- UU Remote 0.2.98 新增原生 Wayland 图片剪贴板同步，GNOME Portal 仍只支持文本。
  925 项测试通过，18 项忽略。EVA 仍启用服务，MUON 仍只安装。

[Emacs #82530](https://debbugs.gnu.org/cgi/bugreport.cgi?bug=82530)：同一套上游 IGC 默认测试，旧版
`b290fa8f` 通过 12/15，新版通过 14/15。新版修复了 `igc-tests-finalization-2` 至 `-4`，但
`-5` 在 MPS 下失败：终结器运行时已无法从弱键表取回它引用的键。最新的非 MPS 修复不覆盖此情况。
保留上游 IGC，不修改回收顺序或测试。原生编译、Doom 初始化、LSP Booster 测试通过。

### 2027-01-01：更新 Roxy、Nightly、Magpie 和 Antigravity 桌面入口

从 `4283cf64` 复核，`ryan/main` 仍为已合入的 `0df8d80c`，没有新提交。以下版本以北京时间
00:03 的复核为准。

- 12 项 nvfetcher 来源中只有 RoxyBrowser 升至 4.1.7。版本查询重定向到返回 403 的阿里云对象，
  继续从厂商的 Vultr 地址下载。独立下载与 nvfetcher 的 SHA-256 一致，DEB 和包内应用版本匹配。
  Bambu Studio 仍为稳定版 02.09.02.65，沿用共享 Zink 封装。UU Remote 仍为 0.2.98，
  Doom core 仍为 `e7852306`，保留子模块和 straight 补丁。
- Firefox 更新到 `982cd601`，只推进其私有 nixpkgs。Linux 默认 Nightly 164.0a1（构建号
  `20261231094419`），保留 Developer Edition 163.0b7。Magpie 独立升至 0.1.8144。
- `llm-agents` 更新到 `8d72f831`。11 个 Linux 输出均通过 Numtide 验签，只有 Antigravity Hub
  2.43.1 的输出变化。[上游 #14564](https://github.com/numtide/llm-agents.nix/pull/14564)
  将桌面入口和窗口类名对齐到 `antigravity-app`。用 EVA 和 MUON 的构建产物验证了
  `antigravity://` 由新入口处理，`antigravity-ide://` 仍交给 IDE。Grok Build 桌面版继续跟随官方
  AppImage（3.37.9），与 `llm-agents.grok` 的终端版分开。

### 2027-01-01 清晨：更新 Emacs IGC、Warp、Codex Desktop、Orca 和 Magpie

从 `b0f750cb` 复核，`ryan/main` 仍为已合入的 `0df8d80c`，没有新的 AI 主机或 Darwin
改动。以下版本以北京时间 05:27 的复核为准。

- 12 项 nvfetcher 来源中更新了 3 项。Emacs IGC 到
  [`769f77e8`](https://github.com/emacs-mirror/emacs/commit/769f77e8659e6807b3e869ef38e0fb85d8db52e7)，
  用 GC 句柄保留终结器回调。用同一份上游测试和 JSON 语法库对照，`180bfd64` 通过 15/18，
  新版通过 18/18，修复了上次记录的 `igc-tests-finalization-5`，新增的 `-6` 和 `-8` 也不再失败。
  Emacs 仍为 32.0.50，原生编译、隔离的 Doom 初始化和 7 项 LSP Booster 测试通过。
- Warp OSS 到 `9d7a0640`，更新网关模型设置和私有仓库克隆错误提示，保留本地快捷键补丁。
  社区版 Codex Desktop 到 `4567ac01`，修复下载中断后的清理及录制回放的运行目录权限，
  应用仍为 26.1218.102019。19 项 Warp 设置测试及 86 项社区版回归测试通过。
- `llm-agents` 到 `03b6432a`。11 个已安装的 Linux 输出均通过 Numtide 验签，只有 Orca
  从 1.4.328 升至 1.4.329。Grok Build 桌面版仍为官方 AppImage 3.37.9。Magpie 独立升级到
  0.1.8163，核对了 8 项发布哈希。EVA 和 MUON 均构建通过，启动和持久化配置不变。

UU Remote 0.2.98、Bambu Studio 稳定版 02.09.02.65、Doom core `e7852306` 和 Firefox `982cd601`
均未变。Linux 仍默认使用 Nightly（`20261231094419`），保留 Developer Edition 163.0b7。

## 常见问题

**GitHub HTTPS 拉取 git
input 失败**：用 SSH 预取同一修订，narHash 相同，之后求值会直接复用 store 中的路径。`shallow=1`
只拉取这一修订，比拉取完整历史快得多：

```bash
nix flake prefetch 'git+ssh://git@github.com/<owner>/<repo>?rev=<rev>&shallow=1'
```

**`nix flake update` 下载 nixpkgs 时反复报
`Truncated tar archive`**：下载太慢、中途断开时，每次重试都重新解析分支，跟随的分支（例如
`master`）移动后又要从头下载新的修订。先固定修订预取，几个 input 可以并行，astra 上可以经代理：

```bash
rev=$(curl -s -H 'Accept: application/vnd.github.sha' https://api.github.com/repos/NixOS/nixpkgs/commits/master)
https_proxy=http://127.0.0.1:<端口> nix flake prefetch --json github:nixos/nixpkgs/$rev > /tmp/master.json
```

分支没有移动的 input（例如 `nixos-26.05`），预取之后直接 `nix flake update <input>`
就会命中缓存。已经移动的，把预取输出的 `locked` 加上 `narHash`（取输出中的 `hash`）写入 `flake.lock`
中这个 input 的 `locked`，`original` 不变；之后 `nix flake lock`
不再改动文件，说明写得正确（2026-11-10 的 nixpkgs-master 就是这样更新的）。

**eva 上求值卡在 `git ls-remote`**：`builtins.fetchGit`（例如 Warp 的 Cargo
git 依赖）缓存的 ref 过期后（默认一小时）要重新查询远程的 HEAD。github.com 不通时，每个查询要等两分多钟才超时，然后改用过期的缓存。求值期间可以结束运行超过 15 秒的查询，效果相同：

```bash
while sleep 5; do
  ps -eo pid=,etimes=,args= | awk '$3 == "git" && $4 == "ls-remote" && $2 > 15 && /github\.com/ {print $1}' | xargs -r kill
done
```

**eva 上求值卡在从 nix-community 下载 `-source`**：flake
input 的源码带 narHash，Nix 会先尝试从 substituters 下载。nix-community 的缓存从 eva 访问很慢时，求值就停在这一步（2026-10-30 的一个 217
MB 的 nixpkgs 源码就是这样）。先只用 cache.nixos.org 取回所有 input，缓存中没有的会直接从 GitHub 下载：

```bash
nix flake archive --option substituters https://cache.nixos.org
```

**从 cache.nixos.org 下载很慢**：构建时由 nix-daemon 下载，它不读取用户 shell 中的代理环境变量。可以先用
`nix build --dry-run` 列出要下载的路径，以用户身份用 `nix copy`
预先取回，再构建。签名由 cache.nixos.org 的密钥校验，换下载来源不影响结果：

```bash
# astra：经本机的 HTTP 代理（2026-10-30：直连约 110 KB/s，经代理约 1.5 MB/s）
https_proxy=http://127.0.0.1:<端口> nix copy --from https://cache.nixos.org <路径>...
# eva：上海交大的 cache.nixos.org 镜像（2026-10-30：直连约 250 KB/s，镜像约 2 MB/s）
nix copy --from https://mirror.sjtu.edu.cn/nix-channels/store <路径>...
```

已配置的 tuna、ustc 镜像只缓存部分路径，2026-10-30 时这些路径都返回 404。CUDA 等不在 cache.nixos.org 的包仍从 nix-community 或 NVIDIA 下载。

**大的 NAR 反复下载到一半断开**（`Failure when receiving data from the peer`、`HTTP error 206`）：Nix 每次重试都从断点开始，但五次之后就放弃。改用
`curl -C -` 断点续传到一个本地的文件缓存，再从那里导入，签名照常校验，结果与正常下载相同：

```bash
c=/tmp/narcache; h=<存储路径的哈希>; src=https://cache.numtide.com   # 或 narinfo 所在的缓存
mkdir -p $c/nar; printf 'StoreDir: /nix/store\n' > $c/nix-cache-info
curl -sf -o $c/$h.narinfo $src/$h.narinfo
url=$(sed -n 's/^URL: //p' $c/$h.narinfo)          # cache.numtide.com 的 narinfo 没有 FileSize，用 HEAD 的 Content-Length 判断是否下完
until curl -sf -C - --speed-limit 5000 --speed-time 60 -o $c/$url $src/$url; do sleep 3; done
nix copy --no-recursive --from file://$c /nix/store/$h-<名字>
```

`--no-recursive` 只导入这一个路径，它引用的路径要已经在 store 中（看 narinfo 的
`References`）；不加的话，Nix 会去本地缓存中找这些引用而失败。

**在 astra 上求值 eva 失败**：eva 的配置用到 IFD（例如 codex-desktop-linux、Warp 的源码），需要 x86_64-linux 构建。改到 eva 上求值。

**eva 上构建 Go 包时下载依赖超时**：Go 包的依赖（`<包>-go-modules`
派生）从 proxy.golang.org 下载，eva 直连不通（`dial tcp ...:443: i/o timeout`）。打开 Clash
Verge 的 TUN 模式后重新构建；或者在沙箱外经 goproxy.cn 构建，再按哈希加入 store。依赖由 `go.sum`
校验，加入 store 时又按 vendorHash 校验，所以换代理不影响结果（2026-10 的 tuios
v0.10.1 就是这样构建的）：

```bash
drv=<失败的 go-modules 派生>; name=<派生的名字>; work=$(mktemp -d)
nix-shell "$drv" --pure --run "export HOME=$work/home GOENV=off GOPROXY=https://goproxy.cn,direct out=$work/$name TMPDIR=$work/tmp; mkdir -p \$HOME \$TMPDIR; cd $work; genericBuild"
nix-store --add-fixed --recursive sha256 "$work/$name"   # 应输出该派生原本的输出路径
```

**eva 构建 Firefox ESR 时被 OOM 杀掉**：eva 和 muon 设置了
`nixpkgs.config.cudaSupport = true`，它们的 Firefox
ESR 因此与缓存中的不同，只能本地编译；链接 libxul 约需 37
GB 内存，与 CUDA 包同时构建时会耗尽 eva 的 60 GB。先用 `--max-jobs 1`
单独构建它，再构建整个系统。目前只有 Zotero 用到 Firefox
ESR，而 2026-10 起 nixpkgs 的 Zotero 用二进制的 Firefox ESR 140，所以现在不必编译。

**拉取合并后 astra 求值失败**：先运行 `just merge-audit <合并提交>`（合并后又有修正提交时，用上文的
`--ours`/`--theirs` 形式），检查合并有没有整个文件取一侧；再看 `just upstream-darwin`
列出的提交是否删除了 astra 使用的选项。

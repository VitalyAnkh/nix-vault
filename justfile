# just is a command runner with simpler syntax than Makefile.
# Keep this lowercase justfile as the canonical file when merging upstream changes.

# Use nushell for shell commands
# To use this justfile, you need to enter a shell with just & nushell installed:
#
#   nix shell nixpkgs#just nixpkgs#nushell
set shell := ["nu", "-c"]

utils_nu := absolute_path("utils.nu")

############################################################################
#
#  Common commands(suitable for all machines)
#
############################################################################

# List all the just commands
default:
    @just --list

[group('dev')]
config_latest_llvm:
  #!/usr/bin/env bash
  echo "==== config llvm-project ===="
  cd $HOME/projects/dev/cpp/llvm-project/
  git pull
  rm build/CMakeCache.txt
  rm build/NATIVE/CMakeCache.txt
  # -DMLIR_ENABLE_SYCL_RUNNER=1 \
  # -DMLIR_ENABLE_CUDA_CUSPARSE=1 \
  # plugin-api.h locates in /usr/include, to build LLVMgold.so plugin
  cmake -G Ninja -B build ./llvm \
    -DCMAKE_EXPORT_COMPILE_COMMANDS=ON \
    -DCMAKE_C_COMPILER_LAUNCHER=sccache \
    -DCMAKE_CXX_COMPILER_LAUNCHER=sccache \
    -DCMAKE_CXX_COMPILER=clang++ \
    -DCMAKE_C_COMPILER=clang \
    -DCMAKE_EXE_LINKER_FLAGS_INIT="-fuse-ld=mold" \
    -DCMAKE_MODULE_LINKER_FLAGS_INIT="-fuse-ld=mold" \
    -DCMAKE_SHARED_LINKER_FLAGS_INIT="-fuse-ld=mold" \
    -DCMAKE_INSTALL_PREFIX=$HOME/.local/opt/llvm@latest \
    -DCMAKE_BUILD_TYPE=RelWithDebInfo \
    -DLLVM_CCACHE_BUILD=ON \
    -DLLVM_USE_LINKER=mold \
    -DCMAKE_CXX_LINK_FLAGS="-Wl,-rpath,$LD_LIBRARY_PATH" \
    -DLLVM_TARGETS_TO_BUILD="X86;NVPTX;RISCV;AMDGPU" \
    -DLLVM_ENABLE_PROJECTS="clang;flang;llvm;mlir;lld;clang-tools-extra;lldb;bolt" \
    -DLLVM_ENABLE_RUNTIMES="openmp;compiler-rt;libcxx;libc;libcxxabi;libunwind;offload" \
    -DMLIR_ENABLE_BINDINGS_PYTHON=ON \
    -DMLIR_ENABLE_CUDA_RUNNER=1 \
    -DMLIR_ENABLE_SPIRV_CPU_RUNNER=1 \
    -DMLIR_INCLUDE_INTEGRATION_TESTS=1 \
    -DMLIR_RUN_CUDA_TENSOR_CORE_TESTS=1 \
    -DLLVM_LIT_ARGS=-v \
    -DLLVM_HAS_NVPTX_TARGET=1 \
    -DLLVM_OPTIMIZED_TABLEGEN=ON \
    -DLLVM_BUILD_UTILS=ON \
    -DLLVM_BUILD_TOOLS=ON \
    -DLLVM_INSTALL_UTILS=ON \
    -DLLVM_ENABLE_ASSERTIONS=ON \
    -DCMAKE_CXX_STANDARD=17
    # -DMLIR_ENABLE_CUDA_CUSPARSELT=1 \
    # -DLLVM_BINUTILS_INCDIR=/usr/include \
    # -DMLIR_ENABLE_VULKAN_RUNNER=1 \
  echo "==== config llvm-project done ===="

install_latest_llvm:
  #!/usr/bin/env bash
  echo "==== build newest llvm ===="
  cd $HOME/projects/dev/cpp/llvm-project/build
  cmake --build . -j$(nproc)
  cmake --install $HOME/projects/dev/cpp/llvm-project/build
  # ln -s /usr/local/opt/llvm@latest /usr/local/opt/llvm
  echo "==== build newest llvm done ===="

llvm_latest: config_latest_llvm install_latest_llvm

# Run eval tests
[group('nix')]
test:
  let result = (nix eval .#evalTests --json --max-jobs 8 --cores 8 --show-trace --print-build-logs --verbose | str trim); if $result != "true" { error make { msg: $"eval tests failed: evalTests returned ($result)" } }

# Build and run the runtime security VM test (needs /dev/kvm; not run by just test)
[linux]
[group('nix')]
test-vm:
  nix build --max-jobs 8 --cores 8 --no-link --print-build-logs .#checks.x86_64-linux.security-exporters

# Evaluate a NixOS host configuration without building it.
[group('nix')]
eval-host host:
  nix eval --max-jobs 8 --cores 8 $".#nixosConfigurations.{{host}}.config.system.build.toplevel.drvPath" --raw --show-trace

# Build a NixOS host system closure without changing the current system.
[group('nix')]
build-host host:
  nix build --max-jobs 8 --cores 8 $".#nixosConfigurations.{{host}}.config.system.build.toplevel" --no-link --print-build-logs

# Build a MicroVM runner locally. microvm-deploy copies the closure to the physical host.
[group('nix')]
build-microvm guest:
  nix build --max-jobs 8 --cores 8 $".#nixosConfigurations.{{guest}}.config.microvm.declaredRunner" --no-link --print-build-logs

# Update all the flake inputs
[group('nix')]
up:
  nix flake update --commit-lock-file
  just sync-cpp-template

# Update specific input
# Usage: just upp nixpkgs
[group('nix')]
upp input:
  nix flake update {{input}} --commit-lock-file

# List all generations of the system profile
[group('nix')]
history:
  nix profile history --profile /nix/var/nix/profiles/system

# Open a nix repl with nixpkgs from the flake registry
[group('nix')]
repl:
  nix repl -f flake:nixpkgs

# remove all generations older than 7 days
# on darwin, you may need to switch to root user to run this command
[group('nix')]
clean:
  # Wipe out NixOS's history
  sudo nix profile wipe-history --profile /nix/var/nix/profiles/system  --older-than 7d
  # Wipe out home-manager's history
  nix profile wipe-history --profile $"($env.XDG_STATE_HOME)/nix/profiles/home-manager" --older-than 7d

# Garbage collect all unused nix store entries
[group('nix')]
gc:
  # garbage collect all unused nix store entries(system-wide)
  sudo nix-collect-garbage --delete-older-than 7d
  # garbage collect all unused nix store entries(for the user - home-manager)
  # https://github.com/NixOS/nix/issues/8508
  nix-collect-garbage --delete-older-than 7d

# Enter a shell session which has all the necessary tools for this flake
[linux]
[group('nix')]
shell:
  nix shell nixpkgs#git nixpkgs#neovim nixpkgs#colmena

# Enter a shell session which has all the necessary tools for this flake
[macos]
[group('nix')]
shell:
  nix shell nixpkgs#git nixpkgs#neovim

# Upgrade Determinate Nix only; this is not the upstream/community Nix upgrade command.
[macos]
[group('nix')]
nix-upgrade:
  if (which determinate-nixd | is-empty) { error make {msg: "nix-upgrade requires Determinate Nix (determinate-nixd)"} }
  sudo determinate-nixd upgrade

[group('nix')]
fmt:
  # format the nix files in this repo
  # (use external find so symlinked dirs like the `result` build output are not followed)
  ^find . -name '*.nix' -not -path './.git/*' | lines | each { |it| nixfmt $it | ignore }

# Show all the auto gc roots in the nix store
[group('nix')]
gcroot:
  ls -al /nix/var/nix/gcroots/auto/

# Verify all the store entries
# Nix Store can contains corrupted entries if the nix store object has been modified unexpectedly.
# This command will verify all the store entries,
# and we need to fix the corrupted entries manually via `sudo nix store delete <store-path-1> <store-path-2> ...`
[group('nix')]
verify-store:
  nix store verify --all

# Repair Nix Store Objects
[group('nix')]
repair-store *paths:
  nix store repair {{paths}}

# Update the secondary nixpkgs inputs (the primary `nixpkgs` needs `just up`)
[group('nix')]
up-nix:
  nix flake update --commit-lock-file nixpkgs-stable nixpkgs-master nixpkgs-darwin nixpkgs-patched

# override nixpkgs's commit hash
[group('nix')]
override-pkgs hash:
  nix flake update --commit-lock-file nixpkgs --override-input nixpkgs github:NixOS/nixpkgs/{{hash}}
  just sync-cpp-template

# Sync templates/cpp/flake.lock to match root flake.lock's nixpkgs revision
[group('nix')]
sync-cpp-template:
  #!/usr/bin/env nu
  let lock = (open --raw flake.lock | from json)
  let node = ($lock.nodes | get $lock.root | get inputs.nixpkgs)
  let locked = ($lock.nodes | get $node | get locked)
  let url = $"github:($locked.owner)/($locked.repo)/($locked.rev)?narHash=($locked.narHash | url encode)"
  nix flake lock path:./templates/cpp --override-input nixpkgs $url

############################################################################
#
#  Upstream (ryan/main) sync, see docs/upstream-sync.md
#
############################################################################

# Usage: just merge-audit [--diff] [--ours <rev> --theirs <rev>] <result> [-- <path>...]
# Audit a merge: files whose result differs from a clean three-way merge of its parents
[group('upstream')]
merge-audit *args:
  python3 scripts/merge-audit.py {{args}}

# Usage: just host-diff <old-rev> <host>...
# Compare hosts' boot, storage, network, secrets and services between <old-rev> and the working tree
[group('upstream')]
host-diff old +hosts:
  python3 scripts/host-diff.py --old {{quote(old)}} {{hosts}}

# By default up to the newest ryan/main commit in HEAD; pass e.g. ryan/main to include unmerged ones.
# List upstream Darwin commits that astra has not reviewed yet
[group('upstream')]
upstream-darwin upstream="":
  #!/usr/bin/env nu
  if not ("ryan" in (^git remote | lines)) {
    error make {msg: "add the upstream remote first: git remote add ryan git@github.com:ryan4yin/nix-config.git"}
  }
  let state = (open docs/upstream-sync.toml).darwin
  let upstream = {{quote(upstream)}}
  let tip = if ($upstream | is-empty) { ^git merge-base HEAD ryan/main | str trim } else { $upstream }
  print $"Upstream commits touching Darwin paths in ($state.reviewed)..($tip):"
  ^git log --no-merges --date=short --format="%h %ad %s" $"($state.reviewed)..($tip)" -- ...$state.paths

############################################################################
#
#  NixOS Desktop related commands
#
############################################################################

# Deploy the nixosConfiguration by hostname match
[linux]
[group('homelab')]
local mode="switch" verbosity="normal":
  #!/usr/bin/env nu
  use {{utils_nu}} *;
  nixos-switch (hostname) {{mode}} {{verbosity}}

# Deploy the niri nixosConfiguration by hostname match
[linux]
[group('desktop')]
niri mode="switch" verbosity="normal":
  #!/usr/bin/env nu
  use {{utils_nu}} *;
  nixos-switch $"(hostname)-niri" {{mode}} {{verbosity}}

# Pin shoukei's home Wi-Fi to a static IPv4 (run once; the profile persists).
[linux]
[group('desktop')]
shoukei-home-wifi:
  sudo nu {{absolute_path("scripts/shoukei-home-wifi-static.nu")}}

############################################################################
#
#  Darwin related commands
#
############################################################################

[macos]
[group('desktop')]
brew-upgrade:
  brew upgrade --cask --greedy

[macos]
[group('desktop')]
darwin-rollback:
  #!/usr/bin/env nu
  use {{utils_nu}} *;
  darwin-rollback

# Deploy the darwinConfiguration matching the macOS HostName (jobs and cores: 1 to 16)
[macos]
[group('desktop')]
local verbosity="normal" jobs="1" cores="1":
  #!/usr/bin/env nu
  use {{utils_nu}} *;
  let name = (darwin-hostname)
  darwin-build $name {{quote(verbosity)}} --max-jobs {{jobs}} --cores {{cores}};
  darwin-switch $name


# Reset launchpad to force it to reindex Applications
[macos]
[group('desktop')]
reset-launchpad:
  defaults write com.apple.dock ResetLaunchPad -bool true
  killall Dock

# Test the Karabiner rule sync, then lint the rules if Karabiner-Elements is installed
[macos]
[group('desktop')]
karabiner-test:
  #!/usr/bin/env nu
  with-env { PYTHONDONTWRITEBYTECODE: "1" } {
    python3 -m unittest discover -s home/darwin/karabiner -p 'test_*.py'
  }
  let cli = "/Library/Application Support/org.pqrs/Karabiner-Elements/bin/karabiner_cli"
  if ($cli | path exists) {
    ^$cli --lint-complex-modifications home/darwin/karabiner/linux-shortcuts.json
  } else {
    print "karabiner_cli not found; skipped the rule lint"
  }

# Test the Warp settings sync (macOS and Linux), with the Python the sync uses
[group('desktop')]
warp-test:
  #!/usr/bin/env nu
  let expr = r#'(builtins.getFlake (toString ./.)).inputs.nixpkgs.legacyPackages.${builtins.currentSystem}.callPackage ./home/base/gui/terminal/warp/python.nix { }'#
  let python = (nix build --no-link --print-out-paths --impure --expr $expr | str trim)
  with-env { PYTHONDONTWRITEBYTECODE: "1" } {
    run-external $"($python)/bin/python3" "-m" "unittest" "discover" "-s" "home/base/gui/terminal/warp" "-p" "test_*.py"
  }

############################################################################
#
#  Homelab - VM host related commands
#
############################################################################

# Remote deployment via colmena
[linux]
[group('homelab')]
col tag mode="switch":
  colmena apply {{mode}} --build-on-target --on '@{{tag}}' --verbose --show-trace

# Deploy one microVM guest: copy its runner to the physical host, then restart the
# guest unit there. microvm.nix's sshSwitch step is not used: it switches the guest over
# SSH and dies on the read-only virtiofs /nix/store (WA-026 in docs/WORKAROUNDS.md).
# The host is the physical machine running the guest.
[linux]
[group('homelab')]
microvm-deploy guest host:
  nix run $".#nixosConfigurations.{{guest}}.config.microvm.deploy.installOnHost" -- root@{{host}}
  ssh root@{{host}} systemctl restart microvm@{{guest}}

# Deploy all the VM hosts (physical machines running the VMs)
[linux]
[group('homelab')]
lab mode="switch":
  colmena apply {{mode}} --build-on-target --on '@virt-*' --verbose --show-trace

[linux]
[group('homelab')]
shoryu mode="switch":
  colmena apply {{mode}} --build-on-target --on '@shoryu' --verbose --show-trace

[linux]
[group('homelab')]
shushou mode="switch":
  colmena apply {{mode}} --build-on-target --on '@shushou' --verbose --show-trace

[linux]
[group('homelab')]
youko mode="switch":
  colmena apply {{mode}} --build-on-target --on '@youko' --verbose --show-trace

[linux]
[group('homelab')]
aquamarine mode="switch":
  colmena apply {{mode}} --build-on-target --on '@aquamarine' --verbose --show-trace

# Wake homelab hosts and wait until they answer. Defaults to all; accepts host
# names, with `aqua` as an alias for aquamarine. Usage: just wake [host ...]
[linux]
[group('homelab')]
wake *hosts:
  python3 {{absolute_path("scripts/wake.py")}} {{hosts}}

############################################################################
#
# Commands for other Virtual Machines
#
############################################################################

[linux]
[group('homelab')]
ruby mode="switch":
  colmena apply {{mode}} --build-on-target --on '@ruby' --verbose --show-trace

[linux]
[group('homelab')]
kana mode="switch":
  colmena apply {{mode}} --build-on-target --on '@kana' --verbose --show-trace

############################################################################
#
# Kubernetes related commands
#
############################################################################

[linux]
[group('homelab')]
k3s-test mode="switch":
  colmena apply {{mode}} --build-on-target --on '@k3s-test-*' --verbose --show-trace

# =================================================
# Emacs related commands
# =================================================

[group('emacs')]
emacs-test:
  doom clean
  doom sync

[group('emacs')]
emacs-purge:
  doom purge
  doom clean
  doom sync

[linux]
[group('emacs')]
emacs-reload:
  doom sync
  systemctl --user restart emacs.service
  systemctl --user status emacs.service


emacs-plist-path := "~/Library/LaunchAgents/org.nix-community.home.emacs.plist"

[macos]
[group('emacs')]
emacs-reload:
  doom sync
  launchctl unload {{emacs-plist-path}}
  launchctl load {{emacs-plist-path}}
  tail -f ~/Library/Logs/emacs-daemon.stderr.log

# =================================================
#
# AI agent commands
#
# =================================================

# Start the dsh web UI without opening a browser, proxied via mihomo's mixed port.
# `just dsh-web lan` listens on this host's static IP from vars/networking.nix (plain HTTP);
# `just dsh-web tailnet` listens on its Tailscale IPv4 address instead.
[group('agents')]
dsh-web listen="local":
  #!/usr/bin/env nu
  let host_args = match "{{listen}}" {
    "lan" => {
      let ip = (^nix eval --raw --impure --expr $"\(import ./vars/networking.nix { lib = \(builtins.getFlake \(toString ./.\)\).inputs.nixpkgs.lib; }\).hostsAddr.(hostname).ipv4")
      [--host $ip]
    }
    "tailnet" => [--host (^tailscale ip -4 | lines | first)]
    _ => []
  }
  # no_proxy keeps local endpoints out of the proxy; the proxy is here for fake-ip.
  # dsh's web fetch refuses a DNS answer it does not call public and fake-ip answers
  # with 198.18.0.0/15, so a proxied hop makes mihomo resolve the origin instead.
  # That makes mihomo a dependency of every Node fetch the harness makes, so it has
  # to stop at the LAN: without no_proxy the llama-swap endpoint (aquamarine,
  # 192.168.5.101) goes through it too. Node reads only lowercase `no_proxy` and
  # matches exact hosts, not CIDR; curl and Go do honor CIDR.
  #
  # Local: the fake-ip reason above is stale. dsh 0.2.1-rc.2 dropped the
  # public-address check (upgrade guide web-fetch-private-destinations), so a
  # fetch behind a TUN proxy works as is. The variables still matter because dsh
  # takes its proxy only from them, never from the macOS or GNOME system proxy:
  # eva's proxy is a TUN and needs none, but astra's is a system proxy, so
  # without them dsh reaches only sites that need no proxy. Both listen on 7911,
  # not on mihomo's (and Clash Verge's) 7897, which only muon still uses; an
  # unreachable proxy fails every request dsh makes, model API calls included.
  # no_proxy keeps the caller's own entries instead of replacing them, and drops
  # Ryan's LAN hosts.
  let proxy = "http://127.0.0.1:7911"
  let no_proxy = (
    [$env.no_proxy? $env.NO_PROXY? "localhost,127.0.0.1,::1,[::1],10.0.0.0/8,172.16.0.0/12,192.168.0.0/16"]
    | compact --empty | str join "," | split row "," | uniq | str join ","
  )
  with-env {
    HTTPS_PROXY: $proxy
    HTTP_PROXY: $proxy
    no_proxy: $no_proxy
    NO_PROXY: $no_proxy
  } { ^dsh --profile web --no-open ...$host_args }

# Render the mihomo config from this repo and validate it with the live core.
[linux]
[group('services')]
mihomo-gen:
  #!/usr/bin/env nu
  # ~/.config/mihomo holds only the private sources.yaml and the generated
  # config.yaml. The generator and policy.yaml stay in the repository, so the
  # live directory can never keep a stale copy of them.
  let mod = ("{{ justfile() }}" | path dirname | path join modules nixos desktop networking mihomo)
  nu ($mod | path join generate.nu)
  # Validate with the core the service actually runs; a nixpkgs one may differ.
  let core = (systemctl show mihomo.service -p ExecStart | str trim | split row "path=" | get 1 | split row " " | get 0)
  let check = (^$core -t -f ($env.HOME | path join .config mihomo config.yaml) | complete)
  if $check.exit_code != 0 {
    print --stderr ($check.stderr | str trim)
    exit $check.exit_code
  }
  print "validated -- restart: sudo systemctl restart mihomo.service"

# Render the mihomo config into a Clash Verge Rev local profile on macOS.
# sources.yaml comes from the encrypted dotfiles sync (nix-secrets `just restore`).
[macos]
[group('services')]
mihomo-verge *args:
  #!/usr/bin/env nu
  let mod = ("{{ justfile() }}" | path dirname | path join modules nixos desktop networking mihomo)
  nu ($mod | path join verge-sync.nu) {{ args }}

# =================================================
#
# Other useful commands
#
# =================================================

[group('common')]
path:
   $env.PATH | split row ":"

[group('common')]
trace-access app *args:
  strace -f -t -e trace=file {{app}} {{args}} | complete | $in.stderr | lines | find -v -r "(/nix/store|/newroot|/proc)" | parse --regex '"(/.+)"' | sort | uniq

[linux]
[group('common')]
penvof pid:
  sudo cat $"/proc/($pid)/environ" | tr '\0' '\n'

# Remove all reflog entries and prune unreachable objects
[group('git')]
ggc:
  git reflog expire --expire-unreachable=now --all
  git gc --prune=now

# Amend the last commit without changing the commit message
[group('git')]
game:
  git commit --amend -a --no-edit

# Delete all failed pods
[group('k8s')]
del-failed:
  kubectl delete pod --all-namespaces --field-selector="status.phase==Failed"

# Start PC VR on idols-ai; WirePlumber routes audio to the headset once it connects.
[linux]
[group('vr')]
vr:
  systemctl --user start wivrn.service

# Stop PC VR when finished.
[linux]
[group('vr')]
vr-stop:
  systemctl --user stop wivrn.service

# Show PC VR service status.
[linux]
[group('vr')]
vr-status:
  systemctl --user status wivrn.service --no-pager

# Follow PC VR service logs.
[linux]
[group('vr')]
vr-logs:
  journalctl --user -u wivrn.service -f

[linux]
[group('services')]
list-inactive:
  systemctl list-units -all --state=inactive

[linux]
[group('services')]
list-failed:
  systemctl list-units -all --state=failed

[linux]
[group('services')]
list-systemd:
  systemctl list-units systemd-*


# =================================================
#
# GitHub CLI + Nixpkgs Review via Github Action
# (pass the repo explicitly, e.g. `OWNER/nixpkgs-review-gha`)
#
# =================================================

[group('github')]
gh-login:
  gh auth login -h github.com --skip-ssh-key --git-protocol ssh

# Run nixpkgs-review for PR
[group('nixpkgs')]
pkg-review pr repo:
  gh workflow run review.yml --repo {{repo}} -f x86_64-darwin=no -f post-result=true -f pr={{pr}}

# Run package tests for PR
[group('nixpkgs')]
pkg-test pr pname repo:
  gh workflow run review.yml --repo {{repo}} -f x86_64-darwin=no -f post-result=true -f pr={{pr}} -f extra-args="-p {{pname}}.passthru.tests"

# View the summary of a workflow
[group('nixpkgs')]
pkg-summary repo:
  gh workflow view review.yml --repo {{repo}}

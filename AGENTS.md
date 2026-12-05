# Nix Vault Agent Instructions

<project_merge_protocol> Project-specific merge rules for this repository:

- Follow `docs/upstream-sync.md` to absorb upstream `ryan/main`. One machine merges everything,
  Linux and Darwin files alike; `astra` can merge and verify the Linux hosts on `eva` over Tailscale
  SSH, in a separate worktree there (never in `eva`'s own checkout). Review upstream Darwin changes
  by path (`just upstream-darwin`), port what a merge resolution left out by hand, and advance
  `darwin.reviewed` in `docs/upstream-sync.toml`. Git records merged commits as merged even when a
  resolution kept the local side, so later merges never bring those changes back.
- The canonical command-runner file at the repository root is lowercase `justfile`. Treat upstream
  `Justfile` as the source lineage for this file: merge future upstream recipe changes into local
  `justfile` while preserving local recipes and intentional overrides. Do not retain both case
  variants or discard upstream changes merely because the local filename differs. On
  case-insensitive filesystems, compare the distinct Git blobs rather than assuming both
  working-tree paths expose different files; preserve unstaged edits before resolving the collision.
- When merging from upstream `ryan/main`, treat upstream `idols-ai` / `ai` host changes as the
  source lineage for local `eva`. The local `eva` host is the adapted successor of upstream's AI
  host, so upstream capability improvements should be migrated into `eva` rather than ignored.
- Ask the user before following an upstream change whose adoption is not clear-cut: removing or
  replacing tools and features the hosts use, changing defaults or the interface, trading
  convenience for security, or replacing a local setup with upstream's. First research upstream's
  reason (commit messages, PRs, `docs/WORKAROUNDS.md`), any replacement, and the measured effect on
  the host (for example the live sysctl values, not only the configuration); then discuss the list
  with the user and record each outcome in `docs/upstream-sync.md`. That the local side never
  touched the lines is not by itself a reason to take such a change.
- The preferred merge policy is to absorb upstream refactors into local hosts when the result is
  functionally equivalent or stronger. The user asked for `zellij` to `tuios`, `clash-verge` to
  native `mihomo`, and removing NetBird and the legacy hardening modules. Keep every locally added
  host, but map upstream host-specific improvements to its local successor: `idols-ai`/`ai` to
  `eva`, and upstream Darwin/macOS improvements to `astra`.
- The user also asked to adapt the upstream AI host's `disko`, swap and NVMe design to `eva`. Do not
  copy AI hardware identifiers or disk UUIDs blindly: translate each capability to EVA's hardware
  and storage layout, keep bootability and required persistent state intact, and validate the
  resulting filesystem/network/activation semantics before deployment.
- `eva` uses NetworkManager for every interface, never systemd-networkd or systemd-resolved (the
  user's decision, which replaced the earlier request to migrate the AI host's networkd and
  resolvectl DNS setup). The networkd block in `hosts/eva/default.nix` stays inert.
- Apply this mapping as an organic refactor rather than a second parallel implementation: shared
  module improvements land in the shared modules, upstream AI host-specific improvements are adapted
  into `eva`, and upstream Darwin/macOS improvements are adapted into `astra`. Do not add an `ai`
  compatibility host merely to satisfy upstream tests when the local successor is `eva`.
- The replacement policy is functional, not cosmetic: `tuios` must provide the interactive terminal
  workflow previously provided by zellij, native `mihomo` must replace Clash GUI/core use on Linux,
  and obsolete NetBird or legacy hardening modules may be removed only when their active consumers
  have a maintained replacement (Tailscale, for NetBird). A replacement that cannot work yet stays
  behind a local option: mihomo needs the host's private `~/.config/mihomo/sources.yaml`, so `eva`
  and `muon` keep Clash Verge through `vr.proxy.backend` until it exists. Keep old state directories
  only when they are needed for a safe migration; they must not keep the removed service active.
- For EVA's disk, keep the checked-in hardware scan as the boot/runtime source of truth and keep
  Disko's NixOS integration installer-only (`disko.enableConfig = false`). The Disko profile must
  match the observed EVA disk (by-id path, partition labels and sizes, subvolumes) and must not
  contain Ryan's LUKS, NVMe, partition, or swap identifiers. Swap follows the AI host (disk swapfile
  plus zswap, no zram) using the swapfile EVA already has on `@swap`; `muon` keeps zram until a
  swapfile there is verified. The AI host's NVMe APST parameter works around its own drive (upstream
  `docs/WORKAROUNDS.md`, formerly WA-008) and is not migrated.
- Preserve `eva` boot, disk, filesystem, and activation semantics unless the user explicitly asks
  for those to change. For potentially disruptive upstream host changes, keep them disabled behind
  local options or record why they were not migrated.
- Treat `eva` preservation as part of the boot/storage contract. When merging host or common NixOS
  changes, compare preservation configuration before and after the merge, including
  `preservation.preserveAt`, system directories/files, user directories/files, `systemd.tmpfiles`
  preservation entries, and the `/persistent` filesystem definition.
- Treat `muon` as a light customization of `eva`. Propagate reusable `eva` improvements to `muon`
  when they apply, and prefer importing shared `eva` modules such as preservation where that keeps
  the configuration simpler. Preserve `muon`'s multi-user configuration and host-local overrides.
- The local `vr` branch intentionally uses packages defined under `pkgs/` instead of Ryan's overlay
  layer. During merges, preserve that package pipeline and make sure important local packages such
  as `emacs-master-pgtk-with-igc`, `nutstore-client`, `nutstore-nautilus`, and local fcitx5/Rime
  data packages still evaluate and remain usable.
- The local fcitx5 setup is custom and should not be replaced by upstream Rime-oriented defaults
  unless the user explicitly requests it.
- The local Emacs setup depends on the `pkgs/` Emacs PGTK build and Doom Emacs configuration
  framework. Preserve `pkgs.emacs-master-pgtk-with-igc`, Doom Emacs activation/config wiring, and
  any Home Manager package references to that Emacs build.
- For flake-based validation, add new files to the git index before running `nix eval` or
  `nixos-rebuild`, because flakes do not see untracked files.

Minimum acceptance checks for upstream `ryan/main` merges:

- Run `just merge-audit <merge>` and review every file it lists: a resolution that takes one side of
  a file wholesale silently drops the other side's changes, even where they merge cleanly. When the
  result spans several commits (a merge and its fixes), audit the final tree against both sides with
  `just merge-audit --ours <local before> --theirs ryan/main <result>`.
- Confirm Git tracks only root `justfile`, with no root `Justfile`; review upstream recipe changes
  against the lowercase result, preserve local commands, and check recipe parsing plus `utils.nu`
  argument compatibility without executing deployment or cleanup recipes as a syntax check.
- Read upstream and local commit messages before resolving conflicts, especially for `flake.lock`,
  host modules, Home Manager modules, and package plumbing.
- Prefer newer flake lock hashes when they are compatible with local customizations, but do not keep
  an upstream lock update if it makes required local builds unverifiable or broken.
- Verify `eva` boot/storage invariants before and after the merge when host or common NixOS files
  changed.
- Verify `eva` preservation invariants before and after the merge when `hosts/eva`,
  `hosts/idols-ai`, Home Manager state paths, or shared persistence-related modules changed.
  Specifically check whether newly preserved paths already contain non-persistent live data that
  must be moved to `/persistent` before `switch`, and whether removed/renamed preserved paths could
  hide existing data after activation.
- Verify `eva` and `muon` keep their intended host roles: `eva` remains boot-safe after the explicit
  AI-capability migration, with its own disks, UUIDs, filesystems, and persistent state preserved;
  `muon` keeps its multi-user additions and imports only applicable shared `eva` behavior.
- Verify local package mechanisms with targeted `nix eval`, including `pkgs` packages, fcitx5
  package/data wiring, `emacs-master-pgtk-with-igc`, Nutstore packages, and Doom Emacs Home Manager
  wiring.
- Run the strongest feasible build check, normally
  `nixos-rebuild build --impure --max-jobs 8 --cores 8 --flake .#eva`. If a build cannot complete
  due to network-only substitute or source-fetch failures, capture the exact failing derivation and
  error and do not misreport it as a configuration success. </project_merge_protocol>

<project_desktop_font_protocol> Project-specific desktop font and GTK troubleshooting rules:

- If GNOME/GTK applications show square tofu boxes after a NixOS switch, do not assume CJK fonts are
  missing. First inspect the live runtime state:
  `gsettings get org.gnome.desktop.interface font-name`, `fc-match -v 'Noto Sans'`,
  `fc-match -s 'Noto Sans:charset=4E2D'`, and user journal lines matching
  `failed to create cairo scaled font`, `font_face status`, `fontconfig`, `pango`, `gtk`, or
  `nautilus`.
- On NixOS, stale user fontconfig caches can reference removed `/nix/store` font paths after flake
  updates or profile switches. Check with `fc-cat ~/.cache/fontconfig/*.cache-*` for old store paths
  such as prior `noto-fonts-*` generations. A plain `fc-cache -r` may not fix running GNOME/GTK
  processes that already hold stale Cairo/Pango font faces; clear `~/.cache/fontconfig/*.cache-*`,
  rebuild caches, and restart affected applications.
- Keep CJK diagnosis character-based. `fc-match -s 'sans:lang=zh-cn'` can list Latin UI fonts before
  CJK fonts, but the decisive check is a real Chinese codepoint, for example
  `fc-match -s 'Noto Sans:charset=4E2D'`. For this repo, the expected CJK fallback includes
  `LXGW WenKai Screen` and `Noto Sans CJK SC` (the Source Han glyphs under their Noto name).
- Do not change the configured UI font from `Noto Sans` to another Latin font merely to work around
  stale cache errors. `Noto Sans` itself is acceptable as the Latin GNOME/GTK UI font as long as
  fontconfig fallback reaches the configured CJK fonts.
- Persist font-cache repairs in Home Manager activation when stale per-user caches are the root
  cause. The activation should run after `writeBoundary`, remove user fontconfig cache files, and
  run `${pkgs.fontconfig}/bin/fc-cache -r`.
- Keep GNOME dconf interface settings aligned with Home Manager GTK settings. If GTK settings are
  generated but GNOME Shell still uses stale values, set
  `dconf.settings."org/gnome/desktop/interface"` from the same `config.gtk.*` and cursor values.
- For GTK4 themes, verify that `gtk.theme.name` exactly matches a real directory under
  `${config.gtk.theme.package}/share/themes`. Home Manager's generated `gtk-4.0/gtk.css` imports
  that exact name; a mismatch creates GTK theme parser errors even when the package exists.
- Runtime verification after a font/GTK fix should include applying or building the relevant Home
  Manager generation, checking the generated `~/.config/gtk-4.0/gtk.css` and `settings.ini`,
  restarting Nautilus or the affected GTK app, and confirming the user journal has no new font/Cairo
  or GTK theme parser warnings. On Wayland, GNOME Shell itself may retain stale font faces until
  logout or shell restart; report that separately from application-level success.
  </project_desktop_font_protocol>

<project_astra_protocol> Project-specific rules for the `astra` macOS (nix-darwin) host:

- `astra` is the Apple Silicon nix-darwin host with Home Manager integrated (`hosts/darwin-astra`,
  `home/hosts/darwin/darwin-astra.nix`, `docs/astra-macos-host.md`). Its account name comes from the
  private `mysecrets` input (`hosts/astra/account.nix`); never write it into this public repository.
- Build as the user, never as root: root cannot fetch the private `mysecrets` input over SSH. Use
  `nix build --no-write-lock-file --max-jobs 8 --cores 8 --out-link result-astra .#darwinConfigurations.astra.system`,
  or `just local`, which builds and then activates. Do not use `sudo darwin-rebuild switch --flake`.
  macOS has no cgroups; use the same explicit `--max-jobs 8 --cores 8` cap unless a task-specific
  resource constraint is requested.
- Activate only when the user explicitly asks for it in the current conversation.
- Before activating, run `brew bundle cleanup --file=<Brewfile>` and `brew bundle check` with
  `HOMEBREW_NO_AUTO_UPDATE=1` against the Brewfile that `<system>/activate` references. Homebrew
  uses `cleanup = "check"`, so activation aborts while any undeclared Homebrew package is installed.
- Set the system profile first (`nix-env -p /nix/var/nix/profiles/system --set <system>`), then run
  `<system>/sw/bin/darwin-rebuild activate`; `just local` does the same. Activating before setting
  the profile can leave `/etc/static` on the previous generation. Never use `darwin-rebuild check`
  as a dry run: it runs the full activation.
- After activating, confirm that `readlink /etc/static` equals
  `readlink -f /run/current-system/etc`.
- Activate from a terminal app that has Full Disk Access and App Management (Warp on `astra`).
  Without them, activation can block on a privacy prompt that never appears, and Home Manager's App
  Management check resets that permission for every app and aborts.
- Karabiner-Elements seizes the keyboards, so macOS modifier remaps do not apply; express modifier
  changes as rules in `home/darwin/karabiner`. Karabiner rewrites `karabiner.json` itself, and
  activation merges the repository's rules into it.
- Run `doom sync` only from a clean login shell (`env -i HOME=... /bin/zsh -lc 'doom sync -e'`) and
  never while the user's own sync runs: Doom's env file records the environment of the process that
  runs the sync. </project_astra_protocol>

---

## NixOS Build Resource Limits

- Every `nixos-rebuild` or `nix build` that evaluates or builds a NixOS configuration must pass
  explicit `--max-jobs` and `--cores` values no greater than `16`.
- For this repository's current merge and validation workflow, use `--max-jobs 8 --cores 8` for
  NixOS and Darwin builds. Do not add an aggregate cgroup memory cap unless the user explicitly
  requests one; the explicit job/core cap is the active resource constraint.
- Do not start another Nix evaluation or build while a constrained configuration build is active,
  unless it is demonstrably isolated within the same resource limits.

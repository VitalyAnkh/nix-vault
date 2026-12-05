{
  lib,
  llm-agents,
  pkgs,
  ...
}:
let
  agentPackages = llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
in
{
  # Agent CLIs from llm-agents live in home/base/tui/agents/packages.nix; the
  # desktop agent apps stay here, out of the TUI-only configurations.
  home.packages =
    with pkgs;
    [
      # IDEs
      jetbrains-toolbox

      # AI cli tools packaged in nixpkgs
      k8sgpt
      kubectl-ai
      qrtool
    ]
    # Grok Build TUI (grok/agent) is already in the shared TUI profile.
    # Keep the real cursor-agent for existing scripts, flags and sessions.
    ++ [ agentPackages.cursor-agent ]
    # Linux only. astra installs Antigravity and Orca from Homebrew casks
    # (hosts/darwin-astra/homebrew.nix), because they update themselves; the
    # others are not installed on macOS.
    ++ (lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      # Antigravity desktop app (`antigravity`). The Antigravity IDE is a
      # separate package, pkgs.antigravity-ide.
      agentPackages.antigravity-hub
      agentPackages.grok-bot
      agentPackages.orca
      agentPackages.zcode
      # magpie is the fifth of these, but llm-agents does not package it and
      # it owns a user service and an autostart entry, so all of its wiring
      # lives in home/linux/gui/base/magpie.nix instead.
    ])
    ++ (lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      mitmproxy
      wireshark
      xeyes
      xvfb-run
    ])
    ++ (lib.optionals pkgs.stdenv.hostPlatform.isx86_64 [
      insomnia
    ]);
}

{
  pkgs,
  llm-agents,
  ...
}:
let
  agentPackages = llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
  # llm-agents.nix still exposes OpenCode V2 as `opencode2` so it can coexist
  # with the v1 package. Re-expose its binary under the normal command name.
  opencode = pkgs.linkFarm "opencode" [
    {
      name = "bin/opencode";
      path = "${agentPackages.opencode2}/bin/opencode2";
    }
  ];
in
{
  home.packages = [
    # Agents
    # Codex is intentionally installed through pnpm, not Nix.
    # agentPackages.codex
    agentPackages.grok
    agentPackages.kimi-code
    agentPackages.minimax-code
    # `dsh` is the llm-agents package for DeepSeek Harness, on every host:
    # astra uses this CLI too, and `just dsh-web` runs it. Upstream installs
    # nur-ryan4yin's dsh instead, and only on Linux (its Macs use the desktop
    # app); that build shims llm-agents' dsh for a nixpkgs node it cannot boot
    # on (node-addon-require-builtin probe):
    # nur-ryan4yin.packages.${pkgs.stdenv.hostPlatform.system}.dsh
    agentPackages.dsh
    opencode
    agentPackages.pi
    # Google Antigravity CLI (`agy`); keeps its state under ~/.gemini.
    agentPackages.antigravity-cli

    # Docs lookup CLI behind the find-docs skill (agents/skills/find-docs). The skill's flags are
    # written against this package, not against upstream's npx instructions.
    pkgs.ctx7

    # MCP servers, configured project-scoped in opencode.jsonc / .codex/config.toml
    pkgs.mcp-grafana
  ];
}

{
  jq,
  lib,
  nixpkgs,
  patchelfUnstable,
  rustPlatform,
  source-codex-desktop-linux,
  stdenv,
  ...
}:

let
  system = stdenv.hostPlatform.system;
  supportedSystems = [ "x86_64-linux" ];
  upstreamSource = source-codex-desktop-linux.src;
  upstreamFlake = import "${upstreamSource}/flake.nix";
  upstreamOutputs = upstreamFlake.outputs {
    self = {
      outPath = upstreamSource;
    };
    inherit nixpkgs;
    flake-utils.lib.eachSystem = systems: f: lib.genAttrs systems f;
  };
  upstreamPackagePath = [
    system
    "packages"
    "codex-desktop-computer-use-ui"
  ];
  upstreamPackage = lib.attrByPath upstreamPackagePath null upstreamOutputs;
  computerUsePluginSource = "${upstreamSource}/plugins/openai-bundled/plugins/computer-use";

  computerUseBackend = rustPlatform.buildRustPackage {
    pname = "codex-computer-use-linux";
    # Follow the crate version of the pinned source instead of a hand-kept label.
    inherit ((lib.importTOML "${upstreamSource}/computer-use-linux/Cargo.toml").package) version;
    src = upstreamSource;

    cargoLock = {
      lockFile = "${upstreamSource}/Cargo.lock";
    };
    buildAndTestSubdir = "computer-use-linux";
    cargoBuildFlags = [
      "-p"
      "codex-computer-use-linux"
    ];
    doCheck = false;

    meta = with lib; {
      description = "Rust MCP backend for Codex Desktop Linux Computer Use";
      homepage = "https://github.com/ilysenko/codex-desktop-linux";
      license = licenses.mit;
      mainProgram = "codex-computer-use-linux";
      platforms = supportedSystems;
    };
  };

  unsupportedPackage = stdenv.mkDerivation {
    pname = "codex-desktop";
    version = "unsupported";

    dontUnpack = true;
    dontConfigure = true;
    dontBuild = true;

    installPhase = ''
      echo "codex-desktop is not packaged for ${system}" >&2
      exit 1
    '';

    meta = with lib; {
      description = "ChatGPT Desktop (formerly Codex Desktop) with Linux Computer Use bundled resources restored";
      homepage = "https://github.com/ilysenko/codex-desktop-linux";
      license = licenses.mit;
      mainProgram = "codex-desktop";
      platforms = supportedSystems;
      broken = true;
    };
  };
in
# Do not import a source flake just to filter out unsupported platforms.
if !(builtins.elem system supportedSystems) || upstreamPackage == null then
  unsupportedPackage
else
  stdenv.mkDerivation {
    pname = "codex-desktop";
    version = upstreamPackage.version or "26.506.21252";
    src = upstreamPackage;

    nativeBuildInputs = [
      jq
      patchelfUnstable
    ];

    dontUnpack = true;
    dontConfigure = true;
    dontBuild = true;

    installPhase = ''
      runHook preInstall

      cp -aT "$src" "$out"
      chmod -R u+w "$out"

      # The copied launchers still point at the upstream package output; repoint
      # only those references so the bundled resource edits under $out are used.
      substituteInPlace "$out/bin/codex-desktop" \
        --replace-fail "$src" "$out"
      substituteInPlace "$out/share/applications/codex-desktop.desktop" \
        --replace-fail "$src" "$out"

      # The main ELF was renamed from `electron` to `ChatGPT` upstream
      # (OpenAI rebranded the Codex desktop app to ChatGPT).
      electron="$out/opt/codex-desktop/ChatGPT"
      electronRpath="$(patchelf --print-rpath "$electron")"
      patchelf --set-rpath "''${electronRpath//$src/$out}" "$electron"

      pluginRoot="$out/opt/codex-desktop/resources/plugins/openai-bundled/plugins/computer-use"
      rm -rf "$pluginRoot"
      cp -aT "${computerUsePluginSource}" "$pluginRoot"
      chmod -R u+w "$pluginRoot"
      rm -rf "$pluginRoot/bin"
      mkdir -p "$pluginRoot/bin"
      install -Dm644 "${upstreamSource}/assets/codex.png" \
        "$pluginRoot/assets/app-icon.png"
      install -Dm755 "${computerUseBackend}/bin/codex-computer-use-linux" \
        "$pluginRoot/bin/codex-computer-use-linux"
      install -Dm755 "${computerUseBackend}/bin/codex-computer-use-cosmic" \
        "$pluginRoot/bin/codex-computer-use-cosmic"

      gnomeExtensionRoot="$out/share/gnome-shell/extensions/codex-window-control@openai.com"
      install -Dm644 "${upstreamSource}/computer-use-linux/gnome-shell-extension/metadata.json" \
        "$gnomeExtensionRoot/metadata.json"
      install -Dm644 "${upstreamSource}/computer-use-linux/gnome-shell-extension/extension.js" \
        "$gnomeExtensionRoot/extension.js"

      marketplace="$out/opt/codex-desktop/resources/plugins/openai-bundled/.agents/plugins/marketplace.json"
      tmpMarketplace="$marketplace.tmp"
      jq '
        .plugins = (
          [.plugins[]? | select(.name != "computer-use")]
          + [{
            name: "computer-use",
            source: {
              source: "local",
              path: "./plugins/computer-use"
            },
            policy: {
              installation: "AVAILABLE",
              authentication: "ON_INSTALL"
            },
            category: "Productivity"
          }]
        )
      ' "$marketplace" > "$tmpMarketplace"
      mv "$tmpMarketplace" "$marketplace"

      runHook postInstall
    '';

    meta = with lib; {
      description = "ChatGPT Desktop (formerly Codex Desktop) with Linux Computer Use bundled resources restored";
      homepage = "https://github.com/ilysenko/codex-desktop-linux";
      license = licenses.mit;
      mainProgram = "codex-desktop";
      platforms = supportedSystems;
    };
  }

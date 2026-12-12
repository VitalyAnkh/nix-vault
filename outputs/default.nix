{
  self,
  nixpkgs,
  pre-commit-hooks,
  ...
}@inputs:
let
  inherit (inputs.nixpkgs) lib;
  mylib = import ../lib { inherit lib; };
  myvars = import ../vars { inherit lib; };

  # Keep npm fetches on the domestic mirror, including inside Nix builds.
  # `rewriteURL` covers plain fetchurl calls; `npmRegistryOverrides` covers
  # fetchNpmDeps (package-lock tarballs and registry packuments).
  nixpkgsConfig = {
    allowUnfree = true;
    # Zotero's end-of-life Firefox ESR; see vars/default.nix.
    inherit (myvars) permittedInsecurePackages;
    # Only Huawei works here: npmmirror 404s on prefetch-npm-deps' doubled
    # slash, and Tencent answers 567 to its concurrent fetches.
    npmRegistryOverrides = {
      "registry.npmjs.org" = "https://mirrors.huaweicloud.com/repository/npm";
    };
    rewriteURL =
      url:
      if lib.hasPrefix "https://registry.npmjs.org/" url then
        "https://registry.npmmirror.com/${lib.removePrefix "https://registry.npmjs.org/" url}"
      else
        url;
  };

  # Add my custom lib, vars, nixpkgs instance, and all the inputs to specialArgs,
  # so that I can use them in all my nixos/home-manager/darwin modules.
  genSpecialArgs =
    system:
    let
      pkgs-stable = import inputs.nixpkgs-stable {
        inherit system;
        config.allowUnfree = true;
      };

    in
    inputs
    // {
      # The spread above exposes each flake input as a top-level argument.
      # Also expose the whole set as `inputs`, which the package overlays
      # (`overlays/*.nix`) receive via `import ../overlays args`.
      inherit
        inputs
        mylib
        myvars
        nixpkgsConfig
        pkgs-stable
        ;

      pkgs-patched = import inputs.nixpkgs-patched {
        inherit system;
        # to use chrome, we need to allow the installation of non-free software
        config.allowUnfree = true;
      };
      pkgs-master = import inputs.nixpkgs-master {
        inherit system;
        # to use chrome, we need to allow the installation of non-free software
        config.allowUnfree = true;
      };
      pkgs-blender = import inputs.nixpkgs-blender {
        inherit system;
        config = lib.optionalAttrs (system == "x86_64-linux") {
          allowUnfree = true;
          cudaSupport = true;
          # CUDA compute capability 8.9 targets the RTX 4090 (Ada) and avoids building kernels
          # for unrelated GPU architectures.
          cudaCapabilities = [ "8.9" ];
        };
      };

      # Some modules expect this input to exist in specialArgs even when the flake input
      # is not configured in `flake.nix` (e.g. on machines that don't need Asahi firmware).
      my-asahi-firmware =
        if builtins.hasAttr "my-asahi-firmware" inputs then inputs."my-asahi-firmware" else null;
    };

  # This is the args for all the haumea modules in this folder.
  args = {
    inherit
      inputs
      lib
      mylib
      myvars
      genSpecialArgs
      ;
  };

  # modules for each supported system
  nixosSystems = {
    x86_64-linux = import ./x86_64-linux (args // { system = "x86_64-linux"; });
    aarch64-linux = import ./aarch64-linux (args // { system = "aarch64-linux"; });
  };
  darwinSystems = {
    aarch64-darwin = import ./aarch64-darwin (args // { system = "aarch64-darwin"; });
  };
  allSystems = nixosSystems // darwinSystems;
  allSystemNames = builtins.attrNames allSystems;
  nixosSystemValues = builtins.attrValues nixosSystems;
  darwinSystemValues = builtins.attrValues darwinSystems;
  allSystemValues = nixosSystemValues ++ darwinSystemValues;

  nixosConfigurations = lib.attrsets.mergeAttrsList (
    map (it: it.nixosConfigurations or { }) nixosSystemValues
  );

  # Per-node deployment settings from `mylib.colmenaSystem`, keyed by host name.
  colmenaDeployments = lib.attrsets.mergeAttrsList (map (it: it.colmena or { }) nixosSystemValues);

  # Raw Colmena hive (nodes + meta), evaluated below into the exposed
  # `colmenaHive` output. The nix-community Colmena rewrite only reads
  # `colmenaHive`, so the raw hive is not an output of its own.
  #
  # Each node is rebuilt from its `nixosConfigurations` entry: the same modules
  # (including the one `nixpkgs.lib.nixosSystem` appends), specialArgs and
  # system. Colmena applies `nodeNixpkgs`' overlays and config on top of the
  # node's own, so it gets a package set with none: not the node's `pkgs`, and
  # not `legacyPackages`, which carries the flake's own overlays.
  rawColmenaHive = {
    meta = {
      nixpkgs = import nixpkgs { system = "x86_64-linux"; };
      nodeNixpkgs = builtins.mapAttrs (
        name: _:
        import nixpkgs {
          inherit (nixosConfigurations.${name}.pkgs.stdenv.hostPlatform) system;
          config = nixpkgsConfig;
        }
      ) colmenaDeployments;
      nodeSpecialArgs = builtins.mapAttrs (
        name: _: nixosConfigurations.${name}._module.specialArgs
      ) colmenaDeployments;
    };
  }
  // builtins.mapAttrs (name: deployment: {
    imports = [
      deployment
      # Colmena evaluates with nixpkgs' plain lib, which lacks the version the
      # flake's lib reports; without this the toplevel differs (`26.11pre-git`).
      # Recorded as WA-042 in docs/WORKAROUNDS.md.
      {
        system.nixos.versionSuffix = lib.trivial.versionSuffix;
        system.nixos.revision = lib.trivial.revisionWithDefault null;
      }
    ]
    ++ nixosConfigurations.${name}._module.args.modules;
  }) colmenaDeployments;

  # Helper function to generate a set of attributes for each system
  forAllSystems = func: (nixpkgs.lib.genAttrs allSystemNames func);
in
{
  # Add attribute sets into outputs, for debugging
  debugAttrs = {
    inherit
      nixosSystems
      darwinSystems
      allSystems
      allSystemNames
      ;
  };

  # NixOS Hosts
  inherit nixosConfigurations;

  # Colmena - remote deployment via SSH. The nix-community evaluator reads the
  # evaluated `colmenaHive` output built from the raw hive in the `let` block.
  colmenaHive = inputs.colmena.lib.makeHive rawColmenaHive;

  # macOS Hosts
  darwinConfigurations = lib.attrsets.mergeAttrsList (
    map (it: it.darwinConfigurations or { }) darwinSystemValues
  );

  # Home Manager configurations (standalone)
  homeConfigurations = lib.attrsets.mergeAttrsList (
    map (it: it.homeConfigurations or { }) allSystemValues
  );

  # Packages
  # Collect packages from per-arch outputs and also from the repo's pkgs directory.
  packages = forAllSystems (
    system:
    let
      # Import appropriate nixpkgs for the target system
      nixpkgsFor =
        if (lib.strings.hasInfix "darwin" system) then inputs.nixpkgs-darwin else inputs.nixpkgs;
      pkgs = import nixpkgsFor {
        inherit system;
        config.allowUnfree = true;
      };

      # Generated sources for pkgs/_sources
      sources = pkgs.callPackage ../pkgs/_sources/generated.nix { };

      # Load all packages defined under ./pkgs as a flat attrset
      repoPkgs = lib.fix (
        selfPkgs:
        mylib.callPackageFromDirectory {
          callPackage = pkgs.lib.callPackageWith (selfPkgs // pkgs // sources // (genSpecialArgs system));
          directory = ../pkgs;
        }
      );

      archPkgs = allSystems.${system}.packages or { };
    in
    archPkgs
    // lib.filterAttrs (_: lib.meta.availableOn pkgs.stdenv.hostPlatform) repoPkgs
    // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
      # Backport the recorder fix only for the stable Linux desktop package.
      celestia = (genSpecialArgs system).pkgs-stable.callPackage ../pkgs/celestia/lib.nix { };
    }
  );

  # Eval Tests for all NixOS & darwin systems. Each system's `evalTests` lists its
  # failures, so an empty attrset means that system passed.
  evalTests = lib.lists.all (it: it.evalTests == { }) allSystemValues;

  checks = forAllSystems (
    system:
    let
      pkgs = nixpkgs.legacyPackages.${system};
      evalResult = allSystems.${system}.evalTests;
      okDrv = pkgs.runCommand "eval-tests-${system}" { } ''
        echo ok > "$out"
      '';
      failDrv = pkgs.runCommand "eval-tests-${system}-failed" { } ''
        echo "Eval tests failed for ${system}" >&2
        echo '${builtins.toJSON evalResult}' >&2
        exit 1
      '';
    in
    {
      # Wrap eval-tests result as a derivation for flake checks
      eval-tests = if evalResult == { } then okDrv else failDrv;

      pre-commit-check = pre-commit-hooks.lib.${system}.run {
        src = mylib.relativeToRoot ".";
        hooks = {
          nixfmt = {
            enable = true;
            settings.width = 100;
          };
          # Source code spell checker
          typos = {
            enable = true;
            settings = {
              write = true; # Automatically fix typos
              # NOTE: git-hooks.nix currently generates a config file in the Nix store for the `typos`
              # hook, so `configPath` may not be used even when set. Read the repo config and pass the
              # parsed TOML as structured config to ensure project-specific words like `osu-lazer` stay
              # intact.
              config = builtins.fromTOML (builtins.readFile (mylib.relativeToRoot ".typos.toml"));
              exclude = "(^rime-data/|^home/base/tui/editors/emacs/doom/init\\.el$|^home/linux/gui/base/fcitx5/pinyin\\.conf$)";
            };
          };
          prettier = {
            enable = true;
            settings = {
              write = true; # Automatically format files
              configPath = ".prettierrc.yaml"; # relative to the flake root
            };
          };
          # deadnix.enable = true; # detect unused variable bindings in `*.nix`
          # statix.enable = true; # lints and suggestions for Nix code(auto suggestions)
        };
      };
    }
    // lib.optionalAttrs (system == "x86_64-linux") {
      eva-wlan-rescan = pkgs.runCommandLocal "eva-wlan-rescan-test" { } ''
        ${pkgs.python3}/bin/python ${../tests/eva-wlan-rescan.py} ${../hosts/eva/wlan-rescan.sh}
        touch "$out"
      '';
      # Test the shared firewall in disposable VMs, without real-host imports,
      # Home Manager or agenix identities. Linux eval tests remain cross-arch.
      security-exporters = import ../tests/security-exporters.nix {
        pkgs = nixpkgs.legacyPackages.${system};
        networking = myvars.networking;
      };
      # Load the audit rules in a VM: one rule that fails to load leaves
      # auditing off, which evaluation cannot catch.
      security-auditd = import ../tests/security-auditd.nix {
        pkgs = nixpkgs.legacyPackages.${system};
        inherit (inputs) agenix;
      };
      # A persisted /etc/ssh must receive the activation copy at boot, which
      # only happens when preservation prepares the mount in initrd.
      security-preservation-etc = import ../tests/security-preservation-etc.nix {
        pkgs = nixpkgs.legacyPackages.${system};
        inherit (inputs) preservation;
      };
    }
  );

  # Development Shells
  devShells = forAllSystems (
    system:
    let
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      default = pkgs.mkShell {
        packages = with pkgs; [
          # fix https://discourse.nixos.org/t/non-interactive-bash-errors-from-flake-nix-mkshell/33310
          bashInteractive
          # fix `cc` replaced by clang, which causes nvim-treesitter compilation error
          gcc
          # Nix-related
          nixfmt
          deadnix
          statix
          # spell checker
          typos
          # code formatter
          prettier
        ];
        name = "dots";
        inherit (self.checks.${system}.pre-commit-check) shellHook;
      };
    }
  );

  # Format the nix code in this flake
  formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt);
}

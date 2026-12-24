{
  fetchFromGitHub,
  godot,
  lib,
  openxr-loader,
  source-godot-master,
  ...
}:

let
  rev = source-godot-master.version;
  shortRev = builtins.substring 0 7 rev;

  # Godot needs XR_EXT_spatial_container, absent from nixpkgs' 1.1.62 loader.
  openxr-loader-main = openxr-loader.overrideAttrs (_old: {
    version = "unstable-2026-12-23";
    src = fetchFromGitHub {
      owner = "KhronosGroup";
      repo = "OpenXR-SDK-Source";
      rev = "b9f4d0e4df7a8e321a027d7bb703220794097b19";
      hash = "sha256-Gdp5+Kd9RyyiWC3gXJ5rP1n1fu5rgprzQR25AzgYHG8=";
    };
  });
in
godot.overrideAttrs (old: {
  version = "master-${shortRev}";
  src = source-godot-master.src;

  buildInputs = map (
    input: if (input.pname or "") == "openxr-loader" then openxr-loader-main else input
  ) (old.buildInputs or [ ]);

  postPatch = (old.postPatch or "") + ''
    rm -rf .git
    mkdir .git
    echo ${lib.escapeShellArg rev} > .git/HEAD
  '';

  meta = (old.meta or { }) // {
    description = "Godot Engine editor built from the official development branch";
    sourceProvenance = [ lib.sourceTypes.fromSource ];
  };
})

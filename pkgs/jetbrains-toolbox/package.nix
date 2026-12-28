{
  lib,
  stdenv,
  buildFHSEnv,
  fetchurl,
  fetchzip,
  jetbrains-toolbox,
}:
let
  version = "3.10.2.90612";
  base = "https://download.jetbrains.com/toolbox/jetbrains-toolbox-${version}";
in
if lib.versionAtLeast jetbrains-toolbox.version version then
  jetbrains-toolbox
else if stdenv.hostPlatform.isDarwin then
  jetbrains-toolbox.overrideAttrs {
    inherit version;
    src = fetchurl {
      url = "${base}-arm64.dmg";
      hash = "sha256-DXKn/0+xBV2n5E4PBUC48x/V4Gx6ltk6T5Gh+83czUM=";
    };
  }
else
  # The Linux FHS wrapper embeds src in both runScript and the desktop entry.
  # Override its inputs before construction rather than just its final attrs.
  jetbrains-toolbox.override {
    buildFHSEnv = args: buildFHSEnv (args // { inherit version; });
    fetchzip =
      _:
      fetchzip {
        url = "${base}${lib.optionalString stdenv.hostPlatform.isAarch64 "-arm64"}.tar.gz";
        hash =
          {
            x86_64-linux = "sha256-dBfE4k9XuiuNa7+drXvSehuU/svvffYV0qFyhWXNByM=";
            aarch64-linux = "sha256-K3CrBis2L1sf13966RB2WuGqlfp5svHXnAZeaNqyIAg=";
          }
          .${stdenv.hostPlatform.system};
      };
  }

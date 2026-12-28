{ lib, qq }:
let
  # Tencent removed the 3.2.35 downloads. Drop after nixpkgs-master
  # incorporates NixOS/nixpkgs#604027 or a newer Linux release.
  version = "3.2.36-2026-12-16";
  release = arch: hash: {
    inherit version;
    src = {
      url = "https://qqdl.gtimg.cn/qqfile/QQNTV2/9.9.38/release/1f13231a/QQ_3.2.36_261216_${arch}_01.deb";
      inherit hash;
    };
  };
in
if lib.versionAtLeast qq.version version then
  qq
else
  qq.overrideAttrs (old: {
    passthru = old.passthru // {
      sources = old.passthru.sources // {
        x86_64-linux = release "amd64" "sha256-aNp9YaB5j3nmV4j7jAdJfhgAlUw7cRDlEKV20hMS9Iw=";
        aarch64-linux = release "arm64" "sha256-1SOwClL7jMgc9AcAlD+lHdV7klwiEP2oDeXr36Nk0Wc=";
      };
    };
  })

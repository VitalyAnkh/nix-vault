{
  lib,
  stdenv,
  fetchzip,
  android-studio-tools,
}:
if !stdenv.hostPlatform.isDarwin then
  android-studio-tools
else
  android-studio-tools.overrideAttrs (
    old:
    let
      # Linux and macOS archives share build numbers; keep this on the newest
      # build in https://dl.google.com/android/repository/repository2-3.xml.
      # Since cmdline-tools 22.0 the macOS archives are per architecture (the
      # unsuffixed commandlinetools-mac name stops at 15641748).
      version = "17093898";
      arch =
        {
          aarch64 = "arm64";
          x86_64 = "x86_64";
        }
        .${stdenv.hostPlatform.parsed.cpu.name};
      hashes = {
        arm64 = "sha256-oefrLJuqS5s+Vm/STqeJRfp5VU/Zox9qxWhY2hKLaPw=";
        x86_64 = "sha256-B44t+kTF774OFG+6W9aF8NgN4uiBCtZoov34lBOxgMM=";
      };
    in
    {
      inherit version;
      # The macOS archive carries Google's signed Darwin JNI libraries and, since
      # cmdline-tools 23.0, the native `android` CLI that sdkmanager forwards to.
      # Its scripts already have the Mac heading.
      src = fetchzip {
        name = "source";
        url = "https://dl.google.com/android/repository/commandlinetools-mac_${arch}-${version}_latest.zip";
        hash = hashes.${arch};
      };

      meta = old.meta // {
        sourceProvenance = with lib.sourceTypes; [
          binaryBytecode
          binaryNativeCode
        ];
      };
    }
  )

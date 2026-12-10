{ celestia, fetchurl }:
let
  recorderFix = fetchurl {
    url = "https://github.com/CelestiaProject/Celestia/commit/c2152be2385429660a2c02351110a8af08db6df8.patch";
    hash = "sha256-UcSUvH5Bz564tlb1o/uH5/0suKpks6BsQqCzoFklVK0=";
  };
in
celestia.overrideAttrs (old: {
  # Run after nixpkgs patches. Backport only for recorders still relying
  # exclusively on the removed AVCodec field; unexpected patch drift fails.
  postPatch = (old.postPatch or "") + ''
    recorder=src/celestia/ffmpegcapture.cpp
    if test -f "$recorder" && grep -q -- '->pix_fmts' "$recorder" &&
       ! grep -q 'avcodec_get_supported_config' "$recorder"; then
      patch --batch --forward -p1 < ${recorderFix}
    fi
  '';
})

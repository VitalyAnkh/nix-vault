{
  stdenv,
  appimageTools,
  bash,
  code-cursor,
  source-cursor-aarch64-linux,
  source-cursor-x86_64-linux,
}:
let
  sources = {
    aarch64-linux = source-cursor-aarch64-linux;
    x86_64-linux = source-cursor-x86_64-linux;
  };
  source = sources.${stdenv.hostPlatform.system};
  # nvfetcher tracks the whole CDN path, including the release ID.
  version = builtins.head (builtins.match "Cursor-([0-9.]+)-.*" (baseNameOf source.version));
  src = appimageTools.extract {
    pname = "cursor";
    inherit version;
    inherit (source) src;
  };
in
code-cursor.overrideAttrs (old: {
  inherit version src;
  sourceRoot = "cursor-${version}-extracted/usr/share/cursor";

  # Cursor ships unpacked Node modules and its own ripgrep; the generic
  # VS Code postPatch expects a populated node_modules.asar and @vscode/rg.
  postPatch = ''
    jq 'del(.updateUrl, .backupUpdateUrl)' resources/app/product.json > product.json
    mv product.json resources/app/product.json
    substituteInPlace resources/app/node_modules/@vscode/sudo-prompt/index.js \
      --replace-fail "/usr/bin/pkexec" "/run/wrappers/bin/pkexec" \
      --replace-fail "/bin/bash" "${bash}/bin/bash"
  '';

  preFixup = (old.preFixup or "") + ''
    sed -i -e '/^MimeType=application\/x-cursor-workspace;$/d' \
      -e 's|^MimeType=|MimeType=application/x-cursor-workspace;|' \
      "$out/share/applications/cursor.desktop"
  '';

  passthru = removeAttrs (old.passthru or { }) [
    "updateScript"
    "fhs"
    "fhsWithPackages"
    "vscodeVersion"
  ];
  meta = old.meta // {
    platforms = builtins.attrNames sources;
    description = "Cursor editor from the official stable Linux AppImage";
  };
})

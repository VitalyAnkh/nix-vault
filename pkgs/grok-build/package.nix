{
  stdenv,
  appimageTools,
  bash,
  code-cursor,
  hostname-debian,
  source-grok-build-aarch64-linux,
  source-grok-build-x86_64-linux,
}:
let
  sources = {
    aarch64-linux = source-grok-build-aarch64-linux;
    x86_64-linux = source-grok-build-x86_64-linux;
  };
  source = sources.${stdenv.hostPlatform.system};
  # nvfetcher tracks the whole CDN path, including the release ID.
  version = builtins.head (builtins.match "Cursor-([0-9.]+)-.*" (baseNameOf source.version));
  src = appimageTools.extract {
    pname = "grok-build";
    inherit version;
    inherit (source) src;
  };
in
code-cursor.overrideAttrs (old: {
  pname = "grok-build";
  executableName = "grok-build";
  longName = "Grok Build";
  shortName = "grok-build";
  libraryName = "grok-build";
  iconName = "grok-build";
  inherit version src;
  sourceRoot = "grok-build-${version}-extracted/usr/share/cursor";

  # Grok Build ships unpacked Node modules and its own ripgrep; the generic
  # VS Code postPatch expects a populated node_modules.asar and @vscode/rg.
  postPatch = ''
    jq 'del(.updateUrl, .backupUpdateUrl)
      | .nameShort = "Grok Build"
      | .nameLong = "Grok Build"
      | .applicationName = "grok-build"
      | .userDataFolderName = "Grok Build"
      | .electronAppName = "Grok Build"
      | .crashReporterProductName = "Grok Build"
      | .dataFolderName = ".grok"
      | .linuxIconName = "grok-build"
      | .urlProtocol = "grok-build"' resources/app/product.json > product.json
    mv product.json resources/app/product.json
    # Electron reads this manifest before the editor chooses its profile.
    jq '.name = "grok-build" | .productName = "Grok Build" | .desktopName = "grok-build.desktop"' \
      resources/app/package.json > package.json
    mv package.json resources/app/package.json

    # The GTK wrapper links to bin/cursor, the editor calls bin/grok-build.
    # Both must launch the installed CLI without the vendor's agent installer.
    cat > bin/grok-build <<EOF
    #!${bash}/bin/bash
    set -eu
    unset NODE_OPTIONS NODE_REPL_EXTERNAL_MODULE
    export ELECTRON_RUN_AS_NODE=1
    exec "$out/lib/cursor/cursor" "$out/lib/cursor/resources/app/out/cli.js" "\$@"
    EOF
    chmod +x bin/grok-build
    ln -sf grok-build bin/cursor
    substituteInPlace resources/app/node_modules/@vscode/sudo-prompt/index.js \
      --replace-fail "/usr/bin/pkexec" "/run/wrappers/bin/pkexec" \
      --replace-fail "/bin/bash" "${bash}/bin/bash"
  '';

  preFixup = (old.preFixup or "") + ''
    sed -i -e '/^MimeType=application\/x-cursor-workspace;$/d' \
      -e 's|^MimeType=|MimeType=application/x-grok-build-workspace;|' \
      "$out/share/applications/cursor.desktop"
  '';

  # code-cursor expands its output paths before overrideAttrs is applied.
  # Rename those paths here so the installed interface contains only Grok Build
  # names, while leaving the vendor's internal resource layout untouched.
  postFixup = (old.postFixup or "") + ''
    mv "$out/bin/cursor" "$out/bin/grok-build"
    mv "$out/bin/.cursor-wrapped" "$out/bin/.grok-build-wrapped"
    substituteInPlace "$out/bin/grok-build" \
      --replace-fail "$out/bin/.cursor-wrapped" "$out/bin/.grok-build-wrapped"
    for file in "$out/share/applications/cursor.desktop" "$out/share/applications/cursor-url-handler.desktop"; do
      if [ -e "$file" ]; then
        new_file="''${file/cursor/grok-build}"
        mv "$file" "$new_file"
        substituteInPlace "$new_file" \
          --replace-warn 'Name=Cursor' 'Name=Grok Build' \
          --replace-warn 'Icon=cursor' 'Icon=grok-build' \
          --replace-warn 'StartupWMClass=cursor' 'StartupWMClass=grok-build' \
          --replace-warn 'Exec=cursor ' 'Exec=grok-build ' \
          --replace-warn 'x-scheme-handler/cursor' 'x-scheme-handler/grok-build' \
          --replace-warn 'application/x-cursor-workspace' 'application/x-grok-build-workspace'
      fi
    done
    for file in "$out/share/pixmaps/cursor.png" "$out/share/icons/hicolor"/*/apps/cursor.png; do
      if [ -e "$file" ]; then
        mv "$file" "''${file/cursor/grok-build}"
      fi
    done
    if [ -e "$out/share/mime/packages/cursor-workspace.xml" ]; then
      mv "$out/share/mime/packages/cursor-workspace.xml" "$out/share/mime/packages/grok-build-workspace.xml"
      substituteInPlace "$out/share/mime/packages/grok-build-workspace.xml" \
        --replace-fail 'x-cursor-workspace' 'x-grok-build-workspace'
    fi
  '';

  doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  nativeInstallCheckInputs = (old.nativeInstallCheckInputs or [ ]) ++ [ hostname-debian ];
  installCheckPhase = ''
    runHook preInstallCheck
    export HOME="$TMPDIR/grok-home"
    export XDG_CONFIG_HOME="$HOME/.config"
    mkdir -p "$XDG_CONFIG_HOME"
    test "$out/bin/.grok-build-wrapped" -ef "$out/lib/cursor/bin/grok-build"
    "$out/bin/grok-build" --version | grep -Fx "${version}"
    "$out/bin/grok-build" --list-extensions
    test -d "$XDG_CONFIG_HOME/Grok Build"
    test -d "$HOME/.grok/extensions"
    test ! -e "$XDG_CONFIG_HOME/Cursor"
    runHook postInstallCheck
  '';

  passthru = removeAttrs (old.passthru or { }) [
    "updateScript"
    "fhs"
    "fhsWithPackages"
    "vscodeVersion"
  ];
  meta = old.meta // {
    platforms = builtins.attrNames sources;
    description = "Grok Build editor from the official stable Linux AppImage";
    homepage = "https://grok.com/product/build";
    mainProgram = "grok-build";
  };
})

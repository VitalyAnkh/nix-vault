{
  emacs31,
  emacs31-pgtk,
  lib,
  stdenv,
  ccacheStdenv,
  source-emacs-master-igc,
  ...
}:
let
  source-emacs = source-emacs-master-igc;
  isDarwin = stdenv.hostPlatform.isDarwin;
  baseEmacs = if isDarwin then emacs31 else emacs31-pgtk;
  # Of nixpkgs' Emacs patches only native-comp is applied: it adds the store paths of
  # libgccjit, binutils and (on Darwin) the SDK to native-comp-driver-options,
  # without which native compilation fails.
  # The IGC source already has the fixes nixpkgs backports to Emacs 31 as
  # patches: the CVE fixes (master abc802ee and 044b0203) and, checked at igc3
  # 0673a078, the .dir-locals.el code-execution fix (bug#82213) with its
  # regression fix (emacs-31 205ae0b0 and 5bf385da). Nothing here uses the
  # Nixpkgs-only early-default library. A patch nixpkgs adds later stops the
  # evaluation until it is listed here.
  appliedPatches = [
    "native-comp-driver-options-30.patch"
  ];
  skippedPatches = [
    "CVE-2024-53920.patch"
    "CVE-2026-108976.patch"
    "fix-arbitrary-code-execution-in-dot-dir-locals-dot-el-handling.patch"
    "fix-regression-after--fix-arbitrary-code-execution-in-dot-dir-locals-dot-el-handling.patch"
    "load-the-early-default-library-after-early-init.el.patch"
  ];
  patchName = patch: patch.name or (baseNameOf (toString patch));
in
# Keep the historical package attribute for Home Manager and emacs-lsp-booster.
(baseEmacs.override (
  {
    #stdenv = ccacheStdenv;
    srcRepo = true;
    withPgtk = !isDarwin;
    # toolkit = "lucid";
    # withCairo = false;
  }
  // lib.optionalAttrs isDarwin {
    # Spell out the NS feature set instead of relying on nixpkgs' Darwin defaults.
    withNS = true;
    withGTK3 = false;
    withGlibNetworking = false;
    withX = false;
    withNativeCompilation = true;
    withTreeSitter = true;
    withSQLite3 = true;
  }
)).overrideAttrs
  (old: rec {
    pname = if isDarwin then "emacs-master-ns-with-igc" else "emacs-master-pgtk-with-igc";
    # Match AC_INIT in the pinned IGC configure.ac, not the base nixpkgs recipe;
    # postPatch below fails the build when a pin bump changes it.
    version = "32.0.50";
    # Prefer nvfetcher git `date` when present; webpage-based pins only have `version` (commit).
    name = "${pname}-${
      if source-emacs ? date then
        builtins.concatStringsSep "" (lib.splitString "-" source-emacs.date)
      else
        builtins.substring 0 8 source-emacs.version
    }";
    inherit (source-emacs) src;
    patches =
      let
        unknown = lib.subtractLists (appliedPatches ++ skippedPatches) (map patchName old.patches);
      in
      assert lib.assertMsg (
        unknown == [ ]
      ) "emacs: decide whether the IGC source needs nixpkgs' new patches: ${toString unknown}";
      builtins.filter (patch: builtins.elem (patchName patch) appliedPatches) old.patches;
    postPatch =
      old.postPatch
      + ''
        grep -qF 'AC_INIT([GNU Emacs], [${version}],' configure.ac || {
          echo "emacs: version ${version} does not match AC_INIT in configure.ac:" >&2
          grep -F 'AC_INIT(' configure.ac >&2
          exit 1
        }
      ''
      # igc3 86cbce1f made the root label mandatory but missed both GUI
      # event queues. Check both ports on every build until upstream fixes them.
      + ''
        substituteInPlace src/pgtkterm.c \
          --replace-fail 'igc_realloc_ambig (evq->q, sizeof *evq->q * evq->cap)' \
                         'igc_realloc_ambig (evq->q, sizeof *evq->q * evq->cap, "buffered_input_event")'
        substituteInPlace src/nsterm.m \
          --replace-fail 'igc_realloc_ambig (hold_event_q.q, nbytes)' \
                         'igc_realloc_ambig (hold_event_q.q, nbytes, "hold_event_q")'
      ''
      # Upstream bug since master feab5fe2 (also in igc3): without xcode-select
      # on exec-path, as in the build sandbox, ffap--darwin-bypass-xcode-p calls
      # zerop on nil, so loading ffap fails and the org manual export aborts the
      # build. The function returns nil at once off Darwin. --replace-fail stops
      # the build once upstream changes the line; drop this then.
      + lib.optionalString isDarwin ''
        substituteInPlace lisp/ffap.el \
          --replace-fail '(not (zerop (ignore-errors' '(not (eql 0 (ignore-errors'
      '';
    # IGC builds the MPS copy bundled in its source tree (mps/); no system libmps is linked.
    configureFlags =
      old.configureFlags
      ++ [ "--with-mps=yes" ]
      ++ lib.optionals isDarwin [
        # Spell out the NS build. Without --without-x, configure's X probe can find
        # XQuartz through /usr/X11 on an unsandboxed builder.
        "--without-pgtk"
        "--without-x"
        "--disable-checking"
      ];
    meta = old.meta // {
      changelog = "https://github.com/emacs-mirror/emacs/blob/${source-emacs.version}/etc/NEWS";
    };
  })

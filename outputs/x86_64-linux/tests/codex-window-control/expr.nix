{
  lib,
  myvars,
  outputs,
  ...
}:
let
  check =
    name:
    let
      hm = outputs.nixosConfigurations.${name}.config.home-manager.users.${myvars.username};
      service = hm.systemd.user.services.codex-window-control or { };
    in
    {
      installsExtension = hm.home.activation ? installCodexWindowControlExtension;
      enablesBeforeLogin = hm.home.activation ? enableCodexWindowControlExtension;
      wantedBy = service.Install.WantedBy or [ ];
      after = service.Unit.After or [ ];
      timeout = service.Service.TimeoutStartSec or null;
      enablesExtension =
        lib.any (lib.hasSuffix "/gnome-extensions enable codex-window-control@openai.com")
          (service.Service.ExecStart or [ ]);
    };
in
lib.genAttrs [ "eva" "muon" ] check

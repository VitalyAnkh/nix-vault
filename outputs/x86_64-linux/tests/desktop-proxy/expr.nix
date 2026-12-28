{
  lib,
  myvars,
  outputs,
  ...
}:
let
  check =
    host:
    let
      cfg = outputs.nixosConfigurations.${host}.config;
      hm = cfg.home-manager.users.${myvars.username};
      active = cfg.vr.proxy.backend == "clash-verge";
      pkg = cfg.vr.proxy.clashVerge.package;
      desktop = "${pkg}/share/applications/clash-verge.desktop";
      service = cfg.systemd.services.clash-verge.serviceConfig.ExecStart or null;
      wrapper = cfg.security.wrappers.clash-verge or null;
    in
    builtins.elem desktop hm.xdg.autostart.entries == active
    && (service == (if active then "${pkg}/bin/clash-verge-service" else null))
    && (
      if active then
        wrapper.source == lib.getExe pkg && lib.hasInfix "cap_net_admin" wrapper.capabilities
      else
        wrapper == null
    );
in
lib.genAttrs [ "eva" "muon" ] check

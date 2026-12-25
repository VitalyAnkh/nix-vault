{ outputs, ... }:
let
  check =
    host:
    let
      cfg = outputs.nixosConfigurations.${host}.config;
      rules = cfg.systemd.tmpfiles.settings.preservation;
      users = builtins.attrNames cfg.preservation.preserveAt."/persistent".users;
      saved =
        user: file:
        let
          path = "${cfg.users.users.${user}.home}/.config/${file}";
          target = "/persistent${path}";
        in
        (rules.${path}.L.argument or null) == target
        && (rules.${target}.f.user or null) == user
        && (rules.${target}.f.mode or null) == "0600";
    in
    users != [ ] && builtins.all (user: saved user "okularrc" && saved user "okularpartrc") users;
in
{
  eva = check "eva";
  muon = check "muon";
}

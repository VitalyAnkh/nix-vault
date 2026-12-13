let
  host = {
    installsExtension = true;
    enablesBeforeLogin = false;
    wantedBy = [ "gnome-session.target" ];
    after = [ "gnome-session.target" ];
    timeout = "5s";
    enablesExtension = true;
  };
in
{
  eva = host;
  muon = host;
}

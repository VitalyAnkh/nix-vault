{ pkgs, ... }:
{
  # Default profiles inherit these flags (zero wake triggers).
  networking.networkmanager.settings = {
    "connection-eva-wlan" = {
      match-device = "interface-name:wlp14s0";
      "wifi.wake-on-wlan" = 0;
    };
    "connection-eva-lan" = {
      match-device = "interface-name:enp15s0";
      "ethernet.wake-on-lan" = 0;
    };
  };

  systemd.services.eva-wlan-rescan = {
    description = "Check EVA's onboard WLAN port and retry missing PCI enumeration";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.bash}/bin/bash ${./wlan-rescan.sh} /sys/class/pci_bus/0000:0e";
      RuntimeDirectory = "eva-wlan-rescan";
      RuntimeDirectoryMode = "0700";
      RuntimeDirectoryPreserve = "yes";
    };
  };

  systemd.timers.eva-wlan-rescan = {
    description = "Watch for loss of EVA's onboard PCI WLAN adapter";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "15s";
      OnUnitInactiveSec = "1min";
      AccuracySec = "5s";
    };
  };
}

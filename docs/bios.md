# BIOS Settings

Manual firmware settings are not managed by Nix. Record values that affect power use, remote wake,
and boot behavior here so they survive BIOS updates and hardware swaps. The related Wake-on-LAN
workflow and verification commands are in [Wake-on-LAN](./wake-on-lan.md).

Enter firmware setup with `Del` unless a host section says otherwise.

## EVA (X870E AORUS PRO ICE)

On 2026-12-09, four boots lacked the WCN7850 PCI endpoint even though its downstream bridge and USB
Bluetooth function were present. Two power-off requests were followed by a new boot about half a
minute later; the logs do not identify a wake source. The following are settings to check in Setup,
not values read from the firmware:

- Enable **ErP** for S5 (soft off), if offered. This can disable USB charging and remote wake while
  off. Disable **Fast Boot** to test full POST.
- Set **AC BACK / Restore after AC loss** to **Stay Off**. Disable RTC alarm and network/PCIe
  power-on from S5 if enabled and not needed.
- After saving, do a normal power-off with AC connected. Leave the system untouched for two minutes;
  power it up manually and check `lspci -nn -d 17cb:1107`. Repeat across warm restarts and
  power-offs. If the adapter is missing, check `journalctl -b -u eva-wlan-rescan.service`.
- If it still requires removing AC, check the PCB revision printed on the board before choosing a
  Gigabyte BIOS. Firmware F13a was observed; the board revision reported by DMI was only `x.x`.

EVA checks the PCI endpoint about once a minute, including after boot. If it stays missing for a
full check interval and the identified bridge is empty, EVA rescans only that bus. It tries at most
twice per disappearance. Seeing the adapter again rearms recovery; rebooting clears the counter. A
different bridge or a populated port is left alone, and the journal records why. A Wi-Fi disconnect
while the PCI device is still present does not trigger a rescan.

## `12kingdoms` mini PCs

Last reviewed: 2026-11-02.

Hosts: `shoryu` (MoreFine S500+), `shushou` (MinisForum UM560), `youko` (Beelink GTR5).

### Common settings

- `Advanced > CPU Configuration > PPC Adjustment (P-State)` = `PState 2` (full-range adjustment
  mode).
- `Advanced > AMD CBS > FCH Common Options > AC Power Loss Options`:
  - `AC Power Loss` = `Always On`
  - `SATA Controller` = `Disabled`
- Disable unused onboard devices where the firmware exposes them (for example `HDD` and WLAN
  options); none are in use on these hosts. `youko`'s two 4TB HDDs are behind a USB JMicron JMS567
  enclosure, so disabling the motherboard SATA controller does not affect them.

### Wake-on-LAN

The firmware path differs by model:

| Host      | Model            | Setting                                |
| --------- | ---------------- | -------------------------------------- |
| `shoryu`  | MoreFine S500+   | `Advanced > Network Stack` = `Enabled` |
| `shushou` | MinisForum UM560 | `Advanced > Resume on LAN` = `Enabled` |
| `youko`   | Beelink GTR5     | `Advanced > Network Stack` = `Enabled` |

The firmware side only exposes the wake path. NixOS arming and verification are documented in
[Wake-on-LAN](./wake-on-lan.md#nixos-configuration).

## `aquamarine`

Board: Colorful CVN Z890 ARK FROZEN V20 (BIOS 1013). Settings changed on 2026-11-01.

| Page             | Setting                  | Value                                          |
| ---------------- | ------------------------ | ---------------------------------------------- |
| Home             | Performance mode         | Power-saving mode                              |
| Home             | Cooler                   | Intel default settings (lowers PL1/PL2 limits) |
| Home             | HD audio                 | Disabled                                       |
| Advanced > Power | RGB lighting             | Disabled                                       |
| Advanced > Power | Restore on AC power loss | Power on                                       |
| OC > Frequency   | Intel 200S Boost         | Disabled                                       |
| OC > Frequency   | Intel Default Settings   | Enabled                                        |

Wake-on-LAN is also required for the idle-suspend path:

- `Advanced > Power Setting > Wake By Lan` = `Enabled`.
- EUP must not cut standby power to the NIC.
- NixOS arms the RTL8125BG through `systemd.network.links`; see
  [Wake-on-LAN](./wake-on-lan.md#verify).

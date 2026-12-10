#!/usr/bin/env bash
set -euo pipefail

bus=${1:?expected the PCI bus directory}
port=$bus/device
slot=$port/0000:0e:00.0
state=${RUNTIME_DIRECTORY:?expected a private systemd runtime directory}

matches() { [[ -r $1 ]] && [[ $(< "$1") == "$2" ]]; }
wlan_present() { matches "$slot/vendor" 0x17cb && matches "$slot/device" 0x1107; }
rearm() {
  if [[ -e $state/attempts || -e $state/skipped ]]; then
    rm -f -- "$state/attempts" "$state/skipped"
    echo "WCN7850 present; recovery rearmed"
  fi
}
skip() {
  if ! matches "$state/skipped" "$1"; then
    printf '%s\n' "$1" > "$state/skipped"
    echo "Skipping WLAN rescan: $1" >&2
  fi
  exit 0
}

if wlan_present; then
  rearm
  exit 0
fi

# Never write to a different bridge or to a populated port, even on the second try.
shopt -s nullglob
functions=("$port"/0000:0e:*)
if ! matches "$port/firmware_node/path" '\_SB_.PCI0.GPP7.UP00.DP40.UP00.DP10'; then
  skip "expected ACPI bridge missing or changed"
elif ! matches "$port/vendor" 0x1022 || ! matches "$port/device" 0x43f5; then
  skip "unexpected PCI bridge ID"
elif (( ${#functions[@]} )); then
  skip "another PCI function occupies the WLAN port"
elif [[ ! -e $bus/rescan || ! -w $bus/rescan ]]; then
  skip "PCI bus rescan control unavailable"
fi

if [[ -e $state/skipped ]]; then rm -- "$state/skipped"; fi
if [[ ! -e $state/attempts ]]; then
  echo 0 > "$state/attempts"
  echo "WCN7850 missing; allowing one check interval for normal enumeration"
  exit 0
fi
case $(< "$state/attempts") in
  0) attempt=1 ;;
  1) attempt=2 ;;
  2) exit 0 ;;
  *) echo "Invalid WLAN recovery state; refusing rescan" >&2; exit 1 ;;
esac
# Count before writing: even a kernel error must not cause unbounded rescans.
echo "$attempt" > "$state/attempts"
echo "WCN7850 missing; rescanning PCI bus 0000:0e (attempt $attempt/2)"
if ! echo 1 > "$bus/rescan"; then
  echo "Kernel rejected WLAN rescan $attempt/2" >&2
fi
if wlan_present; then
  rearm
elif [[ $attempt == 2 ]]; then
  echo "WCN7850 still absent; no more rescans until it reappears or EVA reboots (see docs/bios.md)" >&2
fi

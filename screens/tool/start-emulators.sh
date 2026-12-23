#!/bin/bash
# Start the local test phones with explicit DNS when host DNS forwarding stalls.
set -eu
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
adb="$sdk/platform-tools/adb"
dns="${EMULATOR_DNS:-8.8.8.8,1.1.1.1}"
if [ "$#" -eq 0 ]; then set -- Pixel_8 Pixel_8_2; fi
for name in "$@"; do
  if ! "$sdk/emulator/emulator" -list-avds | grep -Fxq -- "$name"; then
    echo "Unknown emulator $name" >&2
    exit 1
  fi
  running=false
  for device in $("$adb" devices | awk '/^emulator-/ {print $1}'); do
    current=$("$adb" -s "$device" emu avd name | tr -d '\r' | head -1)
    if [ "$current" = "$name" ]; then running=true; break; fi
  done
  if "$running"; then
    echo "$name already running. Close it first to change DNS."
    continue
  fi
  options=()
  if [ "$name" = Pixel_8 ]; then options=(-gpu software); fi
  "$sdk/emulator/emulator" -avd "$name" -no-snapshot-load -dns-server "$dns" ${options[@]+"${options[@]}"} &
done
wait

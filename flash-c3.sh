#!/usr/bin/env bash
# Flash dchristl/esp32_nat_router_extended onto an ESP32-C3 board.
# Usage: ./flash-c3.sh [PORT]   (PORT auto-detected if omitted)
#
# ⚠️  AFTER FLASHING: power the board from a USB wall brick or power bank,
#     NOT from your computer. The v7.1.x/v7.2.x firmware uses GPIO18 as its
#     reset-button pin, but GPIO18 is the ESP32-C3's USB D- line. When a USB
#     host is attached, the firmware reads it as "reset held," wipes NVS and
#     reboots in a loop — the Wi-Fi AP never comes up. See dchristl issue #131.
#     Once booted on power-only, connect to SSID "ESP32_NAT_Router" (open) and
#     visit http://192.168.4.1 to configure.

set -euo pipefail

RELEASE_TAG="v7.2.0"
CHIP="esp32c3"
MODE="full"                                   # writes at 0x0, wipes config
BAUD="460800"

ZIP_NAME="${CHIP}nat_extended_${MODE}_${RELEASE_TAG}.zip"
RELEASE_URL="https://github.com/dchristl/esp32_nat_router_extended/releases/download/${RELEASE_TAG}/${ZIP_NAME}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VENV="$ROOT/.venv"
WORK="$ROOT/firmware/${CHIP}-$RELEASE_TAG"

PY="$VENV/bin/python"
if ! "$PY" -m esptool version >/dev/null 2>&1; then
  echo "==> Setting up esptool in .venv"
  python3 -m venv "$VENV"
  "$PY" -m pip install --quiet --upgrade pip
  "$PY" -m pip install --quiet esptool
fi

mkdir -p "$WORK"
ZIP_PATH="$WORK/$ZIP_NAME"
if [ ! -f "$ZIP_PATH" ]; then
  echo "==> Downloading $ZIP_NAME"
  curl -L -f --progress-bar -o "$ZIP_PATH" "$RELEASE_URL"
fi

BIN_FILE=$(find "$WORK" -maxdepth 1 -name "*full*.bin" -print -quit)
if [ -z "$BIN_FILE" ]; then
  echo "==> Extracting"
  unzip -o "$ZIP_PATH" -d "$WORK" >/dev/null
  BIN_FILE=$(find "$WORK" -maxdepth 1 -name "*full*.bin" -print -quit)
fi
[ -n "$BIN_FILE" ] || { echo "ERROR: no *full*.bin found in $WORK" >&2; exit 1; }
echo "==> Firmware: $(basename "$BIN_FILE")"

PORT="${1:-}"
if [ -z "$PORT" ]; then
  CANDIDATES=$(ls /dev/cu.usbserial-* /dev/cu.SLAB_USBtoUART /dev/cu.wchusbserial* /dev/cu.usbmodem* 2>/dev/null || true)
  COUNT=$(printf '%s\n' $CANDIDATES | sed '/^$/d' | wc -l | tr -d ' ')
  if [ "$COUNT" -eq 0 ]; then
    echo "ERROR: no ESP32-looking serial port found." >&2
    ls /dev/cu.* >&2 2>/dev/null || true
    exit 1
  elif [ "$COUNT" -eq 1 ]; then
    PORT=$(printf '%s\n' $CANDIDATES | sed '/^$/d')
  else
    echo "Multiple candidate ports — pass one explicitly:" >&2
    printf '  %s\n' $CANDIDATES >&2
    exit 1
  fi
fi
echo "==> Port: $PORT"

echo "==> Flashing $CHIP at 0x0 (full install — wipes existing config)"
"$PY" -m esptool --chip "$CHIP" --port "$PORT" --baud "$BAUD" \
  --connect-attempts 10 write-flash 0x0 "$BIN_FILE"
echo "==> Done. Reset the board; SSID 'ESP32_NAT_Router' should appear."

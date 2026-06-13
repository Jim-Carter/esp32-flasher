#!/usr/bin/env bash
# Flash ESPHome Bluetooth Proxy firmware onto a classic ESP32 board.
# After flashing, reset the board: it boots a captive-portal Wi-Fi AP named
# "Bluetooth Proxy ..." — connect your phone to it, enter your real Wi-Fi
# credentials, and Home Assistant will auto-discover it.
# Usage: ./flash-bt-proxy.sh [PORT]   (PORT auto-detected if omitted)

set -euo pipefail

ESPHOME_VERSION="26.4.0"
CHIP="esp32"
BAUD="460800"

BIN_NAME="esp32-bluetooth-proxy-${CHIP}.factory.bin"
RELEASE_URL="https://github.com/esphome/bluetooth-proxies/releases/download/${ESPHOME_VERSION}/${BIN_NAME}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VENV="$ROOT/.venv"
WORK="$ROOT/firmware/bt-proxy-$ESPHOME_VERSION"

# 1. esptool in the shared local venv (idempotent)
PY="$VENV/bin/python"
if ! "$PY" -m esptool version >/dev/null 2>&1; then
  echo "==> Setting up esptool in .venv"
  python3 -m venv "$VENV"
  "$PY" -m pip install --quiet --upgrade pip
  "$PY" -m pip install --quiet esptool
fi

# 2. Download factory image (idempotent)
mkdir -p "$WORK"
BIN_PATH="$WORK/$BIN_NAME"
if [ ! -f "$BIN_PATH" ]; then
  echo "==> Downloading $BIN_NAME"
  curl -L -f --progress-bar -o "$BIN_PATH" "$RELEASE_URL"
fi
echo "==> Firmware: $(basename "$BIN_PATH")"

# 3. Resolve serial port
PORT="${1:-}"
if [ -z "$PORT" ]; then
  CANDIDATES=$(ls /dev/cu.usbserial-* /dev/cu.SLAB_USBtoUART /dev/cu.wchusbserial* /dev/cu.usbmodem* 2>/dev/null || true)
  COUNT=$(printf '%s\n' $CANDIDATES | sed '/^$/d' | wc -l | tr -d ' ')
  if [ "$COUNT" -eq 0 ]; then
    echo "ERROR: no ESP32-looking serial port found." >&2
    echo "Plug in the board over USB, then re-run. Visible ports:" >&2
    ls /dev/cu.* >&2 2>/dev/null || true
    exit 1
  elif [ "$COUNT" -eq 1 ]; then
    PORT=$(printf '%s\n' $CANDIDATES | sed '/^$/d')
  else
    echo "Multiple candidate ports — pass one explicitly:" >&2
    printf '  %s\n' $CANDIDATES >&2
    echo "Then: ./flash-bt-proxy.sh /dev/cu.usbserial-XXXX" >&2
    exit 1
  fi
fi
echo "==> Port: $PORT"

# 4. Flash. Default reset: esptool drives DTR/RTS to enter download mode.
# If auto-reset ever fails, fall back to: hold FLASH button while running script.
ESPTOOL_FLAGS=(--chip "$CHIP" --port "$PORT" --baud "$BAUD" --connect-attempts 10)

echo "==> Flashing $CHIP at 0x0"
"$PY" -m esptool "${ESPTOOL_FLAGS[@]}" write-flash 0x0 "$BIN_PATH"

echo
echo "==> Done. Reset the board, then:"
echo "    1. On your phone/laptop, join Wi-Fi SSID 'Bluetooth Proxy ...'"
echo "    2. Enter your real Wi-Fi credentials in the captive portal"
echo "    3. Home Assistant will auto-discover the proxy on your network"

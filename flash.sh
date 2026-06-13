#!/usr/bin/env bash
# Flash dchristl/esp32_nat_router_extended onto a classic ESP32 board.
# Usage: ./flash.sh [PORT]   (PORT auto-detected if omitted)

set -euo pipefail

RELEASE_TAG="v7.2.0"
CHIP="esp32"                                  # classic ESP32
MODE="full"                                   # writes at 0x0, wipes config
BAUD="460800"

ZIP_NAME="${CHIP}nat_extended_${MODE}_${RELEASE_TAG}.zip"
RELEASE_URL="https://github.com/dchristl/esp32_nat_router_extended/releases/download/${RELEASE_TAG}/${ZIP_NAME}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VENV="$ROOT/.venv"
WORK="$ROOT/firmware/$RELEASE_TAG"

# 1. esptool in a local venv (idempotent).
# We invoke it as `python -m esptool` so spaces in the project path don't
# break shebangs in the venv's bin/ wrapper scripts (a macOS kernel quirk).
PY="$VENV/bin/python"
if ! "$PY" -m esptool version >/dev/null 2>&1; then
  echo "==> Setting up esptool in .venv"
  python3 -m venv "$VENV"
  "$PY" -m pip install --quiet --upgrade pip
  "$PY" -m pip install --quiet esptool
fi

# 2. Download + unzip release (idempotent)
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

# 3. Resolve serial port
PORT="${1:-}"
if [ -z "$PORT" ]; then
  # Common ESP32 USB-UART chip device names on macOS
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
    echo "Then: ./flash.sh /dev/cu.usbserial-XXXX" >&2
    exit 1
  fi
fi
echo "==> Port: $PORT"

# 4. Flash
echo "==> Flashing $CHIP at 0x0 (full install — wipes existing config)"
"$PY" -m esptool --chip "$CHIP" --port "$PORT" --baud "$BAUD" write-flash 0x0 "$BIN_FILE"
echo "==> Done. Reset the board; SSID 'ESP32_NAT_Router' should appear."

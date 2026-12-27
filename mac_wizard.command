#!/bin/bash
# DS 7 Crossback (NAC Wave 4) — macOS Visual Setup Wizard v2.0 by ONEY
# Double-click to open the 4-step visual wizard in your default browser.
cd "$(dirname "$0")"

if ! command -v python3 >/dev/null 2>&1; then
    echo "[ERROR] python3 not found. Install it via 'xcode-select --install' or use mac_install.command."
    read -r -p "Press Enter to close..."
    exit 1
fi

# caffeinate: keeps the Mac awake during backup and installation
exec caffeinate -i python3 "$PWD/wizard/mac_wizard.py"

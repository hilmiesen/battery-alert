#!/bin/bash
# Derler, /Applications'a kurar ve çalıştırır.
set -euo pipefail
cd "$(dirname "$0")"
./build.sh "$@"
APP="/Applications/Battery Alert.app"
pkill -x PilUyari && sleep 1 || true   # 1.2.7 ve öncesi
pkill -x BatteryAlert && sleep 1 || true
rm -rf "$APP"
ditto "build/Battery Alert.app" "$APP"
open "$APP"

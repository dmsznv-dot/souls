#!/bin/sh
# Builds the release folders that butler pushes, one per itch channel:
#   build/windows/  NightGrave.exe (the game packed inside) + THIRD_PARTY_LICENSES.txt
#   build/osx/      Night Grave.app (universal, signed ad hoc) + THIRD_PARTY_LICENSES.txt
# Needs the Godot 4.7.2 editor and its export templates.
# Usage: tools/build_release.sh [path-to-godot]
set -e
GODOT="${1:-godot}"
cd "$(dirname "$0")/.."
rm -rf build/windows build/osx build/macos
mkdir -p build/windows build/osx build/macos
"$GODOT" --headless --path . --export-release "Windows Desktop" build/windows/NightGrave.exe
"$GODOT" --headless --path . --export-release "macOS" build/macos/NightGrave.zip
# butler pushes plain folders: the .app goes in unzipped (it keeps the bundle and the executable bit).
unzip -q build/macos/NightGrave.zip -d build/osx
rm -rf build/macos
"$GODOT" --headless --path . --script res://tools/licenses.gd -- build/THIRD_PARTY_LICENSES.txt
cp build/THIRD_PARTY_LICENSES.txt build/windows/
cp build/THIRD_PARTY_LICENSES.txt build/osx/
echo "Release folders ready: build/windows and build/osx"

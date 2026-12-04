#!/usr/bin/env bash
# Télécharge Godot (version GODOT_VERSION) et ses modèles d'export.
set -euo pipefail
base="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable"
curl -fsSL -o godot.zip "$base/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip"
unzip -q godot.zip
mv "Godot_v${GODOT_VERSION}-stable_linux.x86_64" godot
chmod +x godot
curl -fsSL -o templates.tpz "$base/Godot_v${GODOT_VERSION}-stable_export_templates.tpz"
dest="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable"
mkdir -p "$dest"
unzip -q templates.tpz
mv templates/* "$dest/"
rm -rf templates godot.zip templates.tpz
./godot --version

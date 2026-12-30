#!/usr/bin/env bash
# Headless Godot warmup and Android debug export. Single CI export path for APK workflows.
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "usage: ci_export_android_apk.sh <apk-output-path>" >&2
  exit 2
fi

apk="$1"
mkdir -p "$(dirname "$apk")"
# Debug APKs keep Studio available for phone testing.
preset_backup="$(mktemp)"
cp export_presets.cfg "$preset_backup"
project_backup="$(mktemp)"
cp project.godot "$project_backup"
trap 'mv "$preset_backup" export_presets.cfg; mv "$project_backup" project.godot' EXIT
commit="$(git rev-parse --short=8 HEAD)"
sed -i "s|^config/build_commit=.*|config/build_commit=\"$commit\"|" project.godot
godot --headless --editor --quit-after 200 --path . || true
sed -i 's|, dev_tools/[*]"$|"|' export_presets.cfg
godot --headless --path . --export-debug "Android" "$apk"
test -s "$apk"
ls -l "$apk"

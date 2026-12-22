#!/usr/bin/env bash
# Run the mixer check with fresh settings. Pass --import for a cold checkout.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export XDG_CONFIG_HOME="$scratch/config" XDG_DATA_HOME="$scratch/data" XDG_CACHE_HOME="$scratch/cache"
godot="${GODOT:-godot}"

if [[ "${1:-}" == --import ]]; then
  timeout 300 "$godot" --headless --path . --import
fi
echo "== Audio check (res://tools/audio_check.gd, Dummy audio driver) =="
mkdir -p artifacts/out
audio_log=artifacts/out/audio_check.log
status=0
"$godot" --headless --audio-driver Dummy --path . \
  --script res://tools/audio_check.gd 2>&1 | tee "$audio_log" || status=$?
if [[ "$status" != 0 ]] ||
    grep -Eq 'SCRIPT ERROR:|Parse [Ee]rror|Failed to load script|Failed loading resource' "$audio_log" ||
    ! grep -q '^AUDIO_CHECK_OK' "$audio_log"; then
  echo "error: audio check failed (exit $status); see artifacts/out/audio_check*" >&2
  exit 1
fi
echo "Audio check: ok"

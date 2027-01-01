#!/usr/bin/env bash
# Run the local equivalents of CI verify, dedicated smoke and selected drives.
set -euo pipefail

if [[ $# -gt 1 ]]; then
  echo "Usage: $0 [base-ref]  (default: origin/main)" >&2
  exit 2
fi
if [[ "${1:-}" == --help ]]; then
  echo "Usage: $0 [base-ref]  (default: origin/main)"
  exit 0
fi
cd "$(dirname "${BASH_SOURCE[0]}")/.."
base="$(git merge-base "${1:-origin/main}" HEAD)"
scratch="$(mktemp -d)"
skill=.cursor/skills/verify-flagoria
export GODOT="${GODOT:-godot}"
export VERIFY_RUN_PARENT="$scratch"

cleanup() {
  if [[ -d "$scratch/.run" ]]; then
    "$skill/bin/cleanup.sh" || true
  fi
  rm -rf "$scratch"
}
trap cleanup EXIT

# Include the branch, index and working tree so this can run before committing.
{
  git diff --name-only "$base" --
  git ls-files --others --exclude-standard
} | LC_ALL=C sort -u > "$scratch/paths"
classify=(--files "$scratch/paths")
if grep -qx 'project.godot' "$scratch/paths"; then
  git show "$base:project.godot" > "$scratch/base.godot"
  classify+=(--base-project "$scratch/base.godot")
  if [[ -f project.godot ]]; then
    classify+=(--head-project project.godot)
  fi
fi
GITHUB_OUTPUT="$scratch/classify" python3 tools/play_review_paths.py "${classify[@]}"
gameplay="$(sed -n 's/^gameplay=//p' "$scratch/classify")"
GITHUB_OUTPUT="$scratch/picks" python3 tools/verify_drive_picks.py \
  --files "$scratch/paths" --gameplay "$gameplay"
read -r -a drives <<< "$(sed -n 's/^drives=//p' "$scratch/picks")"

echo "Godot version: $("$GODOT" --version)"
skipped="$(python3 tools/stress_netcode.py --list)"
session_tests=(dedicated_session_smoke dedicated_websocket_session_smoke dedicated_websocket_home_respawns dedicated_manual_rejoin)
echo "Scenarios skipped by CI-mode verify (dedicated session checks run separately):"
printf '%s\n' "$skipped" "${session_tests[@]}"

XDG_CONFIG_HOME="$scratch/verify-config" XDG_DATA_HOME="$scratch/verify-data" \
XDG_CACHE_HOME="$scratch/verify-cache" FLAGORIA_CI_VERIFY=1 ./tools/verify.sh
python3 tools/stress_netcode.py -n 1 -j 1 --timeout 60 --only="$(printf '%s\n' "${session_tests[@]}" | paste -sd ,)"

failed=0
for name in "${drives[@]}"; do
  if [[ ! "$name" =~ ^[a-z0-9_]+$ || ! -f "$skill/drives/$name.gd" ]]; then
    echo "No drive drives/$name.gd" >&2
    failed=1
    continue
  fi
  if [[ "$name" == studio_shadows ]]; then
    python_bin="$(./tools/ensure_gdtoolkit.sh)"
    export PATH="$python_bin:$PATH"
  fi
  drive="drives/$name.gd"
  seed="$("$skill/bin/launch.sh" "$drive" --print-seed)"
  echo "Drive $name (--display), seed $seed (0 uses a random map)"
  code=0
  VERIFY_READY_TIMEOUT=60 VERIFY_DRIVE_TIMEOUT=300 VERIFY_WINDOW_SIZE=1280x720 \
    "$skill/bin/launch.sh" "$drive" --display | tee "$scratch/drive.log" || code=1
  run="$(sed -n 's/^launch: run=\([^ ]*\) .*/\1/p' "$scratch/drive.log")"
  if [[ "$code" == 0 ]] && grep -q '^VERIFY_IDLE' "$scratch/drive.log"; then
    "$skill/bin/doctor.sh" --instance "$run" || code=1
  fi
  "$skill/bin/cleanup.sh" || code=1
  log="$skill/artifacts/out/runs/$run/game.log"
  if [[ -n "$run" && -f "$log" ]] && renderer="$(grep -m 1 '^OpenGL API ' "$log")"; then
    echo "GL renderer: $renderer"
  else
    echo "GL renderer: unavailable in drive log"
  fi
  if [[ "$code" != 0 ]]; then
    failed=1
  fi
done
exit "$failed"

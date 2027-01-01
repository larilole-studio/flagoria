#!/usr/bin/env bash
# Headless check: this Godot 4.7 project imports, opens, and every GDScript parses.
#
# Uses --headless, --editor, --quit, and --script, all present in Godot 4.7.2
# --help. Parsing every GDScript is one process (tools/parse_scripts.gd).
# --editor --quit exits 0 even when a script fails to parse, and shutdown prints
# benign RID-leak ERROR lines. This script treats those leaks as non-fatal and
# fails on parse/load errors instead.
#
# Usage:
#   ./tools/verify.sh
#   GODOT=/path/to/Godot_v4.7.x_linux.x86_64 ./tools/verify.sh
#   FLAGORIA_VERIFY_EDITOR_LOGS=1 ./tools/verify.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

GODOT="${GODOT:-godot}"

# Godot keeps editor settings, user:// files (saved map and audio settings) and
# caches under the XDG dirs, which are shared by every checkout on a machine.
# Give each run its own dirs so parallel runs, and settings saved by a manual
# play session, cannot leak into the checks. An XDG var the caller already set
# is kept.
verify_tmp="$(mktemp -d)"
# Tests start servers and clients with OS.create_process, which puts each one
# in its own session, so Ctrl-C on this script never reaches them and a failed
# or interrupted run would leave them running. Tag the run in the environment,
# which every child inherits, and on exit kill any Godot process that still
# carries the tag. Needs /proc (Linux); elsewhere this is a no-op.
export FLAGORIA_VERIFY_RUN="${verify_tmp}"
kill_tagged_godots() {
  local godot_exe env pid pids=()
  godot_exe="$(readlink -f "$(command -v "$GODOT" 2>/dev/null)" 2>/dev/null)" || return 0
  [[ -n "${godot_exe}" ]] || return 0
  for env in /proc/[0-9]*/environ; do
    pid="${env#/proc/}"
    pid="${pid%/environ}"
    [[ "$(readlink "/proc/${pid}/exe" 2>/dev/null)" == "${godot_exe}" ]] || continue
    if grep -qzxF "FLAGORIA_VERIFY_RUN=${verify_tmp}" "${env}" 2>/dev/null; then
      pids+=("${pid}")
    fi
  done
  [[ ${#pids[@]} -eq 0 ]] && return 0
  echo "Stopping ${#pids[@]} Godot process(es) left by this run:" >&2
  for pid in "${pids[@]}"; do
    echo "  ${pid} $(tr '\0' ' ' <"/proc/${pid}/cmdline" 2>/dev/null | cut -c1-200)" >&2
  done
  kill -TERM "${pids[@]}" 2>/dev/null || true
  local _ alive
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    alive=()
    for pid in "${pids[@]}"; do
      kill -0 "${pid}" 2>/dev/null && alive+=("${pid}")
    done
    [[ ${#alive[@]} -eq 0 ]] && return 0
    sleep 0.2
  done
  kill -KILL "${alive[@]}" 2>/dev/null || true
}
trap 'kill_tagged_godots; rm -rf "${verify_tmp}"' EXIT
# Ctrl-C or kill must fail the run. Without these traps bash keeps going after
# the current Godot step and can still print "Verification passed." and exit 0.
# The EXIT trap above still stops tagged Godots and removes the temp dirs.
trap 'echo "error: interrupted (SIGINT)" >&2; exit 130' INT
trap 'echo "error: terminated (SIGTERM)" >&2; exit 143' TERM
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-${verify_tmp}/config}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-${verify_tmp}/data}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-${verify_tmp}/cache}"
echo "Godot user dirs: XDG_CONFIG_HOME=${XDG_CONFIG_HOME} XDG_DATA_HOME=${XDG_DATA_HOME} XDG_CACHE_HOME=${XDG_CACHE_HOME}"

python3 "$ROOT/tools/script_pre_lint.py"
python3 "$ROOT/tools/staged_import_hook_test.py"

echo "== GDScript format (gdformat) =="
gdtoolkit_bin="$("$ROOT/tools/ensure_gdtoolkit.sh")"
gdscript_list="${verify_tmp}/gdtoolkit-files"
find . \( -path './addons' -o -path './.git' -o -path './.godot' \) -prune \
  -o -type f -name '*.gd' -print0 | LC_ALL=C sort -z >"${gdscript_list}"
mapfile -d '' -t gdscript_files <"${gdscript_list}"
if [[ ${#gdscript_files[@]} -eq 0 ]]; then
  echo "error: no GDScript files found for format and lint" >&2
  exit 1
fi
"$gdtoolkit_bin/gdformat" --check "${gdscript_files[@]}"

echo "== GDScript lint (gdlint) =="
python3 "$ROOT/tools/check_gdlint.py" "$gdtoolkit_bin/gdlint" "${gdscript_files[@]}"

python3 "$ROOT/tools/structure_wall_lint.py"
"$gdtoolkit_bin/python" "$ROOT/tools/art/generate_shadows.py" --check
"$gdtoolkit_bin/python" "$ROOT/tools/icon/make_icon.py" --check

echo "== Drive picks (tools/verify_drive_picks.py) =="
python3 "$ROOT/tools/verify_drive_picks.py" --self-test

python3 "$ROOT/tools/host_spending_lint.py"

echo "== Player-path drive lint (tools/drive_lint.py) =="
python3 "$ROOT/tools/drive_lint.py" --self-test
python3 "$ROOT/tools/drive_lint.py"

python3 "$ROOT/tools/save_boundary_lint.py"

python3 "$ROOT/tools/presentation_boundary_lint.py"

python3 "$ROOT/tools/dev_tools_boundary_lint.py"

echo "== Architecture inventory (tools/architecture_inventory.py) =="
python3 "$ROOT/tools/architecture_inventory.py" --self-test
python3 "$ROOT/tools/architecture_inventory.py" --check

python3 "$ROOT/tools/world_boundary_lint.py"

echo "== Banned patterns (tools/banned_patterns.py) =="
python3 "$ROOT/tools/banned_patterns.py" --self-test
python3 "$ROOT/tools/banned_patterns.py"

python3 "$ROOT/tools/map_settings_lint.py"

echo "== File size budget (tools/file_budget.py) =="
# Fast and needs no Godot. Budgets and the allowlist are in
# tools/file_budget.py and tools/file_budget_allow.txt.
python3 "$ROOT/tools/file_budget.py" --self-test
if ! python3 "$ROOT/tools/file_budget.py"; then
  echo "error: a file is over its size budget (see above)" >&2
  exit 1
fi

echo "== Issue triage scorer (tools/issue_triage_test.py) =="
# Fast and needs no Godot. Parser and path rule for the issue triage labels.
if ! python3 "$ROOT/tools/issue_triage_test.py"; then
  echo "error: issue triage scorer tests failed (see above)" >&2
  exit 1
fi

echo "== Bug history counter (tools/bug_history_test.py) =="
# Offline CLI test, no Godot needed.
if ! python3 "$ROOT/tools/bug_history_test.py"; then
  echo "error: bug history counter tests failed (see above)" >&2
  exit 1
fi

echo "== Command output cap (tools/cap_output_test.py) =="
if ! python3 "$ROOT/tools/cap_output_test.py"; then
  echo "error: command output cap tests failed (see above)" >&2
  exit 1
fi

echo "== Verify fast path classifier (tools/verify_fast_path.py) =="
if ! python3 "$ROOT/tools/verify_fast_path.py" --self-test; then
  echo "error: verify fast path self-test failed (see above)" >&2
  exit 1
fi

echo "== Session file map (tools/file_map_test.py) =="
if ! python3 "$ROOT/tools/file_map_test.py"; then
  echo "error: session file map tests failed (see above)" >&2
  exit 1
fi

echo "== Required CI check names (tools/required_checks.py) =="
if ! python3 "$ROOT/tools/required_checks_test.py"; then
  echo "error: required checks self-test failed (see above)" >&2
  exit 1
fi
if ! python3 "$ROOT/tools/required_checks.py"; then
  echo "error: required check names do not match workflows (see above)" >&2
  exit 1
fi

echo "== Dedicated release updater (tools/flagoria_update_test.py) =="
python3 "$ROOT/tools/flagoria_update_test.py"

echo "== Feature map (check-map.sh) =="
# Fast and needs no Godot. Every feature file must carry a Drive: line; see
# .cursor/skills/verify-flagoria/bin/check-map.sh.
"$ROOT/.cursor/skills/verify-flagoria/bin/check-map.sh" --self-test
if ! "$ROOT/.cursor/skills/verify-flagoria/bin/check-map.sh"; then
  echo "error: feature map check failed (see above)" >&2
  exit 1
fi

if [[ ! -x "$GODOT" ]] && ! command -v "$GODOT" >/dev/null 2>&1; then
  echo "error: Godot 4.7 editor binary not found (set GODOT to the binary path)" >&2
  exit 127
fi

version="$("$GODOT" --version)"
echo "Godot version: ${version}"
case "${version}" in
  4.7.*) ;;
  *)
    echo "error: project.godot targets Godot 4.7. Refusing to run ${version}." >&2
    exit 1
    ;;
esac

# Real failures. RID leak lines from headless editor shutdown are not included.
log_has_project_error() {
  grep -E -q 'SCRIPT ERROR:|Parse [Ee]rror|Failed to load script|Failed loading resource' "$1"
}

run_editor() {
  local log="$1"
  local status
  set +e
  "$GODOT" --headless --path "$ROOT" --editor --quit >"${log}" 2>&1
  status=$?
  set -e
  if [[ "${FLAGORIA_VERIFY_EDITOR_LOGS:-0}" == 1 ]]; then
    cat "${log}"
  fi
  return "${status}"
}

echo "== Import project (--headless --editor --quit) =="
import_log="${verify_tmp}/editor-import.log"
if ! run_editor "${import_log}"; then
  if [[ "${FLAGORIA_VERIFY_EDITOR_LOGS:-0}" != 1 ]]; then
    cat "${import_log}"
  fi
  echo "error: Godot editor exited non-zero during import" >&2
  exit 1
fi

echo "== Load project again, after resources have been imported =="
load_log="${verify_tmp}/editor-load.log"
editor_logs=("${import_log}" "${load_log}")
load_status=0
run_editor "${load_log}" || load_status=$?

# The first open can preload an editor-plugin icon before its .ctex exists.
# Only the later open checks that the project loads with imported resources.
if [[ "${load_status}" -eq 0 ]] && log_has_project_error "${load_log}" \
  && grep -q 'Make sure resources have been imported' "${load_log}"; then
  echo "== Import still incomplete; opening the project once more =="
  load_log="${verify_tmp}/editor-retry.log"
  editor_logs+=("${load_log}")
  load_status=0
  run_editor "${load_log}" || load_status=$?
fi

if [[ "${load_status}" -ne 0 ]] || log_has_project_error "${load_log}"; then
  if [[ "${FLAGORIA_VERIFY_EDITOR_LOGS:-0}" != 1 ]]; then
    cat "${editor_logs[@]}"
  fi
  echo "error: project failed to load cleanly" >&2
  exit 1
fi
echo "Project load: ok"

echo "== Parse GDScript (one process, tools/parse_scripts.gd) =="
parse_list="$(mktemp -p "${verify_tmp}")"
find . -type f -name '*.gd' -not -path './.git/*' -not -path './.godot/*' | sort >"${parse_list}"
if [[ ! -s "${parse_list}" ]]; then
  echo "error: no GDScript files found" >&2
  exit 1
fi
parse_log="$(mktemp -p "${verify_tmp}")"
set +e
"$GODOT" --headless --path "$ROOT" --script res://tools/parse_scripts.gd -- --list="${parse_list}" >"${parse_log}" 2>&1
parse_status=$?
set -e
cat "${parse_log}"
if [[ "${parse_status}" -ne 0 ]] || log_has_project_error "${parse_log}" || ! grep -q 'Script parse: ok' "${parse_log}"; then
  echo "error: project failed to parse (exit ${parse_status})" >&2
  rm -f "${parse_log}" "${parse_list}"
  exit 1
fi
rm -f "${parse_log}" "${parse_list}"
echo "Script parse: ok"

# ---------------------------------------------------------------------------
# Tests (headless GDScript)
# Separate step so later verify.sh additions merge cleanly.
# ---------------------------------------------------------------------------
echo "== Test registry lint (tools/test_lint.py) =="
python3 "$ROOT/tools/test_lint.py" --self-test
if ! python3 "$ROOT/tools/test_lint.py"; then
  echo "error: test registry lint failed (see above)" >&2
  exit 1
fi
echo "Test registry lint: ok"

echo "== Stress scenario lint (tools/stress_scenario_lint.py) =="
# Fast, no Godot. Bare sleeps and unseeded randomness in stress scenarios.
python3 "$ROOT/tools/stress_scenario_lint.py" --self-test
if ! python3 "$ROOT/tools/stress_scenario_lint.py"; then
  echo "error: stress scenario lint failed (see above)" >&2
  exit 1
fi
echo "Stress scenario lint: ok"

echo "== Tests (godot --headless --script res://tests/run_tests.gd) =="
test_log="$(mktemp -p "${verify_tmp}")"
test_args=()
if [[ "${FLAGORIA_CI_VERIFY:-}" == 1 ]]; then
  stress_tests="$(python3 "$ROOT/tools/stress_netcode.py" --list)"
  session_tests=dedicated_session_smoke,dedicated_websocket_session_smoke,dedicated_websocket_home_respawns
  test_args=(-- "--exclude=$(paste -sd , <<< "$stress_tests"),$session_tests,dedicated_manual_rejoin,websocket_map_join_budget,dedicated_websocket_held_upgrade")
fi
set +e
"$GODOT" --headless --path "$ROOT" --script res://tests/run_tests.gd "${test_args[@]}" >"${test_log}" 2>&1
test_status=$?
set -e
cat "${test_log}"
if [[ "${test_status}" -ne 0 ]] || log_has_project_error "${test_log}"; then
  echo "error: tests failed (exit ${test_status})" >&2
  rm -f "${test_log}"
  exit 1
fi
if ! grep -q 'All tests passed.' "${test_log}"; then
  echo "error: tests did not report success" >&2
  rm -f "${test_log}"
  exit 1
fi
rm -f "${test_log}"
echo "Tests: ok"

if [[ "${FLAGORIA_CI_VERIFY:-}" == 1 || "${FLAGORIA_VERIFY_JOIN_DOMAIN:-}" == 1 ]]; then
  echo "== Bare hostname Join (isolated loopback TLS and UDP) =="
  join_domain_log="${verify_tmp}/join-domain.log"
  join_domain_status=0
  GODOT="$GODOT" "$ROOT/tools/verify_join_domain.sh" >"$join_domain_log" 2>&1 || join_domain_status=$?
  cat "$join_domain_log"
  if [[ "$join_domain_status" != 0 ]] || log_has_project_error "$join_domain_log" \
    || ! grep -q '^PASS join_domain ' "$join_domain_log"; then
    echo "error: bare hostname Join fixture failed" >&2
    exit 1
  fi
fi

echo "== Biome coverage (res://tools/render_biomes.gd) =="
biome_log="$(mktemp -p "${verify_tmp}")"
set +e
"$GODOT" --headless --path "$ROOT" --script res://tools/render_biomes.gd -- --seed=42 --size=4096 --step=16 \
  --out=res://artifacts/out/verify_biomes >"${biome_log}" 2>&1
biome_status=$?
set -e
cat "${biome_log}"
if [[ "${biome_status}" -ne 0 ]] || log_has_project_error "${biome_log}" || ! grep -q 'BIOME_COVERAGE_OK' "${biome_log}"; then
  echo "error: biome render is missing a biome, or a biome grows no plants (exit ${biome_status})" >&2
  rm -f "${biome_log}"
  exit 1
fi
rm -f "${biome_log}"
echo "Biome coverage: ok"

if [[ "${FLAGORIA_CI_VERIFY:-}" != 1 ]]; then
  "$ROOT/tools/verify_audio.sh"
fi

echo "== Generator smoke (res://tools/generator_smoke.gd) =="
gen_log="$(mktemp -p "${verify_tmp}")"
gen_args=()
# Regenerate the hero sheet when Pillow is available and compare it with the
# committed one; without Pillow only the committed art is checked.
if python3 -c 'import PIL' >/dev/null 2>&1; then
  python3 "$ROOT/tools/hero/make_hero.py" --out "${verify_tmp}/hero" flagbearer >/dev/null
  gen_args=(-- "--hero-sheet=${verify_tmp}/hero/flagbearer_sheet.png")
else
  echo "Hero regeneration: skipped (python3 with Pillow not found)"
fi
set +e
"$GODOT" --headless --path "$ROOT" --script res://tools/generator_smoke.gd "${gen_args[@]}" >"${gen_log}" 2>&1
gen_status=$?
set -e
cat "${gen_log}"
if [[ "${gen_status}" -ne 0 ]] || log_has_project_error "${gen_log}" || ! grep -q 'GENERATOR_SMOKE_OK' "${gen_log}"; then
  echo "error: generator smoke failed (exit ${gen_status})" >&2
  rm -f "${gen_log}"
  exit 1
fi
rm -f "${gen_log}"
echo "Generator smoke: ok"

echo "== Map render golden (res://tools/cli.gd) =="
# Fails when generation changes. If the change is intended, regenerate with
# the same command (--out tests/golden/map_render_seed42.txt) and commit it.
cli_log="$(mktemp -p "${verify_tmp}")"
cli_out="${verify_tmp}/map_render_seed42.txt"
set +e
"$GODOT" --headless --path "$ROOT" --script res://tools/cli.gd -- map render --seed 42 --out "${cli_out}" >"${cli_log}" 2>&1
cli_status=$?
set -e
cat "${cli_log}"
if [[ "${cli_status}" -ne 0 ]] || log_has_project_error "${cli_log}" || ! cmp -s "${cli_out}" "$ROOT/tests/golden/map_render_seed42.txt"; then
  echo "error: map render golden failed (exit ${cli_status}); diff against tests/golden/map_render_seed42.txt:" >&2
  diff "$ROOT/tests/golden/map_render_seed42.txt" "${cli_out}" >&2 || true
  rm -f "${cli_log}"
  exit 1
fi
rm -f "${cli_log}"
echo "Map render golden: ok"

echo "Verification passed."

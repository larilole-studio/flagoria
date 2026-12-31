#!/bin/sh
# Dedicated server inside the image. PID 1 is Godot, so SIGTERM reaches the
# Linux helper shipped with the project.
set -eu

params="${FLAGORIA_PARAMS:-}"
if [ "${1:-}" = preflight ]; then
	if [ -z "$params" ]; then
		exit 0
	fi
	exec godot --headless --path /opt/flagoria -- "--check-params=$params"
fi

# Smoke only. The file lives in the container home, so a restart of the
# same container continues into the server instead of exiting again.
if [ "${FLAGORIA_CRASH_ONCE:-}" = 1 ] && [ ! -f "${HOME}/crashed-once" ]; then
	touch "${HOME}/crashed-once"
	echo "dedicated server: exiting once so the restart policy can run" >&2
	exit 1
fi

port="${FLAGORIA_SERVER_PORT:-9786}"
case "$port" in
	''|*[!0-9]*)
		echo "FLAGORIA_SERVER_PORT must be a number from 1 to 65535" >&2
		exit 1
		;;
esac
if [ "$port" -lt 1 ] || [ "$port" -gt 65535 ]; then
	echo "FLAGORIA_SERVER_PORT must be a number from 1 to 65535" >&2
	exit 1
fi

set -- --server --port "$port" "--save-file=${FLAGORIA_SAVE_FILE:-/data/world.json}"
if [ -n "$params" ]; then
	set -- "$@" --params "$params"
fi

exec godot --headless --path /opt/flagoria -- "$@"

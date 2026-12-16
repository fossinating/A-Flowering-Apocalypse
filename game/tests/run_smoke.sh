#!/bin/sh
# Imports the project and runs the smoke test. Fails on a non-zero exit or on
# any ERROR line, so "opens with no errors" is checked too.
set -u
project=$(cd "$(dirname "$0")/.." && pwd)
godot=${GODOT:-godot}
log=$(mktemp)
trap 'rm -f "$log"' EXIT

[ -f "$project/project.godot" ] || { echo "smoke: no project.godot in $project" >&2; exit 1; }

run() {
	"$godot" --headless --path "$project" "$@" >"$log" 2>&1
	status=$?
	cat "$log"
	[ "$status" -eq 0 ] || { echo "smoke: godot $* exited $status" >&2; exit 1; }
	if grep -qE '(^|[^A-Z_])ERROR:|SCRIPT ERROR' "$log"; then
		echo "smoke: godot $* printed errors" >&2
		exit 1
	fi
}

run --import
run -s res://tests/smoke_test.gd

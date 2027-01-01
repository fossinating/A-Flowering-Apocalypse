#!/bin/sh
# Runs every GUT test under game/tests headlessly. Exits non-zero if any test
# fails, a test file doesn't load, no test ran, or Godot can't run them. Usage: sh game/tests/run.sh [extra gut args]
# e.g. sh game/tests/run.sh -gselect=test_sample   (one file)
# Set GODOT to use a Godot binary that isn't `godot` on PATH.
set -u
project=$(cd "$(dirname "$0")/.." && pwd)
godot=${GODOT:-godot}

[ -f "$project/project.godot" ] || { echo "tests: no project.godot in $project" >&2; exit 1; }
[ -f "$project/addons/gut/gut_cmdln.gd" ] || { echo "tests: GUT is missing from $project/addons/gut" >&2; exit 1; }

# Import first so class_name scripts and assets are known on a fresh clone.
"$godot" --headless --path "$project" --import >/dev/null 2>&1

# Show GUT's output as it comes, and keep it and the exit code to check below.
# --fixed-fps runs game time as fast as the machine can, so waits in tests are
# short. Work on other threads still takes real time: see test_zombie_paths.gd.
out=$(mktemp -d) || exit 1
trap 'rm -rf "$out"' EXIT
{
	"$godot" --headless --fixed-fps 60 --path "$project" -s res://addons/gut/gut_cmdln.gd "$@" 2>&1
	echo $? >"$out/code"
} | tee "$out/log"
code=$(cat "$out/code")

# These options only print something, so no test is meant to run.
for arg; do
	case $arg in -gh | -gpo | -gprint_gutconfig_sample) exit "$code" ;; esac
done

# GUT also exits 0 when it skips a test file that doesn't parse, when it finds no
# tests, and when it gives up before starting (e.g. the import above failed). It
# prints its run summary only if at least one test ran, so require that.
skipped=$(sed -n 's/.*Ignoring script \(res:[^ ]*\) because.*/\1/p' "$out/log" | sort -u | tr '\n' ' ')
if [ -n "$skipped" ]; then
	echo "tests: FAILED, these files didn't load, so their tests never ran: $skipped" >&2
	[ "$code" -ne 0 ] || code=1
elif ! grep -q '= Run Summary' "$out/log"; then
	echo "tests: FAILED, no tests ran" >&2
	[ "$code" -ne 0 ] || code=1
fi
exit "$code"

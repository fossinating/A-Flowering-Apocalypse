#!/bin/sh
# Runs every GUT test under game/tests headlessly. Exits non-zero if any test
# fails or Godot can't run them. Usage: sh game/tests/run.sh [extra gut args]
# e.g. sh game/tests/run.sh -gselect=test_sample   (one file)
# Set GODOT to use a Godot binary that isn't `godot` on PATH.
set -u
project=$(cd "$(dirname "$0")/.." && pwd)
godot=${GODOT:-godot}

[ -f "$project/project.godot" ] || { echo "tests: no project.godot in $project" >&2; exit 1; }
[ -f "$project/addons/gut/gut_cmdln.gd" ] || { echo "tests: GUT is missing from $project/addons/gut" >&2; exit 1; }

# Import first so class_name scripts and assets are known on a fresh clone.
"$godot" --headless --path "$project" --import >/dev/null 2>&1

exec "$godot" --headless --path "$project" -s res://addons/gut/gut_cmdln.gd "$@"

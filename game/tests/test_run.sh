#!/bin/sh
# Tests run.sh itself: it must fail whenever a test fails or didn't run.
# Each case runs in its own temporary copy of the project, all at once, with a
# one-test stub in place of the game's tests: run.sh has run those already.
# Usage: sh game/tests/test_run.sh
set -u
project=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# start NAME [ARG]: copies the project, swaps its tests for the stub (none for
# no_tests), writes stdin to a test file unless it's empty, and runs run.sh (with
# ARG) in the background.
start() {
	mkdir -p "$tmp/$1/data"
	cp -R "$project" "$tmp/$1/game"
	rm -rf "$tmp/$1/game/.godot"
	unit=$tmp/$1/game/tests/unit
	rm -rf "$unit"
	mkdir "$unit"
	[ "$1" = no_tests ] || printf 'extends GutTest\nfunc test_stub() -> void:\n\tassert_true(true)\n' >"$unit/test_stub.gd"
	cat >"$tmp/$1/case.gd"
	[ -s "$tmp/$1/case.gd" ] && cp "$tmp/$1/case.gd" "$unit/test_case.gd"
	(
		[ "$1" = failed_import ] && export GODOT="$tmp/no_import"
		XDG_DATA_HOME=$tmp/$1/data sh "$tmp/$1/game/tests/run.sh" "${2:--gdisable_colors}" \
			"-gjunit_xml_file=$tmp/$1/results.xml" >"$tmp/$1/log" 2>&1
		echo $? >"$tmp/$1/exit"
	) &
}

# check NAME pass|fail TEXT: the exit code is right and the output has TEXT.
failed=0
check() {
	code=$(cat "$tmp/$1/exit")
	if [ "$code" = 0 ]; then got=pass; else got=fail; fi
	if [ "$got" = "$2" ] && grep -qF -- "$3" "$tmp/$1/log"; then
		echo "ok   $1 (exit $code)"
	else
		echo "FAIL $1: expected $2 with \"$3\", got exit $code. Its output ends:"
		tail -n 15 "$tmp/$1/log" | sed 's/^/     | /'
		# Quiet runs don't say which test failed or why; GUT's report does.
		if [ -f "$tmp/$1/results.xml" ]; then
			awk '/<testsuite /{suite=$0} /<testcase /{test=$0} /<failure/{print suite; print test; left=8} left>0{print; left--}' \
				"$tmp/$1/results.xml" | sed 's/^/     > /'
		fi
		failed=1
	fi
}

# A Godot whose import step fails, so GUT's classes are never registered.
cat >"$tmp/no_import" <<SH
#!/bin/sh
for arg; do [ "\$arg" = --import ] && exit 1; done
exec "${GODOT:-godot}" "\$@"
SH
chmod +x "$tmp/no_import"

start clean </dev/null
start failing_test <<'GD'
extends GutTest
func test_case() -> void:
	assert_eq(1, 2)
GD
start syntax_error <<'GD'
extends GutTest
func test_case( -> void:
	assert_true(true)
GD
start no_tests </dev/null
start failed_import </dev/null
start help -gh </dev/null
start quiet -glog=0 </dev/null
wait

check clean pass "All tests passed"
check failing_test fail "1 failing tests"
check syntax_error fail "tests: FAILED, these files didn't load, so their tests never ran: res://tests/unit/test_case.gd"
check no_tests fail "tests: FAILED, no tests ran"
check failed_import fail "tests: FAILED, no tests ran"
check help pass "-gselect"
check quiet pass "All tests passed"
# The cases are about run.sh, so they mustn't spend time on the game's own tests.
if grep -q '<testsuites[^>]* tests="1"' "$tmp/clean/results.xml"; then
	echo "ok   clean ran only the stub test"
else
	echo "FAIL clean should run only the stub test: $(grep -m1 '<testsuites' "$tmp/clean/results.xml")"
	failed=1
fi
exit $failed

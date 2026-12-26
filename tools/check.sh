#!/usr/bin/env bash
# Everything to run before a commit, in one command and in well under a minute:
#
#   tools/check.sh
#
# The tests, the Chataigne module against the settings, and the MIDI profiles against
# the settings. CI runs the same three. They do not depend on each other, so they run
# at the same time, after the one import that all of them need.
set -uo pipefail
cd "$(dirname "$0")/.."
. tools/godot.sh

logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT
$GODOT --headless --path . --import >"$logs/import" 2>&1

declare -A jobs
SKIP_IMPORT=1 tests/run.sh >"$logs/tests" 2>&1 & jobs[tests]=$!
python3 tools/build_chataigne_module.py --check >"$logs/chataigne" 2>&1 & jobs[chataigne]=$!
python3 tools/build_midi_map.py --check >"$logs/midi" 2>&1 & jobs[midi]=$!

failed=0
for name in tests chataigne midi; do
	if wait "${jobs[$name]}"; then
		echo " ok  $name: $(grep -E 'checks,|current|level with' "$logs/$name" | tail -1)"
	else
		failed=1
		echo "FAIL $name"
		grep -E '^FAIL|✗|SCRIPT ERROR|Parse Error' -A2 "$logs/$name" | head -40
		[ "$name" = tests ] || tail -20 "$logs/$name"
	fi
done
exit $failed

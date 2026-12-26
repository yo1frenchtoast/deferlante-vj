#!/usr/bin/env bash
# Photographs the show, for a refactor that must not change a pixel:
#
#   tests/pixels.sh /path/before       on the code as it was (a git worktree does)
#   tests/pixels.sh /path/after        on the code as it is
#   diff -r /path/before /path/after   says nothing when nothing changed
#
# It takes about ten seconds. It needs something to draw in: the session's own display,
# or `cage` where there is none (a terminal over ssh). With the flatpak, the folder has
# to be under your home, because the flatpak cannot see /tmp.
set -uo pipefail
[ $# -eq 1 ] || { sed -n '2,11p' "$0"; exit 2; }
mkdir -p "$1"
out=$(cd "$1" && pwd)
cd "$(dirname "$0")/.."
. tools/godot.sh

run=()
if [ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
	command -v cage >/dev/null || { echo "no display, and no cage to stand in for one" >&2; exit 1; }
	export WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman
	run=(cage --)
fi
$GODOT --headless --path . --import >/dev/null 2>&1
log=$(mktemp)
trap 'rm -f "$log"' EXIT
timeout 120 "${run[@]}" $GODOT --path . --rendering-method gl_compatibility --fixed-fps 60 \
	--resolution 960x540 res://tests/pixels.tscn -- --out="$out" >"$log" 2>&1
if grep -E 'SCRIPT ERROR|Parse Error' -A3 "$log"; then exit 1; fi
count=$(find "$out" -name '*.png' | wc -l)
[ "$count" -gt 0 ] || { tail -20 "$log"; exit 1; }
echo "$count pictures in $out"

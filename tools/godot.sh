# Sourced by the other scripts: sets GODOT to a Godot that runs on this machine.
# `GODOT` wins if it is set, then a `godot` on the PATH (what CI installs), then the
# flatpak. `tools/build_chataigne_module.py` looks in the same order.
if [ -z "${GODOT:-}" ]; then
	if command -v godot >/dev/null; then
		GODOT=godot
	elif command -v flatpak >/dev/null && flatpak info org.godotengine.Godot >/dev/null 2>&1; then
		GODOT="flatpak run --command=godot org.godotengine.Godot"
	else
		echo "No Godot found: put one on the PATH or set GODOT=/path/to/godot" >&2
		exit 1
	fi
fi
export GODOT

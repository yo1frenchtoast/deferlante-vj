extends Node

## Photographs what the show draws, for a refactor that must not change a pixel.
##
##     tests/pixels.sh /path/before      on the code as it was
##     tests/pixels.sh /path/after       on the code as it is
##     diff -r /path/before /path/after
##
## The headless tests cannot see this: they compile no shader and draw nothing. The
## seed and the frame rate are fixed, so two runs of the same code give identical
## files. Every step goes through a setting or an action, never through an effect's
## own code, so the same script runs on both sides of a refactor.

## What is asked for, and on which frame. Between them the steps switch on every
## effect and every full-screen pass.
const STEPS := {
	0: {"lasers/count": 7, "sphere/count": 14, "warp/count": 80, "bezier/count": 4,
		"letters/count": 9},
	20: {"global/chaos": 0.6, "global/glow": 0.9, "spot/arcs": 3, "spot/length": 0.5,
		"spot/spin": 0.7, "sphere/glass": 0.4, "letters/case": 2, "letters/font": 2},
	40: {"lasers/parallel": 0.7, "lasers/scroll": 0.6, "lasers/width": 9, "lasers/length": 0.6,
		"lasers/count": 11, "sphere/sides": 5, "sphere/flat": 0.5, "sphere/count": 20,
		"bezier/length": 1.6, "bezier/count": 7, "warp/count": 120, "color/mode": 1,
		"color/cycle": 1.0},
	60: {"mirror/effect": 1, "mirror/segments": 7, "mirror/rotation": 0.5,
		"color/mode": 0},
	80: {"mirror/effect": 0, "blur/amount": 0.5, "fx/tunnel": 0.4, "fx/tunnel_twist": 0.5},
	100: {"fx/wave": 0.5, "fx/slice": 0.4, "fx/aberration": 0.6, "fx/aberration_radial": 0.5,
		"fx/aberration_angle": 0.3},
	120: {"global/speed": -1.5, "color/red": 0.2, "color/green": 0.9, "lasers/count": 3,
		"sphere/count": 6, "letters/count": 4, "bezier/count": 2, "warp/count": 30},
}
const ACTIONS := {50: "randomize", 90: "glitch", 130: "randomize"}
const EVERY := 5
const LAST := 145


func _ready():
	var dir: String = load("res://tests/run.gd").arg("out")
	# This machine's own answers at the launcher must not reach the picture.
	Launch.console_window = false
	Launch.spout_enabled = false
	Launch.hide_panel = true
	Launch.auto_start = 0
	seed(1234)
	var root: Node = load("res://scenes/main.tscn").instantiate()
	root.get_node("VJController/MidiInput").enabled = false
	add_child(root)
	var show := root.get_node("VJController")

	for frame in range(LAST + 1):
		for slug in STEPS.get(frame, {}):
			show.registry.find(slug).set_value(STEPS[frame][slug])
		if ACTIONS.has(frame):
			show.actions.fire(ACTIONS[frame])
		await RenderingServer.frame_post_draw
		if frame % EVERY == 0:
			var image: Image = show.show_viewport.get_texture().get_image()
			image.save_png("%s/%03d.png" % [dir, frame])
	get_tree().quit()

class_name LaserRig
extends RefCounted

## The strokes that sweep the screen, as one instrument.
##
## They are instanced from `scenes/laser.tscn`, and there are as many as the LASERS
## COUNT setting says. Every setting here is handed to all of them and remembered, so
## that a stroke spawned mid-set comes up looking like the ones already there.
##
## The fan's angle and its scrolling phase live here rather than in each stroke, so
## that they agree even when a stroke is spawned in the middle of a set.

var lasers: Array[LaserLine] = []

var speed_scale: float = 1.0:
	set(value):
		speed_scale = value
		_all("speed_scale", value)
var chaos: float = 0.0:
	set(value):
		chaos = value
		_all("chaos", value)
var halo_amount: float = 0.0:
	set(value):
		halo_amount = value
		_all("halo_amount", value)
var width: float = 5.0:
	set(value):
		width = value
		draw_width(value)
var length: float = 1.0:
	set(value):
		length = value
		draw_length(value)
var spin: float = 1.0:
	set(value):
		spin = value
		_all("spin_scale", value)
var align: float = 0.0:
	set(value):
		align = value
		_all("align", value)
## How fast the parallel fan drifts sideways, signed.
var scroll: float = 0.0
## How many strokes.
var count: int:
	get:
		return lasers.size()
	set(value):
		_set_count(value)

var _scene: PackedScene
var _parent: Node
var _palette: Palette
var _area: Callable
var _align_angle: float = 0.0
var _scroll_phase: float = 0.0


## `area` answers with the size strokes are scattered over when they spawn. It is a
## callable rather than a number because the window can change size under us.
func _init(scene: PackedScene, parent: Node, palette: Palette, area: Callable):
	_scene = scene
	_parent = parent
	_palette = palette
	_area = area


func _all(property: StringName, value: Variant):
	for l in lasers:
		l.set(property, value)


func _set_count(target: int):
	while lasers.size() > target:
		lasers.pop_back().queue_free()
	while lasers.size() < target:
		_spawn()
	_reslot()


func _spawn():
	var screen_size: Vector2 = _area.call()
	var laser: LaserLine = _scene.instantiate()
	_parent.add_child(laser)
	laser.position = Vector2(
		randf_range(0, screen_size.x),
		randf_range(0, screen_size.y)
	)
	# A laser spawned mid-set must inherit the current settings.
	laser.speed_scale = speed_scale
	laser.spin_scale = spin
	laser.chaos = chaos
	laser.width = width
	laser.use_palette(_palette)
	laser.length_scale = length
	laser.align = align
	laser.halo_amount = halo_amount
	lasers.append(laser)


## Spreads the strokes evenly across the fan. Without this the scanlines would
## inherit the random spacing they had as a scatter, which is most of what makes
## them read as scanlines rather than as parallel lines that happen to coincide.
func _reslot():
	for i in range(lasers.size()):
		lasers[i].slot = float(i) / maxf(1.0, float(lasers.size()))


## What the sound writes. Not `width` and `length`: those are the settings, and the
## sound must never change what a setting says — it only leans on what is drawn.
func draw_width(value: float):
	_all("width", value)


func draw_length(value: float):
	_all("length_scale", value)


func randomize_look():
	for l in lasers:
		l.randomize_look()


## The fan turns and scrolls once per frame, and every stroke reads the same two
## numbers — that is what keeps them parallel and evenly spaced.
func process(delta: float):
	if align <= 0.0:
		return
	var step := delta * speed_scale
	_align_angle += spin * step * 0.4
	_scroll_phase += scroll * step * 0.25
	_all("align_angle", _align_angle)
	_all("scroll_phase", _scroll_phase)

class_name Hyperspace
extends Swarm

## A star field rushing past the eye, drawn as streaks.
##
## Stars live in a tube ahead of the viewer. Each one holds a fixed direction
## `(x, y)` and a depth `z`, and only the depth changes: the star walks towards the
## eye and its projection `xy / z` runs away from the centre of the screen, slowly
## at first and then very fast. That acceleration is the whole effect. Nothing here
## animates a streak growing longer — the streak grows because the star is nearer.
##
## CHAOS swerves the vanishing point and lets each star keep its own pace, so the field
## stops moving as one block. At 0 it flies dead ahead. See `Swarm` for what it shares
## with the curves and the characters.

## Depth at which a star has passed the eye and is recycled. Not 0: the projection
## divides by it, and the last few centimetres are off screen in any case.
const NEAR := 0.04

## Depths crossed per second. At 1 a star takes about a second to come the whole way.
@export var approach: float = 1.0
## How long a trail to draw, in **seconds of travel**. It is a shutter speed, not a
## length: the same setting gives short dashes at low speed and long streaks at high
## speed, which is what the eye expects and one less setting to ride during a set.
@export var shutter: float = 0.12
## Radius of the tube at the far plane, in half-screens. Small keeps the stars
## coming straight at you; large starts them wide and throws them past the corners.
@export var field: float = 0.7
@export var line_width: float = 2.0

var _time: float = 0.0
var _x: PackedFloat32Array = []
var _y: PackedFloat32Array = []
var _z: PackedFloat32Array = []
## Per-star pace offset in [-0.5, 0.5], scaled by CHAOS and otherwise unused.
var _wobble: PackedFloat32Array = []


func _resize(size: int):
	_x.resize(size)
	_y.resize(size)
	_z.resize(size)
	_wobble.resize(size)


func _spawn(index: int):
	_launch(index, randf())


## Places a star on a fresh line of sight at depth `depth`. Called both to build the
## field and to recycle a star that has gone past the eye.
func _launch(index: int, depth: float):
	# sqrt of a uniform draw spreads the stars evenly over the disc. Without it
	# they crowd the axis, where they also happen to move the least, and the middle
	# of the screen silts up.
	var radius := sqrt(randf()) * field
	var angle := randf() * TAU
	_x[index] = cos(angle) * radius
	_y[index] = sin(angle) * radius
	_z[index] = depth
	_hues[index] = randf()
	_wobble[index] = randf() - 0.5


func _process(delta: float):
	_time += delta
	var rate := approach * speed_scale
	for i in range(count):
		_z[i] -= delta * rate * (1.0 + _wobble[i] * chaos * 1.5)
		# Both ends wrap, so a negative SPEED backs the field out again rather than
		# emptying the screen: the show reverses everything else the same way.
		if _z[i] <= NEAR:
			_launch(i, 1.0)
		elif _z[i] > 1.0:
			_launch(i, NEAR)
	queue_redraw()


func _draw():
	if not _drawable():
		return

	var viewport := get_viewport_rect().size
	# The projection is expressed in half-screens, so a field set for a 16:9 wall
	# reads the same on a 4:3 one.
	var unit := viewport.y / 2.0
	var centre := viewport / 2.0
	if chaos > 0.0:
		# The vanishing point wanders. It is the one thing that stops the effect
		# reading as a screensaver: a ship on a heading, not a fixed tunnel.
		centre += Vector2(sin(_time * 0.7), cos(_time * 0.53)) * chaos * 0.25 * unit

	var rate := approach * speed_scale
	for i in range(count):
		var z := _z[i]
		# Where the star was `shutter` seconds ago. Signed, so the trail sits behind
		# the star whichever way the field is running.
		var tail := maxf(NEAR, z + shutter * rate * (1.0 + _wobble[i] * chaos * 1.5))
		var dir := Vector2(_x[i], _y[i]) * unit

		# Fade in over the far quarter of the tube. A star switched on at full
		# brightness pops, and with a hundred of them recycling the whole field
		# twinkles at the back.
		var tint := palette.resolve(_hues[i])
		tint.a = smoothstep(1.0, 0.75, z)
		if tint.a <= 0.004:
			continue
		# Perspective on the thickness as well: a streak about to pass the ear is
		# wider than one still at the back.
		var width := line_width * clampf(0.6 / (z + 0.4), 0.5, 2.0)

		var head := centre + dir / z
		var back := centre + dir / tail
		if halo_amount > 0.0:
			for ring in Halo.RINGS:
				draw_line(back, head, Halo.ring_color(ring, tint, halo_amount),
					width + ring[0] * halo_amount)
		draw_line(back, head, tint, width)

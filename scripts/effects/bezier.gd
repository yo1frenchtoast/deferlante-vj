class_name Bezier
extends Swarm

## Cubic curves that bounce around the screen, in the manner of the old Windows
## screensaver.
##
## Each curve is four control points, and each point is a ball with a velocity that
## bounces off the edges of the picture. The curve is whatever those four balls
## happen to describe: it folds, unfolds and loops without anything being animated
## as a shape.
##
## The effect keeps **no history**. The ghost of the old screensaver — the same curve
## repeated a little further back — is the TRAIL setting's job (`motion_blur.gd`),
## which echoes everything in the picture and does it for one pass instead of one
## copy per curve. Here a curve is drawn once, where it is now.
##
## CHAOS lets the points accelerate and hang back independently, so the curve stops
## moving as one body. At 0 every point keeps its own steady pace.
##
## See `Swarm` for what it shares with the stars and the characters.

## Points sampled along each curve. Enough that a tight loop still reads as a curve
## at 4K, few enough that twelve curves and their halos stay a trifle.
const SEGMENTS := 48
## Control points per curve. A cubic: the two in the middle pull, the two at the ends
## hold.
const POINTS := 4
## Slowest and fastest a point travels, in screens per second. A point is never
## still: a curve with a stationary end looks like a fault, not a choice.
const SPEED_MIN := 0.12
const SPEED_MAX := 0.34

## How fast the points travel, as a multiple of their own pace. The global SPEED
## scales it again, and a negative one runs the curves backwards.
@export var pace: float = 1.0
@export var line_width: float = 2.0
## How much of each curve is drawn, as a fraction of its whole length, taken from the
## middle. 1 is the full curve between its two end points; a small value leaves a short
## stretch of it, which still follows every fold of the four points. The control
## points keep moving the whole time, so this is a window on the curve and not a
## smaller curve. Above 1 the curve is carried on past its two end points, along the
## line the polynomial already draws: it reaches for the edges of the picture and
## leaves them, which is the point of asking for it.
@export_range(0.05, 2.0) var length: float = 1.0

## Control points, `POINTS` per curve, in screens (0..1 both ways). Kept off pixels so
## a resize of the window does not leave the curves outside the picture.
var _pos: PackedVector2Array = []
## Velocity of each point, in screens per second.
var _vel: PackedVector2Array = []
## Per-point pace offset in [-0.5, 0.5], scaled by CHAOS and otherwise unused.
var _wobble: PackedFloat32Array = []


func _resize(size: int):
	_pos.resize(size * POINTS)
	_vel.resize(size * POINTS)
	_wobble.resize(size * POINTS)


## Places curve `index` at random, with four points each heading its own way.
func _spawn(index: int):
	for k in range(POINTS):
		var at := index * POINTS + k
		_pos[at] = Vector2(randf(), randf())
		_vel[at] = Vector2.from_angle(randf() * TAU) * randf_range(SPEED_MIN, SPEED_MAX)
		_wobble[at] = randf() - 0.5
	_hues[index] = randf()


func _process(delta: float):
	var step := minf(delta, MAX_STEP) * pace * speed_scale
	for at in range(count * POINTS):
		var moved := _pos[at] + _vel[at] * step * (1.0 + _wobble[at] * chaos * 1.5)
		# Reflect rather than clamp: a point that is pinned to the wall for a frame
		# is a point that sticks, and a row of them draws a straight edge.
		var v := _vel[at]
		if moved.x < 0.0 or moved.x > 1.0:
			moved.x = clampf(-moved.x if moved.x < 0.0 else 2.0 - moved.x, 0.0, 1.0)
			v.x = -v.x
		if moved.y < 0.0 or moved.y > 1.0:
			moved.y = clampf(-moved.y if moved.y < 0.0 else 2.0 - moved.y, 0.0, 1.0)
			v.y = -v.y
		_pos[at] = moved
		_vel[at] = v
	_drift_hues(delta)
	queue_redraw()


func _draw():
	if not _drawable():
		return

	var size := get_viewport_rect().size
	var curve := PackedVector2Array()
	curve.resize(SEGMENTS + 1)
	# Centred on the curve, so shortening it trims both ends and leaves the bulge,
	# which is what the eye reads as the curve, where it is.
	var from := (1.0 - length) / 2.0
	for i in range(count):
		var base := i * POINTS
		var a := _pos[base] * size
		var b := _pos[base + 1] * size
		var c := _pos[base + 2] * size
		var d := _pos[base + 3] * size
		for s in range(SEGMENTS + 1):
			curve[s] = a.bezier_interpolate(b, c, d, from + length * float(s) / SEGMENTS)

		var tint := palette.resolve(_hues[i])
		if halo_amount > 0.0:
			for ring in Halo.RINGS:
				draw_polyline(curve, Halo.ring_color(ring, tint, halo_amount),
					line_width + ring[0] * halo_amount)
		draw_polyline(curve, tint, line_width)

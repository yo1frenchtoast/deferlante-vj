class_name SliceGlitch
extends ScreenPass

## Full-screen pass that tears the picture into sliding bands.
##
## It sits above the wave and below the aberration: the tear cuts the rippled picture,
## and the fringes are put on what is left.

## How many bands the picture is cut into.
var bands: float = 12.0:
	set(value):
		bands = value
		_apply()
## How many times a second the tear changes into a new one. The global SPEED scales it,
## and at 0 the tear holds still.
var rate: float = 8.0

var _clock: float = 0.0


func _send():
	_shader("strength", _drawn)
	_shader("bands", bands)


func _process(delta: float):
	if not rect.visible:
		return
	_clock += absf(speed_scale) * rate * delta
	# A new tear each time the clock passes a whole number. Wrapped, so that the value
	# a shader hashes never grows large enough to lose its precision.
	_shader("seed", fposmod(floorf(_clock), 997.0))

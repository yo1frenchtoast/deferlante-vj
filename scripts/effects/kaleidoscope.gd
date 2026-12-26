class_name Kaleidoscope
extends ScreenPass

## Full-screen pass that folds the image into symmetrical wedges.
##
## The fold is off or on, so the amount is the visibility of the pass and nothing else —
## the shader has no blend to feed.

var segments: int = 6:
	set(value):
		segments = value
		_apply()
## Signed. CHAOS unsettles the pace of it.
var spin: float = 0.0

var _rotation: float = 0.0
var _time: float = 0.0


func _send():
	_shader("segments", segments)


func _process(delta: float):
	if not rect.visible or spin == 0.0:
		return
	var scaled_delta := delta * speed_scale
	_time += scaled_delta
	# Chaos unsettles the pace of the fold, never starts it: at ROTATION 0 the mirror
	# stays still whatever the chaos. Two waves that do not share a period keep the
	# wander from ever repeating, and at 1 the swing is wide enough to take the rate
	# through zero — the mirror stalls and turns back the other way.
	var wander := sin(_time * 0.9) * 0.6 + sin(_time * 2.3 + 1.7) * 0.4
	var rate := spin * (1.0 + wander * chaos * 2.0)
	_rotation += scaled_delta * rate
	_shader("rotation", _rotation)

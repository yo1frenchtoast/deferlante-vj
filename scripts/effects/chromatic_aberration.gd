class_name ChromaticAberration
extends ScreenPass

## Full-screen pass that splits the colour channels apart at the edges.
##
## It sits above the mirror, so the fold is already in the image it reads: the fringes
## follow the mirrored shapes, where a pass below the mirror would be folded into
## symmetrical fringes that no lens would make.

## The most a channel moves, at amount 1, as a fraction of the screen height: 32 pixels
## on a 1080 p screen. The top of a slider should be too much; the middle is where the
## set lives.
const MAX_SHIFT := 0.03

## 0 moves the channels the same way everywhere, 1 spreads them from the centre.
var radial: float = 0.0:
	set(value):
		radial = value
		_apply()
## The direction of the uniform part, in turns: 0 to 1 is once round.
var angle: float = 0.0:
	set(value):
		angle = value
		_apply()


func _send():
	_shader("shift", _drawn * MAX_SHIFT)
	_shader("radial", radial)
	_shader("angle", angle * TAU)

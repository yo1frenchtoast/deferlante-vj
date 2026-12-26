class_name Wave
extends ScreenPass

## Full-screen pass that makes the picture ripple.
##
## It sits above the mirror, so the fold is already in the image it reads and the
## ripple runs across the whole kaleidoscope, and below the aberration, so the fringes
## follow the waves rather than being waved themselves.

## The most a point is pulled, at amount 1, as a fraction of the screen: 77 pixels on a
## 1920 wide one. The top of a slider should be too much.
const MAX_AMPLITUDE := 0.04
## A wave at speed 1 travels this many turns of phase a second.
const TURNS_PER_SECOND := 0.5

## Waves across the height of the screen.
var count: float = 4.0:
	set(value):
		count = value
		_apply()
## Signed: which way the waves travel, and how fast. 0 holds them still.
var speed: float = 0.3

var _phase: float = 0.0


func _send():
	_shader("amplitude", _drawn * MAX_AMPLITUDE)
	_shader("count", count)


func _process(delta: float):
	if not rect.visible or speed == 0.0:
		return
	_phase += speed * speed_scale * TURNS_PER_SECOND * TAU * delta
	# Kept small: a phase that grows for an hour loses the precision a sine needs.
	_phase = fposmod(_phase, TAU * 4.0)
	_shader("phase", _phase)

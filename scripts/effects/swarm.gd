class_name Swarm
extends Node2D

## Base of the effects made of `count` small things, all drawn in one canvas item:
## stars, curves, characters.
##
## One canvas item rather than a `Line2D` per element: at 300 stars that is 300 nodes
## and 300 halos saved, and nothing here has a shape worth keeping between frames. The
## elements live in packed arrays, one per property, with the same index throughout.
##
## A swarm writes four things: `_resize()` sizes its arrays, `_spawn()` fills one line
## of them, `_process()` moves everything and `_draw()` draws it. Start `_draw()` with
## `if not _drawable(): return`, and take each element's colour from `palette`.

## A frame longer than this is a hitch, not a long step. Without the cap a stall flings
## everything a whole screen at once and it crosses the edge twice.
const MAX_STEP := 0.1

## How many. 0 switches the effect off outright — no work, no draw.
var count: int = 0:
	set(value):
		# Only a real change rebuilds. A preset crossfade writes every setting on every
		# frame, and most of those writes land on the number already there: without this
		# the whole swarm was respawned sixty times a second.
		var wanted := maxi(0, value)
		if wanted == count:
			return
		count = wanted
		if is_inside_tree():
			_rebuild()
## How fast the colours slide through the palette, in turns of the wheel per ten
## seconds. 0 leaves each element the colour it was born with.
var hue_drift: float = 0.0

## Mirrors of the global settings: GLOW, SPEED and CHAOS.
var halo_amount: float = 0.0
var speed_scale: float = 1.0
var chaos: float = 0.0
## Shared reference to the colour state: nothing is copied.
var palette: Palette

var _hues: PackedFloat32Array = []


func _ready():
	material = Halo.additive()
	_rebuild()


func use_palette(p: Palette):
	palette = p


func randomize_look():
	for i in range(count):
		_hues[i] = randf()


## Only the elements that are new get placed. Resizing keeps what the arrays already
## hold, so a count that moves during a crossfade does not teleport the ones on screen.
func _rebuild():
	var had := _hues.size()
	_hues.resize(count)
	_resize(count)
	for i in range(had, count):
		_spawn(i)
	# A swarm of nothing must not cost a frame of anything.
	set_process(count > 0)
	queue_redraw()


## Sizes every array the effect keeps. `_hues` is already done.
func _resize(_size: int):
	pass


## Places element `index` at random, its hue included.
func _spawn(_index: int):
	pass


func _drawable() -> bool:
	return count > 0 and palette != null


func _drift_hues(delta: float):
	if hue_drift <= 0.0:
		return
	var slide := delta * hue_drift * 0.1
	for i in range(count):
		_hues[i] = fposmod(_hues[i] + slide, 1.0)

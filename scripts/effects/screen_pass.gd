class_name ScreenPass
extends CanvasLayer

## Base of every full-screen pass: a `ColorRect` named `Rect` that carries a shader,
## switched on by one amount.
##
## At 0 a pass is genuinely switched off rather than left running as an identity: it
## covers the whole screen, and the machine in the room is often the weakest one the
## show ever runs on.
##
## The passes stack by `layer`, in `main.tscn`: trail (-1, under the strokes), mirror
## (0), wave (1), slices (2), aberration (3). Each one reads the picture the passes
## under it made. All of them sit below the settings panel: the sliders are not part
## of the picture.
##
## A pass writes `_send()`, and calls `_apply()` whenever one of its settings moves. It
## overrides `_running()` only if something besides the amount can switch it on.

@onready var rect: ColorRect = $Rect

## The setting, 0 to 1.
var amount: float = 0.0:
	set(value):
		amount = value
		draw_amount(value)
## Mirrors of the global SPEED and CHAOS. Every pass is given them; one that has no use
## for them ignores them.
var speed_scale: float = 1.0
var chaos: float = 0.0

## What is on screen: `amount`, plus whatever the sound is adding to it this frame.
var _drawn: float = 0.0


func _ready():
	_apply()


## What the sound writes: the strength that is *drawn*, which is not the setting. The
## setting stays what the slider says, and writing it puts the drawing back.
## A pass is added to, not multiplied: its ordinary state is off, and a kick that could
## only scale a zero would never show.
func draw_amount(value: float):
	_drawn = clampf(value, 0.0, 1.0)
	_apply()


func _apply():
	rect.visible = _running()
	if rect.visible:
		_send()


func _running() -> bool:
	return _drawn > 0.0


## Hands the settings to the shader. Only called while the pass is on.
func _send():
	pass


func _shader(parameter: StringName, value: Variant):
	(rect.material as ShaderMaterial).set_shader_parameter(parameter, value)

class_name Letters
extends Swarm

## Plain letters, turning as they drift across the picture.
##
## Each letter is a character, a place on the screen, a colour and a rate of its own.
## SPIN is shared the way the lasers' is: one signed setting, whose sign turns every
## letter the same way and whose size sets how fast. What stays a letter's own is its
## share of that speed, so a field of them never turns in lockstep.
##
## Like the curves it keeps no history: the ghost is the TRAIL setting's job. See `Swarm`
## for what it shares with them.

## The faces, in the order of the FONT setting. Bundled with the show: a system font
## would make the same set look different on every machine it plays on.
const FONTS := [
	"res://fonts/Lato-Hairline.ttf",
	"res://fonts/Lato-Black.ttf",
	"res://fonts/LiberationMono-Bold.ttf",
	"res://fonts/LiberationSerif-Bold.ttf",
	"res://fonts/LiberationSerif-Italic.ttf",
]
## Names shown for the faces. The same in every language, so not translated.
const FONT_NAMES := ["HAIRLINE", "BLACK", "MONO", "SERIF", "ITALIC"]
const LOWER := "abcdefghijklmnopqrstuvwxyz"
const UPPER := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
## Drawn alongside the letters, whatever the case. No 0: it reads as an O.
const DIGITS := "123456789"
## A letter's share of the shared speed, at the slowest and the fastest.
const RATE_MIN := 0.35
const RATE_MAX := 1.0
## Slowest and fastest a letter drifts, in screens per second at MOVE = 1.
const DRIFT_MIN := 0.04
const DRIFT_MAX := 0.12
## Turns per second at SPIN = 1 and a share of 1.
const TURNS := 0.25
## How far CHAOS swings a letter's pace about its own, at CHAOS 1. Under 1 so the
## pace never reaches zero: at 1 a letter coming up on the slow angle slowed down
## the closer it got and never passed it, and stayed frozen there.
const CHAOS_SWAY := 0.8

## Height of a letter, as a fraction of the picture's height.
@export var letter_size: float = 0.2
## Signed, like the lasers': the sign is the direction of every letter.
@export var spin: float = 0.6
## How fast the letters travel, as a multiple of their own pace. 0 leaves them where
## they were put, turning on the spot. The global SPEED scales it too.
@export var travel: float = 0.5
## 0 lower case, 1 capitals, 2 either, drawn at random for each letter.
@export var letter_case: int = 1:
	set(value):
		if value == letter_case:
			return
		letter_case = value
		if is_inside_tree():
			_reroll_chars()
@export var font_index: int = 0:
	set(value):
		font_index = clampi(value, 0, FONTS.size() - 1)
		queue_redraw()

## Place of each letter in screens (0..1 both ways).
var _pos: PackedVector2Array = []
var _vel: PackedVector2Array = []
var _angle: PackedFloat32Array = []
var _rate: PackedFloat32Array = []
## Per letter: a draw in [0, 1) that picks its character and its case.
var _pick: PackedFloat32Array = []
var _chars: PackedStringArray = []
var _fonts: Array = []


func _ready():
	for path in FONTS:
		_fonts.append(load(path))
	super()


func _resize(size: int):
	_pos.resize(size)
	_vel.resize(size)
	_angle.resize(size)
	_rate.resize(size)
	_pick.resize(size)
	_chars.resize(size)


func _spawn(index: int):
	_pos[index] = Vector2(randf_range(0.05, 0.95), randf_range(0.08, 0.92))
	_vel[index] = Vector2.from_angle(randf() * TAU) * randf_range(DRIFT_MIN, DRIFT_MAX)
	_angle[index] = randf() * TAU
	_rate[index] = randf_range(RATE_MIN, RATE_MAX)
	_hues[index] = randf()
	_pick[index] = randf()
	_chars[index] = _char_for(index)


func _char_for(index: int) -> String:
	var letters := LOWER
	if letter_case == 1:
		letters = UPPER
	elif letter_case == 2 and fmod(_pick[index] * 7.0, 1.0) < 0.5:
		letters = UPPER
	# Digits take their share of the draw: 9 out of 35 in either case.
	var pool := letters + DIGITS
	return pool[int(_pick[index] * pool.length()) % pool.length()]


func _reroll_chars():
	for i in range(count):
		_chars[i] = _char_for(i)
	queue_redraw()


func randomize_look():
	for i in range(count):
		_hues[i] = randf()
		_pick[i] = randf()
		_pos[i] = Vector2(randf_range(0.05, 0.95), randf_range(0.08, 0.92))
	_reroll_chars()


func _process(delta: float):
	var step := minf(delta, MAX_STEP) * speed_scale * spin * TAU * TURNS
	for i in range(count):
		_angle[i] = fposmod(_angle[i] + step * _rate[i] * (1.0 + chaos * CHAOS_SWAY * sin(_angle[i] * 3.0)),
			TAU)
	var run := minf(delta, MAX_STEP) * speed_scale * travel
	if run != 0.0:
		for i in range(count):
			var moved := _pos[i] + _vel[i] * run
			var v := _vel[i]
			# Reflect inside the margins the letters are placed in, so a letter turns
			# back before it leaves the picture rather than after.
			if moved.x < 0.05 or moved.x > 0.95:
				moved.x = clampf(moved.x, 0.05, 0.95)
				v.x = -v.x
			if moved.y < 0.08 or moved.y > 0.92:
				moved.y = clampf(moved.y, 0.08, 0.92)
				v.y = -v.y
			_pos[i] = moved
			_vel[i] = v
	_drift_hues(delta)
	queue_redraw()


func _draw():
	if not _drawable():
		return
	var font: Font = _fonts[font_index]
	var view := get_viewport_rect().size
	var px := maxi(8, int(view.y * letter_size))
	var up := font.get_ascent(px)
	var down := font.get_descent(px)
	for i in range(count):
		var ch := _chars[i]
		var half := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / 2.0
		# Turn about the middle of the line box, so the letter stays where it was put.
		draw_set_transform(_pos[i] * view, _angle[i], Vector2.ONE)
		var at := Vector2(-half, (up - down) / 2.0)
		var tint := palette.resolve(_hues[i])
		if halo_amount > 0.0:
			for ring in Halo.RINGS:
				font.draw_string_outline(get_canvas_item(), at, ch, HORIZONTAL_ALIGNMENT_LEFT,
					-1, px, int(ring[0] * halo_amount * 0.5),
					Halo.ring_color(ring, tint, halo_amount))
		font.draw_string(get_canvas_item(), at, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

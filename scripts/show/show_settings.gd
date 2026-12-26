class_name ShowSettings
extends RefCounted

## The list of settings, and what each one drives. **This is the file to edit to add
## one**: a line here creates the slider, the keyboard row, the OSC address, the REST
## endpoint, the row on the phone and the Chataigne command in one go. Its words go in
## `lang.gd`. See `docs/developing.md`, "Add a setting".
##
## The first argument is the OSC address, which never changes. What appears on screen
## comes from `Lang`, keyed by that same address. Order counts: it is the order every
## surface shows the settings in, and the order they are applied in at start-up.
##
## Three ways to declare one:
##   - `_prop()` writes a property on an object. It is the ordinary case, and the one to
##     aim for: give the effect a property with a setter rather than a function here.
##   - `_choice()` does the same for a setting made of named choices.
##   - `_fn()` calls something, for the few that need logic.

## Out of the auto-pilot's reach: tempo, glow and colour are decisions — the room, the
## track — rather than variations to be subjected to.
##
## `spot/track`, `spot/handback` and `spot/manual` are here for a second reason: they are
## the feel of the operator's handle, not a look. Rolling the tracking speed while a hand
## is on the stick changes how the beam answers mid-follow, and rolling the hand-back
## delay decides how long the beam sits still afterwards.
const NOT_RANDOMIZABLE := [
	"global/speed", "global/randomizer", "global/glow", "global/recall", "global/panel",
	"global/autodim",
	"color/mode", "color/cycle", "color/saturation", "color/red", "color/green", "color/blue",
	"spot/manual", "spot/track", "spot/handback",
	"audio/reactivity", "audio/randomizer",
]

const OFF_ON := ["mode.off", "mode.on"]

var _show: VJController
var _registry: ParamRegistry
var _section: String = ""


func _init(show: VJController, registry: ParamRegistry):
	_show = show
	_registry = registry


func declare():
	_global()
	_color()
	_mirror()
	_effects()
	_lasers()
	_spot()
	_audio()
	_sphere()
	_warp()
	_bezier()
	_letters()
	for slug in NOT_RANDOMIZABLE:
		_registry.find(slug).randomizable = false


# --------------------------------------------------------------------------
# The settings, one function per section
# --------------------------------------------------------------------------

func _global():
	_section = "section.global"
	_fn("global/speed", -3, 3, 0.05, 1.0, _to_all("speed_scale"), true)
	_fn("global/chaos", 0, 1, 0.02, 0.0, _to_all("chaos"))
	_fn("global/randomizer", 0, 1, 0.02, 0.0, _show.autopilot.set_amount)
	# No longer the post-process glow: each stroke draws its own wide, faint echo (see
	# `halo.gd`). Off by default: with a haze machine the beam is diffused physically, and
	# adding a software halo on top only softens the edges.
	_fn("global/glow", 0, 2, 0.05, 0.0, _to_instruments("halo_amount"))
	_prop("global/recall", 0, 10, 0.1, 0.0, _show.presets, "recall_time")
	_fn("global/panel", 0.05, 1, 0.05, 1.0, _show.panel.set_brightness)
	_choice("global/autodim", OFF_ON, 1, _show, "autodim")


func _color():
	_section = "section.color"
	_choice("color/mode", ["mode.random", "mode.cycle", "mode.manual"], 0, _show.palette, "mode")
	_prop("color/cycle", 0, 1, 0.02, 0.2, _show.palette, "cycle_speed")
	_prop("color/saturation", 0, 1, 0.02, 0.7, _show.palette, "saturation")
	_fn("color/red", 0, 1, 0.02, 1.0, _set_channel.bind(0)).tint = Color(1, 0.45, 0.4)
	_fn("color/green", 0, 1, 0.02, 0.25, _set_channel.bind(1)).tint = Color(0.45, 1, 0.5)
	_fn("color/blue", 0, 1, 0.02, 0.1, _set_channel.bind(2)).tint = Color(0.5, 0.65, 1)


func _mirror():
	_section = "section.mirror"
	# Off or on, with nothing in between. The cross-fade that used to live here was
	# `mix(image, folded, amount)`, and on additive neon over black that is the wrong
	# operator: at 0.5 it gives the whole image at half brightness plus the whole
	# fold at half brightness. On a monitor that reads as a mirror opening. Through a
	# projector into haze, which has no contrast to spare, it reads as a washed-out
	# ghost. The pad has written 0 or 1 here since the day it got a mirror button.
	_choice("mirror/effect", OFF_ON, 0, _show.kaleido, "amount")
	_prop("mirror/segments", 2, 16, 1, 5.0, _show.kaleido, "segments")
	_prop("mirror/rotation", -1, 1, 0.02, 0.0, _show.kaleido, "spin", true)


func _effects():
	_section = "section.blur"
	# One setting, and it is the exposure time. What a longer trail does to the look
	# is not a second decision to be made here: the strokes on screen already carry
	# their own speed, and the blur only says how long the eye is allowed to keep
	# them. A second slider for the strength of the ghost would be a second way of
	# saying the same thing, out of step with the first.
	_prop("blur/amount", 0, 1, 0.02, 0.0, _show.blur, "amount")

	# The section holds every full-screen effect, and started as the motion blur
	# alone. Its key, `section.blur`, and TRAIL's address, `blur/amount`, kept their
	# names: one is written into saved panel layouts and the other is mapped in
	# consoles. What the operator reads is EFFECTS. The effects that came after it
	# live under `fx/`, so that one shuffle can roll them together.
	#
	# Off by default: a show saved before these existed comes up unchanged.
	_prop("fx/tunnel", -1, 1, 0.02, 0.0, _show.blur, "tunnel", true)
	_prop("fx/tunnel_twist", -1, 1, 0.02, 0.0, _show.blur, "twist", true)
	_prop("fx/wave", 0, 1, 0.02, 0.0, _show.wave, "amount")
	_prop("fx/wave_count", 1, 16, 0.5, 4.0, _show.wave, "count")
	_prop("fx/wave_speed", -1, 1, 0.05, 0.3, _show.wave, "speed", true)
	_prop("fx/slice", 0, 1, 0.02, 0.0, _show.slices, "amount")
	_prop("fx/slice_bands", 2, 40, 1, 12.0, _show.slices, "bands")
	_prop("fx/slice_rate", 1, 30, 1, 8.0, _show.slices, "rate")
	_prop("fx/aberration", 0, 1, 0.02, 0.0, _show.aberration, "amount")
	_prop("fx/aberration_radial", 0, 1, 0.02, 0.0, _show.aberration, "radial")
	_prop("fx/aberration_angle", 0, 1, 0.01, 0.0, _show.aberration, "angle")


func _lasers():
	_section = "section.lasers"
	_prop("lasers/count", 0, 40, 1, _show.laser_count, _show.rig, "count")
	_prop("lasers/width", 1, 24, 0.5, 5.0, _show.rig, "width")
	_prop("lasers/length", 0.1, 2, 0.05, 1.0, _show.rig, "length")
	_prop("lasers/spin", -1, 1, 0.05, 1.0, _show.rig, "spin", true)
	_prop("lasers/parallel", 0, 1, 0.02, 0.0, _show.rig, "align")
	_prop("lasers/scroll", -1, 1, 0.02, 0.0, _show.rig, "scroll", true)


func _spot():
	_section = "section.spot"
	var circle := _show.circle
	_prop("spot/radius", 20, 600, 5, 200.0, circle, "base_radius")
	_prop("spot/pulse", 0, 300, 5, 25.0, circle, "fluctuation_range")
	_prop("spot/width", 1, 24, 0.5, 3.0, circle, "line_width")
	_prop("spot/speed", 0, 2, 0.05, 0.5, circle, "seek_speed")
	_prop("spot/hold", 0, 3, 0.05, 1.8, circle, "hold_time")
	_prop("spot/shake", 0, 3, 0.05, 0.4, circle, "wobble_amount")
	_prop("spot/frequency", 0, 20, 0.5, 6.0, circle, "wobble_speed")
	_prop("spot/spread", 0, 1, 0.02, 0.35, circle, "spread_amount")
	# The shutter. Both default to the full circle, so no show that exists changes.
	_prop("spot/arcs", 1, 12, 1, 1.0, circle, "arcs")
	_prop("spot/length", 0.05, 1, 0.01, 1.0, circle, "arc_length")
	_prop("spot/spin", -1, 1, 0.05, 0.0, circle, "spin", true)
	_prop("spot/glitch", 0, 0.05, 0.001, 0.0, circle, "glitch_chance")
	# Locked to the stick, or free to go hunting again after the hand-back delay.
	_choice("spot/manual", ["mode.auto", "mode.manual_lock"], 0, circle, "manual_lock")
	_prop("spot/track", 0.2, 3, 0.05, 0.9, circle, "track_speed")
	_prop("spot/handback", 2, 120, 1, 30.0, circle, "manual_hold")


func _audio():
	_section = "section.audio"
	_prop("audio/reactivity", 0, 1, 0.02, 0.0, _show.modulation, "react")
	_prop("audio/punch", 0, 1, 0.02, 0.35, _show.audio, "punch")
	# Ranges deliberately past the point of good taste. The envelope now pulses
	# rather than swells, which makes each hit shorter as well as sharper, and a
	# ceiling that stopped at something reasonable meant the top of the slider was
	# merely brisk. The top of a slider should be too much; the middle is where the
	# set lives.
	# In the order the ear takes them, low to high, which is also the order the
	# vu-metre draws them. They used to run mids, bass, treble — the order they were
	# written in — and reading the panel meant translating every time.
	_amount("audio/spot", 12, 0.05, 2.5)
	# The one band shared by two effects. Four effects and three bands leave no
	# choice, and the kick is where a jump to light speed belongs. What the doc
	# below warns against is two effects breathing on the same *property*: the
	# spotlight takes the bass as a size, the star field takes it as a speed, and
	# the two read as separate layers rather than as one pump.
	_amount("audio/warp", 12, 0.05, 2.5)
	# Off by default, unlike the four beside it: they arrived with the sound, and this
	# came after — a show that already had REACTIVITY up must not find its kick
	# throwing fringes it never asked for.
	_amount("audio/aberration", 12, 0.05, 0.0)
	_amount("audio/slice", 12, 0.05, 0.0)
	_amount("audio/lasers", 12, 0.05, 2.5)
	_amount("audio/sphere", 12, 0.05, 2.5)
	# Not a multiplier like the four above: the sound does not scale a setting here,
	# it hits SHUFFLE. So this one is the chance that a kick rolls the show, and it
	# starts at 0 — a show saved before this existed comes up with the auto-pilot on
	# its own clock, the way it was left.
	_amount("audio/randomizer", 1, 0.02, 0.0)


func _sphere():
	_section = "section.sphere"
	var sphere := _show.sphere
	_prop("sphere/count", 0, 80, 1, 14.0, sphere, "circle_count")
	_prop("sphere/size", 0.03, 0.8, 0.01, 0.13, sphere, "circle_size")
	_prop("sphere/sides", 0, 12, 1, 0.0, sphere, "sides")
	_prop("sphere/radius", 100, 800, 10, 400.0, sphere, "sphere_radius")
	_prop("sphere/spin", -1, 1, 0.05, 0.6, sphere, "spin", true)
	_prop("sphere/depth", 1.2, 10, 0.1, 2.0, sphere, "eye_distance")
	_prop("sphere/width", 1, 24, 0.5, 3.0, sphere, "line_width")
	_prop("sphere/glass", 0, 1, 0.02, 0.0, sphere, "back_dim")
	_prop("sphere/flat", 0, 1, 0.02, 0.0, sphere, "flatness")


func _warp():
	_section = "section.warp"
	var warp := _show.warp
	# Off by default, unlike the sphere. This effect arrived after nine preset slots
	# had been filled on machines already in use, and a preset saved before it
	# existed carries no value for it. One that lit itself up on launch would appear
	# in every one of those shows, uninvited, until each was saved again.
	_prop("warp/count", 0, 400, 5, 0.0, warp, "count")
	_prop("warp/speed", 0, 4, 0.05, 1.0, warp, "approach")
	_prop("warp/streak", 0, 0.4, 0.01, 0.12, warp, "shutter")
	_prop("warp/width", 0.5, 12, 0.5, 2.0, warp, "line_width")
	_prop("warp/spread", 0.1, 2, 0.05, 0.7, warp, "field")


func _bezier():
	_section = "section.bezier"
	var curves := _show.curves
	# Off by default, for the reason given under HYPERSPACE: a preset saved before this
	# effect existed carries no value for it, and one that lit itself on recall would
	# put curves in every show already filled.
	_prop("bezier/count", 0, 12, 1, 0.0, curves, "count")
	_prop("bezier/speed", 0, 4, 0.05, 1.0, curves, "pace")
	_prop("bezier/length", 0.05, 2, 0.01, 1.0, curves, "length")
	_prop("bezier/width", 0.5, 12, 0.5, 2.0, curves, "line_width")
	_prop("bezier/drift", 0, 1, 0.02, 0.3, curves, "hue_drift")


func _letters():
	_section = "section.letters"
	var letters := _show.letters
	# Off by default, for the reason given under CURVES.
	_prop("letters/count", 0, 40, 1, 0.0, letters, "count")
	_prop("letters/size", 0.03, 0.8, 0.01, 0.2, letters, "letter_size")
	_prop("letters/spin", -1, 1, 0.05, 0.6, letters, "spin", true)
	_prop("letters/travel", 0, 3, 0.05, 0.5, letters, "travel")
	_choice("letters/font", Letters.FONT_NAMES, 0, letters, "font_index").translate_choices = false
	_choice("letters/case", ["case.lower", "case.upper", "case.mixed"], 1, letters, "letter_case")
	_prop("letters/drift", 0, 1, 0.02, 0.2, letters, "hue_drift")


# --------------------------------------------------------------------------
# Ways to declare one
# --------------------------------------------------------------------------

## A setting that writes a property. `signed` means that the sign is a direction, shown
## as an arrow, rather than a smaller number.
func _prop(slug: String, mn: float, mx: float, step: float, value: float,
		target: Object, property: StringName, signed: bool = false) -> VJParam:
	# `Object.set()` says nothing about a property that does not exist: the slider moves
	# and drives nothing, which looks like a broken effect rather than a typo.
	assert(property in target, "%s drives %s, which its target does not have" % [slug, property])
	return _fn(slug, mn, mx, step, value, func(v): target.set(property, v), signed)


## A setting made of named choices, whose value is the place in the list. The names are
## `Lang` keys, unless the caller turns `translate_choices` off.
func _choice(slug: String, names: Array, value: int, target: Object,
		property: StringName) -> VJParam:
	var p := _prop(slug, 0, names.size() - 1, 1, value, target, property)
	p.choices = PackedStringArray(names)
	return p


## How far one band of the sound pushes one effect. The key in `AudioModulation.amounts`
## is the last part of the address.
func _amount(slug: String, mx: float, step: float, value: float) -> VJParam:
	var key := slug.get_slice("/", 1)
	var modulation := _show.modulation
	assert(modulation.amounts.has(key), "%s scales nothing in AudioModulation" % slug)
	return _fn(slug, 0, mx, step, value, func(v): modulation.amounts[key] = v)


## A setting that needs logic. Returns the parameter so it can be refined on the spot.
func _fn(slug: String, mn: float, mx: float, step: float, value: float,
		apply: Callable, signed: bool = false) -> VJParam:
	var p := VJParam.new(slug, mn, mx, step, value, apply, signed)
	p.section = _section
	_registry.add(p)
	return p


# --------------------------------------------------------------------------
# What the ones with logic do
# --------------------------------------------------------------------------

## Writes the same property on every effect and every pass.
func _to_all(property: StringName) -> Callable:
	return _to_each(_show.instruments + _show.passes, property)


## The same, for what only makes sense on something that draws strokes.
func _to_instruments(property: StringName) -> Callable:
	return _to_each(_show.instruments, property)


## Static so that the callable holds the effects and not this object: this object holds
## the registry, the registry holds the callable, and the three would never be freed.
static func _to_each(effects: Array, property: StringName) -> Callable:
	for effect in effects:
		assert(property in effect, "%s has no %s: see the contract in docs/developing.md" % [
			effect, property])
	return func(v):
		for effect in effects:
			effect.set(property, v)


## Touching a colour switches to manual: without that, moving RED while in random
## mode would do nothing visible and the slider would look broken.
##
## It has to stay quiet for anything that sets several values at once, though. On
## launch and on a preset recall the colour channels land alongside the mode, and
## they would drag a preset saved in random mode straight back into manual.
func _set_channel(value: float, index: int):
	_show.palette.set_channel(index, value)
	if _show.starting or _show.presets.applying:
		return
	if _show.palette.mode != Palette.MANUAL:
		_registry.find("color/mode").set_value(Palette.MANUAL)

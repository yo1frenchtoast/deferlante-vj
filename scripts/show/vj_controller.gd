class_name VJController
extends Node2D

## Conductor: builds the parts of the show and introduces them to each other.
##
## It is the only script that knows that the others exist. What it does **not** hold:
## the list of settings (`ShowSettings`), the protocols (`control/`), the panel (`ui/`)
## and the drawing (`effects/`). Read `_ready()` from top to bottom to see how a show
## is put together.

@export var laser_scene: PackedScene = preload("res://scenes/laser.tscn")
@export var laser_count: int = 3
## Where the F2 key ducks the panel to: readable up close, all but gone on a wall.
@export_range(0.05, 1.0, 0.05) var discreet_brightness: float = 0.15

## Every purely-visual node lives inside this SubViewport, kept separate from
## the control panel so the two can be captured independently (see SpoutSender).
@onready var show_viewport: SubViewport = $ShowLayer/ShowViewportContainer/ShowViewport
@onready var circle: GlitchCircle = show_viewport.get_node("GlitchCircle")
@onready var sphere: SphereCircles = show_viewport.get_node("SphereCircles")
@onready var warp: Hyperspace = show_viewport.get_node("Hyperspace")
@onready var curves: Bezier = show_viewport.get_node("Bezier")
@onready var letters: Letters = show_viewport.get_node("Letters")
@onready var kaleido: Kaleidoscope = show_viewport.get_node("Kaleidoscope")
@onready var blur: MotionBlur = show_viewport.get_node("MotionBlur")
@onready var wave: Wave = show_viewport.get_node("Wave")
@onready var slices: SliceGlitch = show_viewport.get_node("Slices")
@onready var aberration: ChromaticAberration = show_viewport.get_node("Aberration")
@onready var panel: ControlPanel = $ControlPanel
@onready var osc: Node = $OscServer
@onready var web: Node = $WebServer
@onready var pad: Node = $Gamepad
@onready var midi: MidiInput = $MidiInput
@onready var presets: Presets = $Presets
@onready var audio: Node = $Audio
@onready var api: Node = $RestApi
@onready var autopilot: Node = $Autopilot
@onready var spout: Node = $SpoutSender
@onready var console: Node = $Console

var lang := Lang.new()
## Shared colour state, held by reference by every effect.
var palette := Palette.new()
var registry := ParamRegistry.new()
## Held, not only built: a Callable made from a method of a RefCounted does not keep the
## object alive. The same goes for every object below.
var settings: ShowSettings
var rig: LaserRig
var modulation: AudioModulation
var actions: ShowActions
var osc_router: OscRouter
var web_bridge: WebBridge
var launch_surface: LaunchSurface
var status: StatusLine

## What draws strokes. Each one has `speed_scale`, `chaos`, `halo_amount` and
## `randomize_look()`, and SPEED, CHAOS, GLOW and the R key reach all of them by walking
## this list. **An effect that is not in it ignores those four.**
var instruments: Array = []
## The full-screen passes (`ScreenPass`), reached by SPEED and CHAOS the same way.
var passes: Array = []

## Whether the panel gets out of the way when another surface takes over (AUTO DIM).
var autodim: bool = true:
	set(value):
		autodim = value
		if not autodim:
			panel.set_external_control(false, discreet_brightness)
## True while start-up values are being applied: without this guard, setting the
## initial RED would flip the project into manual colour mode on launch.
var starting: bool = true

var _status_tick: float = 0.0


func _ready():
	# Settled at the launcher and fixed for the run. It was a setting on the panel
	# once; it is a decision about who is standing in front of the machine, made
	# before the show rather than during it.
	lang.set_language(Launch.language)

	_build_the_picture()
	_declare_the_settings()
	_open_the_surfaces()
	status.refresh()

	# Asked for by a generator rather than by an operator: describe the show and
	# stand down without ever putting anything on screen.
	var wanted := ShowDump.requested_path()
	if wanted != "":
		get_tree().quit(0 if ShowDump.write(wanted, registry, presets) else 1)
		return

	_open_the_doors()


## The effects, and what reaches several of them at once.
func _build_the_picture():
	rig = LaserRig.new(laser_scene, show_viewport, palette,
		func(): return get_viewport_rect().size)
	for effect in [circle, sphere, warp, curves, letters]:
		effect.use_palette(palette)
		instruments.append(effect)
	# The rig hands the palette to each stroke it spawns.
	instruments.append(rig)
	passes = [kaleido, blur, wave, slices, aberration]
	modulation = AudioModulation.new(registry, audio, rig, circle, sphere, warp, aberration, slices)


func _declare_the_settings():
	settings = ShowSettings.new(self, registry)
	settings.declare()
	for p in registry.all():
		p.use_language(lang)
	panel.build(registry.all(), lang)

	rig.count = laser_count
	for p in registry.all():
		p.apply_current()
	starting = false


## Everything that moves a setting from outside the panel, given what it needs.
func _open_the_surfaces():
	autopilot.registry = registry
	autopilot.randomize_colours = _randomize_all
	autopilot.palette = palette
	actions = ShowActions.new(circle, autopilot, presets, _randomize_all)

	osc_router = OscRouter.new(registry, actions, presets, _external_touch)
	osc.message_received.connect(osc_router.handle)

	api.registry = registry
	api.describe = func(p): return p.describe(Lang.EN)
	api.presets = presets
	api.actions = ShowActions.LIST
	api.fire = actions.fire
	web.api_handler = api.handle

	launch_surface = LaunchSurface.new(lang, presets, console)
	web_bridge = WebBridge.new(web, registry, lang, presets, launch_surface, actions,
		modulation, audio, _external_touch)
	web_bridge.connect_surface()

	for p in registry.all():
		# A fader holding this setting is now lying about where it is: a preset
		# recall, the auto-pilot or a phone just moved it under the operator's hand.
		p.changed.connect(func(_v): midi.on_param_changed(p.slug))

	# The kick, offered to the auto-pilot. Connected rather than polled: a rising
	# edge read once a frame from here would be a beat missed on any frame the
	# envelope crossed and came back within.
	audio.beat.connect(func(): autopilot.on_beat(modulation.beat_chance()))

	console.setup(panel, show_viewport, lang, route_key)

	if Launch.spout_enabled:
		spout.start(show_viewport.get_texture())

	status = StatusLine.new(panel, lang, web, osc, midi, pad, audio, modulation)


## What an ordinary run does and a description of the show does not: windows, hardware,
## and the state the show comes up in.
func _open_the_doors():
	# The operator's own window, where there are two screens to put one on. Deferred,
	# because a second window cannot join the tree while the first is still building
	# it, which is what `_ready()` is.
	if Launch.console_window:
		console.open.call_deferred()

	# A deliberate click hands the panel back, exactly like a keypress does.
	panel.mouse_reclaimed.connect(func(): panel.set_external_control(false, discreet_brightness))

	presets.registry = registry
	presets.slots_changed.connect(web_bridge.send_schema)

	# The state the show comes up in, settled at the launcher. This is the one
	# decision no surface can make for us: at this moment nothing is connected, no
	# console has sent anything, and there is nobody at the keyboard — which is the
	# whole situation the row exists for. Instant rather than a crossfade: a fade
	# from the defaults is a fade from a look nobody chose, and there is no audience
	# yet to fade for. A slot that was never saved simply leaves the defaults
	# standing, the same way an empty slot does everywhere else.
	if Launch.auto_start > 0:
		presets.recall(Launch.auto_start, true)

	# Every door the MIDI surface can open is one another surface already had: the
	# settings by slug, and `ShowActions.fire()` for the one-shots. Nothing new to reach
	# means the Chataigne module still covers everything a profile can.
	midi.setup(registry, actions.fire, _external_touch, ShowActions.LIST, presets.SLOTS)
	midi.surface_changed.connect(status.refresh)
	midi.start()

	pad.connection_changed.connect(status.refresh)
	pad.registry = registry
	pad.touched = _external_touch
	pad.aim.connect(circle.aim_by)
	pad.aim.connect(func(_a, _b, _c): _external_touch())
	pad.aim_released.connect(circle.release_aim)
	pad.glitch_requested.connect(circle.apply_glitch)
	pad.randomize_requested.connect(_randomize_all)
	pad.panel_toggled.connect(func():
		panel.pinned = not panel.pinned
		panel.wake())


## Something other than this keyboard just moved a setting: get the panel out of
## the way, and out of the mouse's reach.
func _external_touch():
	if autodim and not starting:
		panel.set_external_control(true, discreet_brightness)


func _process(delta: float):
	modulation.apply()

	# The meter has to be refreshed on a clock: the status line is otherwise only
	# rebuilt on events, and levels are not events.
	_status_tick += delta
	if _status_tick > 0.2:
		_status_tick = 0.0
		if audio.capturing:
			status.refresh()

	web_bridge.process(delta)
	rig.process(delta)
	palette.advance(delta)


## R key: back to random colours, with a fresh draw. This is the way out of manual
## mode, the one you find without thinking mid-set.
func _randomize_all():
	if palette.mode != Palette.RANDOM:
		registry.find("color/mode").set_value(Palette.RANDOM)
	for effect in instruments:
		effect.randomize_look()


# --------------------------------------------------------------------------
# Show shortcuts (the panel handles its own: arrows, H, F3)
# --------------------------------------------------------------------------

## Which preset slot a key means, if any.
##
## Read from the *physical* key rather than the character it produces. On AZERTY
## the top row is & é " ' ( - è _ ç, and only é, è and ç fell through to a digit —
## Godot maps the ASCII ones to their punctuation keycodes, so six slots out of
## nine were unreachable. The physical code is the same key wherever the layout
## puts it, which is also what any game means by "the 1 key".
func _preset_slot(event: InputEventKey) -> int:
	if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9:
		return event.physical_keycode - KEY_0
	# The numeric keypad is laid out the same everywhere, so it can use its own
	# keycodes — and it is the obvious surface for stabbing presets anyway.
	if event.keycode >= KEY_KP_1 and event.keycode <= KEY_KP_9:
		return event.keycode - KEY_KP_0
	return 0


func _unhandled_input(event: InputEvent):
	route_key(event)


## Every key the show answers to, wherever it was typed.
##
## The keyboard goes to the window that has the focus, and with the console open
## there are two of them: the panel is in one, the show's nodes are in the other,
## and whichever the operator clicked last is the one the keys reach. Thus neither
## window handles keys of its own — both hand them here, and here decides. The panel
## gets first refusal, because its keys are the ones held down repeatedly.
func route_key(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()
	if not (event is InputEventKey and event.pressed):
		return
	# Any key takes the wheel back from whatever external surface had it.
	panel.set_external_control(false, discreet_brightness)
	if panel.handle_key(event):
		return

	# Number keys: recall a preset, or save into it with Ctrl held. Ctrl rather
	# than Shift because Shift is already the fine-adjust modifier on the arrows.
	var slot := _preset_slot(event)
	if slot > 0:
		if event.ctrl_pressed:
			presets.save_slot(slot)
		else:
			presets.recall(slot)
		return

	match event.keycode:
		KEY_F2:
			# One key to duck the panel out of sight and back. A slider is fine for
			# choosing how discreet, but not for getting there quickly. F2 sits
			# beside F3, the other key that changes what is on screen rather than
			# what the visuals do.
			#
			# Comparing against the midpoint rather than against the dim level
			# itself: the setting is snapped to its step, so the value never comes
			# back bit-identical and `value > dim` stayed true forever.
			var p := registry.find("global/panel")
			var midpoint := (discreet_brightness + 1.0) * 0.5
			p.set_value(discreet_brightness if p.value > midpoint else 1.0)
		KEY_SPACE:
			circle.apply_glitch()
		KEY_R:
			_randomize_all()
		KEY_F4:
			# The projector that gets plugged in after the show has started, which
			# is most of them. Beside F2 and F3: the keys that change what the
			# operator sees rather than what the room sees.
			console.toggle()
		KEY_F11:
			var mode := DisplayServer.window_get_mode()
			if mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			else:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

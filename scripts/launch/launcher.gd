extends Control

## The screen before the show: what has to be decided while the process is still
## young enough to change it.
##
## Everything here could have been a command-line flag, and for a while that is what
## it was. But the machine in the room is not the machine these were typed on — it
## is a laptop on a table in the dark, ten minutes before doors, and a flag you have
## to remember is a flag nobody sets. The values live in `user://launch.cfg`, so the
## dialogue opens on last night's answers and `LANCER` is usually the only key.
##
## Two of these cannot be applied to a running process. The **renderer** is chosen by
## Godot before any script runs: picking the other one starts the process again, with
## the flag, and the new one skips this screen. The **ports** and the **audio source**
## are merely bound early, so they are read from the config rather than set from here.
##
## It steps aside without being asked in two cases: a `--headless` run, which has
## nobody to click it, and an explicit `-- --skip-launcher`, which is what the
## relaunch uses. Both go straight to the show on the saved settings.

const MAIN_SCENE := "res://scenes/main.tscn"
const LOGO := preload("res://branding/logo.svg")

var lang := Lang.new()

var _renderer: OptionButton
var _msaa: OptionButton
var _msaa_note: Label
var _resolution: OptionButton
var _fullscreen: CheckBox
var _vsync: CheckBox
var _max_fps: OptionButton
var _audio: AudioRow
var _spout: CheckBox
var _hide_panel: CheckBox
var _console: CheckBox
var _auto_start: OptionButton
var _web_access: OptionButton
var _web_port: SpinBox
var _osc_access: OptionButton
var _osc_port: SpinBox
var _midi: OptionButton
## The profile ids the row offers, in its own order, minus AUTO and OFF.
var _midi_profiles: PackedStringArray = []
var _language: OptionButton
var _restart_note: Label

## The addresses behind both access rows, in the order they list them after their
## shared first entry. The two rows offer the same list and answer it separately.
var _access_addresses: PackedStringArray
## Guards against handing over twice. See `_go()`.
var _going: bool = false
## The launch button, kept so Enter can tell whether it is aimed here. See the guard
## in `_unhandled_input()`.
var _go_button: Button


func _ready():
	if _should_skip():
		_start_show()
		return
	lang.set_language(Launch.language)
	_build()
	_load_values()


## Nobody to answer: a headless run has no window, and the relaunch has already been
## answered once. Deliberately not a saved "do not ask again" — this screen is meant
## to be seen, and a preference that hides it is a preference nobody remembers
## setting when the ports turn out to be wrong in the room.
func _should_skip() -> bool:
	# A browser has nothing to ask: no ports to open, no second window, no sound to
	# route, and a renderer that is not a choice. The show starts on its defaults.
	return (DisplayServer.get_name() == "headless"
		or OS.has_feature("web")
		or "--skip-launcher" in OS.get_cmdline_user_args())


# --------------------------------------------------------------------------
# Layout
# --------------------------------------------------------------------------

func _build():
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var background := ColorRect.new()
	background.color = Color.BLACK
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	# The form scrolls and LANCER does not. The form used to be one centred column that
	# fitted a 1080p screen to the last row; on the projector the extra notes and the
	# longer French text pushed it past the bottom, and LANCER with it, out of reach of
	# a remote. Now the button is pinned under the form and the form follows the focus.
	var page := VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 10)
	add_child(page)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	page.add_child(scroll)

	var centre := CenterContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(centre)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	centre.add_child(column)

	var footer := VBoxContainer.new()
	footer.custom_minimum_size = Vector2(640, 0)
	footer.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	footer.add_theme_constant_override("separation", 6)
	page.add_child(footer)
	page.add_child(LaunchForm.spacer(8))

	# The subtitle sits beside the logo, on its baseline, not under it: the form
	# already fills a 1080p screen to the last row, and a logo stacked on top of a
	# subtitle pushed LANCER off the bottom.
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", 18)
	column.add_child(header)

	# Drawn at the size its import rasterises it to, so the blocks stay sharp.
	var title := TextureRect.new()
	title.texture = LOGO
	title.stretch_mode = TextureRect.STRETCH_KEEP
	header.add_child(title)

	var subtitle := Label.new()
	subtitle.text = lang.text("launch.subtitle")
	subtitle.add_theme_color_override("font_color", LaunchForm.DIM)
	subtitle.size_flags_vertical = Control.SIZE_SHRINK_END
	header.add_child(subtitle)

	column.add_child(LaunchForm.spacer(8))

	var form := LaunchForm.new(lang)
	column.add_child(form)

	# First, and on purpose: it is the row that decides what every other row says.
	_language = form.option("launch.language", Lang.LANGUAGES)
	_language.item_selected.connect(_on_language_picked)

	_renderer = form.option("launch.renderer",
		LaunchOptions.renderers(lang))
	_renderer.item_selected.connect(func(_i): _refresh_renderer_dependants())

	_msaa = form.option("launch.msaa", LaunchOptions.msaa(lang, "MSAA %d×"))
	_msaa_note = form.note()

	_resolution = form.option("launch.resolution", LaunchOptions.resolutions(lang))
	_fullscreen = form.check("launch.fullscreen")
	_vsync = form.check("launch.vsync")
	_max_fps = form.option("launch.maxfps", LaunchOptions.frame_rates(lang, "%d fps"))

	_audio = AudioRow.new(form)
	_spout = form.check("launch.spout", "launch.spout.on")
	if not ClassDB.class_exists("SpoutOutput"):
		# A checkbox that can never do anything on this build has to say so, the
		# same way the audio row does when this backend cannot route sound either.
		_spout.disabled = true
		form.note().text = lang.text("launch.spout.unavailable")
	_hide_panel = form.check("launch.panel", "launch.panel.hidden")
	# Under PANEL because it answers the same question from the other side: not
	# whether the panel is there, but which screen it is on.
	_console = form.check("launch.console", "launch.console.on")
	if not DisplayServer.has_feature(DisplayServer.FEATURE_SUBWINDOWS):
		# Android, and anything else with one window: a box that could never open a
		# second one has to say so rather than sit there looking operational.
		_console.disabled = true
		form.note().text = lang.text("launch.console.unavailable")
	else:
		form.note().text = lang.text("launch.console.hint")
	# Beside PANEL on purpose: both answer the same question, which is whether
	# anybody is standing in front of this machine tonight.
	_auto_start = form.option("launch.autostart", LaunchOptions.auto_start(lang, Presets.slots_on_disk()))
	form.note().text = lang.text("launch.autostart.hint")
	_access_addresses = Launch.local_addresses()
	_web_access = form.option("launch.access", LaunchOptions.addresses(lang, _access_addresses))
	# A saved address the network has taken back would fail to bind and leave the
	# surface silently off. It falls back to this machine; the row says so rather
	# than reopening on a choice that is no longer the one that will be honoured.
	if Launch.web_bind != Launch.LOCAL and not _access_addresses.has(Launch.web_bind):
		form.note().text = lang.text("launch.access.gone")
	_web_port = form.spin("launch.webport", 1024, 65534)
	_osc_access = form.option("launch.oscaccess", LaunchOptions.addresses(lang, _access_addresses))
	if Launch.osc_bind != Launch.LOCAL and not _access_addresses.has(Launch.osc_bind):
		form.note().text = lang.text("launch.access.gone")
	_osc_port = form.spin("launch.oscport", 1024, 65535)
	# Beside the OSC row rather than with the audio ones: both answer "what is
	# driving this show from outside", and a controller is a desk before it is a
	# device. The list is read from the profiles that ship, so a third controller
	# appears here by existing.
	_midi = form.option("launch.midi", _midi_choices())
	if _midi_profiles.is_empty():
		_midi.disabled = true
	form.note().text = lang.text("launch.midi.hint")

	_restart_note = Label.new()
	_restart_note.add_theme_color_override("font_color", LaunchForm.DIM)
	_restart_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_child(_restart_note)

	_go_button = Button.new()
	_go_button.text = lang.text("launch.go")
	_go_button.custom_minimum_size = Vector2(0, 44)
	_go_button.pressed.connect(_go)
	footer.add_child(_go_button)
	_go_button.grab_focus()


## AUTO, then every profile in `res://midi/`, then OFF. AUTO is first because it
## is right nearly every night: plug the controller in and the show knows it.
func _midi_choices() -> PackedStringArray:
	var out := PackedStringArray([lang.text("launch.midi.auto")])
	_midi_profiles = PackedStringArray()
	for profile in MidiInput.profiles_on_disk():
		_midi_profiles.append(profile["id"])
		out.append(profile.get("name", profile["id"]))
	out.append(lang.text("launch.midi.off"))
	return out


# --------------------------------------------------------------------------
# Config in, config out
# --------------------------------------------------------------------------

func _load_values():
	_renderer.selected = LaunchOptions.index_in(Launch.RENDERERS, Launch.rendering_method)
	_msaa.selected = LaunchOptions.index_in(Launch.MSAA_SAMPLES, Launch.msaa)
	_resolution.selected = LaunchOptions.index_in(Launch.RESOLUTIONS, Launch.resolution)
	_fullscreen.button_pressed = Launch.fullscreen
	_vsync.button_pressed = Launch.vsync
	_max_fps.selected = LaunchOptions.index_in(Launch.MAX_FPS, Launch.max_fps)
	_audio.load_value()
	_spout.button_pressed = Launch.spout_enabled and not _spout.disabled
	_hide_panel.button_pressed = Launch.hide_panel
	_console.button_pressed = Launch.console_window and not _console.disabled
	_auto_start.selected = clampi(Launch.auto_start, 0, Presets.SLOTS)
	_web_access.selected = LaunchOptions.index_of_address(Launch.web_bind, _access_addresses)
	_web_port.value = Launch.web_port
	_osc_access.selected = LaunchOptions.index_of_address(Launch.osc_bind, _access_addresses)
	_osc_port.value = Launch.osc_port
	# A profile saved from a machine that had a file this one does not falls back to
	# AUTO rather than to whatever sits at that index.
	if Launch.midi_profile == "off":
		_midi.selected = _midi.item_count - 1
	else:
		_midi.selected = maxi(0, _midi_profiles.find(Launch.midi_profile) + 1)
	_language.selected = Lang.choice_of(Launch.language)
	_refresh_renderer_dependants()


func _collect():
	Launch.rendering_method = Launch.RENDERERS[_renderer.selected]
	Launch.msaa = Launch.MSAA_SAMPLES[_msaa.selected] if Launch.msaa_available() else 0
	Launch.resolution = Launch.RESOLUTIONS[_resolution.selected]
	Launch.fullscreen = _fullscreen.button_pressed
	Launch.vsync = _vsync.button_pressed
	Launch.max_fps = Launch.MAX_FPS[_max_fps.selected]
	_audio.collect()
	Launch.spout_enabled = _spout.button_pressed
	Launch.hide_panel = _hide_panel.button_pressed
	Launch.console_window = _console.button_pressed
	Launch.auto_start = _auto_start.selected
	Launch.web_bind = LaunchOptions.address_at(_web_access.selected, _access_addresses)
	Launch.web_port = int(_web_port.value)
	Launch.osc_bind = LaunchOptions.address_at(_osc_access.selected, _access_addresses)
	Launch.osc_port = int(_osc_port.value)
	if _midi.selected == 0 or _midi.disabled:
		Launch.midi_profile = ""
	elif _midi.selected == _midi.item_count - 1:
		Launch.midi_profile = "off"
	else:
		Launch.midi_profile = _midi_profiles[_midi.selected - 1]
	Launch.language = Lang.value_of(_language.selected)


## Two things follow from the renderer, and both are the kind of surprise that costs
## a set: an antialiasing setting that silently does nothing, and a relaunch nobody
## was expecting. Say so on screen rather than let either be discovered.
func _refresh_renderer_dependants():
	var chosen: String = Launch.RENDERERS[_renderer.selected]
	var forward := chosen == "forward_plus"
	_msaa.disabled = not forward
	_msaa_note.text = "" if forward else lang.text("launch.msaa.unavailable")

	_restart_note.text = ("" if chosen == RenderingServer.get_current_rendering_method()
		else lang.text("launch.restart"))


func _on_language_picked(index: int):
	lang.set_language(Lang.value_of(index))
	# Relabelling every control in place would mean holding a reference to each
	# label; there are twelve rows and the screen is not yet doing anything, so it
	# is cheaper — in code and in reading — to build it again.
	_collect()
	Launch.language = Lang.value_of(index)
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_build()
	_load_values()


# --------------------------------------------------------------------------
# Go
# --------------------------------------------------------------------------

func _unhandled_input(event: InputEvent):
	if not (event is InputEventKey and event.pressed):
		return
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			# A remote control has no mouse: OK arrives as Enter, and the row it
			# lands on is far more often a droplist than the launch button. Controls
			# act on the key *release* (see `_go()`), so the press falls through to
			# here first — which made one press of OK unfold a list and start the
			# show in the same breath, with no way left to change a setting from the
			# sofa. Enter is a launch only when nothing else is waiting to answer it.
			var focused := get_viewport().gui_get_focus_owner()
			if focused != null and focused != _go_button:
				return
			_go()
		KEY_ESCAPE:
			get_tree().quit()


func _go():
	# Enter arrives here twice: the focused button emits `pressed` on the key
	# *release*, so the press itself goes unhandled and reaches `_unhandled_input`
	# first. `get_tree().quit()` only takes effect at the end of the frame, which
	# left the second call time to start a second process — measured on an exported
	# build: two shows racing for the same ports, one losing and warning about it.
	# Handing over is a one-way door, so it is latched like one.
	if _going:
		return
	_going = true
	_collect()
	Launch.save()
	if Launch.rendering_method != RenderingServer.get_current_rendering_method():
		_relaunch()
		return
	_start_show()


func _start_show():
	AudioRow.route()
	Launch.apply_runtime()
	# Deferred: on the skip path this runs from `_ready`, where the tree is still
	# adding children and refuses to have the scene swapped out from under it.
	get_tree().change_scene_to_file.call_deferred(MAIN_SCENE)


## Start over with the other renderer. The new process skips this screen — the
## question has just been answered — and reads everything else from the file that
## was saved a moment ago.
func _relaunch():
	if not Launch.relaunch():
		# Stranding the operator on a black screen ten minutes before doors is worse
		# than the wrong renderer. Carry on in the one already running, and say why.
		push_warning("Launcher: cannot restart for %s, staying on %s"
			% [Launch.rendering_method, RenderingServer.get_current_rendering_method()])
		_start_show()
		return

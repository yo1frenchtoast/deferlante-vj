class_name AudioRow
extends RefCounted

## The launcher's row that says where the sound comes from, and the live meter under it.
##
## Two different questions wearing one row. Where the sound can be routed from here
## (`AudioRouting`, Linux), the useful choice is *which output to listen to*. Where it
## cannot, all that is left is Godot's own input list, which some backends ignore.
##
## Where it can be routed, the row asks the same question at two depths. **Listen to an
## output** and the show taps its monitor: the ordinary answer, and the one that needs
## nothing arranged beforehand. **Capture an input** and it taps nothing at all, it simply
## listens where it is told — which is what you want the moment something else on the
## machine insists on standing in the middle. EasyEffects hands every recording to its own
## source; naming that source here makes it a link in the chain rather than a thing to be
## fought.

## Whether the sound can be routed from here, probed once and remembered: every answer
## costs a subprocess, and the row is rebuilt from scratch on each change of language.
## -1 is "not asked yet".
static var _routable: int = -1

var _lang: Lang
var _picker: OptionButton
## Every line of the row where the sound can be routed, in the order it is shown, so a
## selection index maps straight back to what it means. The separators keep their place in
## here precisely so that mapping stays a plain lookup rather than an arithmetic apology.
var _entries: Array[Dictionary] = []
## The inputs Godot is willing to name, where it cannot.
var _devices: PackedStringArray = []
## Only built where the sound can be routed from here, which is also the only place the
## meter could follow a change of choice.
var _meter: ProgressBar
var _hint: Label
var _probe: AudioProbe


func _init(form: LaunchForm):
	_lang = form.lang
	if can_route():
		_picker = form.option("launch.listen", [])
		_list_routes()
		_build_meter(form)
		_picker.item_selected.connect(_on_picked)
		return
	_picker = form.option("launch.audio", _list_devices())
	if not _input_honoured():
		# A picker that cannot pick has to say so rather than sit there looking
		# operational. Whether it can is probed, not assumed — see `_input_honoured()`.
		_picker.disabled = true
		form.note().text = _lang.text("launch.audio.blind")


static func can_route() -> bool:
	if _routable == -1:
		_routable = 1 if AudioRouting.available() else 0
	return _routable == 1


## Put the tap on the chosen output, before anything opens a capture.
##
## Done on every launch, including the ones that walk straight past the launcher. The
## tap survives a reboot; the machine's output does not necessarily stay the same,
## and a tap left on last night's interface reads as perfect silence — the failure
## with no symptom that `audio_reactor.gd` counts the seconds of. Redoing it costs
## nothing when it is already right, and is the whole fix when it is not.
##
## Never fatal. A show with no reactivity is a disappointment; a show that refuses to
## start ten minutes before doors is an incident.
static func route():
	if not can_route():
		return
	# A named source is an instruction not to route anything: the operator has said
	# where to listen, and the chain that gets the sound there is theirs to arrange.
	if Launch.audio_device != "":
		if not AudioRouting.capture_from(Launch.audio_device):
			push_warning("Launcher: cannot capture from %s — the show will start "
				% Launch.audio_device + "on whatever the machine offers instead")
		return
	if not AudioRouting.listen(Launch.audio_sink):
		push_warning("Launcher: cannot listen to %s — the show will start without it"
			% (Launch.audio_sink if Launch.audio_sink != "" else "the current output"))


## Opens on the saved answer, or on the first entry — "whatever is playing" — when it
## names something this machine no longer has. An output that went away with the interface
## it belonged to is the ordinary case, not an error.
func load_value():
	_picker.selected = _saved_index()


func _saved_index() -> int:
	if not can_route():
		return maxi(0, _devices.find(Launch.audio_device) + 1)
	for i in _entries.size():
		var entry := _entries[i]
		# A named source wins outright: it is the more specific of the two answers,
		# and it is only ever set by having been chosen here.
		if entry["kind"] == "source" and entry["name"] == Launch.audio_device:
			return i
		if (entry["kind"] == "sink" and Launch.audio_device == ""
				and entry["name"] == Launch.audio_sink):
			return i
	return 0


func collect():
	if not can_route():
		# A disabled picker means this build ignores the choice; saving one would
		# leave a setting in the file that quietly does nothing on the next launch.
		Launch.audio_device = ("" if _picker.disabled or _picker.selected == 0
			else _devices[_picker.selected - 1])
		return
	var entry: Dictionary = ({"kind": "auto"} if _picker.selected >= _entries.size()
		else _entries[_picker.selected])
	match entry["kind"]:
		"sink":
			Launch.audio_sink = entry["name"]
			Launch.audio_device = ""
		"source":
			Launch.audio_device = entry["name"]
		_:
			Launch.audio_sink = ""
			Launch.audio_device = ""


func _list_routes():
	_picker.add_item(_lang.text("launch.listen.auto"))
	_entries.append({"kind": "auto"})
	_list_group("launch.listen.outputs", "sink", AudioRouting.outputs())
	_list_group("launch.listen.sources", "source", AudioRouting.sources())


func _list_group(title: String, kind: String, found: Array[Dictionary]):
	_picker.add_separator(_lang.text(title))
	_entries.append({"kind": "separator"})
	for line in found:
		_picker.add_item(line["label"])
		_entries.append({"kind": kind, "name": line["name"]})


func _list_devices() -> Array:
	for device in AudioServer.get_input_device_list():
		# Godot's own "Default" is what the first entry already means, spelled in the
		# operator's language. Listing both would offer the same thing twice.
		if device != "Default":
			_devices.append(device)
	var out: Array = [_lang.text("launch.audio.auto")]
	out.append_array(_devices)
	return out


## Does this build actually follow a chosen input?
##
## Godot's PulseAudio backend does not. Assigning `AudioServer.input_device` reads
## back empty, and the capture keeps following the system default — measured by
## pointing it at a source known to hold nothing but silence and still reading the
## music. Other backends do honour it, so this assigns a real device and checks
## whether it stuck, rather than hardcoding a platform.
##
## Safe here and nowhere else: the launcher has no capture open, so the assignment
## and its undo cost nothing. Once `audio_reactor.gd` has started, touching this
## kills the capture outright.
func _input_honoured() -> bool:
	if _devices.is_empty():
		return false
	var before := AudioServer.input_device
	AudioServer.input_device = _devices[0]
	var held := AudioServer.input_device == _devices[0]
	AudioServer.input_device = before
	return held


## The meter, and the line under it.
##
## A launcher that lets you choose where the sound comes from and then says nothing
## about it has moved the guesswork rather than removed it: every wrong answer looks
## exactly like every right one until the show is running. This is the difference,
## and it is worth the twenty lines.
func _build_meter(form: LaunchForm):
	form.add_child(Control.new())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	form.add_child(column)

	_meter = ProgressBar.new()
	_meter.show_percentage = false
	_meter.min_value = 0.0
	_meter.max_value = 1.0
	_meter.step = 0.001
	_meter.custom_minimum_size = Vector2(340, 8)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.14, 0.14, 0.14)
	var fill := StyleBoxFlat.new()
	fill.bg_color = LaunchForm.HEADING
	_meter.add_theme_stylebox_override("background", back)
	_meter.add_theme_stylebox_override("fill", fill)
	column.add_child(_meter)

	_hint = Label.new()
	_hint.add_theme_color_override("font_color", LaunchForm.DIM)
	_hint.text = _lang.text("launch.listen.hint")
	column.add_child(_hint)

	# Under the meter rather than beside the form: it goes away with the row.
	_probe = AudioProbe.new()
	column.add_child(_probe)
	_probe.level_changed.connect(_on_level)
	_probe.listen(_metered_source())


## Which line the meter should be reading: the one just chosen, or the tap when the
## choice was an output to listen to.
func _metered_source() -> String:
	return Launch.audio_device if Launch.audio_device != "" else AudioRouting.SOURCE


func _on_level(value: float):
	_meter.value = value
	_hint.text = _lang.text(
		"launch.listen.nothing" if _probe.silent else "launch.listen.hint")


## Re-point the capture the moment the choice changes, so the meter answers about the
## line just picked rather than about the one before it. This is the same routing the
## GO button applies — doing it now only means the operator sees the result of their
## own choice before committing to it.
func _on_picked(_index: int):
	collect()
	route()
	_probe.listen(_metered_source())

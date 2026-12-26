extends TestCase

## The start-up screen: what it opens on is what it hands back, and what goes to the disk
## comes back from it. Nothing here writes to the real `launch.cfg`.

const NEEDS_SHOW := false
const FIELDS := ["rendering_method", "msaa", "resolution", "fullscreen", "vsync", "max_fps",
	"audio_sink", "audio_device", "spout_enabled", "console_window", "hide_panel", "auto_start",
	"web_bind", "web_port", "osc_bind", "osc_port", "midi_profile", "language"]


## The launcher steps aside when it is headless, which is how the tests run.
class Open extends "res://scripts/launch/launcher.gd":
	func _should_skip() -> bool:
		return false


func _now() -> Dictionary:
	var out := {}
	for field in FIELDS:
		out[field] = Launch.get(field)
	return out


func _put(values: Dictionary):
	for field in values:
		Launch.set(field, values[field])


func _round_trip(values: Dictionary) -> Dictionary:
	var before := _now()
	_put(values)
	var screen := Open.new()
	Engine.get_main_loop().root.add_child(screen)
	screen._collect()
	var after := _now()
	screen.free()
	_put(before)
	return after


func test_the_screen_hands_back_what_it_opened_on():
	var wanted := {"rendering_method": "forward_plus", "msaa": 4, "resolution": Vector2i(1920, 1080),
		"fullscreen": true, "vsync": false, "max_fps": 75, "hide_panel": true, "auto_start": 3,
		"web_port": 8123, "osc_port": 9123, "midi_profile": "apc64", "language": Lang.EN,
		"audio_sink": "", "audio_device": ""}
	var got := _round_trip(wanted)
	for field in wanted:
		same(got[field], wanted[field], field)


func test_the_other_end_of_every_row():
	var wanted := {"rendering_method": "gl_compatibility", "msaa": 0, "resolution": Vector2i.ZERO,
		"fullscreen": false, "vsync": true, "max_fps": 0, "hide_panel": false, "auto_start": 0,
		"web_bind": Launch.LOCAL, "osc_bind": Launch.LOCAL, "midi_profile": "off",
		"language": Lang.FR}
	var got := _round_trip(wanted)
	for field in wanted:
		same(got[field], wanted[field], field)


func test_what_the_machine_no_longer_has_falls_back():
	var got := _round_trip({"web_bind": "192.0.2.1", "midi_profile": "gone", "resolution": Vector2i(3, 3),
		"rendering_method": "gl_compatibility", "msaa": 8})
	same(got["web_bind"], Launch.LOCAL, "an address the network took back")
	same(got["midi_profile"], "", "a profile this machine has not")
	same(got["resolution"], Vector2i.ZERO, "a size that is not offered")
	same(got["msaa"], 0, "antialiasing the renderer would ignore")


func test_changing_the_language_keeps_the_rest():
	var before := _now()
	Launch.language = Lang.FR
	Launch.max_fps = 60
	var screen := Open.new()
	Engine.get_main_loop().root.add_child(screen)
	screen._on_language_picked(Lang.choice_of(Lang.EN))
	same(Launch.language, Lang.EN, "the tongue moved")
	screen._collect()
	same(Launch.max_fps, 60, "and the other rows did not")
	same(screen._go_button.text, Lang.new().text_in("launch.go", Lang.EN), "the screen is in it")
	screen.free()
	_put(before)


func test_the_file_keeps_its_sections_and_keys_and_comes_back():
	# `launch.cfg` is on machines already in use: a key that moved is a setting lost.
	var path := "user://test_launch.cfg"
	var before := _now()
	Launch.max_fps = 144
	Launch.auto_start = 7
	Launch.web_port = 8222
	Launch.language = Lang.EN
	Launch.save(path)
	var cfg := ConfigFile.new()
	same(cfg.load(path), OK, "written")
	same(cfg.get_sections(), PackedStringArray(["render", "io", "ui"]), "the sections")
	same(cfg.get_section_keys("render"), PackedStringArray(["method", "msaa", "resolution",
		"fullscreen", "vsync", "max_fps"]), "render")
	same(cfg.get_section_keys("io"), PackedStringArray(["audio_sink", "audio_device",
		"spout_enabled", "web_bind", "web_port", "osc_bind", "osc_port", "midi_profile"]), "io")
	same(cfg.get_section_keys("ui"), PackedStringArray(["hide_panel", "console_window",
		"auto_start", "language"]), "ui")
	same(cfg.get_value("ui", "language"), "en", "a code, not a number")
	var saved := _now()
	_put(before)
	Launch.load_from_disk(path)
	same(_now(), saved, "and read back whole")
	_put(before)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

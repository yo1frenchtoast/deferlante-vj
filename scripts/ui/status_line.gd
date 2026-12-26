class_name StatusLine
extends RefCounted

## The line under the panel: where to reach this machine, what it hears, and what is
## plugged in. It is looked up rather than remembered, so it belongs on screen and not
## only in the console, where it scrolls away before anyone needs it.

const GLYPHS := ["▁", "▂", "▃", "▄", "▅", "█"]
const SEPARATOR := "   ·   "

var _panel: ControlPanel
var _lang: Lang
var _web: Node
var _osc: Node
var _midi: Node
var _pad: Node
var _audio: Node
var _modulation: AudioModulation


func _init(panel: ControlPanel, lang: Lang, web: Node, osc: Node, midi: Node, pad: Node,
		audio: Node, modulation: AudioModulation):
	_panel = panel
	_lang = lang
	_web = web
	_osc = osc
	_midi = midi
	_pad = pad
	_audio = audio
	_modulation = modulation


func refresh():
	_panel.set_status(text())


func text() -> String:
	var bits := PackedStringArray()
	if _web.address() != "":
		bits.append("%s  %s" % [_lang.text("status.web"), _web.address()])
	if _osc.address() != "":
		bits.append("osc  %s" % _osc.address())
	bits.append(_meter())
	if _midi.surface() != "":
		bits.append("midi  %s" % _midi.surface())
	if _pad.is_connected_pad():
		bits.append("%s  %s" % [_lang.text("status.pad"), _pad.pad_name()])
	else:
		bits.append(_lang.text("status.nopad"))
	return SEPARATOR.join(bits)


## A live bar in the status line. Without it, "the visuals are not moving" could be
## silence, wrong routing, a stale process or a slider at zero, and nothing on
## screen told them apart.
func _meter() -> String:
	var label: String = _lang.text("status.audio")
	if not _audio.capturing:
		return "%s %s" % [label, _lang.text("status.deaf")]
	# Told apart from a quiet passage on purpose: this one means the capture is open
	# on something that carries nothing, which is almost always the wrong source.
	if _audio.is_silent():
		return "%s %s" % [label, _lang.text("status.silent")]
	var bars := ""
	for value in [_audio.bass, _audio.mid, _audio.treble]:
		bars += GLYPHS[clampi(int(round(value * 5.0)), 0, 5)]
	# The amount is shown next to the bars: bars moving while this reads 0 % is
	# the difference between "it cannot hear you" and "you have not turned it up".
	return "%s %s %.0f%%" % [label, bars, _modulation.react * 100.0]

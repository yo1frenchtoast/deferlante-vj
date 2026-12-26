class_name ControlPanel
extends CanvasLayer

## Settings panel: one row per parameter, keyboard navigation, auto-hide and an
## FPS readout.
##
## The panel only comes back on a gesture from the operator. A value arriving over
## OSC does update its slider, but without waking the display: otherwise a
## Chataigne automation would leave the sliders on screen — and therefore
## projected on the wall — for the whole set.

## Seconds of inactivity before the sliders fade out on their own.
@export var hide_delay: float = 4.0
@export var show_fps: bool = false

@onready var rows: VBoxContainer = $Controls
## The shortcut list and the machine's address, kept at the top of the screen so
## the bottom belongs entirely to the settings — that is where the eye goes when
## reaching for a slider, and where the columns want to grow.
@onready var help_box: VBoxContainer = $Help
@onready var fps_label: FpsReadout = $FpsLabel

var params: Array[VJParam] = []
var selected: int = 0
## Pinned: the panel stays on screen while settings are being dialled in.
var pinned: bool = false

var lang: Lang
var _sliders: Array[HSlider] = []
## Setting indices in the order the panel puts them on screen, which is no longer
## the order they were declared in. `↑` and `↓` walk this rather than `params`: the
## arrows have to move to the row under the one you are looking at, and a section
## that reads third down the first column may well be declared sixth.
var _reading_order: PackedInt32Array = []
var _name_labels: Array[Label] = []
var _value_labels: Array[Label] = []
var section_labels: Array[Label] = []
var section_keys: PackedStringArray = []
var _help_labels: Array[Label] = []
## Where to reach the machine, kept apart from the shortcut lines because it is
## looked up rather than remembered — it is what gets typed into a phone.
var _status: Label
var _status_text: String = ""

## Panel brightness. The panel is projected on the wall along with the visuals, so
## turning it down lets the operator keep reading it at arm's length while the room
## barely sees it. 1 is the ordinary look.
var brightness: float = 1.0
## An external surface — phone, pad, console — is driving. The panel ducks out of
## the way *and* stops taking the mouse: dimming alone would hide the sliders
## without making them any harder to nudge by accident, which is the actual risk.
##
## Moving the mouse does not end it, but clicking does. A brush of the trackpad is
## not a decision; a click is. The click that ends it is swallowed rather than
## passed on, so the gesture that takes the panel back cannot also move a slider —
## the same way clicking an unfocused window activates it without pressing what
## happens to be under the pointer.
var external_control: bool = false
var _restore_brightness: float = 1.0

var _idle: float = 0.0
var _fade: Tween

const HELP_KEYS := ["help.params", "help.actions", "help.keys", "help.pad"]

## Section header colour: warm, so it stands apart from the white values without
## pulling more attention than the settings themselves.
const SECTION_COLOR := Color(1.0, 0.72, 0.35)

# Rough heights used for the automatic layout live in `PanelLayout`.
const HELP_HEIGHT := 0

## Narrowest a column may be, so a panel of short labels does not look cramped. The
## grid widens past these on its own when the text asks for it.
const MIN_NAME_WIDTH := 130.0
const MIN_VALUE_WIDTH := 100.0

## Pixels kept clear at the top and bottom of the screen.
@export var vertical_margin: float = 48.0

var _column: GridContainer

## Which section goes where, and which are put away. See `PanelLayout`.
var layout := PanelLayout.new()
## Where it is kept. A variable so that a test can point it somewhere it may write.
var layout_path: String = PanelLayout.PATH
## The mode in which the operator arranges the sections. See `PanelEditor`.
var editor := PanelEditor.new(self)
## Settings whose section is hidden but shown anyway, dimmed, because the panel is
## being edited: they are on screen, and they are not to be selected or read.
var _dimmed: Dictionary = {}
## The run of columns, kept so the panel can be measured against the window it is
## in. See `_fit_window()`.
var columns: HBoxContainer
## What `_build_row()` connected to each setting, so `relayout()` can take it back
## off again. Rebuilding without this leaves every old row still listening, and the
## count grows by one panel every time the window changes size.
var _row_listeners: Array = []
## The viewport the layout is currently measured against. The panel moves between
## two of them — the projection and the console — and each has its own size to
## follow, so the connection moves with it.
var _watched: Viewport

## True while the panel lives in the console window rather than over the projection.
## Three of its habits exist only because it is normally projected on the wall, and
## all three are wrong on a screen the audience cannot see: it fades out when left
## alone, it ducks when another surface takes over, and it can be told to stay away
## for the whole set. On the console it simply stays up.
var on_console: bool = false

## Chosen at the launcher: the panel is never shown at all, whatever anyone presses.
## For a machine that only projects, where the sliders would be on the wall and the
## driving happens from a phone. `F3` still works — a readout you have to ask for is
## a diagnostic, not an interface.
var hidden_for_good: bool = false


func build(p_params: Array[VJParam], p_lang: Lang):
	params = p_params
	lang = p_lang
	lang.changed.connect(_retranslate)
	hidden_for_good = Launch.hide_panel
	layout = PanelLayout.load_from(layout_path)

	_build_columns()
	_build_help()

	_watch_viewport()

	select(0)
	fps_label.lang = lang
	fps_label.visible = show_fps
	if hidden_for_good:
		rows.visible = false
		help_box.visible = false
		return
	wake()


## Lays the settings out in as many columns as it takes to fit the screen, breaking
## only between sections so a section is never split in two. The panel used to be a
## single column and simply grew past the bottom of the screen every time a setting
## was added; this way it cannot.
func _build_columns():
	var groups := group_by_section()

	# A widget per setting, put in place by the setting's own index rather than
	# appended. The panel no longer builds the settings in the order they were
	# declared, and `select()` reads these arrays alongside `params`. A setting in a
	# hidden section has no widgets at all, and its slot stays null.
	_name_labels.clear()
	_sliders.clear()
	_value_labels.clear()
	_name_labels.resize(params.size())
	_sliders.resize(params.size())
	_value_labels.resize(params.size())
	_reading_order.clear()
	_dimmed.clear()

	columns = HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	# Columns run left to right from the screen edge; each one is bottom-aligned
	# inside itself, so the whole panel sits in the bottom-left corner as before.
	columns.alignment = BoxContainer.ALIGNMENT_BEGIN
	columns.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rows.add_child(columns)

	# The width the columns end up needing is not known here: a column is as wide as
	# its widest label, and a label coming from the fallback font measures short
	# until it has been drawn (see `_new_column()`). Thus the fit is not computed
	# once but followed — every time the run of columns settles on a new size.
	columns.resized.connect(_fit_window)
	# The scale has to be put back after every sort. A container fits each child into its
	# rectangle and, doing so, resets that child's scale to 1 — so a scale set once was
	# undone by the next sort, and how long it lived was a matter of timing. Measured
	# with four columns: the panel came up 2062 px wide in a 1920 window and stayed that
	# wide, with its last column off the right edge. `resized` alone cannot catch this,
	# because the run of columns does not change size when its scale is taken away.
	if not rows.sort_children.is_connected(_fit_window):
		rows.sort_children.connect(_fit_window)

	var placed := plan(groups, editor.active)
	if editor.active:
		editor.keep_a_section(placed)

	for keys in placed:
		_column = _new_column(columns)
		for at in range(keys.size()):
			_build_section(_group_of(groups, keys[at]), at > 0)


## What the layout says goes where, for the window the panel is in now.
func plan(groups: Array, with_hidden: bool) -> Array:
	var infos: Array = []
	for group in groups:
		infos.append({"key": group["key"], "rows": group["params"].size()})
	var budget := get_viewport().get_visible_rect().size.y - vertical_margin - HELP_HEIGHT
	return layout.plan(infos, budget, with_hidden)


## One section: its header, then a row per setting. In edit mode a hidden section is
## drawn too, dimmed, and its settings stay out of the reading order.
func _build_section(group: Dictionary, spaced: bool):
	var key: String = group["key"]
	var away := layout.hidden.has(key)
	_build_section_header(key, spaced)
	for p in group["params"]:
		var index := params.find(p)
		_build_row(p, index)
		if away:
			_dimmed[index] = true
			# On screen so that it can be brought back, and out of reach until then.
			_sliders[index].mouse_filter = Control.MOUSE_FILTER_IGNORE
			_name_labels[index].mouse_filter = Control.MOUSE_FILTER_IGNORE
			_value_labels[index].mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:
			_reading_order.append(index)


static func _group_of(groups: Array, key: String) -> Dictionary:
	for group in groups:
		if group["key"] == key:
			return group
	return {}


## Moves the panel to the console window, or brings it back over the projection.
## Called by `console_window.gd` once the reparenting is done, because everything
## here has to be measured against the window the panel is in *now*.
func set_on_console(value: bool):
	on_console = value
	_watch_viewport()
	relayout()
	if on_console:
		# Whatever the launcher decided about the panel, it decided it about a panel
		# projected on a wall. On the console there is no wall.
		wake()
		return
	if hidden_for_good:
		rows.visible = false
		help_box.visible = false
	else:
		wake()


## The layout is measured against the window the panel is in, thus it has to be
## redone when that window changes — a resize, or the move to and from the console.
func _watch_viewport():
	var current := get_viewport()
	if _watched == current:
		return
	if _watched != null and _watched.size_changed.is_connected(_on_viewport_resized):
		_watched.size_changed.disconnect(_on_viewport_resized)
	_watched = current
	_watched.size_changed.connect(_on_viewport_resized)


## Lays the panel out again for the window it is in now. Called when that window is
## resized, and when the panel moves between the projection and the console: the
## column count comes from the height on offer, and neither answer survives the trip.
##
## The settings themselves are untouched — this rebuilds the widgets that show them,
## and puts the selection back where the operator left it.
func relayout():
	# Nothing to measure against while the panel is between two windows: the console
	# closing frees its window, and the size it reports on the way out belongs to a
	# viewport this panel has already left.
	if params.is_empty() or get_viewport() == null:
		return
	# The widgets a drag is holding are about to be replaced.
	editor.end_drag()
	for pair in _row_listeners:
		pair[0].changed.disconnect(pair[1])
	_row_listeners.clear()
	for child in rows.get_children():
		child.queue_free()
		rows.remove_child(child)
	section_labels.clear()
	section_keys.clear()

	var was_selected := selected
	_build_columns()
	select(was_selected)


func _on_viewport_resized():
	# Only the window the panel is in now. A window being torn down resizes as it
	# goes, and that is not a layout this panel has any business following.
	if get_viewport() != _watched:
		return
	relayout()
	# A window that has just appeared, or grown, is a gesture as much as a keypress.
	wake()


## Scales the settings down when the window cannot hold them at full size.
##
## The column count comes from the height on offer, and on a short window that
## answer is "many" — which then runs off the right-hand edge, where nobody can read
## it and nothing says so. The console window makes this ordinary: it is whatever
## size the operator's screen and window manager leave it, not the 1080p the panel
## was drawn for.
##
## Only ever shrinks. A panel blown up to fill a large window would be a different
## instrument from the one the same operator used last night on the projector.
func _fit_window():
	if columns == null or get_viewport() == null:
		return
	var room := get_viewport().get_visible_rect().size
	var needed := columns.get_combined_minimum_size()
	if needed.x <= 0.0 or needed.y <= 0.0:
		return
	# The panel sits 24 px in from the left edge and keeps the same margin on the
	# right; the help text at the top is not ours to scale.
	var across := (room.x - 48.0) / needed.x
	var down := (room.y - vertical_margin - HELP_HEIGHT) / needed.y
	var factor := clampf(minf(across, down), 0.35, 1.0)
	# Grown from the bottom-left corner, which is where the panel has always been
	# anchored and where the hand looks for it.
	columns.pivot_offset = Vector2(0.0, columns.size.y)
	columns.scale = Vector2(factor, factor)


func group_by_section() -> Array:
	var groups: Array = []
	var current := ""
	for p in params:
		if p.section != current:
			current = p.section
			groups.append({"key": current, "params": []})
		groups[-1]["params"].append(p)
	return groups


## One screen column: a three-column grid, so the name, the slider and the value line
## up across every row in it by construction — section headers included, since they
## simply take a row of their own.
##
## Column alignment is the engine's job here, and it was this file's first. That did
## not hold. A glyph coming from the **fallback** font — every arrow in this panel:
## the `←` in "SPHERE ← TREBLE", the `→` on two-way values — measures about twenty
## pixels narrower than it is drawn, until it has been drawn once. Asked from
## `build()`, "LASERS ← MID" answered 111 px against a real 131; asked a frame later,
## still short; right only after some tens of frames. Any number of frames to wait
## would have been a guess that happened to work here. A container has no such
## problem: when the metric settles, the minimum size changes and the layout follows
## it, that frame and every frame after.
##
## The bottom alignment lives on a box wrapped around the grid: a GridContainer has
## no alignment of its own, and the panel has always grown upwards from the bottom
## edge of the screen.
func _new_column(parent: HBoxContainer) -> GridContainer:
	var wrapper := VBoxContainer.new()
	wrapper.alignment = BoxContainer.ALIGNMENT_END
	parent.add_child(wrapper)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 2)
	wrapper.add_child(grid)
	return grid


func _build_section_header(key: String, spaced: bool):
	if spaced:
		for i in 3:
			var spacer := Control.new()
			spacer.custom_minimum_size.y = 10
			_column.add_child(spacer)

	var header := Label.new()
	header.text = _header_text(key)
	header.add_theme_font_size_override("font_size", 13)
	header.add_theme_color_override("font_color", SECTION_COLOR)
	if editor.active:
		# The mouse takes a section by its name; `_edit_mouse()` does the rest. The
		# label only has to be there to hit, and to say so with the cursor.
		header.mouse_filter = Control.MOUSE_FILTER_STOP
		header.mouse_default_cursor_shape = Control.CURSOR_MOVE
	else:
		# Outside the edit mode a double click on the name of a section puts every
		# setting in it back to its default. Not in the edit mode, where the same
		# gesture puts the section away.
		header.mouse_filter = _row_mouse_filter()
		header.gui_input.connect(_on_header_input.bind(key))
	_column.add_child(header)
	# The two cells the header does not use. A grid row is three cells wide whether
	# or not anything is in them.
	_column.add_child(Control.new())
	_column.add_child(Control.new())
	section_labels.append(header)
	section_keys.append(key)
	_style_header(header, key)


## Writes the names of the sections again, and marks the one being edited.
func refresh_headers():
	for i in range(section_labels.size()):
		section_labels[i].text = _header_text(section_keys[i])
		_style_header(section_labels[i], section_keys[i])


func _header_text(key: String) -> String:
	var text := lang.text(key)
	if not editor.active:
		return text
	if layout.hidden.has(key):
		text += "  " + lang.text("layout.hidden")
	return ("▸ " if key == editor.section else "  ") + text


## In edit mode the section being moved is the bright one, and a hidden one is faint.
func _style_header(header: Label, key: String):
	var color := SECTION_COLOR
	if editor.active and key == editor.section:
		color = Color.WHITE
	header.add_theme_color_override("font_color", color)
	header.modulate.a = 0.35 if (editor.active and layout.hidden.has(key)) else 1.0


func _build_row(p: VJParam, index: int):
	var name_label := Label.new()
	name_label.custom_minimum_size.x = MIN_NAME_WIDTH
	if p.tint.a > 0.0:
		name_label.add_theme_color_override("font_color", p.tint)
	# The name is a place to double click as much as the slider is: a label ignores the
	# mouse by default, so it has to be told not to.
	name_label.mouse_filter = _row_mouse_filter()
	name_label.gui_input.connect(_on_slider_input.bind(index))
	_column.add_child(name_label)

	var slider := HSlider.new()
	slider.min_value = p.min_value
	slider.max_value = p.max_value
	slider.step = p.step
	slider.value = p.value
	slider.custom_minimum_size.x = 200
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Without this the sliders swallow the arrow keys and break navigation.
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(_on_slider_moved.bind(index))
	slider.gui_input.connect(_on_slider_input.bind(index))
	slider.mouse_filter = _row_mouse_filter()
	_column.add_child(slider)

	var value_label := Label.new()
	value_label.custom_minimum_size.x = MIN_VALUE_WIDTH
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.mouse_filter = _row_mouse_filter()
	value_label.gui_input.connect(_on_slider_input.bind(index))
	_column.add_child(value_label)

	_name_labels[index] = name_label
	_sliders[index] = slider
	_value_labels[index] = value_label

	var listener := _on_param_changed.bind(index)
	p.changed.connect(listener)
	_row_listeners.append([p, listener])


## Whether a row takes the mouse. Not while an external surface has the wheel: the panel
## refuses the mouse then, so a stray touch on a projected panel cannot move anything, and
## that has to hold for the names and the numbers as much as for the sliders. Asked at the
## moment a row is built too, because the panel is rebuilt whenever its window changes,
## and a row built during a hand-over would otherwise come up taking the mouse.
func _row_mouse_filter() -> int:
	return Control.MOUSE_FILTER_IGNORE if external_control else Control.MOUSE_FILTER_STOP


func _build_help():
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 13)
	_status.add_theme_color_override("font_color", SECTION_COLOR)
	help_box.add_child(_status)

	help_box.add_child(editor.banner)

	for key in HELP_KEYS:
		var label := Label.new()
		label.text = lang.text(key)
		label.add_theme_font_size_override("font_size", 13)
		label.modulate = Color(1, 1, 1, 0.55)
		help_box.add_child(label)
		_help_labels.append(label)


## Set by the controller once the servers are up: the address to type into a phone,
## and whether a pad is plugged in.
func set_status(text: String):
	_status_text = text
	if _status:
		_status.text = text


## Where a control is on screen, in the panel's canvas coordinates. Read through its
## transform, so it is right when the columns are scaled down to fit a small window.
static func rect_of(control: Control) -> Rect2:
	var t := control.get_global_transform()
	return Rect2(t * Vector2.ZERO, Vector2.ZERO).expand(t * control.size)


## The label of a section, or null when it is not on the panel.
func header_of(key: String) -> Label:
	var at := section_keys.find(key)
	return section_labels[at] if at >= 0 else null


## Rewrites every piece of text in place when the language changes. Cheaper and
## far less disruptive than tearing the panel down and rebuilding it.
func _retranslate():
	refresh_headers()
	editor.refresh_banner()
	for i in range(_help_labels.size()):
		_help_labels[i].text = lang.text(HELP_KEYS[i])
	select(selected)


# --------------------------------------------------------------------------
# Keeping values and display in step
# --------------------------------------------------------------------------

## A double click on a row — its slider, its name or its number — puts the setting back to
## the value it was declared with. On a slider the first click of the pair has already
## moved it to where it landed, and this then overrides it, so the double click ends at
## the default wherever it fell. Taken, so that the slider does not go on to start a drag
## from it.
func _on_slider_input(event: InputEvent, index: int):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed and event.double_click:
		params[index].reset()
		select(index)
		wake()
		get_viewport().set_input_as_handled()


## A double click on the name of a section puts every setting in it back to the value it
## was declared with. It does what a double click on one row does, for all of them.
func _on_header_input(event: InputEvent, key: String):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed and event.double_click:
		reset_section(key)
		get_viewport().set_input_as_handled()


## Every setting of a section back to its declared value.
##
## Done from the last to the first. The colour channels flip the colour mode to manual
## when they are written — that is what makes a RED slider do something in random mode —
## and the mode is declared before them, so resetting in declaration order would put the
## mode back to random and then have the channels knock it over again. The other way
## round, the mode is the last word, and a reset colour section is a random one.
func reset_section(key: String):
	var first := -1
	for i in range(params.size() - 1, -1, -1):
		if params[i].section == key:
			params[i].reset()
			first = i
	if first >= 0:
		select(first)
		wake()


func _on_slider_moved(value: float, index: int):
	params[index].set_value(value)
	select(index)
	wake()


## The parameter changed, wherever it came from. The slider is put back in place
## without re-emitting, otherwise an OSC round trip would loop on itself.
func _on_param_changed(value: float, index: int):
	_sliders[index].set_value_no_signal(value)
	_value_labels[index].text = params[index].format_value()


## The setting one row up or down the panel from the selected one, wrapping at the
## end of the last column.
func _step(direction: int) -> int:
	var at := _reading_order.find(selected)
	if at < 0:
		return selected
	return _reading_order[wrapi(at + direction, 0, _reading_order.size())]


func select(index: int):
	selected = wrapi(index, 0, params.size())
	# A setting in a hidden section is not on the panel to be selected: land on the
	# first one that is.
	if not _reading_order.is_empty() and not _reading_order.has(selected):
		selected = _reading_order[0]
	for i in range(params.size()):
		if _name_labels[i] == null:
			continue
		var on := i == selected
		var alpha := 1.0 if on else 0.5
		if _dimmed.has(i):
			on = false
			alpha = 0.2
		_name_labels[i].text = ("  ▸ " if on else "     ") + params[i].label()
		_name_labels[i].modulate = Color(1, 1, 1, alpha)
		_value_labels[i].modulate = Color(1, 1, 1, alpha)
		_value_labels[i].text = params[i].format_value()


# --------------------------------------------------------------------------
# Auto-hide
# --------------------------------------------------------------------------

func set_brightness(value: float):
	brightness = clampf(value, 0.0, 1.0)
	fps_label.modulate.a = brightness
	help_box.modulate.a = brightness
	# Only touch the panel if it is actually up: mid-fade or hidden, the alpha
	# belongs to the fade and writing to it would flash the panel back on.
	if rows.visible and _fade == null:
		rows.modulate.a = brightness


## Called when something other than this keyboard moves a setting. Any keypress
## hands control back, so the way out is the thing you were about to do anyway.
func set_external_control(active: bool, dim_to: float):
	# On the console there is nothing to duck out of the way of: the wall does not
	# show this panel, and a console that dimmed itself every time Chataigne moved a
	# fader would be unreadable for exactly as long as the set lasts.
	if on_console:
		return
	if active == external_control:
		return
	external_control = active
	for row in [_sliders, _name_labels, _value_labels]:
		for control in row:
			if control != null:
				control.mouse_filter = _row_mouse_filter()
	# The names of the sections as well, or a double click on one would reset a whole
	# section under a hand that is not the operator's. In the edit mode they take the
	# mouse for the edit mode itself, and that is not affected.
	if not editor.active:
		for header in section_labels:
			if is_instance_valid(header):
				header.mouse_filter = _row_mouse_filter()
	if active:
		_restore_brightness = brightness
		set_brightness(dim_to)
	else:
		set_brightness(_restore_brightness)


func wake():
	# Every route back on screen goes through here — a keypress, a click, the pad,
	# a language change — so one guard covers all of them.
	if hidden_for_good and not on_console:
		return
	_idle = 0.0
	if _fade:
		_fade.kill()
		_fade = null
	rows.visible = true
	rows.modulate.a = brightness
	help_box.visible = true
	help_box.modulate.a = brightness


func _fade_out():
	_fade = create_tween()
	_fade.tween_property(rows, "modulate:a", 0.0, 0.7)
	_fade.parallel().tween_property(help_box, "modulate:a", 0.0, 0.7)
	_fade.tween_callback(func():
		rows.visible = false
		help_box.visible = false)


signal mouse_reclaimed


func _input(event: InputEvent):
	if editor.active and editor.handle_mouse(event):
		return
	if external_control and event is InputEventMouse:
		# A click asks for the panel back; motion does not.
		if event is InputEventMouseButton and event.pressed:
			mouse_reclaimed.emit()
			wake()
			get_viewport().set_input_as_handled()
		return

	# The slightest gesture calls the panel back; it is silence that hides it.
	if event is InputEventKey or event is InputEventMouse:
		if rows.visible and _fade == null:
			_idle = 0.0
		else:
			wake()


## The panel's own shortcuts. Public and called by the controller rather than taken
## from `_unhandled_input`, because the keyboard reaches whichever window has the
## focus and the panel is only ever in one of them: with the console open, the
## arrows have to work from the projection window too, where this node is not.
func handle_key(event: InputEventKey) -> bool:
	if not event.pressed:
		return false
	if event.keycode == KEY_F6:
		editor.set_active(not editor.active)
		return true
	if editor.active and editor.handle_key(event):
		return true
	match event.keycode:
		KEY_UP:
			select(_step(-1))
		KEY_DOWN:
			select(_step(1))
		KEY_LEFT:
			if _reading_order.has(selected):
				params[selected].nudge(-1, event.shift_pressed)
		KEY_RIGHT:
			if _reading_order.has(selected):
				params[selected].nudge(1, event.shift_pressed)
		KEY_H:
			pinned = not pinned
			wake()
		KEY_F3:
			fps_label.toggle()
		_:
			return false
	return true


# --------------------------------------------------------------------------
# Loop
# --------------------------------------------------------------------------

func _process(delta: float):
	if rows.visible and not pinned and not editor.active and not on_console and _fade == null:
		_idle += delta
		if _idle >= hide_delay:
			_fade_out()

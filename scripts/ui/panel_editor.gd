class_name PanelEditor
extends RefCounted

## The mode in which the operator arranges the panel: sections move up and down and
## across columns, and can be put away. `F6` opens and closes it.
##
## This is the hand's half: which key or gesture means which move, and what follows the
## pointer. What a move *does* is `PanelLayout`, which has no nodes in it, and drawing
## the result is `ControlPanel.relayout()`. The mouse and the keys end in the same calls.
##
## The mouse: a press on a section name chooses it; moved past a few pixels it becomes a
## drag, and the section lands where it is let go.

const DRAG_THRESHOLD := 6.0
## How far right of the last column a drop still means "beside it" rather than in it.
const NEW_COLUMN_MARGIN := 30.0

var active: bool = false
## The section the edit keys act on.
var section: String = ""
## The line that says how to use the mode. The panel puts it with the help.
var banner := Label.new()

var pressed_key: String = ""
## The release that ends a double click, which has nothing left to do.
var swallow_release: bool = false
var dragging: bool = false
## The name that follows the pointer, and the bar that shows where it would land.
var ghost: Label
var marker: ColorRect

var _press_at: Vector2 = Vector2.ZERO
var _panel: ControlPanel


func _init(panel: ControlPanel):
	_panel = panel
	banner.add_theme_font_size_override("font_size", 13)
	banner.visible = false


## Falls back to the first section when the one being edited is not in this plan.
func keep_a_section(plan: Array):
	for column in plan:
		if column.has(section):
			return
	section = plan[0][0] if not plan.is_empty() else ""


## The sections as they are placed now, the hidden ones included.
func _everything() -> Array:
	return _panel.plan(_panel.group_by_section(), true)


## Enters or leaves the edit mode, in which the sections can be moved, put away and
## brought back. It is left with the same key, and the arrangement is saved as it goes
## and again on the way out.
##
## Refused on a projection that was told to show no panel: the operator cannot see
## what they would be moving. On the console there is nothing to refuse.
func set_active(on: bool):
	if on == active:
		return
	if on and _panel.hidden_for_good and not _panel.on_console:
		return
	active = on
	if not on:
		_panel.layout.save(_panel.layout_path)
	_panel.relayout()
	refresh_banner()
	_panel.wake()


func refresh_banner():
	banner.visible = active
	banner.text = _panel.lang.text("layout.help")
	banner.add_theme_color_override("font_color", Color.WHITE)


## The keys of the edit mode. Everything else falls through to the show, so the
## presets and the rest still answer while the panel is being arranged — but not
## SPACE and R, which the operator has no reason to press here and would fire in
## front of the room.
func handle_key(event: InputEventKey) -> bool:
	match event.keycode:
		KEY_UP, KEY_DOWN:
			var direction := -1 if event.keycode == KEY_UP else 1
			if event.shift_pressed:
				_apply_edit(_panel.layout.move_vertical(_everything(), section, direction))
			else:
				_step_section(direction)
		KEY_LEFT, KEY_RIGHT:
			var direction := -1 if event.keycode == KEY_LEFT else 1
			_apply_edit(_panel.layout.move_horizontal(_everything(), section, direction))
		KEY_ENTER, KEY_KP_ENTER, KEY_X:
			if section != "":
				_apply_edit(_panel.layout.toggle_hidden(section))
		KEY_BACKSPACE, KEY_DELETE:
			_panel.layout.reset()
			_apply_edit(true)
		KEY_SPACE, KEY_R:
			pass
		_:
			return false
	return true


func _apply_edit(changed: bool):
	if not changed:
		return
	_panel.layout.save(_panel.layout_path)
	_panel.relayout()


## Previous or next section in the order the panel shows them, wrapping.
func _step_section(direction: int):
	var order: Array = []
	for column in _everything():
		order.append_array(column)
	if order.is_empty():
		return
	var at := order.find(section)
	_choose_section(order[wrapi(at + direction, 0, order.size())])


func _choose_section(key: String):
	section = key
	_panel.refresh_headers()


## The mouse in the edit mode. Answers whether it took the event.
##
## Everything is worked out in the panel's own canvas coordinates, from the on-screen
## rectangles of what is there. The columns may be scaled down to fit a small window,
## and a rectangle read through its transform is still right when they are.
func handle_mouse(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var at := _canvas_position(event)
			if event.pressed:
				var key := _header_at(at)
				if key == "":
					return false
				_choose_section(key)
				if event.double_click:
					# Twice on a name puts the section away, or brings it back. Taken
					# on the second press, and its release is swallowed with it, so
					# that a hand still moving cannot start a drag from a section that
					# is about to be redrawn.
					swallow_release = true
					_apply_edit(_panel.layout.toggle_hidden(key))
					_panel.get_viewport().set_input_as_handled()
					return true
				pressed_key = key
				_press_at = at
				dragging = false
				_panel.get_viewport().set_input_as_handled()
				return true
			if swallow_release:
				swallow_release = false
				_panel.get_viewport().set_input_as_handled()
				return true
			if pressed_key != "":
				if dragging:
					_drop(at)
				end_drag()
				_panel.get_viewport().set_input_as_handled()
				return true
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			if dragging:
				# The way out of a drag that was a mistake. Not ESC: that quits the show.
				end_drag()
				_panel.get_viewport().set_input_as_handled()
				return true
			# Not dragging, the right button is free: on a name it puts the section
			# away, or brings it back, like a double click and like ENTER.
			var key := _header_at(_canvas_position(event))
			if key == "":
				return false
			_choose_section(key)
			end_drag()
			_apply_edit(_panel.layout.toggle_hidden(key))
			_panel.get_viewport().set_input_as_handled()
			return true
	elif event is InputEventMouseMotion and pressed_key != "":
		var at := _canvas_position(event)
		if not dragging and at.distance_to(_press_at) > DRAG_THRESHOLD:
			_begin_drag()
		if dragging:
			_update_drag(at)
		_panel.get_viewport().set_input_as_handled()
		return true
	return false


## Where an event is, in the coordinates the panel's controls are drawn in.
func _canvas_position(event: InputEvent) -> Vector2:
	var local := _panel.rows.make_input_local(event) as InputEventMouse
	return _panel.rows.get_global_transform() * local.position


## The section whose name is under this point, or "".
func _header_at(at: Vector2) -> String:
	for i in range(_panel.section_labels.size()):
		if is_instance_valid(_panel.section_labels[i]) and ControlPanel.rect_of(_panel.section_labels[i]).has_point(at):
			return _panel.section_keys[i]
	return ""


func _begin_drag():
	dragging = true
	if ghost == null:
		ghost = Label.new()
		ghost.add_theme_font_size_override("font_size", 15)
		ghost.add_theme_color_override("font_color", Color.WHITE)
		ghost.modulate.a = 0.85
		ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ghost.z_index = 10
		_panel.add_child(ghost)
		marker = ColorRect.new()
		marker.color = ControlPanel.SECTION_COLOR
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		marker.z_index = 10
		_panel.add_child(marker)
	ghost.text = _panel.lang.text(pressed_key)
	ghost.visible = true


## The section follows the pointer, and a bar shows where it would land — or nothing,
## where letting go would change nothing, so that the bar never promises a move that
## does not happen.
func _update_drag(at: Vector2):
	ghost.position = at + Vector2(14.0, 10.0)
	var target := _drop_target(at)
	marker.visible = false
	if target.is_empty() or not _would_change(target):
		return
	var wrappers := _panel.columns.get_children()
	if target["column"] >= wrappers.size():
		var last := ControlPanel.rect_of(wrappers[-1])
		marker.position = Vector2(last.end.x + NEW_COLUMN_MARGIN * 0.5, last.position.y)
		marker.size = Vector2(3.0, last.size.y)
	else:
		var column := ControlPanel.rect_of(wrappers[target["column"]])
		var kept: Array = target["kept"]
		var y := column.end.y - 2.0
		if target["index"] < kept.size():
			y = ControlPanel.rect_of(_panel.header_of(kept[target["index"]])).position.y - 8.0
		marker.position = Vector2(column.position.x, y)
		marker.size = Vector2(column.size.x, 3.0)
	marker.visible = true


## Which column, and which place in it, a drop at this point means. `kept` is that
## column without the section being dragged, which is what `index` counts.
func _drop_target(at: Vector2) -> Dictionary:
	var plan := _everything()
	var wrappers := _panel.columns.get_children()
	if plan.is_empty() or wrappers.size() != plan.size():
		return {}
	if at.x > ControlPanel.rect_of(wrappers[-1]).end.x + NEW_COLUMN_MARGIN:
		return {"column": plan.size(), "index": 0, "kept": []}

	var best := 0
	var best_gap := INF
	for i in range(wrappers.size()):
		var r := ControlPanel.rect_of(wrappers[i])
		var gap := 0.0 if (at.x >= r.position.x and at.x <= r.end.x) \
				else minf(absf(at.x - r.position.x), absf(at.x - r.end.x))
		if gap < best_gap:
			best = i
			best_gap = gap

	var kept: Array = plan[best].filter(func(k): return k != pressed_key)
	var index := 0
	for key in kept:
		if ControlPanel.rect_of(_panel.header_of(key)).get_center().y < at.y:
			index += 1
	return {"column": best, "index": index, "kept": kept}


func _would_change(target: Dictionary) -> bool:
	# Tried on a copy: the real layout is not touched until the drop.
	var trial := PanelLayout.from_dict(_panel.layout.to_dict())
	return trial.move_to(_everything(), pressed_key,
		target["column"], target["index"])


func _drop(at: Vector2):
	var target := _drop_target(at)
	if target.is_empty():
		return
	_apply_edit(_panel.layout.move_to(_everything(), pressed_key,
		target["column"], target["index"]))


func end_drag():
	pressed_key = ""
	dragging = false
	if ghost:
		ghost.visible = false
		marker.visible = false

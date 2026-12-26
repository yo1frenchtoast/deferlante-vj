class_name LaunchForm
extends GridContainer

## The launcher's form: a name on the left, a control on the right, one row per setting,
## with an optional note under it.

## Matches the panel's section headers, so the two screens look like one program.
const HEADING := Color(1.0, 0.72, 0.35)
const DIM := Color(0.62, 0.62, 0.62)

var lang: Lang


func _init(p_lang: Lang):
	lang = p_lang
	columns = 2
	add_theme_constant_override("h_separation", 28)
	add_theme_constant_override("v_separation", 9)


static func spacer(height: int) -> Control:
	var empty := Control.new()
	empty.custom_minimum_size = Vector2(0, height)
	return empty


func option(key: String, choices: Array) -> OptionButton:
	_heading(key)
	var button := OptionButton.new()
	button.custom_minimum_size = Vector2(340, 0)
	for choice in choices:
		button.add_item(choice)
	add_child(button)
	return button


func check(key: String, label_key: String = "") -> CheckBox:
	_heading(key)
	var box := CheckBox.new()
	if label_key != "":
		box.text = lang.text(label_key)
	add_child(box)
	return box


func spin(key: String, low: int, high: int) -> SpinBox:
	_heading(key)
	var box := SpinBox.new()
	box.min_value = low
	box.max_value = high
	box.step = 1
	box.custom_minimum_size = Vector2(140, 0)
	add_child(box)
	return box


## An empty cell in the left column, so a note can sit under the control it explains
## without breaking the two-column rhythm.
func note() -> Label:
	add_child(Control.new())
	var label := Label.new()
	label.add_theme_color_override("font_color", DIM)
	add_child(label)
	return label


func _heading(key: String):
	var label := Label.new()
	label.text = lang.text(key)
	label.add_theme_color_override("font_color", HEADING)
	add_child(label)

extends Control

signal action_requested(action: StringName)
signal speed_selected(speed: float)

const ART := preload("res://scripts/ui_art.gd")
const SPEEDS: Array[float] = [1.0, 10.0, 50.0, 100.0, 200.0, 1000.0]

var _toggle: Button
var _options: PanelContainer
var _speed: OptionButton
var _next_wave: Button
var _p2: Button
var _hint: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position = Vector2(16, 12)
	_toggle = _button("Controls")
	_toggle.custom_minimum_size.x = 118
	add_child(_toggle)
	_toggle.pressed.connect(toggle)

	_options = PanelContainer.new()
	_options.position = Vector2(0, 54)
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("#18202bf5")
	frame.border_color = Color("#b49a63")
	frame.set_border_width_all(1)
	frame.set_corner_radius_all(8)
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		frame.set_content_margin(side, 12.0)
	_options.add_theme_stylebox_override("panel", frame)
	add_child(_options)
	_options.hide()

	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 280
	column.add_theme_constant_override("separation", 8)
	_options.add_child(column)

	_hint = Label.new()
	_hint.text = "Tap a unit to select it.\nPinch to zoom. Drag the lane when zoomed."
	_hint.add_theme_font_size_override("font_size", 13)
	column.add_child(_hint)

	_speed = OptionButton.new()
	_speed.focus_mode = Control.FOCUS_NONE
	_speed.custom_minimum_size.y = 46
	for speed: float in SPEEDS:
		_speed.add_item("Speed  %d×" % int(speed))
	_speed.get_popup().add_theme_constant_override("v_separation", 22)
	_speed.item_selected.connect(func(index: int) -> void: speed_selected.emit(SPEEDS[index]))
	column.add_child(_speed)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	column.add_child(grid)
	_next_wave = _add_action(grid, "Next Wave", &"next_wave")
	_add_action(grid, "Lighting Mood", &"mood")
	_add_action(grid, "Zoom In", &"zoom_in")
	_add_action(grid, "Zoom Out", &"zoom_out")
	_p2 = _add_action(grid, "P2: CPU", &"toggle_p2")
	_add_action(grid, "Main Menu", &"menu")


func toggle() -> void:
	_options.visible = not _options.visible
	_toggle.text = "Close Controls" if _options.visible else "Controls"


func refresh(state: Dictionary) -> void:
	visible = not bool(state.get("battle_over", false))
	_p2.disabled = not bool(state.get("p2_can_toggle", false))
	_p2.text = "P2: CPU" if state.get("p2_is_cpu", false) else "P2: Tap"
	_next_wave.disabled = not bool(state.get("can_force_wave", true))
	var index := SPEEDS.find(float(state.get("speed_text", "1")))
	if index >= 0 and _speed.selected != index:
		_speed.select(index)


func _button(label: String) -> Button:
	var button := Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 46
	ART.button_skin(button)
	return button


func _add_action(parent: Control, label: String, action: StringName) -> Button:
	var button := _button(label)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(func() -> void: action_requested.emit(action))
	parent.add_child(button)
	return button

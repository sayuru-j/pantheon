extends Control
class_name HpBar2D
## Screen-space HP bar that tracks a 3D world position for the player.

var follow_target: Node3D
var world_offset: Vector3 = Vector3(0.0, 2.0, 0.0)
var show_value_label: bool = false

var _bg: ColorRect
var _fill: ColorRect
var _label: Label
var _bar_size: Vector2 = Vector2(64.0, 10.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_widgets()


func bind(
	target: Node3D,
	offset: Vector3,
	bar_size: Vector2,
	with_label: bool = false
) -> void:
	follow_target = target
	world_offset = offset
	_bar_size = bar_size
	show_value_label = with_label
	_ensure_widgets()
	custom_minimum_size = _bar_size
	size = _bar_size
	if _bg:
		_bg.size = _bar_size
	if _fill:
		_fill.size = Vector2(_bar_size.x, maxf(_bar_size.y - 2.0, 2.0))
		_fill.position = Vector2(0.0, 1.0)
	if _label:
		_label.visible = with_label
		_label.position = Vector2(0.0, -18.0)
		_label.size = Vector2(_bar_size.x, 16.0)
	set_ratio(1.0)


func set_ratio(ratio: float) -> void:
	_ensure_widgets()
	var clamped: float = clampf(ratio, 0.0, 1.0)
	var fill_height: float = maxf(_bar_size.y - 2.0, 2.0)
	if clamped <= 0.0001:
		_fill.visible = false
		_fill.size = Vector2(0.0, fill_height)
		return
	_fill.visible = true
	_fill.size = Vector2(_bar_size.x * clamped, fill_height)
	_fill.position = Vector2(0.0, 1.0)


func set_value_text(text: String) -> void:
	_ensure_widgets()
	if _label:
		_label.text = text


func _process(_delta: float) -> void:
	if follow_target == null or not is_instance_valid(follow_target):
		visible = false
		return

	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		visible = false
		return

	var world_pos: Vector3 = follow_target.global_position + world_offset
	if camera.is_position_behind(world_pos):
		visible = false
		return

	visible = true
	var screen_pos: Vector2 = camera.unproject_position(world_pos)
	global_position = screen_pos - Vector2(_bar_size.x * 0.5, _bar_size.y * 0.5)


func _ensure_widgets() -> void:
	if _bg != null:
		return

	_bg = ColorRect.new()
	_bg.color = Color(0.35, 0.07, 0.07, 0.92)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.size = _bar_size
	add_child(_bg)

	_fill = ColorRect.new()
	_fill.color = Color(0.28, 0.86, 0.34, 1.0)
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.position = Vector2(0.0, 1.0)
	_fill.size = Vector2(_bar_size.x, maxf(_bar_size.y - 2.0, 2.0))
	add_child(_fill)

	_label = Label.new()
	_label.visible = false
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85, 1.0))
	_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_label.add_theme_constant_override("outline_size", 4)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)

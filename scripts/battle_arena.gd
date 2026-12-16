extends Node3D
## Battle lane arena: camera, spawn helpers, test hotkeys, and victory flow.

const UNIT_SCENE: PackedScene = preload("res://scenes/unit.tscn")
const GOD_KATARAGAMA: String = "sri_lankan_kataragama"
const GOD_VIBHISHANA: String = "sri_lankan_vibhishana"

@export var lane_min_x: float = -16.0
@export var lane_max_x: float = 16.0
@export var lane_half_width: float = 2.5

@export_group("Camera — side view")
@export var camera_position: Vector3 = Vector3(0.0, 7.5, 28.0)
@export var camera_look_at: Vector3 = Vector3(0.0, 1.0, 0.0)
@export var camera_fov: float = 42.0
@export var camera_near: float = 0.1
@export var camera_far: float = 2500.0
@export var camera_dof_strength: float = 0.0

@export_group("Camera — pan")
@export var enable_camera_pan: bool = false
@export var camera_pan_speed: float = 10.0
@export var camera_edge_margin: float = 24.0
@export var camera_pan_limit: float = 12.0

@export_group("Test spawn")
@export var auto_battle_interval: float = 3.0

@onready var _camera: Camera3D = $Camera3D
@onready var _left_spawn: Marker3D = $LeftSpawn
@onready var _right_spawn: Marker3D = $RightSpawn
@onready var _left_base: ArenaBase = $LeftBase
@onready var _right_base: ArenaBase = $RightBase
@onready var _units_root: Node3D = $Units
@onready var _victory_layer: Control = $UI/VictoryLayer
@onready var _victory_label: Label = $UI/VictoryLayer/VictoryLabel
@onready var _restart_label: Label = $UI/VictoryLayer/RestartLabel
@onready var _help_label: Label = $UI/HelpLabel

var _camera_home: Vector3 = Vector3.ZERO
var _look_at_home: Vector3 = Vector3.ZERO
var _pan_offset_x: float = 0.0
var _battle_over: bool = false
var _auto_battle: bool = false
var _auto_battle_timer: float = 0.0
var _kataragama_units: Array[Dictionary] = []
var _vibhishana_units: Array[Dictionary] = []


func _ready() -> void:
	_camera_home = camera_position
	_look_at_home = camera_look_at
	_apply_camera_attributes()
	_setup_camera()
	_cache_unit_lists()
	_wire_bases()
	_victory_layer.visible = false
	_help_label.text = "TEST: 1/2/3 Kataragama (L)  |  8/9/0 Vibhishana (R)  |  Space auto-battle  |  R restart"


func _process(delta: float) -> void:
	if enable_camera_pan and not _battle_over:
		_update_camera_pan(delta)
	_setup_camera()

	if _battle_over:
		return

	if _auto_battle:
		_auto_battle_timer -= delta
		if _auto_battle_timer <= 0.0:
			_auto_battle_timer = auto_battle_interval
			_spawn_random_for_side("left")
			_spawn_random_for_side("right")


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return

	var key_event: InputEventKey = event
	if _battle_over:
		if key_event.physical_keycode == KEY_R:
			get_tree().reload_current_scene()
		return

	match key_event.physical_keycode:
		KEY_1:
			_spawn_god_unit_by_index(GOD_KATARAGAMA, "left", 0)
		KEY_2:
			_spawn_god_unit_by_index(GOD_KATARAGAMA, "left", 1)
		KEY_3:
			_spawn_god_unit_by_index(GOD_KATARAGAMA, "left", 2)
		KEY_8:
			_spawn_god_unit_by_index(GOD_VIBHISHANA, "right", 0)
		KEY_9:
			_spawn_god_unit_by_index(GOD_VIBHISHANA, "right", 1)
		KEY_0:
			_spawn_god_unit_by_index(GOD_VIBHISHANA, "right", 2)
		KEY_SPACE:
			_auto_battle = not _auto_battle
			_auto_battle_timer = 0.0
			_help_label.text = (
				"AUTO-BATTLE ON  |  Space to stop  |  R restart"
				if _auto_battle
				else "TEST: 1/2/3 Kataragama (L)  |  8/9/0 Vibhishana (R)  |  Space auto-battle  |  R restart"
			)


func get_spawn_position(side: String) -> Vector3:
	match side.to_lower():
		"left":
			return _left_spawn.global_position
		"right":
			return _right_spawn.global_position
		_:
			push_warning("Unknown spawn side '%s'; expected 'left' or 'right'." % side)
			return Vector3.ZERO


func get_enemy_base_x(side: String) -> float:
	match side.to_lower():
		"left":
			return lane_max_x + 2.5
		"right":
			return lane_min_x - 2.5
		_:
			push_warning("Unknown side '%s'; expected 'left' or 'right'." % side)
			return 0.0


func spawn_unit(unit_id: String, side: String) -> LaneUnit:
	if _battle_over:
		return null
	var data: Dictionary = DataLoader.get_unit(unit_id)
	if data.is_empty():
		push_warning("Unknown unit_id '%s'" % unit_id)
		return null

	var unit: LaneUnit = UNIT_SCENE.instantiate() as LaneUnit
	var lane_z: float = randf_range(-lane_half_width, lane_half_width)
	var spawn_pos: Vector3 = get_spawn_position(side)
	spawn_pos.z = lane_z
	_units_root.add_child(unit)
	unit.global_position = spawn_pos
	unit.setup(data, side, self, lane_z)
	return unit


func _cache_unit_lists() -> void:
	_kataragama_units = DataLoader.get_units_by_god(GOD_KATARAGAMA)
	_vibhishana_units = DataLoader.get_units_by_god(GOD_VIBHISHANA)


func _wire_bases() -> void:
	_left_base.side = "left"
	_right_base.side = "right"
	_left_base.destroyed.connect(_on_base_destroyed)
	_right_base.destroyed.connect(_on_base_destroyed)


func _spawn_god_unit_by_index(god_id: String, side: String, index: int) -> void:
	var list: Array[Dictionary] = _kataragama_units if god_id == GOD_KATARAGAMA else _vibhishana_units
	if index < 0 or index >= list.size():
		return
	var unit_id: String = String(list[index].get("unit_id", ""))
	spawn_unit(unit_id, side)


func _spawn_random_for_side(side: String) -> void:
	var list: Array[Dictionary] = _kataragama_units if side == "left" else _vibhishana_units
	if list.is_empty():
		return
	var pick: Dictionary = list[randi() % list.size()]
	spawn_unit(String(pick.get("unit_id", "")), side)


func _on_base_destroyed(side_name: String) -> void:
	if _battle_over:
		return
	_battle_over = true
	_auto_battle = false
	if side_name == "left":
		_victory_label.text = "Vibhishana Wins!"
	else:
		_victory_label.text = "Kataragama Wins!"
	_restart_label.text = "Press R to restart"
	_victory_layer.visible = true


func _setup_camera() -> void:
	var pos := camera_position + Vector3(_pan_offset_x, 0.0, 0.0)
	var target := camera_look_at + Vector3(_pan_offset_x, 0.0, 0.0)
	_camera.fov = camera_fov
	_camera.near = camera_near
	_camera.far = camera_far
	_camera.position = pos
	_camera.look_at(target, Vector3.UP)


func _apply_camera_attributes() -> void:
	var attrs := CameraAttributesPractical.new()
	if camera_dof_strength > 0.0:
		attrs.dof_blur_far_enabled = true
		attrs.dof_blur_near_enabled = true
		attrs.dof_blur_amount = clampf(camera_dof_strength * 0.12, 0.0, 1.0)
		attrs.dof_blur_far_distance = 24.0
		attrs.dof_blur_far_transition = 16.0
		attrs.dof_blur_near_distance = 2.0
		attrs.dof_blur_near_transition = 2.5
	else:
		attrs.dof_blur_far_enabled = false
		attrs.dof_blur_near_enabled = false
		attrs.dof_blur_amount = 0.0
	_camera.attributes = attrs


func _update_camera_pan(delta: float) -> void:
	var pan_input: float = 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		pan_input -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		pan_input += 1.0

	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	if mouse_pos.x <= camera_edge_margin:
		pan_input -= 1.0
	elif mouse_pos.x >= viewport_size.x - camera_edge_margin:
		pan_input += 1.0

	pan_input = clampf(pan_input, -1.0, 1.0)
	if is_zero_approx(pan_input):
		return

	_pan_offset_x = clampf(
		_pan_offset_x + pan_input * camera_pan_speed * delta,
		-camera_pan_limit,
		camera_pan_limit
	)

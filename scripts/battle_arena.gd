extends Node3D
## Battle lane arena for Pantheon: The Lane Battle.
## Fixed 2.5D side-view camera with lane helpers for upcoming units.

@export var lane_min_x: float = -16.0
@export var lane_max_x: float = 16.0
@export var lane_half_width: float = 2.5

@export_group("Camera — side view")
@export var camera_position: Vector3 = Vector3(0.0, 7.5, 28.0)
@export var camera_look_at: Vector3 = Vector3(0.0, 1.0, 0.0)
@export var camera_fov: float = 42.0
@export var camera_near: float = 0.1
@export var camera_far: float = 2500.0
@export var camera_dof_strength: float = 0.0 ## 0 keeps the lane sharp.

@export_group("Camera — pan")
@export var enable_camera_pan: bool = false
@export var camera_pan_speed: float = 10.0
@export var camera_edge_margin: float = 24.0
@export var camera_pan_limit: float = 12.0

@onready var _camera: Camera3D = $Camera3D
@onready var _left_spawn: Marker3D = $LeftSpawn
@onready var _right_spawn: Marker3D = $RightSpawn

var _camera_home: Vector3 = Vector3.ZERO
var _look_at_home: Vector3 = Vector3.ZERO
var _pan_offset_x: float = 0.0


func _ready() -> void:
	_camera_home = camera_position
	_look_at_home = camera_look_at
	_apply_camera_attributes()
	_setup_camera()


func _process(delta: float) -> void:
	if enable_camera_pan:
		_update_camera_pan(delta)
	_setup_camera()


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
			# Left-side units advance toward the right base.
			return lane_max_x + 2.5
		"right":
			# Right-side units advance toward the left base.
			return lane_min_x - 2.5
		_:
			push_warning("Unknown side '%s'; expected 'left' or 'right'." % side)
			return 0.0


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

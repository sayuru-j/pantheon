extends Node3D
## Battle lane arena for Pantheon: The Lane Battle.
## Provides spawn helpers and a fixed 2.5D side-view camera.

@export var lane_min_x: float = -16.0
@export var lane_max_x: float = 16.0
@export var lane_half_width: float = 2.5
@export var enable_camera_pan: bool = false
@export var camera_pan_speed: float = 8.0
@export var camera_edge_margin: float = 24.0
@export var camera_pan_limit: float = 6.0
@export var camera_position: Vector3 = Vector3(0.0, 22.0, 20.0)
@export var camera_look_at: Vector3 = Vector3(0.0, 0.5, 0.0)
@export var camera_fov: float = 48.0

@onready var _camera: Camera3D = $Camera3D
@onready var _left_spawn: Marker3D = $LeftSpawn
@onready var _right_spawn: Marker3D = $RightSpawn

var _camera_home: Vector3 = Vector3.ZERO


func _ready() -> void:
	_setup_camera()
	_camera_home = _camera.position


func _setup_camera() -> void:
	_camera.position = camera_position
	_camera.fov = camera_fov
	_camera.look_at(camera_look_at, Vector3.UP)


func _process(delta: float) -> void:
	if not enable_camera_pan:
		return
	_update_camera_pan(delta)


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


func _update_camera_pan(delta: float) -> void:
	var pan_input: float = 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		pan_input -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		pan_input += 1.0

	# Optional mouse-edge pan.
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	if mouse_pos.x <= camera_edge_margin:
		pan_input -= 1.0
	elif mouse_pos.x >= viewport_size.x - camera_edge_margin:
		pan_input += 1.0

	pan_input = clampf(pan_input, -1.0, 1.0)
	if is_zero_approx(pan_input):
		return

	var next_x: float = _camera.position.x + pan_input * camera_pan_speed * delta
	next_x = clampf(next_x, _camera_home.x - camera_pan_limit, _camera_home.x + camera_pan_limit)
	_camera.position.x = next_x

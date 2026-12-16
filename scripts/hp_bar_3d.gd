extends Node3D
class_name HpBar3D
## Compact world-space HP bar, parented to a unit and camera-facing.

@export var bar_width: float = 0.7
@export var bar_height: float = 0.1

var _bg: MeshInstance3D
var _fill: MeshInstance3D
var _fill_mesh: BoxMesh


func _ready() -> void:
	_build()


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	look_at(camera.global_position, Vector3.UP)
	rotate_object_local(Vector3.UP, PI)


func set_ratio(ratio: float) -> void:
	if _fill == null:
		_build()
	var clamped: float = clampf(ratio, 0.0, 1.0)
	if clamped <= 0.0001:
		_fill.visible = false
		_fill_mesh.size = Vector3(0.001, bar_height * 0.7, 0.04)
		_fill.position.x = -bar_width * 0.5
		return

	_fill.visible = true
	_fill_mesh.size = Vector3(bar_width * clamped, bar_height * 0.7, 0.04)
	_fill.position.x = -bar_width * 0.5 + _fill_mesh.size.x * 0.5
	_fill.position.z = 0.02
	_fill.scale = Vector3.ONE


func _build() -> void:
	if _fill != null:
		return

	var bg_mesh := BoxMesh.new()
	bg_mesh.size = Vector3(bar_width, bar_height, 0.03)
	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.4, 0.08, 0.08, 1.0)
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_bg = MeshInstance3D.new()
	_bg.mesh = bg_mesh
	_bg.material_override = bg_mat
	add_child(_bg)

	_fill_mesh = BoxMesh.new()
	_fill_mesh.size = Vector3(bar_width, bar_height * 0.7, 0.04)
	var fill_mat := StandardMaterial3D.new()
	fill_mat.albedo_color = Color(0.28, 0.86, 0.34, 1.0)
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_fill = MeshInstance3D.new()
	_fill.mesh = _fill_mesh
	_fill.material_override = fill_mat
	_fill.position.z = 0.02
	add_child(_fill)
	set_ratio(1.0)

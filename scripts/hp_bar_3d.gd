extends Node3D
class_name HpBar3D
## Billboarded red/green HP bar for units and bases.

@export var bar_width: float = 1.2
@export var bar_height: float = 0.14

var _bg: MeshInstance3D
var _fill: MeshInstance3D
var _fill_mesh: BoxMesh


func _enter_tree() -> void:
	if _fill == null:
		_build()


func set_ratio(ratio: float) -> void:
	if _fill == null:
		_build()
	var clamped: float = clampf(ratio, 0.0, 1.0)
	_fill.scale = Vector3(clamped, 1.0, 1.0)
	_fill.position.x = -bar_width * 0.5 * (1.0 - clamped)


func _build() -> void:
	if _fill != null:
		return
	var bg_mesh := BoxMesh.new()
	bg_mesh.size = Vector3(bar_width, bar_height, 0.04)
	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.45, 0.08, 0.08, 1.0)
	bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_bg = MeshInstance3D.new()
	_bg.mesh = bg_mesh
	_bg.material_override = bg_mat
	add_child(_bg)

	_fill_mesh = BoxMesh.new()
	_fill_mesh.size = Vector3(bar_width, bar_height * 0.7, 0.05)
	var fill_mat := StandardMaterial3D.new()
	fill_mat.albedo_color = Color(0.25, 0.85, 0.3, 1.0)
	fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_fill = MeshInstance3D.new()
	_fill.mesh = _fill_mesh
	_fill.material_override = fill_mat
	_fill.position.z = 0.01
	add_child(_fill)
	set_ratio(1.0)

extends Node3D
## Low-poly trees behind / beside the lane — never between the camera and the fight.

@export var near_tree_count: int = 90
@export var far_tree_count: int = 140
## Camera sits on +Z looking toward the lane. Keep this entire half clear.
@export var camera_clear_z: float = 4.0
## How far behind the lane (negative Z) trees may begin.
@export var back_start_z: float = -6.0
@export var near_radius: float = 60.0
@export var far_radius: float = 190.0
@export var lane_half_length: float = 26.0


func _ready() -> void:
	_spawn_forest_band(near_tree_count, 6.0, near_radius, 0.85, 1.35, false)
	_spawn_forest_band(far_tree_count, near_radius * 0.55, far_radius, 0.75, 1.85, true)


func _spawn_forest_band(
	count: int,
	inner_r: float,
	outer_r: float,
	scale_min: float,
	scale_max: float,
	distant: bool
) -> void:
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.12
	trunk_mesh.bottom_radius = 0.18
	trunk_mesh.height = 1.2
	trunk_mesh.radial_segments = 6

	var canopy_mesh := PrismMesh.new()
	canopy_mesh.size = Vector3(1.4, 2.2, 1.4)

	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.32, 0.2, 0.1, 1.0) if not distant else Color(0.22, 0.16, 0.1, 1.0)
	trunk_mat.roughness = 1.0

	var canopy_mat := StandardMaterial3D.new()
	canopy_mat.albedo_color = Color(0.18, 0.28, 0.14, 1.0) if distant else Color(0.22, 0.42, 0.18, 1.0)
	canopy_mat.roughness = 1.0

	var rng := RandomNumberGenerator.new()
	rng.seed = 4173 if distant else 9041

	var placed: int = 0
	var attempts: int = 0
	var max_attempts: int = count * 8
	while placed < count and attempts < max_attempts:
		attempts += 1
		var pos := _random_backdrop_point(rng, inner_r, outer_r)
		if not _is_view_safe(pos):
			continue

		var tree := Node3D.new()
		tree.position = pos
		tree.rotation.y = rng.randf() * TAU
		var s: float = rng.randf_range(scale_min, scale_max)
		if distant:
			var depth_t: float = clampf((-pos.z - 6.0) / maxf(outer_r, 1.0), 0.0, 1.0)
			s *= lerpf(1.0, 1.55, depth_t)
		tree.scale = Vector3(s, s, s)

		var trunk := MeshInstance3D.new()
		trunk.mesh = trunk_mesh
		trunk.material_override = trunk_mat
		trunk.position.y = 0.6
		tree.add_child(trunk)

		var canopy := MeshInstance3D.new()
		canopy.mesh = canopy_mesh
		canopy.material_override = canopy_mat
		canopy.position.y = 1.9
		tree.add_child(canopy)

		if not distant and rng.randf() > 0.55:
			var canopy2 := MeshInstance3D.new()
			canopy2.mesh = canopy_mesh
			canopy2.material_override = canopy_mat
			canopy2.position.y = 2.7
			canopy2.scale = Vector3(0.7, 0.7, 0.7)
			tree.add_child(canopy2)

		add_child(tree)
		placed += 1


func _is_view_safe(pos: Vector3) -> bool:
	# Never place trees on the camera side of the lane (blocks the fight).
	if pos.z > camera_clear_z:
		return false
	# Keep a clear pocket around the lane strip itself.
	if pos.z > back_start_z and absf(pos.x) < lane_half_length + 4.0:
		return false
	# Extra margin: nothing rising just behind the lane in the playable X range.
	if pos.z > back_start_z - 2.0 and absf(pos.x) < lane_half_length:
		return false
	return true


func _random_backdrop_point(rng: RandomNumberGenerator, inner_r: float, outer_r: float) -> Vector3:
	# Prefer the far side of the lane (negative Z) and outer left/right wings.
	var roll: float = rng.randf()
	if roll < 0.7:
		# Behind the lane — fills the horizon without crossing the camera.
		var x: float = rng.randf_range(-outer_r, outer_r)
		var z: float = rng.randf_range(-outer_r, minf(back_start_z, -inner_r * 0.5))
		return Vector3(x, 0.0, z)
	# Far left / right wings, still kept off the camera-forward half.
	var wing_x: float = rng.randf_range(lane_half_length + 8.0, outer_r)
	if rng.randf() < 0.5:
		wing_x = -wing_x
	var wing_z: float = rng.randf_range(-outer_r, camera_clear_z - 1.0)
	return Vector3(wing_x, 0.0, wing_z)

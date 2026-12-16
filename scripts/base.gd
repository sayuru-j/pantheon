extends Node3D
class_name ArenaBase
## Destructible lane base with a self-defense turret from bases.json.

signal destroyed(side_name: String)
signal hp_changed(current_hp: int, max_hp_value: int)

@export var max_hp: int = 1500
@export var side: String = "left"
@export var armour_type: String = "armoured"
@export var hp_bar_height: float = 3.2
@export var god_id: String = ""
## Local Y of the lane floor top relative to this base node (bases sit on y=0.25 world).
@export var lane_surface_y: float = 0.0

var current_hp: int = 1500
var is_alive: bool = true
var base_id: String = ""
var display_name: String = ""
var turret_range: float = 7.5
var turret_damage: int = 40
var turret_attack_speed: float = 1.0
var turret_target_preference: String = "nearest"
var visual_theme: String = ""
var death_effect: String = ""

const TARGET_FOOTPRINT: float = 5.0
const TARGET_HEIGHT: float = 4.2

var _hp_bar: HpBar2D
var _flash_tween: Tween
var _turret_mount: Marker3D
var _turret_cooldown: float = 0.0
var _arena: Node3D
var _model_root: Node3D
var _placeholders_hidden: bool = false
var _model_path: String = ""
var _ruined_model_path: String = ""
var _fitted_height: float = 3.2


func _ready() -> void:
	_turret_mount = get_node_or_null("TurretMount") as Marker3D
	add_to_group("bases")
	add_to_group("%s_base" % side)
	call_deferred("_create_hp_bar")


func _physics_process(delta: float) -> void:
	if not is_alive:
		return
	_turret_cooldown = maxf(_turret_cooldown - delta, 0.0)
	if _turret_cooldown > 0.0:
		return
	var target: LaneUnit = _pick_turret_target()
	if target == null:
		return
	_fire_turret(target)
	_turret_cooldown = 1.0 / maxf(turret_attack_speed, 0.05)


func setup_from_data(data: Dictionary, arena: Node3D) -> void:
	_arena = arena
	base_id = String(data.get("base_id", ""))
	display_name = String(data.get("display_name", base_id))
	god_id = String(data.get("god_id", god_id))
	max_hp = int(data.get("max_hp", max_hp))
	turret_range = float(data.get("turret_range", turret_range))
	turret_damage = int(data.get("turret_damage", turret_damage))
	turret_attack_speed = float(data.get("turret_attack_speed", turret_attack_speed))
	turret_target_preference = String(data.get("turret_target_preference", turret_target_preference))
	visual_theme = String(data.get("visual_theme", ""))
	death_effect = String(data.get("death_effect", ""))
	_model_path = String(data.get("model_path", ""))
	_ruined_model_path = String(data.get("ruined_model_path", ""))
	if _ruined_model_path.is_empty() and not _model_path.is_empty():
		_ruined_model_path = _model_path.get_basename() + "_ruined.glb"
	current_hp = max_hp
	is_alive = true
	_apply_visual_model(_model_path)
	_refresh_hp_visuals()


func _apply_visual_model(model_path: String) -> void:
	if _model_root != null and is_instance_valid(_model_root):
		_model_root.queue_free()
		_model_root = null

	if model_path.is_empty() or not ResourceLoader.exists(model_path):
		_set_placeholder_meshes_visible(true)
		if not model_path.is_empty():
			push_warning("ArenaBase: missing model '%s'" % model_path)
		return

	var packed: PackedScene = load(model_path) as PackedScene
	if packed == null:
		_set_placeholder_meshes_visible(true)
		push_warning("ArenaBase: could not load model '%s'" % model_path)
		return

	_set_placeholder_meshes_visible(false)
	_model_root = packed.instantiate() as Node3D
	if _model_root == null:
		_set_placeholder_meshes_visible(true)
		return

	add_child(_model_root)
	# Keep turret mount above the imported mesh hierarchy.
	if _turret_mount != null:
		move_child(_turret_mount, get_child_count() - 1)

	_autofit_base_model(_model_root)


func _set_placeholder_meshes_visible(visible: bool) -> void:
	_placeholders_hidden = not visible
	for child: Node in get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).visible = visible


## Uniform scale + floor snap for intact and ruined base .glb meshes.
func _autofit_base_model(model: Node3D) -> float:
	model.scale = Vector3.ONE
	model.position = Vector3.ZERO
	model.rotation = Vector3.ZERO

	var aabb: AABB = _compute_model_local_aabb(model)
	var size: Vector3 = aabb.size
	if size.y <= 0.001:
		return 0.0

	var horiz: float = maxf(size.x, size.z)
	var scale_factor: float = TARGET_HEIGHT / size.y
	if horiz > 0.001:
		scale_factor = minf(TARGET_FOOTPRINT / horiz, TARGET_HEIGHT / size.y)

	model.scale = Vector3.ONE * scale_factor
	model.position = Vector3(
		-aabb.get_center().x * scale_factor,
		lane_surface_y - aabb.position.y * scale_factor,
		-aabb.get_center().z * scale_factor
	)
	# Face toward lane center after grounding so the AABB fit stays valid.
	model.rotation.y = 0.0 if side == "left" else PI

	_fitted_height = size.y * scale_factor
	_sync_mounts_and_hp_bar(_fitted_height)
	return scale_factor


func _compute_model_local_aabb(model: Node3D) -> AABB:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model, meshes)
	var merged: AABB = AABB()
	var has_any: bool = false
	for mesh_node: MeshInstance3D in meshes:
		if mesh_node.mesh == null:
			continue
		var mesh_aabb: AABB = mesh_node.mesh.get_aabb()
		# Transform mesh AABB into the model root's local space.
		var xf: Transform3D = model.global_transform.affine_inverse() * mesh_node.global_transform
		var local_aabb: AABB = xf * mesh_aabb
		if not has_any:
			merged = local_aabb
			has_any = true
		else:
			merged = merged.merge(local_aabb)
	return merged if has_any else AABB()


func _sync_mounts_and_hp_bar(scaled_height: float) -> void:
	if _turret_mount != null:
		_turret_mount.position = Vector3(0.0, scaled_height, 0.0)
	hp_bar_height = scaled_height + 1.0
	if _hp_bar != null and is_instance_valid(_hp_bar):
		_hp_bar.world_offset = Vector3(0.0, hp_bar_height, 0.0)


func take_damage(amount: int, attacker_id: String = "", attacker_side: String = "") -> void:
	if not is_alive or amount <= 0:
		return
	var applied: int = mini(amount, current_hp)
	current_hp = maxi(current_hp - amount, 0)
	hp_changed.emit(current_hp, max_hp)
	_refresh_hp_visuals()
	_flash_hit()
	if _arena != null and _arena.has_method("report_damage"):
		_arena.call("report_damage", attacker_id, attacker_side, applied, true)
	if current_hp <= 0:
		_defeat()


func get_armour_type() -> String:
	return armour_type


func _create_hp_bar() -> void:
	var layer: Node = get_tree().get_first_node_in_group("hp_bars_layer")
	if layer == null:
		push_warning("ArenaBase: missing hp_bars_layer")
		return
	_hp_bar = HpBar2D.new()
	layer.add_child(_hp_bar)
	_hp_bar.bind(self, Vector3(0.0, hp_bar_height, 0.0), Vector2(110.0, 12.0), true)
	if _fitted_height > 0.0:
		_sync_mounts_and_hp_bar(_fitted_height)
	_refresh_hp_visuals()


func _pick_turret_target() -> LaneUnit:
	var enemies: Array[LaneUnit] = []
	for node: Node in get_tree().get_nodes_in_group("units"):
		if not (node is LaneUnit):
			continue
		var unit: LaneUnit = node
		if not unit.is_alive or unit.side == side:
			continue
		var dist: float = absf(global_position.x - unit.global_position.x)
		if dist <= turret_range:
			enemies.append(unit)
	if enemies.is_empty():
		return null

	match turret_target_preference:
		"highest_threat":
			var best: LaneUnit = enemies[0]
			for unit: LaneUnit in enemies:
				if unit.max_hp > best.max_hp:
					best = unit
			return best
		"random":
			return enemies[randi() % enemies.size()]
		_:
			var nearest: LaneUnit = enemies[0]
			var nearest_dist: float = absf(global_position.x - nearest.global_position.x)
			for unit: LaneUnit in enemies:
				var dist: float = absf(global_position.x - unit.global_position.x)
				if dist < nearest_dist:
					nearest = unit
					nearest_dist = dist
			return nearest


func _fire_turret(target: LaneUnit) -> void:
	_spawn_turret_projectile(target, turret_damage)


func _spawn_turret_projectile(target: LaneUnit, damage: int) -> void:
	var start: Vector3 = global_position + Vector3(0.0, 2.0, 0.0)
	if _turret_mount != null:
		start = _turret_mount.global_position

	var projectile := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true

	if side == "left":
		# Vel spear streak — elongated crimson/gold capsule.
		var spear := CapsuleMesh.new()
		spear.radius = 0.06
		spear.height = 0.55
		projectile.mesh = spear
		mat.albedo_color = Color(0.95, 0.35, 0.12, 1.0)
		mat.emission = Color(1.0, 0.55, 0.15, 1.0)
		mat.emission_energy_multiplier = 2.2
	else:
		# Dharma chakra — flat spinning disc.
		var disc := TorusMesh.new()
		disc.inner_radius = 0.08
		disc.outer_radius = 0.2
		projectile.mesh = disc
		mat.albedo_color = Color(1.0, 0.86, 0.35, 1.0)
		mat.emission = Color(1.0, 0.9, 0.45, 1.0)
		mat.emission_energy_multiplier = 2.0

	projectile.material_override = mat
	projectile.global_position = start
	projectile.add_to_group("projectiles")
	if _arena != null:
		_arena.add_child(projectile)
	else:
		get_tree().current_scene.add_child(projectile)

	var end_pos: Vector3 = target.global_position + Vector3(0.0, 1.0, 0.0)
	var travel: float = clampf(start.distance_to(end_pos) / 45.0, 0.08, 0.22)
	var tween := projectile.create_tween()
	tween.set_parallel(true)
	tween.tween_property(projectile, "global_position", end_pos, travel)
	if side == "right":
		tween.tween_property(projectile, "rotation:y", TAU, travel)
	tween.chain().tween_callback(func() -> void:
		if is_instance_valid(target) and target.is_alive:
			target.take_damage(damage, "turret", side)
		if is_instance_valid(projectile):
			projectile.queue_free()
	)


func _defeat() -> void:
	if not is_alive:
		return
	if current_hp > 0:
		return
	current_hp = 0
	is_alive = false
	_refresh_hp_visuals()
	_play_death_effect()
	_apply_broken_visual()
	destroyed.emit(side)


func _play_death_effect() -> void:
	var burst := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.4
	sphere.height = 0.8
	burst.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.5, 0.15, 0.85) if side == "left" else Color(1.0, 0.9, 0.45, 0.85)
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 2.5
	burst.material_override = mat
	burst.global_position = global_position + Vector3(0.0, 1.5, 0.0)
	if _arena != null:
		_arena.add_child(burst)
	else:
		add_child(burst)
	var tween := burst.create_tween()
	tween.tween_property(burst, "scale", Vector3(3.5, 3.5, 3.5), 0.35)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tween.tween_callback(burst.queue_free)


func _apply_broken_visual() -> void:
	# Prefer a dedicated ruined .glb fitted with the same helper so placement matches.
	if not _ruined_model_path.is_empty() and ResourceLoader.exists(_ruined_model_path):
		_apply_visual_model(_ruined_model_path)
		return

	# Fallback: darken in place without shifting the grounded footprint.
	var mesh_nodes: Array[MeshInstance3D] = []
	var collect_root: Node = _model_root if _model_root != null else self
	_collect_meshes(collect_root, mesh_nodes)
	for i: int in range(mesh_nodes.size()):
		var mesh_node: MeshInstance3D = mesh_nodes[i]
		if not mesh_node.visible:
			continue
		var mat: Material = mesh_node.get_active_material(0)
		if mat is StandardMaterial3D:
			var broken_mat: StandardMaterial3D = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			broken_mat.albedo_color = broken_mat.albedo_color.darkened(0.45)
			broken_mat.roughness = 1.0
			broken_mat.metallic = 0.0
			mesh_node.material_override = broken_mat


func _collect_meshes(node: Node, out_meshes: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out_meshes.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_meshes(child, out_meshes)


func _refresh_hp_visuals() -> void:
	if _hp_bar == null:
		return
	_hp_bar.set_ratio(0.0 if max_hp <= 0 else float(current_hp) / float(max_hp))
	_hp_bar.set_value_text("%d / %d" % [current_hp, max_hp])


func _flash_hit() -> void:
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	scale = Vector3.ONE
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "scale", Vector3(1.06, 1.06, 1.06), 0.05)
	_flash_tween.tween_property(self, "scale", Vector3.ONE, 0.08)


func _exit_tree() -> void:
	if _hp_bar != null and is_instance_valid(_hp_bar):
		_hp_bar.queue_free()
		_hp_bar = null

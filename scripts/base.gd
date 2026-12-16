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

var _hp_bar: HpBar2D
var _flash_tween: Tween
var _turret_mount: Marker3D
var _turret_cooldown: float = 0.0
var _arena: Node3D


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
	current_hp = max_hp
	is_alive = true
	_refresh_hp_visuals()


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
	# Collapse the base into a tilted rubble pile and darken all meshes.
	var mesh_nodes: Array[MeshInstance3D] = []
	_collect_meshes(self, mesh_nodes)
	for i: int in range(mesh_nodes.size()):
		var mesh_node: MeshInstance3D = mesh_nodes[i]
		var mat: Material = mesh_node.get_active_material(0)
		if mat is StandardMaterial3D:
			var broken_mat: StandardMaterial3D = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			broken_mat.albedo_color = broken_mat.albedo_color.darkened(0.45)
			broken_mat.roughness = 1.0
			broken_mat.metallic = 0.0
			mesh_node.material_override = broken_mat

		var scatter := Vector3(
			randf_range(-0.55, 0.55),
			randf_range(-0.35, 0.05),
			randf_range(-0.55, 0.55)
		)
		var tilt := Vector3(
			randf_range(-0.7, 0.7),
			randf_range(-0.4, 0.4),
			randf_range(-0.7, 0.7)
		)
		var tween := create_tween()
		tween.set_parallel(true)
		tween.tween_property(mesh_node, "position", mesh_node.position + scatter, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tween.tween_property(mesh_node, "rotation", mesh_node.rotation + tilt, 0.45)
		tween.tween_property(mesh_node, "scale", mesh_node.scale * randf_range(0.55, 0.85), 0.45)

	# Whole base settles slightly into the ground.
	var settle := create_tween()
	settle.tween_property(self, "position:y", position.y - 0.35, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	settle.parallel().tween_property(self, "rotation:z", randf_range(-0.25, 0.25), 0.5)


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

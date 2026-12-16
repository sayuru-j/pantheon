extends Node3D
class_name LaneUnit
## Greybox lane unit: march, acquire targets, attack, and die.

signal died(unit: LaneUnit)

var unit_id: String = ""
var display_name: String = ""
var side: String = "left"
var tier: int = 1
var armour_type: String = "light"
var move_speed: float = 2.0
var damage_vs_light: int = 10
var damage_vs_armoured: int = 10
var attack_range: float = 1.1
var attack_speed: float = 1.0
var max_hp: int = 100
var current_hp: int = 100
var is_alive: bool = true

var _arena: Node3D
var _body: MeshInstance3D
var _body_mat: StandardMaterial3D
var _hp_bar: HpBar2D
var _lane_z: float = 0.0
var _attack_cooldown: float = 0.0
var _base_scale: Vector3 = Vector3.ONE
var _flash_tween: Tween
var _facing: float = 1.0
var _hp_world_offset: Vector3 = Vector3(0.0, 2.0, 0.0)


func setup(data: Dictionary, unit_side: String, arena: Node3D, lane_z: float) -> void:
	_arena = arena
	side = unit_side
	_lane_z = lane_z
	unit_id = String(data.get("unit_id", ""))
	display_name = String(data.get("display_name", unit_id))
	tier = int(data.get("tier", 1))
	armour_type = String(data.get("armour_type", "light"))
	move_speed = float(data.get("move_speed", 2.0))
	damage_vs_light = int(data.get("damage_vs_light", 10))
	damage_vs_armoured = int(data.get("damage_vs_armoured", 10))
	attack_range = float(data.get("range", 1.1))
	attack_speed = maxf(float(data.get("attack_speed", 1.0)), 0.05)
	max_hp = int(data.get("hp", 100))
	current_hp = max_hp
	_facing = 1.0 if side == "left" else -1.0
	_build_visuals()
	_create_hp_bar()
	add_to_group("units")
	add_to_group("%s_units" % side)


func _physics_process(delta: float) -> void:
	if not is_alive:
		return
	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)

	var target: Node3D = _find_target()
	if target != null and _engagement_distance_to(target) <= attack_range:
		if _attack_cooldown <= 0.0:
			_perform_attack(target)
			_attack_cooldown = 1.0 / attack_speed
		return

	# March toward the enemy base, but never overshoot it — victory only by HP to 0.
	var next_x: float = global_position.x + _facing * move_speed * delta
	var enemy_base: ArenaBase = _get_enemy_base()
	if enemy_base != null and enemy_base.is_alive:
		var stand_off: float = minf(attack_range * 0.85, 0.95)
		var siege_x: float = enemy_base.global_position.x - _facing * stand_off
		if _facing > 0.0:
			next_x = minf(next_x, siege_x)
		else:
			next_x = maxf(next_x, siege_x)
	global_position.x = next_x
	global_position.z = _lane_z
	global_position.y = 0.35


func take_damage(amount: int) -> void:
	if not is_alive:
		return
	current_hp = maxi(current_hp - amount, 0)
	if _hp_bar:
		_hp_bar.set_ratio(float(current_hp) / float(max_hp))
	_flash_hit()
	if current_hp <= 0:
		_die()


func get_armour_type() -> String:
	return armour_type


func compute_damage_against(target_armour: String) -> int:
	match target_armour:
		"light":
			return damage_vs_light
		"armoured":
			return damage_vs_armoured
		"spell-resistant":
			return int((damage_vs_light + damage_vs_armoured) / 2.0)
		_:
			return damage_vs_armoured


func _build_visuals() -> void:
	_body = MeshInstance3D.new()
	_body_mat = StandardMaterial3D.new()
	if side == "left":
		_body_mat.albedo_color = Color(0.72, 0.18, 0.14, 1.0) if tier < 3 else Color(0.85, 0.55, 0.15, 1.0)
	else:
		_body_mat.albedo_color = Color(0.88, 0.9, 0.92, 1.0) if tier < 3 else Color(0.35, 0.75, 0.72, 1.0)
	_body_mat.roughness = 0.7
	_body.material_override = _body_mat

	match tier:
		1:
			var capsule := CapsuleMesh.new()
			capsule.radius = 0.28
			capsule.height = 0.9
			_body.mesh = capsule
			_body.position.y = 0.55
			_base_scale = Vector3.ONE
		2:
			var box := BoxMesh.new()
			box.size = Vector3(0.7, 1.2, 0.7)
			_body.mesh = box
			_body.position.y = 0.7
			_base_scale = Vector3(1.15, 1.15, 1.15)
		_:
			var tall := BoxMesh.new()
			tall.size = Vector3(0.45, 1.55, 0.45)
			_body.mesh = tall
			_body.position.y = 0.9
			_base_scale = Vector3(1.0, 1.25, 1.0)
			var hat := MeshInstance3D.new()
			var hat_mesh := BoxMesh.new()
			hat_mesh.size = Vector3(0.7, 0.18, 0.7)
			hat.mesh = hat_mesh
			hat.position.y = 1.75
			hat.material_override = _body_mat
			add_child(hat)

	scale = _base_scale
	add_child(_body)
	_hp_world_offset = Vector3(0.0, 1.7 + float(tier) * 0.35, 0.0)


func _find_target() -> Node3D:
	var best: Node3D = null
	var best_dist: float = INF

	for node: Node in get_tree().get_nodes_in_group("units"):
		if node == self:
			continue
		if not (node is LaneUnit):
			continue
		var other: LaneUnit = node
		if not other.is_alive or other.side == side:
			continue
		var dist: float = _engagement_distance_to(other)
		if dist < best_dist:
			best_dist = dist
			best = other

	var enemy_base: ArenaBase = _get_enemy_base()
	if enemy_base != null and enemy_base.is_alive:
		var base_dist: float = _engagement_distance_to(enemy_base)
		if base_dist < best_dist:
			best = enemy_base

	return best


func _get_enemy_base() -> ArenaBase:
	if _arena == null:
		return null
	var path: String = "RightBase" if side == "left" else "LeftBase"
	var node: Node = _arena.get_node_or_null(path)
	if node is ArenaBase:
		return node as ArenaBase
	return null


func _engagement_distance_to(target: Node3D) -> float:
	# Lane combat uses X distance so Z scatter does not block melee vs bases.
	return absf(global_position.x - target.global_position.x)


func _perform_attack(target: Node3D) -> void:
	var target_armour: String = "armoured"
	if target.has_method("get_armour_type"):
		target_armour = String(target.call("get_armour_type"))

	var damage: int = compute_damage_against(target_armour)
	# Bases always take armoured damage profile.
	if target is ArenaBase:
		damage = damage_vs_armoured

	if attack_range > 2.0:
		_spawn_projectile(target, damage)
	else:
		_apply_damage_to(target, damage)
		_punch_scale()


func _apply_damage_to(target: Node3D, damage: int) -> void:
	if target != null and is_instance_valid(target) and target.has_method("take_damage"):
		target.call("take_damage", damage)


func _spawn_projectile(target: Node3D, damage: int) -> void:
	var projectile := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.12
	sphere.height = 0.24
	projectile.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.25, 1.0) if side == "left" else Color(0.45, 0.95, 0.95, 1.0)
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 1.4
	projectile.material_override = mat
	projectile.global_position = global_position + Vector3(0.0, 1.0, 0.0)
	_arena.add_child(projectile)

	var end_pos: Vector3 = target.global_position + Vector3(0.0, 1.0, 0.0)
	var tween := projectile.create_tween()
	tween.tween_property(projectile, "global_position", end_pos, 0.18)
	tween.finished.connect(func() -> void:
		if is_instance_valid(target):
			_apply_damage_to(target, damage)
		if is_instance_valid(projectile):
			projectile.queue_free()
	)


func _flash_hit() -> void:
	if _body_mat == null:
		return
	var original: Color = _body_mat.albedo_color
	_body_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	var tween := create_tween()
	tween.tween_interval(0.06)
	tween.tween_callback(func() -> void:
		if is_instance_valid(_body_mat):
			_body_mat.albedo_color = original
	)


func _punch_scale() -> void:
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	scale = _base_scale
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "scale", _base_scale * 1.12, 0.05)
	_flash_tween.tween_property(self, "scale", _base_scale, 0.08)


func _create_hp_bar() -> void:
	var layer: Node = get_tree().get_first_node_in_group("hp_bars_layer")
	if layer == null and _arena != null:
		layer = _arena.get_node_or_null("UI/HpBars")
	if layer == null:
		push_warning("LaneUnit: missing hp_bars_layer")
		return
	_hp_bar = HpBar2D.new()
	layer.add_child(_hp_bar)
	# Narrow bars so dense waves stay readable.
	var width: float = 24.0 + float(tier) * 4.0
	_hp_bar.bind(self, _hp_world_offset, Vector2(width, 5.0), false)
	_hp_bar.set_ratio(1.0)


func _die() -> void:
	is_alive = false
	if _hp_bar != null and is_instance_valid(_hp_bar):
		_hp_bar.queue_free()
		_hp_bar = null
	died.emit(self)
	queue_free()


func _exit_tree() -> void:
	if _hp_bar != null and is_instance_valid(_hp_bar):
		_hp_bar.queue_free()
		_hp_bar = null

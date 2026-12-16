extends Node3D
class_name LaneUnit
## Greybox lane unit: march, acquire targets, attack, specials, and die.

signal died(unit: LaneUnit)

const BASE_FRONT_MARGIN: float = 1.5

var unit_id: String = ""
var display_name: String = ""
var side: String = "left"
var tier: int = 1
var armour_type: String = "light"
var move_speed: float = 2.0
var base_move_speed: float = 2.0
var damage_vs_light: int = 10
var damage_vs_armoured: int = 10
var attack_range: float = 1.1
var attack_speed: float = 1.0
var max_hp: int = 100
var current_hp: int = 100
var is_alive: bool = true
var special_ability: String = ""

var _arena: Node3D
var _body: MeshInstance3D
var _body_mat: StandardMaterial3D
var _hp_bar: HpBar3D
var _lane_z: float = 0.0
var _lane_half_width: float = 2.5
var _attack_cooldown: float = 0.0
var _base_scale: Vector3 = Vector3.ONE
var _flash_tween: Tween
var _facing: float = 1.0
var _celebrating: bool = false
var _celebrate_time: float = 0.0
var _celebrate_base_y: float = 0.35

# Special state
var _charge_used: bool = false
var _burn_timer: float = 0.0
var _burn_tick: float = 0.0
var _slow_timer: float = 0.0
var _mantra_timer: float = 0.0
var _natural_color: Color = Color.WHITE


func setup(data: Dictionary, unit_side: String, arena: Node3D, lane_z: float) -> void:
	_arena = arena
	side = unit_side
	_lane_z = lane_z
	if arena != null:
		var half_w: Variant = arena.get("lane_half_width")
		if typeof(half_w) == TYPE_FLOAT or typeof(half_w) == TYPE_INT:
			_lane_half_width = float(half_w)
	unit_id = String(data.get("unit_id", ""))
	display_name = String(data.get("display_name", unit_id))
	tier = int(data.get("tier", 1))
	armour_type = String(data.get("armour_type", "light"))
	base_move_speed = float(data.get("move_speed", 2.0))
	move_speed = base_move_speed
	damage_vs_light = int(data.get("damage_vs_light", 10))
	damage_vs_armoured = int(data.get("damage_vs_armoured", 10))
	attack_range = float(data.get("range", 1.1))
	attack_speed = maxf(float(data.get("attack_speed", 1.0)), 0.05)
	max_hp = int(data.get("hp", 100))
	current_hp = max_hp
	var special_raw: Variant = data.get("special_ability", null)
	special_ability = "" if special_raw == null else String(special_raw)
	_facing = 1.0 if side == "left" else -1.0
	_build_visuals()
	_create_hp_bar()
	_clamp_to_lane()
	add_to_group("units")
	add_to_group("%s_units" % side)


func _physics_process(delta: float) -> void:
	if not is_alive:
		return
	if _celebrating:
		_process_celebration(delta)
		return

	_tick_status_effects(delta)
	_tick_mantra(delta)
	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)

	var target: Node3D = _find_target()
	if target != null and _engagement_distance_to(target) <= attack_range:
		if _attack_cooldown <= 0.0:
			_perform_attack(target)
			_attack_cooldown = 1.0 / _effective_attack_speed()
		_clamp_to_lane()
		return

	var move_dir: float = _facing
	var distance_to_target: float = INF
	if target != null:
		var target_x: float = _target_x(target)
		var dx: float = target_x - global_position.x
		distance_to_target = absf(dx)
		if distance_to_target > 0.05:
			move_dir = signf(dx)

	var step: float = _effective_move_speed() * delta
	if target != null and distance_to_target < INF:
		step = minf(step, maxf(0.0, distance_to_target - attack_range * 0.9))
	global_position.x += step * move_dir
	global_position.y = 0.35
	global_position.z = _lane_z
	_clamp_to_lane()


func take_damage(amount: int, attacker_id: String = "", attacker_side: String = "") -> void:
	if not is_alive or amount <= 0:
		return
	var mitigated: int = _mitigate_incoming_damage(amount)
	current_hp = maxi(current_hp - mitigated, 0)
	if _hp_bar:
		_hp_bar.set_ratio(float(current_hp) / float(max_hp))
	_flash_hit()
	if _arena != null and _arena.has_method("report_damage"):
		_arena.call("report_damage", attacker_id, attacker_side, mitigated, false)
	if current_hp <= 0:
		if _arena != null and _arena.has_method("report_kill"):
			_arena.call("report_kill", attacker_id, attacker_side)
		_die()


func heal(amount: int) -> void:
	if not is_alive or amount <= 0 or current_hp >= max_hp:
		return
	current_hp = mini(current_hp + amount, max_hp)
	if _hp_bar:
		_hp_bar.set_ratio(float(current_hp) / float(max_hp))
	_flash_heal()


func apply_burn(duration: float = 3.0) -> void:
	_burn_timer = maxf(_burn_timer, duration)


func apply_slow(duration: float = 2.0) -> void:
	_slow_timer = maxf(_slow_timer, duration)
	_update_slow_tint()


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


func _effective_attack_speed() -> float:
	var rate: float = attack_speed
	if special_ability == "fury_haste" and current_hp < max_hp * 0.5:
		rate *= 1.25
	return maxf(rate, 0.05)


func _effective_move_speed() -> float:
	if _slow_timer > 0.0:
		return base_move_speed * 0.55
	return base_move_speed


func _mitigate_incoming_damage(amount: int) -> int:
	var mult: float = 1.0
	if special_ability == "oath_guard_damage_share" and _has_nearby_ally(2.5):
		mult *= 0.8
	if _is_inside_royal_decree_aura():
		mult *= 0.8
	return maxi(int(round(float(amount) * mult)), 1) if amount > 0 else 0


func _has_nearby_ally(radius: float) -> bool:
	for node: Node in get_tree().get_nodes_in_group("%s_units" % side):
		if node == self or not (node is LaneUnit):
			continue
		var ally: LaneUnit = node
		if ally.is_alive and global_position.distance_to(ally.global_position) <= radius:
			return true
	return false


func _is_inside_royal_decree_aura() -> bool:
	for node: Node in get_tree().get_nodes_in_group("%s_units" % side):
		if not (node is LaneUnit):
			continue
		var ally: LaneUnit = node
		if not ally.is_alive or ally.special_ability != "royal_decree_shield_aura":
			continue
		if global_position.distance_to(ally.global_position) <= 4.0:
			return true
	return false


func _tick_status_effects(delta: float) -> void:
	if _burn_timer > 0.0:
		_burn_timer -= delta
		_burn_tick += delta
		while _burn_tick >= 1.0:
			_burn_tick -= 1.0
			# Direct HP loss so burn bypasses mitigation recursion edge cases.
			current_hp = maxi(current_hp - 6, 0)
			if _hp_bar:
				_hp_bar.set_ratio(float(current_hp) / float(max_hp))
			if current_hp <= 0:
				_die()
				return
		if _burn_timer <= 0.0:
			_burn_tick = 0.0

	if _slow_timer > 0.0:
		_slow_timer -= delta
		if _slow_timer <= 0.0:
			_slow_timer = 0.0
			_update_slow_tint()


func _tick_mantra(delta: float) -> void:
	if special_ability != "mantra_heal_armour_buff":
		return
	_mantra_timer += delta
	if _mantra_timer < 3.0:
		return
	_mantra_timer = 0.0
	var best: LaneUnit = null
	var best_missing: int = 0
	for node: Node in get_tree().get_nodes_in_group("%s_units" % side):
		if not (node is LaneUnit):
			continue
		var ally: LaneUnit = node
		if not ally.is_alive:
			continue
		if global_position.distance_to(ally.global_position) > 5.5:
			continue
		var missing: int = ally.max_hp - ally.current_hp
		if missing > best_missing:
			best_missing = missing
			best = ally
	if best != null:
		best.heal(25)


func _build_visuals() -> void:
	_body = MeshInstance3D.new()
	_body_mat = StandardMaterial3D.new()
	if side == "left":
		_body_mat.albedo_color = Color(0.72, 0.18, 0.14, 1.0) if tier < 3 else Color(0.85, 0.55, 0.15, 1.0)
	else:
		_body_mat.albedo_color = Color(0.88, 0.9, 0.92, 1.0) if tier < 3 else Color(0.35, 0.75, 0.72, 1.0)
	if tier >= 5:
		_body_mat.albedo_color = Color(0.78, 0.22, 0.12, 1.0) if side == "left" else Color(0.75, 0.82, 0.95, 1.0)
	_body_mat.roughness = 0.7
	_natural_color = _body_mat.albedo_color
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
		3:
			var tall := BoxMesh.new()
			tall.size = Vector3(0.45, 1.55, 0.45)
			_body.mesh = tall
			_body.position.y = 0.9
			_base_scale = Vector3(1.05, 1.3, 1.05)
			_add_hat(1.75, 0.7, false)
		4:
			var lancer := BoxMesh.new()
			lancer.size = Vector3(0.55, 1.7, 0.55)
			_body.mesh = lancer
			_body.position.y = 1.0
			_base_scale = Vector3(1.25, 1.45, 1.25)
			_add_hat(2.0, 0.85, true)
		_:
			var closer := BoxMesh.new()
			closer.size = Vector3(0.85, 2.1, 0.85)
			_body.mesh = closer
			_body.position.y = 1.2
			_base_scale = Vector3(1.45, 1.7, 1.45)
			_add_hat(2.45, 1.1, true)
			_add_crown_ring(2.7)

	_body.scale = _base_scale
	add_child(_body)


func _add_hat(y: float, size: float, gold: bool) -> void:
	var hat := MeshInstance3D.new()
	var hat_mesh := BoxMesh.new()
	hat_mesh.size = Vector3(size, 0.18, size)
	hat.mesh = hat_mesh
	hat.position.y = y
	if gold:
		var gold_mat := StandardMaterial3D.new()
		gold_mat.albedo_color = Color(0.9, 0.72, 0.2, 1.0)
		gold_mat.metallic = 0.7
		gold_mat.roughness = 0.35
		hat.material_override = gold_mat
	else:
		hat.material_override = _body_mat
	add_child(hat)


func _add_crown_ring(y: float) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.2
	torus.outer_radius = 0.45
	ring.mesh = torus
	ring.position.y = y
	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(1.0, 0.82, 0.25, 1.0)
	gold_mat.emission_enabled = true
	gold_mat.emission = Color(1.0, 0.85, 0.3, 1.0)
	gold_mat.emission_energy_multiplier = 1.2
	gold_mat.metallic = 0.8
	ring.material_override = gold_mat
	add_child(ring)


func _find_target() -> Node3D:
	var best_unit: LaneUnit = null
	var best_unit_dist: float = INF
	for node: Node in get_tree().get_nodes_in_group("units"):
		if node == self or not (node is LaneUnit):
			continue
		var other: LaneUnit = node
		if not other.is_alive or other.side == side:
			continue
		var dist: float = _engagement_distance_to(other)
		if dist < best_unit_dist:
			best_unit_dist = dist
			best_unit = other
	if best_unit != null:
		return best_unit
	var enemy_base: ArenaBase = _get_enemy_base()
	if enemy_base != null and enemy_base.is_alive:
		return enemy_base
	return null


func _get_enemy_base() -> ArenaBase:
	if _arena == null:
		return null
	var path: String = "RightBase" if side == "left" else "LeftBase"
	var node: Node = _arena.get_node_or_null(path)
	if node is ArenaBase:
		return node as ArenaBase
	return null


func _base_front_x(base: ArenaBase) -> float:
	if base.side == "left":
		return base.global_position.x + BASE_FRONT_MARGIN
	return base.global_position.x - BASE_FRONT_MARGIN


func _target_x(target: Node3D) -> float:
	if target is ArenaBase:
		return _base_front_x(target as ArenaBase)
	return target.global_position.x


func _engagement_distance_to(target: Node3D) -> float:
	return absf(global_position.x - _target_x(target))


func _clamp_to_lane() -> void:
	var x_min: float = -17.0
	var x_max: float = 17.0
	if _arena != null:
		var left_base: ArenaBase = _arena.get_node_or_null("LeftBase") as ArenaBase
		var right_base: ArenaBase = _arena.get_node_or_null("RightBase") as ArenaBase
		if left_base != null:
			x_min = left_base.global_position.x + BASE_FRONT_MARGIN
		if right_base != null:
			x_max = right_base.global_position.x - BASE_FRONT_MARGIN
	global_position.x = clampf(global_position.x, x_min, x_max)
	global_position.z = clampf(global_position.z, -_lane_half_width, _lane_half_width)
	_lane_z = global_position.z
	global_position.y = 0.35


func _perform_attack(target: Node3D) -> void:
	var target_armour: String = "armoured"
	if target.has_method("get_armour_type"):
		target_armour = String(target.call("get_armour_type"))
	var damage: int = compute_damage_against(target_armour)
	if target is ArenaBase:
		damage = damage_vs_armoured

	if attack_range > 2.0:
		_spawn_projectile(target, damage)
	else:
		_resolve_hit(target, damage)
		_punch_scale()


func _resolve_hit(target: Node3D, damage: int) -> void:
	var final_damage: int = damage
	if special_ability == "charge_first_hit" and not _charge_used:
		final_damage = int(round(float(damage) * 1.8))
		_charge_used = true

	_apply_damage_to(target, final_damage)

	if special_ability == "burn_dot" and target is LaneUnit:
		(target as LaneUnit).apply_burn(3.0)
	if special_ability == "dharma_root_slow" and target is LaneUnit:
		(target as LaneUnit).apply_slow(2.0)
	if special_ability == "vel_cleave_aoe" and target is LaneUnit:
		_apply_cleave(target as LaneUnit, final_damage)


func _apply_cleave(primary: LaneUnit, primary_damage: int) -> void:
	var splash: int = int(round(float(primary_damage) * 0.5))
	if splash <= 0:
		return
	for node: Node in get_tree().get_nodes_in_group("units"):
		if node == primary or node == self or not (node is LaneUnit):
			continue
		var other: LaneUnit = node
		if not other.is_alive or other.side == side:
			continue
		if primary.global_position.distance_to(other.global_position) <= 2.0:
			other.take_damage(splash, unit_id, side)


func _apply_damage_to(target: Node3D, damage: int) -> void:
	if target != null and is_instance_valid(target) and target.has_method("take_damage"):
		target.call("take_damage", damage, unit_id, side)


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
	projectile.add_to_group("projectiles")
	_arena.add_child(projectile)

	var end_pos: Vector3 = Vector3(_target_x(target), 1.0, target.global_position.z)
	var tween := projectile.create_tween()
	tween.tween_property(projectile, "global_position", end_pos, 0.18)
	tween.finished.connect(func() -> void:
		if is_instance_valid(target) and is_instance_valid(self) and is_alive:
			_resolve_hit(target, damage)
		if is_instance_valid(projectile):
			projectile.queue_free()
	)


func _update_slow_tint() -> void:
	if _body_mat == null:
		return
	if _slow_timer > 0.0:
		_body_mat.albedo_color = _natural_color.lerp(Color(0.35, 0.85, 1.0, 1.0), 0.45)
	else:
		_body_mat.albedo_color = _natural_color


func _flash_hit() -> void:
	if _body_mat == null:
		return
	var restore: Color = _body_mat.albedo_color
	_body_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	var tween := create_tween()
	tween.tween_interval(0.06)
	tween.tween_callback(func() -> void:
		if is_instance_valid(_body_mat):
			_body_mat.albedo_color = restore if _slow_timer <= 0.0 else _natural_color.lerp(Color(0.35, 0.85, 1.0, 1.0), 0.45)
	)


func _flash_heal() -> void:
	if _body_mat == null:
		return
	_body_mat.albedo_color = Color(0.35, 1.0, 0.45, 1.0)
	var tween := create_tween()
	tween.tween_interval(0.12)
	tween.tween_callback(func() -> void:
		if is_instance_valid(self) and is_instance_valid(_body_mat):
			_update_slow_tint()
	)


func _punch_scale() -> void:
	if _body == null:
		return
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	_body.scale = _base_scale
	_flash_tween = create_tween()
	_flash_tween.tween_property(_body, "scale", _base_scale * 1.12, 0.05)
	_flash_tween.tween_property(_body, "scale", _base_scale, 0.08)


func _create_hp_bar() -> void:
	_hp_bar = HpBar3D.new()
	_hp_bar.bar_width = 0.7 + float(maxi(tier - 3, 0)) * 0.15
	_hp_bar.bar_height = 0.1
	_hp_bar.position = Vector3(0.0, 1.5 + float(maxi(tier - 3, 0)) * 0.35, 0.0)
	add_child(_hp_bar)
	_hp_bar.set_ratio(1.0)


func celebrate() -> void:
	if not is_alive or _celebrating:
		return
	_celebrating = true
	_celebrate_time = 0.0
	_celebrate_base_y = global_position.y
	if _hp_bar:
		_hp_bar.visible = false


func _process_celebration(delta: float) -> void:
	_celebrate_time += delta
	var bounce: float = absf(sin(_celebrate_time * 8.0)) * 0.55
	global_position.y = _celebrate_base_y + bounce
	if _body != null:
		_body.rotation.y += delta * 6.0
		_body.rotation.z = sin(_celebrate_time * 10.0) * 0.25


func _die() -> void:
	is_alive = false
	died.emit(self)
	queue_free()

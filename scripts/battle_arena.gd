extends Node3D
## Battle lane arena: camera, wave economy, 2P picker, adaptive CPU, and victory.

const UNIT_SCENE: PackedScene = preload("res://scenes/unit.tscn")
const MAIN_MENU_SCENE: String = "res://scenes/main_menu.tscn"
const SPAWN_STAGGER: float = 0.12
const TOUCH := preload("res://scripts/touch_layout.gd")
const UI_ART := preload("res://scripts/ui_art.gd")

@export var lane_min_x: float = -16.0
@export var lane_max_x: float = 16.0
@export var lane_half_width: float = 2.5

@export_group("Camera — diorama")
@export var camera_position: Vector3 = Vector3(0.0, 7.7, 19.3)
@export var camera_look_at: Vector3 = Vector3(0.0, 0.25, 0.0)
@export var camera_fov: float = 70.0
@export var camera_near: float = 0.1
@export var camera_far: float = 180.0

@export_group("Camera — zoom / pan")
@export var camera_zoom_min: float = 0.65
@export var camera_zoom_max: float = 2.75
@export var camera_zoom_step: float = 0.12
@export var enable_camera_pan: bool = false
@export var camera_pan_speed: float = 14.0
@export var camera_edge_margin: float = 24.0
@export var camera_pan_limit: float = 14.0

@export_group("Match — waves")
@export var wave_interval: float = 29.0
@export var starting_mana: int = 120
@export var base_income: int = 100
@export var income_growth: int = 25

@onready var _camera: Camera3D = $Camera3D
@onready var _camera_focus := _camera.attributes as CameraAttributesPractical
@onready var _mood: EnvironmentMoodController = $EnvironmentMoodController
@onready var _left_spawn: Marker3D = $LeftSpawn
@onready var _right_spawn: Marker3D = $RightSpawn
@onready var _left_base: ArenaBase = $LeftBase
@onready var _right_base: ArenaBase = $RightBase
@onready var _units_root: Node3D = $Units
@onready var _victory_layer: Control = $UI/VictoryLayer
@onready var _victory_label: Label = $UI/VictoryLayer/VictoryLabel
@onready var _summary_body: Label = $UI/VictoryLayer/SummaryBody
@onready var _footer_label: Label = $UI/VictoryLayer/FooterLabel
@onready var _copied_toast: Label = $UI/VictoryLayer/CopiedToast
@onready var _match_hud: MatchHud = $UI/MatchHud

var _match_stats: MatchStats = MatchStats.new()
var _copied_toast_timer: float = 0.0

var _pan_offset_x: float = 0.0
var _zoom: float = 1.0
var _display_pan: float = 0.0
var _display_zoom: float = 1.0
var _touch_mode := false
var _lane_touches: Dictionary[int, Vector2] = {}
var _battle_over: bool = false
var _time_scale: float = 1.0
var _left_units: Array[Dictionary] = []
var _right_units: Array[Dictionary] = []
var _left_god_id: String = "sri_lankan_kataragama"
var _right_god_id: String = "sri_lankan_vibhishana"
var _left_god_name: String = "Kataragama"
var _right_god_name: String = "Vibhishana"
var _match_mode: String = "vs_cpu"

var _wave_number: int = 1
var _wave_timer: float = 29.0
var _p1_mana: int = 120
var _p2_mana: int = 120
var _p1_selected_index: int = 0
var _p2_selected_index: int = 0
var _p1_is_cpu: bool = false
var _p2_is_cpu: bool = true
var _wave_resolving: bool = false
var _spawn_queue: Array[Dictionary] = []
var _spawn_stagger_timer: float = 0.0


func _ready() -> void:
	_touch_mode = TOUCH.is_touch_device()
	_apply_match_config()
	var renderer := RenderingServer.get_current_rendering_method()
	if renderer == "forward_plus":
		var environment: Environment = $WorldEnvironment.environment
		environment.ssao_enabled = true
		environment.ssil_enabled = true
		environment.sdfgi_enabled = true
	if renderer != "gl_compatibility":
		_camera_focus.dof_blur_near_enabled = true
		_camera_focus.dof_blur_far_enabled = true
	_wave_timer = wave_interval
	_p1_mana = starting_mana
	_p2_mana = starting_mana
	_disable_hud_focus()
	_camera.fov = camera_fov
	_camera.near = camera_near
	_camera.far = camera_far
	_position_camera()
	_cache_unit_lists()
	_wire_bases()
	_match_stats.reset()
	_match_stats.set_side_names(_left_god_name, _right_god_name)
	_victory_layer.visible = false
	_copied_toast.visible = false
	if _match_hud:
		_match_hud.p1_unit_selected.connect(_on_p1_unit_selected)
		_match_hud.apply_faction_art(DataLoader.get_god(_left_god_id), DataLoader.get_god(_right_god_id))
		if _touch_mode:
			_match_hud.p2_unit_selected.connect(_on_p2_unit_selected)
			_match_hud.touch_action_requested.connect(_on_touch_action)
			_match_hud.touch_speed_selected.connect(_set_time_scale)
	if _touch_mode:
		_build_touch_summary()
	_set_time_scale(1.0)
	_refresh_match_hud()


func _apply_match_config() -> void:
	_match_mode = MatchConfig.mode
	_left_god_id = MatchConfig.left_god_id
	_right_god_id = MatchConfig.right_god_id
	wave_interval = MatchConfig.wave_interval
	_p1_is_cpu = MatchConfig.is_left_cpu()
	_p2_is_cpu = MatchConfig.is_right_cpu()

	var left_god: Dictionary = DataLoader.get_god(_left_god_id)
	var right_god: Dictionary = DataLoader.get_god(_right_god_id)
	_left_god_name = String(left_god.get("display_name", _left_god_id))
	_right_god_name = String(right_god.get("display_name", _right_god_id))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	if not _battle_over and _is_pan_enabled():
		_update_camera_pan(real_delta)
	_update_camera(real_delta)

	if _copied_toast_timer > 0.0:
		_copied_toast_timer = maxf(_copied_toast_timer - real_delta, 0.0)
		if _copied_toast_timer <= 0.0 and _copied_toast:
			_copied_toast.visible = false

	if _battle_over:
		return

	_match_stats.add_sim_time(delta)
	_process_spawn_queue(delta)

	if not _wave_resolving:
		_wave_timer = maxf(_wave_timer - delta, 0.0)
		if _wave_timer <= 0.0:
			_trigger_wave()
	_refresh_match_hud()


func _input(event: InputEvent) -> void:
	if _touch_mode and event is InputEventScreenTouch and not event.pressed:
		_lane_touches.erase(event.index)
	elif _touch_mode and event is InputEventScreenDrag and _lane_touches.has(event.index):
		_drag_lane(event.index, event.position)
		get_viewport().set_input_as_handled()
		return
	# Use _input (not _unhandled_input) so arrow keys are not eaten by UI focus.
	if event is InputEventMouseButton and event.pressed:
		var mouse_button: InputEventMouseButton = event
		if mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_adjust_zoom(camera_zoom_step)
			get_viewport().set_input_as_handled()
			return
		if mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_adjust_zoom(-camera_zoom_step)
			get_viewport().set_input_as_handled()
			return

	if not (event is InputEventKey) or not event.pressed or event.echo:
		return

	var key_event: InputEventKey = event
	var code: Key = key_event.keycode
	if code == KEY_NONE:
		code = key_event.physical_keycode

	match code:
		KEY_F1:
			_set_time_scale(1.0)
			get_viewport().set_input_as_handled()
		KEY_F2:
			_set_time_scale(10.0)
			get_viewport().set_input_as_handled()
		KEY_F3:
			_set_time_scale(50.0)
			get_viewport().set_input_as_handled()
		KEY_F4:
			_set_time_scale(100.0)
			get_viewport().set_input_as_handled()
		KEY_F5:
			_set_time_scale(200.0)
			get_viewport().set_input_as_handled()
		KEY_F6:
			_set_time_scale(1000.0)
			get_viewport().set_input_as_handled()
		KEY_ESCAPE:
			_return_to_main_menu()
			get_viewport().set_input_as_handled()
		KEY_H:
			if _match_hud:
				_match_hud.toggle_controls()
			get_viewport().set_input_as_handled()
		KEY_L:
			_mood.toggle_mood()
			get_viewport().set_input_as_handled()
		KEY_M:
			if _battle_over:
				_return_to_main_menu()
				get_viewport().set_input_as_handled()
		KEY_R:
			if _battle_over:
				_rematch()
				get_viewport().set_input_as_handled()
		KEY_C:
			if _battle_over:
				_copy_stats_json()
				get_viewport().set_input_as_handled()
		KEY_W:
			if not _battle_over and not _p1_is_cpu:
				_cycle_selection(true, -1)
				get_viewport().set_input_as_handled()
		KEY_S:
			if not _battle_over and not _p1_is_cpu:
				_cycle_selection(true, 1)
				get_viewport().set_input_as_handled()
		KEY_UP:
			if not _battle_over and _match_mode != "cpu_vs_cpu":
				# Arrow select always works; switches P2 to human if CPU was on.
				if _p2_is_cpu:
					_p2_is_cpu = false
				_cycle_selection(false, -1)
				_refresh_match_hud()
				get_viewport().set_input_as_handled()
		KEY_DOWN:
			if not _battle_over and _match_mode != "cpu_vs_cpu":
				if _p2_is_cpu:
					_p2_is_cpu = false
				_cycle_selection(false, 1)
				_refresh_match_hud()
				get_viewport().set_input_as_handled()
		KEY_TAB:
			if not _battle_over and _match_mode != "cpu_vs_cpu":
				_toggle_p2_cpu()
				get_viewport().set_input_as_handled()
		KEY_N:
			if not _battle_over and not _wave_resolving:
				_trigger_wave()
				get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_lane_touches.clear()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		_return_to_main_menu()


func _unhandled_input(event: InputEvent) -> void:
	if not _touch_mode or _battle_over:
		return
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		_lane_touches[event.index] = event.position
		get_viewport().set_input_as_handled()


func _drag_lane(index: int, position_on_screen: Vector2) -> void:
	var previous := _lane_touches[index]
	_lane_touches[index] = position_on_screen
	if _lane_touches.size() == 1:
		if _is_pan_enabled():
			var origin := _camera.unproject_position(Vector3.ZERO).x
			var pixels_per_unit := absf(_camera.unproject_position(Vector3.RIGHT).x - origin)
			_pan_offset_x -= (position_on_screen.x - previous.x) / maxf(pixels_per_unit, 1.0)
			_clamp_pan_to_limit()
	elif _lane_touches.size() == 2:
		var fingers := _lane_touches.keys()
		var other := _lane_touches[fingers[1] if index == fingers[0] else fingers[0]]
		var old_distance := previous.distance_to(other)
		var new_distance := position_on_screen.distance_to(other)
		if old_distance > 8.0 and new_distance > 8.0:
			_adjust_zoom(_zoom * (new_distance / old_distance - 1.0))


func _on_touch_action(action: StringName) -> void:
	match action:
		&"next_wave":
			if not _battle_over and not _wave_resolving:
				_trigger_wave()
		&"toggle_p2":
			if not _battle_over and _match_mode != "cpu_vs_cpu":
				_toggle_p2_cpu()
		&"mood":
			_mood.toggle_mood()
		&"zoom_in":
			_adjust_zoom(camera_zoom_step)
		&"zoom_out":
			_adjust_zoom(-camera_zoom_step)
		&"menu":
			_return_to_main_menu()


func _disable_hud_focus() -> void:
	for node: Node in [
		_victory_layer,
		_victory_label,
		_summary_body,
		_footer_label,
		_copied_toast,
	]:
		if node is Control:
			(node as Control).focus_mode = Control.FOCUS_NONE
	if _match_hud:
		_match_hud.focus_mode = Control.FOCUS_NONE
	var hp_bars: Node = get_node_or_null("UI/HpBars")
	if hp_bars is Control:
		(hp_bars as Control).focus_mode = Control.FOCUS_NONE


func get_spawn_position(side: String) -> Vector3:
	# Always in front of the owning base, toward lane center — never behind.
	match side.to_lower():
		"left":
			return Vector3(_left_spawn.global_position.x, 0.35, 0.0)
		"right":
			return Vector3(_right_spawn.global_position.x, 0.35, 0.0)
		_:
			push_warning("Unknown spawn side '%s'; expected 'left' or 'right'." % side)
			return Vector3.ZERO


func get_enemy_base_x(side: String) -> float:
	match side.to_lower():
		"left":
			return _right_base.global_position.x - 1.5
		"right":
			return _left_base.global_position.x + 1.5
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
	# Safety: never allow spawn X behind either base.
	var x_min: float = _left_base.global_position.x + 1.5
	var x_max: float = _right_base.global_position.x - 1.5
	spawn_pos.x = clampf(spawn_pos.x, x_min, x_max)
	_units_root.add_child(unit)
	unit.global_position = spawn_pos
	unit.setup(data, side, self, lane_z)
	_match_stats.record_spawn(
		side,
		unit_id,
		String(data.get("display_name", unit_id)),
		int(data.get("cost", 0))
	)
	return unit


func _cache_unit_lists() -> void:
	_left_units = DataLoader.get_units_by_god(_left_god_id)
	_right_units = DataLoader.get_units_by_god(_right_god_id)
	_p1_selected_index = 0
	_p2_selected_index = 0


func _wire_bases() -> void:
	_left_base.side = "left"
	_right_base.side = "right"
	var left_data: Dictionary = DataLoader.get_base_by_god(_left_god_id)
	var right_data: Dictionary = DataLoader.get_base_by_god(_right_god_id)
	if not left_data.is_empty():
		_left_base.setup_from_data(left_data, self)
	if not right_data.is_empty():
		_right_base.setup_from_data(right_data, self)
	_left_base.destroyed.connect(_on_base_destroyed)
	_right_base.destroyed.connect(_on_base_destroyed)


func _cycle_selection(is_p1: bool, direction: int) -> void:
	var roster: Array[Dictionary] = _left_units if is_p1 else _right_units
	if roster.is_empty():
		return
	if is_p1:
		_p1_selected_index = posmod(_p1_selected_index + direction, roster.size())
	else:
		_p2_selected_index = posmod(_p2_selected_index + direction, roster.size())
	_refresh_match_hud()


func _trigger_wave() -> void:
	if _battle_over or _wave_resolving:
		return
	_wave_resolving = true
	_wave_timer = 0.0
	_spawn_queue.clear()
	_spawn_stagger_timer = 0.0

	var income: int = _income_for_wave(_wave_number)
	_p1_mana += income
	_p2_mana += income

	if _p1_is_cpu:
		_adaptive_cpu_select(true)
	if _p2_is_cpu:
		_adaptive_cpu_select(false)

	var p1_unit: Dictionary = _selected_unit_data(true)
	var p2_unit: Dictionary = _selected_unit_data(false)
	_enqueue_wave_batch("left", p1_unit, _affordable_count(_p1_mana, p1_unit))
	_enqueue_wave_batch("right", p2_unit, _affordable_count(_p2_mana, p2_unit))

	# If nothing to spawn, close the wave immediately.
	if _spawn_queue.is_empty():
		_finish_wave_resolve()


func _enqueue_wave_batch(side: String, unit_data: Dictionary, count: int) -> void:
	if unit_data.is_empty() or count <= 0:
		return
	var unit_id: String = String(unit_data.get("unit_id", ""))
	var cost: int = int(unit_data.get("cost", 0))
	for _i: int in range(count):
		if side == "left":
			if _p1_mana < cost:
				break
			_p1_mana -= cost
		else:
			if _p2_mana < cost:
				break
			_p2_mana -= cost
		_spawn_queue.append({"side": side, "unit_id": unit_id})


func _process_spawn_queue(delta: float) -> void:
	if not _wave_resolving:
		return
	if _spawn_queue.is_empty():
		_finish_wave_resolve()
		return

	_spawn_stagger_timer -= delta
	if _spawn_stagger_timer > 0.0:
		return

	_spawn_stagger_timer = SPAWN_STAGGER
	var job: Dictionary = _spawn_queue.pop_front()
	spawn_unit(String(job.get("unit_id", "")), String(job.get("side", "left")))
	_refresh_match_hud()


func _finish_wave_resolve() -> void:
	if not _wave_resolving:
		return
	_match_stats.waves_completed += 1
	_wave_number += 1
	_wave_timer = wave_interval
	_wave_resolving = false
	_refresh_match_hud()
	_refresh_match_hud()


func report_damage(attacker_id: String, attacker_side: String, amount: int, to_enemy_base: bool) -> void:
	_match_stats.record_damage(attacker_id, attacker_side, amount, to_enemy_base)


func report_kill(attacker_id: String, attacker_side: String) -> void:
	_match_stats.record_kill(attacker_id, attacker_side)


func _income_for_wave(wave_number: int) -> int:
	return base_income + (maxi(wave_number, 1) - 1) * income_growth


func _selected_unit_data(is_p1: bool) -> Dictionary:
	var roster: Array[Dictionary] = _left_units if is_p1 else _right_units
	var index: int = _p1_selected_index if is_p1 else _p2_selected_index
	if roster.is_empty() or index < 0 or index >= roster.size():
		return {}
	return roster[index]


func _affordable_count(mana: int, unit_data: Dictionary) -> int:
	if unit_data.is_empty():
		return 0
	var cost: int = int(unit_data.get("cost", 0))
	if cost <= 0:
		return 0
	return int(mana / cost)


func _preview_spawn_count(is_p1: bool) -> int:
	var mana: int = _p1_mana if is_p1 else _p2_mana
	var upcoming: int = mana + _income_for_wave(_wave_number)
	return _affordable_count(upcoming, _selected_unit_data(is_p1))


func _adaptive_cpu_select(is_left: bool) -> void:
	var roster: Array[Dictionary] = _left_units if is_left else _right_units
	if roster.is_empty():
		return

	var enemy_group: String = "right_units" if is_left else "left_units"
	var friendly_group: String = "left_units" if is_left else "right_units"
	var light_count: int = 0
	var armoured_count: int = 0
	for node: Node in get_tree().get_nodes_in_group(enemy_group):
		if not (node is LaneUnit):
			continue
		var enemy: LaneUnit = node
		if not enemy.is_alive:
			continue
		match enemy.armour_type:
			"light":
				light_count += 1
			"armoured":
				armoured_count += 1

	var friendly_alive: int = 0
	var friendly_melee_alive: int = 0
	for node: Node in get_tree().get_nodes_in_group(friendly_group):
		if not (node is LaneUnit):
			continue
		var ally: LaneUnit = node
		if not ally.is_alive:
			continue
		friendly_alive += 1
		if ally.attack_range < 4.0:
			friendly_melee_alive += 1

	# Income is already applied in _trigger_wave; budget = current mana for this spawn.
	var current_mana: int = _p1_mana if is_left else _p2_mana
	var budget: int = current_mana
	var focus_armour: String = "light" if light_count >= armoured_count else "armoured"
	var early_game: bool = _wave_number <= 2

	var scored: Array[Dictionary] = []
	for i: int in range(roster.size()):
		var data: Dictionary = roster[i]
		var cost: int = int(data.get("cost", 0))
		if cost <= 0 or cost > budget:
			continue
		var damage: float = float(data.get("damage_vs_light", 0))
		if focus_armour == "armoured":
			damage = float(data.get("damage_vs_armoured", 0))
		var attack_speed: float = maxf(float(data.get("attack_speed", 1.0)), 0.01)
		var dps_vs_enemy: float = damage * attack_speed
		var hp: float = maxf(float(data.get("hp", 1)), 1.0)
		var score: float = (dps_vs_enemy * sqrt(hp)) / float(cost)

		var special_raw: Variant = data.get("special_ability", null)
		var special: String = "" if special_raw == null else str(special_raw)
		var unit_range: float = float(data.get("range", 0.0))
		if unit_range >= 4.0 and friendly_melee_alive >= 2:
			score *= 1.15
		if special == "mantra_heal_armour_buff" and friendly_alive >= 2:
			score *= 1.35
		if armoured_count >= 3 and (special == "dharma_root_slow" or (unit_range >= 4.0 and focus_armour == "armoured")):
			score *= 1.25
		if early_game:
			var tier: int = int(data.get("tier", 0))
			if tier <= 2:
				score *= 1.45
			elif tier >= 4:
				score *= 0.55

		scored.append({"index": i, "score": score})

	if scored.is_empty():
		return

	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("score", 0.0)) > float(b.get("score", 0.0))
	)

	var chosen_index: int = int(scored[0].get("index", 0))
	if scored.size() >= 2 and randf() >= 0.70:
		chosen_index = int(scored[1].get("index", chosen_index))

	if is_left:
		_p1_selected_index = chosen_index
	else:
		_p2_selected_index = chosen_index


func _on_base_destroyed(side_name: String) -> void:
	if _battle_over:
		return
	var fallen: ArenaBase = _left_base if side_name == "left" else _right_base
	if fallen == null or fallen.current_hp > 0 or fallen.is_alive:
		return
	_battle_over = true
	_lane_touches.clear()
	_wave_resolving = false
	_spawn_queue.clear()
	_clear_projectiles()
	var winner_side: String = "right" if side_name == "left" else "left"
	var winner_name: String = (
		"%s Wins!" % _right_god_name if side_name == "left" else "%s Wins!" % _left_god_name
	)
	_match_stats.set_winner(winner_side, winner_name)
	_play_victory_celebration(winner_side)
	_show_match_summary(winner_name)
	_refresh_match_hud()


func _show_match_summary(winner_name: String) -> void:
	_victory_label.text = winner_name
	# Summary body skips the duplicate winner line from build_summary_text.
	var full: String = _match_stats.build_summary_text()
	var lines: PackedStringArray = full.split("\n")
	if lines.size() > 1:
		lines.remove_at(0)
	_summary_body.text = "\n".join(lines)
	_copied_toast.visible = false
	_victory_layer.visible = true


func _build_touch_summary() -> void:
	_footer_label.hide()
	get_viewport().size_changed.connect(_fit_touch_summary)
	_fit_touch_summary()

	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_CENTER)
	scroll.offset_left = -340.0
	scroll.offset_right = 340.0
	scroll.offset_top = -200.0
	scroll.offset_bottom = 195.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_victory_layer.add_child(scroll)
	_summary_body.reparent(scroll, false)
	_summary_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_body.add_theme_font_size_override("font_size", 16)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	actions.set_anchors_preset(Control.PRESET_CENTER)
	actions.offset_left = -340.0
	actions.offset_right = 340.0
	actions.offset_top = 201.0
	actions.offset_bottom = 249.0
	_victory_layer.add_child(actions)
	_add_summary_button(actions, "Rematch", _rematch)
	_add_summary_button(actions, "Main Menu", _return_to_main_menu)
	_add_summary_button(actions, "Copy Report", _copy_stats_json)
	_copied_toast.offset_top = 254.0


func _fit_touch_summary() -> void:
	TOUCH.fit_safe_area(_victory_layer)


func _add_summary_button(parent: Control, label: String, action: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(142, 48)
	UI_ART.button_skin(button)
	button.pressed.connect(action)
	parent.add_child(button)


func _rematch() -> void:
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()


func _return_to_main_menu() -> void:
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func _copy_stats_json() -> void:
	DisplayServer.clipboard_set(_match_stats.to_json_report())
	_copied_toast.visible = true
	_copied_toast_timer = 1.6


func _play_victory_celebration(winner_side: String) -> void:
	var winner_group: String = "%s_units" % winner_side
	var loser_group: String = "%s_units" % ("left" if winner_side == "right" else "right")
	for node: Node in get_tree().get_nodes_in_group(winner_group):
		if node is LaneUnit and (node as LaneUnit).is_alive:
			(node as LaneUnit).celebrate()
	# Losing troops freeze in place (stop fighting).
	for node: Node in get_tree().get_nodes_in_group(loser_group):
		if node is LaneUnit:
			var loser: LaneUnit = node
			loser.set_physics_process(false)


func _clear_projectiles() -> void:
	for node: Node in get_tree().get_nodes_in_group("projectiles"):
		if is_instance_valid(node):
			node.queue_free()


func _refresh_match_hud() -> void:
	if _match_hud == null:
		return
	var income: int = _income_for_wave(_wave_number)
	_match_hud.refresh({
		"left_god_name": _left_god_name,
		"right_god_name": _right_god_name,
		"left_hp": _left_base.current_hp if _left_base else 0,
		"left_max_hp": _left_base.max_hp if _left_base else 1,
		"right_hp": _right_base.current_hp if _right_base else 0,
		"right_max_hp": _right_base.max_hp if _right_base else 1,
		"wave_number": _wave_number,
		"wave_timer": _wave_timer,
		"wave_interval": wave_interval,
		"speed_text": _format_speed(_time_scale),
		"mode_text": _mode_hud_text(),
		"left_control": _side_control_hint(true),
		"right_control": _side_control_hint(false),
		"p1_mana": _p1_mana,
		"p2_mana": _p2_mana,
		"income": income,
		"p1_preview": _preview_spawn_count(true),
		"p2_preview": _preview_spawn_count(false),
		"left_roster": _left_units,
		"right_roster": _right_units,
		"p1_selected": _p1_selected_index,
		"p2_selected": _p2_selected_index,
		"p1_budget": _p1_mana + income,
		"p2_budget": _p2_mana + income,
		"p1_clickable": not _p1_is_cpu and not _battle_over,
		"p2_clickable": not _p2_is_cpu and not _battle_over,
		"p2_can_toggle": _match_mode != "cpu_vs_cpu",
		"p2_is_cpu": _p2_is_cpu,
		"can_force_wave": not _wave_resolving,
		"battle_over": _battle_over,
		"controls_text": _controls_overlay_text(),
	})


func _mode_hud_text() -> String:
	match _match_mode:
		"cpu_vs_cpu":
			return "CPU vs CPU"
		"local_2p":
			return "2P Local"
		_:
			var control := "P2: Adaptive CPU" if _p2_is_cpu else "P2: Human"
			return control if _touch_mode else control + " [Tab]"


func _side_control_hint(is_p1: bool) -> String:
	var is_cpu: bool = _p1_is_cpu if is_p1 else _p2_is_cpu
	if is_cpu:
		return "CPU"
	if _touch_mode:
		return "Tap"
	return "W/S" if is_p1 else "Up/Down"


func _on_p1_unit_selected(index: int) -> void:
	if _battle_over or _p1_is_cpu:
		return
	if index < 0 or index >= _left_units.size():
		return
	_p1_selected_index = index
	_refresh_match_hud()


func _set_time_scale(scale: float) -> void:
	_time_scale = scale
	Engine.time_scale = scale
	_refresh_match_hud()


func _on_p2_unit_selected(index: int) -> void:
	if not _battle_over and not _p2_is_cpu and index >= 0 and index < _right_units.size():
		_p2_selected_index = index
		_refresh_match_hud()


func _toggle_p2_cpu() -> void:
	_p2_is_cpu = not _p2_is_cpu
	_refresh_match_hud()


func _controls_overlay_text() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("CONTROLS")
	lines.append("")
	if not _p1_is_cpu:
		lines.append("W / S — Select P1 unit")
	else:
		lines.append("P1 — Adaptive CPU")
	if _match_mode != "cpu_vs_cpu":
		lines.append("Up / Down — Select P2 unit")
		lines.append("Tab — Toggle P2 Human / CPU")
	else:
		lines.append("P2 — Adaptive CPU")
	lines.append("F1–F6 — Sim speed (1x–1000x)")
	lines.append("N — Force next wave")
	lines.append("Scroll — Zoom camera")
	lines.append("A / D — Pan when zoomed")
	lines.append("[L] Lighting Mood")
	lines.append("Esc — Main menu")
	if _battle_over:
		lines.append("R — Rematch")
		lines.append("M — Main menu")
		lines.append("C — Copy JSON report")
	lines.append("H — Toggle this panel")
	return "\n".join(lines)


func _format_speed(scale: float) -> String:
	if is_equal_approx(scale, roundf(scale)):
		return str(int(roundf(scale)))
	return "%.1f" % scale


func _update_camera(real_delta: float) -> void:
	if is_equal_approx(_display_zoom, _zoom) and is_equal_approx(_display_pan, _pan_offset_x):
		return
	var response := 1.0 - exp(-14.0 * real_delta)
	_display_zoom = lerpf(_display_zoom, _zoom, response)
	_display_pan = lerpf(_display_pan, _pan_offset_x, response)
	_position_camera()


func _position_camera() -> void:
	var home_offset: Vector3 = camera_position - camera_look_at
	var target := camera_look_at + Vector3(_display_pan, 0.0, 0.0)
	_camera.position = target + home_offset / maxf(_display_zoom, 0.01)
	_camera.look_at(target, Vector3.UP)
	_update_focus_band()


func _update_focus_band() -> void:
	# Camera-space depth keeps both ends of the lane sharp during horizontal pan.
	var lane_y := _left_base.global_position.y
	var extent := maxf(lane_half_width, ArenaBase.TARGET_FOOTPRINT * 0.5)
	var front := Vector3(_display_pan, lane_y + ArenaBase.TARGET_HEIGHT, extent)
	var back := Vector3(_display_pan, lane_y, -extent)
	_camera_focus.dof_blur_near_distance = maxf(_camera.near, -_camera.to_local(front).z - 0.9)
	_camera_focus.dof_blur_far_distance = -_camera.to_local(back).z + 2.0


func _adjust_zoom(delta_zoom: float) -> void:
	_zoom = clampf(_zoom + delta_zoom, camera_zoom_min, camera_zoom_max)
	_clamp_pan_to_limit()
	if not _is_zoomed_in() and not enable_camera_pan:
		_pan_offset_x = 0.0
	_refresh_match_hud()


func _is_zoomed_in() -> bool:
	return _zoom > 1.02


func _is_pan_enabled() -> bool:
	return enable_camera_pan or _is_zoomed_in()


func _effective_pan_limit() -> float:
	if enable_camera_pan and not _is_zoomed_in():
		return camera_pan_limit * 0.35
	var zoom_span: float = maxf(camera_zoom_max - 1.0, 0.01)
	var t: float = clampf((_zoom - 1.0) / zoom_span, 0.0, 1.0)
	return camera_pan_limit * t


func _clamp_pan_to_limit() -> void:
	var limit: float = _effective_pan_limit()
	_pan_offset_x = clampf(_pan_offset_x, -limit, limit)


func _update_camera_pan(real_delta: float) -> void:
	var pan_input: float = 0.0
	# A/D only — arrow keys reserved for P2 unit selection.
	if Input.is_physical_key_pressed(KEY_A):
		pan_input -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		pan_input += 1.0

	if not _touch_mode:
		var mouse_pos: Vector2 = get_viewport().get_mouse_position()
		var viewport_size: Vector2 = get_viewport().get_visible_rect().size
		if mouse_pos.x <= camera_edge_margin:
			pan_input -= 1.0
		elif mouse_pos.x >= viewport_size.x - camera_edge_margin:
			pan_input += 1.0

	pan_input = clampf(pan_input, -1.0, 1.0)
	if is_zero_approx(pan_input):
		_clamp_pan_to_limit()
		return

	_pan_offset_x += pan_input * camera_pan_speed * real_delta
	_clamp_pan_to_limit()

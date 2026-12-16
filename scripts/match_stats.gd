extends RefCounted
class_name MatchStats
## Per-match telemetry for balance testing and post-match reports.

var sim_time_seconds: float = 0.0
var waves_completed: int = 0
var winner_side: String = ""
var winner_name: String = ""
var left_display_name: String = "Left"
var right_display_name: String = "Right"

## side -> { mana_spent, units_spawned, unit_kills, turret_kills, base_damage }
var sides: Dictionary = {}
## unit_id -> { display_name, side, spawned, kills, damage_dealt }
var units: Dictionary = {}


func reset() -> void:
	sim_time_seconds = 0.0
	waves_completed = 0
	winner_side = ""
	winner_name = ""
	left_display_name = "Left"
	right_display_name = "Right"
	sides.clear()
	units.clear()
	_ensure_side("left")
	_ensure_side("right")


func set_side_names(left_name: String, right_name: String) -> void:
	left_display_name = left_name if left_name != "" else "Left"
	right_display_name = right_name if right_name != "" else "Right"


func add_sim_time(delta: float) -> void:
	sim_time_seconds += maxf(delta, 0.0)


func record_spawn(side: String, unit_id: String, display_name: String, cost: int) -> void:
	_ensure_side(side)
	sides[side]["mana_spent"] = int(sides[side]["mana_spent"]) + cost
	sides[side]["units_spawned"] = int(sides[side]["units_spawned"]) + 1
	var entry: Dictionary = _ensure_unit(unit_id, display_name, side)
	entry["spawned"] = int(entry["spawned"]) + 1


func record_damage(
	attacker_id: String,
	attacker_side: String,
	amount: int,
	to_enemy_base: bool
) -> void:
	if amount <= 0:
		return
	if attacker_side == "left" or attacker_side == "right":
		_ensure_side(attacker_side)
		if to_enemy_base:
			sides[attacker_side]["base_damage"] = int(sides[attacker_side]["base_damage"]) + amount
	if attacker_id != "" and attacker_id != "turret":
		var entry: Dictionary = _ensure_unit(attacker_id, attacker_id, attacker_side)
		entry["damage_dealt"] = int(entry["damage_dealt"]) + amount


func record_kill(attacker_id: String, attacker_side: String) -> void:
	if attacker_side == "left" or attacker_side == "right":
		_ensure_side(attacker_side)
		if attacker_id == "turret":
			sides[attacker_side]["turret_kills"] = int(sides[attacker_side]["turret_kills"]) + 1
		else:
			sides[attacker_side]["unit_kills"] = int(sides[attacker_side]["unit_kills"]) + 1
	if attacker_id != "" and attacker_id != "turret":
		var entry: Dictionary = _ensure_unit(attacker_id, attacker_id, attacker_side)
		entry["kills"] = int(entry["kills"]) + 1


func set_winner(side: String, display_name: String) -> void:
	winner_side = side
	winner_name = display_name


func format_sim_clock() -> String:
	var total: int = int(floor(sim_time_seconds))
	var minutes: int = int(total / 60.0)
	var seconds: int = total % 60
	return "%02d:%02d" % [minutes, seconds]


func get_mvp_unit_id() -> String:
	var best_id: String = ""
	var best_score: int = -1
	for unit_id: String in units.keys():
		var entry: Dictionary = units[unit_id]
		var score: int = int(entry.get("kills", 0)) * 1000 + int(entry.get("damage_dealt", 0))
		if score > best_score and int(entry.get("spawned", 0)) > 0:
			best_score = score
			best_id = unit_id
	return best_id


func get_unit_rows_sorted() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for unit_id: String in units.keys():
		var entry: Dictionary = units[unit_id].duplicate(true)
		entry["unit_id"] = unit_id
		if int(entry.get("spawned", 0)) <= 0:
			continue
		rows.append(entry)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ak: int = int(a.get("kills", 0))
		var bk: int = int(b.get("kills", 0))
		if ak == bk:
			return int(a.get("damage_dealt", 0)) > int(b.get("damage_dealt", 0))
		return ak > bk
	)
	return rows


func to_report_dictionary() -> Dictionary:
	return {
		"winner_side": winner_side,
		"winner_name": winner_name,
		"sim_time_seconds": snappedf(sim_time_seconds, 0.01),
		"sim_time_clock": format_sim_clock(),
		"waves_completed": waves_completed,
		"sides": sides.duplicate(true),
		"units": units.duplicate(true),
		"mvp_unit_id": get_mvp_unit_id(),
	}


func to_json_report() -> String:
	return JSON.stringify(to_report_dictionary(), "\t")


func build_summary_text() -> String:
	var left: Dictionary = sides.get("left", {})
	var right: Dictionary = sides.get("right", {})
	var lines: PackedStringArray = PackedStringArray()
	lines.append(winner_name)
	lines.append("Waves: %d  |  Sim Time: %s" % [waves_completed, format_sim_clock()])
	lines.append("")
	lines.append(
		"                 %-14s %s" % [left_display_name, right_display_name]
	)
	lines.append(_cmp_row("Mana Spent", left, right, "mana_spent"))
	lines.append(_cmp_row("Units Spawned", left, right, "units_spawned"))
	lines.append(_cmp_row("Unit Kills", left, right, "unit_kills"))
	lines.append(_cmp_row("Turret Kills", left, right, "turret_kills"))
	lines.append(_cmp_row("Base Damage", left, right, "base_damage"))
	lines.append("")
	lines.append("Unit Breakdown (kills / damage)")
	var mvp: String = get_mvp_unit_id()
	for row: Dictionary in get_unit_rows_sorted():
		var mark: String = " ★ MVP" if String(row.get("unit_id", "")) == mvp else ""
		lines.append(
			"  %s [%s]  spawned %d  kills %d  dmg %d%s"
			% [
				String(row.get("display_name", "?")),
				String(row.get("side", "?")),
				int(row.get("spawned", 0)),
				int(row.get("kills", 0)),
				int(row.get("damage_dealt", 0)),
				mark,
			]
		)
	lines.append("")
	lines.append("[R] Rematch     [M] Main Menu     [C] Copy JSON Report")
	return "\n".join(lines)


func _cmp_row(label: String, left: Dictionary, right: Dictionary, key: String) -> String:
	return "%-16s %10d %14d" % [label, int(left.get(key, 0)), int(right.get(key, 0))]


func _ensure_side(side: String) -> void:
	if sides.has(side):
		return
	sides[side] = {
		"mana_spent": 0,
		"units_spawned": 0,
		"unit_kills": 0,
		"turret_kills": 0,
		"base_damage": 0,
	}


func _ensure_unit(unit_id: String, display_name: String, side: String) -> Dictionary:
	if not units.has(unit_id):
		units[unit_id] = {
			"display_name": display_name,
			"side": side,
			"spawned": 0,
			"kills": 0,
			"damage_dealt": 0,
		}
	elif display_name != "" and display_name != unit_id:
		units[unit_id]["display_name"] = display_name
	if side != "":
		units[unit_id]["side"] = side
	return units[unit_id]

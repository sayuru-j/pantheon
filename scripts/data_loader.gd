extends Node
## Scans mythology packs under res://data/packs/* for units, bases, and gods.

var units_by_id: Dictionary = {}
var bases_by_id: Dictionary = {}
var bases_by_god: Dictionary = {}
var gods_by_id: Dictionary = {}
var gods_ordered: Array[Dictionary] = []


func _ready() -> void:
	reload_packs()


func reload_packs() -> void:
	units_by_id.clear()
	bases_by_id.clear()
	bases_by_god.clear()
	gods_by_id.clear()
	gods_ordered.clear()
	var packs_root: DirAccess = DirAccess.open("res://data/packs")
	if packs_root == null:
		push_warning("DataLoader: missing res://data/packs")
		return

	packs_root.list_dir_begin()
	var pack_name: String = packs_root.get_next()
	while pack_name != "":
		if packs_root.current_is_dir() and not pack_name.begins_with("."):
			var pack_path: String = "res://data/packs/%s" % pack_name
			_load_pack_units("%s/units.json" % pack_path)
			_load_pack_bases("%s/bases.json" % pack_path)
			_load_pack_gods("%s/gods.json" % pack_path)
		pack_name = packs_root.get_next()
	packs_root.list_dir_end()


func get_unit(unit_id: String) -> Dictionary:
	if units_by_id.has(unit_id):
		return (units_by_id[unit_id] as Dictionary).duplicate(true)
	return {}


func get_units_by_god(god_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for unit_id: String in units_by_id.keys():
		var unit_data: Dictionary = units_by_id[unit_id]
		if String(unit_data.get("god_id", "")) == god_id:
			result.append(unit_data.duplicate(true))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("tier", 0)) < int(b.get("tier", 0))
	)
	return result


func get_base(base_id: String) -> Dictionary:
	if bases_by_id.has(base_id):
		return (bases_by_id[base_id] as Dictionary).duplicate(true)
	return {}


func get_base_by_god(god_id: String) -> Dictionary:
	if bases_by_god.has(god_id):
		return (bases_by_god[god_id] as Dictionary).duplicate(true)
	return {}


func get_god(god_id: String) -> Dictionary:
	if gods_by_id.has(god_id):
		return (gods_by_id[god_id] as Dictionary).duplicate(true)
	return {}


func get_all_gods() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in gods_ordered:
		result.append(entry.duplicate(true))
	return result


func _load_pack_units(path: String) -> void:
	for entry: Dictionary in _read_json_array(path):
		var unit_id: String = String(entry.get("unit_id", ""))
		if unit_id.is_empty():
			continue
		_resolve_pack_art(entry, path.get_base_dir())
		units_by_id[unit_id] = entry


func _load_pack_bases(path: String) -> void:
	for entry: Dictionary in _read_json_array(path):
		var base_id: String = String(entry.get("base_id", ""))
		var god_id: String = String(entry.get("god_id", ""))
		if base_id.is_empty():
			continue
		bases_by_id[base_id] = entry
		if not god_id.is_empty():
			bases_by_god[god_id] = entry


func _load_pack_gods(path: String) -> void:
	for entry: Dictionary in _read_json_array(path):
		var god_id: String = String(entry.get("god_id", ""))
		if god_id.is_empty():
			continue
		_resolve_pack_art(entry, path.get_base_dir())
		gods_by_id[god_id] = entry
		gods_ordered.append(entry)


func _resolve_pack_art(entry: Dictionary, directory: String) -> void:
	var ui: Variant = entry.get("ui")
	if not ui is Dictionary:
		return
	for key: String in ["portrait", "emblem", "hud_panel"]:
		var value: Variant = ui.get(key)
		if value is String and not value.is_empty() and not value.begins_with("res://"):
			ui[key] = directory.path_join(value).simplify_path()


func _read_json_array(path: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		return result
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("DataLoader: could not open %s" % path)
		return result

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_ARRAY:
		push_warning("DataLoader: expected array in %s" % path)
		return result

	for entry: Variant in parsed:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		result.append(entry as Dictionary)
	return result

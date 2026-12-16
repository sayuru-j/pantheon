extends Node
## Scans mythology packs under res://data/packs/*/units.json and caches unit defs.

var units_by_id: Dictionary = {}


func _ready() -> void:
	reload_packs()


func reload_packs() -> void:
	units_by_id.clear()
	var packs_root: DirAccess = DirAccess.open("res://data/packs")
	if packs_root == null:
		push_warning("DataLoader: missing res://data/packs")
		return

	packs_root.list_dir_begin()
	var pack_name: String = packs_root.get_next()
	while pack_name != "":
		if packs_root.current_is_dir() and not pack_name.begins_with("."):
			_load_pack_units("res://data/packs/%s/units.json" % pack_name)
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


func _load_pack_units(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("DataLoader: could not open %s" % path)
		return

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_ARRAY:
		push_warning("DataLoader: expected array in %s" % path)
		return

	for entry: Variant in parsed:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var unit_data: Dictionary = entry
		var unit_id: String = String(unit_data.get("unit_id", ""))
		if unit_id.is_empty():
			continue
		units_by_id[unit_id] = unit_data

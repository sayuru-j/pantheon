extends Node3D
class_name ArenaScenery
## Deterministic scenery made from procedural geometry and materials.

const MEADOW := preload("res://shaders/painterly_meadow.gdshader")
const RIVER := preload("res://shaders/river.gdshader")
const GRASS := preload("res://shaders/meadow_grass.gdshader")
const CANOPY := preload("res://shaders/fluffy_foliage.gdshader")
const STONE := preload("res://shaders/painterly_stone_clay.gdshader")
const CANOPY_CARDS := preload("res://scripts/canopy_cards.gd")

const LANE_Y := 0.25
const WATER_Y := -0.53
const GRASS_COUNT := 1800
const FLOWER_COUNT := 180
const BROADLEAF_COUNT := 44
const CONIFER_COUNT := 36
const BOULDER_COUNT := 60
const EMBER_GOLD := Color("#ffb347")
const SANCTUARY_GOLD := Color("#ffe08a")
const RAIN_AMBER := Color("#ffbe55")

var _rng := RandomNumberGenerator.new()
var _cliff_trees: Array[Vector3] = []
var _boulder_centers: Array[Vector2] = []
var _lantern_lights: Array[OmniLight3D] = []
var _lantern_flames: Array[StandardMaterial3D] = []


func _ready() -> void:
	_rng.seed = 73921
	_build_meadow()
	_build_river()
	var rock := _rock_mesh()
	var stone := _shader_material(STONE)
	_build_cliffs(rock, stone)
	_build_lane_dressing(rock, stone)
	_build_boulders(rock, stone)
	_build_forest()
	_build_grass()
	_build_flowers()


func _lane_edge(x: float, side: float) -> float:
	return side * (3.17 + 0.23 * sin(x * 0.47 + side) + 0.11 * sin(x * 0.97)) \
		+ 0.15 * sin(x * 0.31)


func _path_distance(point: Vector2) -> float:
	var end_x := clampf(point.x, -18.35, 18.35)
	var north := _lane_edge(end_x, -1.0)
	var south := _lane_edge(end_x, 1.0)
	var center := Vector2(end_x, (north + south) * 0.5)
	return point.distance_to(center) - (south - north) * 0.5


func _river_center(x: float) -> float:
	return -18.0 - 5.8 * sin((x + 24.0) * 0.094) + 2.7 * sin((x + 7.0) * 0.21) \
		- 3.5 * smoothstep(3.0, 28.0, x)


func _river_width(x: float) -> float:
	return 2.27 + 0.43 * sin(x * 0.139 + 0.8) + 0.28 * cos(x * 0.38)


func _bank_distance(point: Vector2) -> float:
	return absf(point.y - _river_center(point.x)) - _river_width(point.x)


func _meadow_height(point: Vector2) -> float:
	var rolling := -0.05 + sin(point.x * 0.27 + point.y * 0.37) * 0.16
	rolling += cos(point.y * 0.73 - point.x * 0.22) * 0.09
	rolling += smoothstep(28.0, 47.0, -point.y) * (0.7 + 0.74 * sin(point.x * 0.16))
	var bank := smoothstep(-1.02, 1.15, _bank_distance(point))
	var valley := lerpf(-1.24, rolling, bank)
	return lerpf(LANE_Y, valley, smoothstep(0.15, 1.7, _path_distance(point)))


func _floor_at(point: Vector2) -> Vector3:
	return Vector3(point.x, _meadow_height(point), point.y)


func _build_meadow() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Dense grid around the lane and banks, with a cheaper apron beyond the camera.
	var columns := _grid_axis(-108, -51, 51, 108)
	var rows := _grid_axis(-101, -54, 23, 68)
	for z: float in rows:
		for x: float in columns:
			var point := Vector2(x, z)
			surface.set_uv(Vector2(_path_distance(point), _bank_distance(point)))
			surface.add_vertex(_floor_at(point))
	var stride := columns.size()
	for row: int in range(rows.size() - 1):
		for col: int in range(stride - 1):
			var corner := row * stride + col
			_index_quad(surface, corner, corner + 1, corner + stride + 1, corner + stride)
	surface.generate_normals()

	var material := _shader_material(MEADOW)
	for side: String in ["left", "right"]:
		var base := get_node("../%sBase" % side.capitalize()) as Node3D
		material.set_shader_parameter(side + "_base", Vector2(base.position.x, base.position.z))
	var meadow := _add_mesh("MeadowAndLane", surface.commit(), material)
	meadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _grid_axis(start: int, dense_start: int, dense_end: int, end: int) -> PackedFloat32Array:
	var coordinates := PackedFloat32Array()
	for coordinate: int in range(start, dense_start, 2):
		coordinates.append(float(coordinate))
	for half_step: int in range(dense_start * 2, dense_end * 2 + 1):
		coordinates.append(half_step * 0.5)
	for coordinate: int in range(dense_end + 2, end + 1, 2):
		coordinates.append(float(coordinate))
	return coordinates


func _build_river() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGMENTS := 416
	for i: int in range(SEGMENTS + 1):
		var x := lerpf(-104.0, 104.0, float(i) / SEGMENTS)
		var width := _river_width(x)
		for side: float in [-1.33, 1.33]:
			surface.set_uv(Vector2(x, side))
			surface.set_normal(Vector3.UP)
			surface.add_vertex(Vector3(x, WATER_Y, _river_center(x) + side * width))
	for i: int in range(SEGMENTS):
		var corner := i * 2
		_index_quad(surface, corner, corner + 2, corner + 3, corner + 1)
	var river := _add_mesh("WindingStream", surface.commit(), _shader_material(RIVER))
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	river.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


func _build_cliffs(rock: Mesh, stone: Material) -> void:
	var ledges: Array[Transform3D] = []
	# Rear cliffs rise in two steps, following the bends on the far bank.
	for i: int in range(22):
		var x := -59.0 + i * 5.55 + _rng.randf_range(-0.6, 0.6)
		var bank_z := _river_center(x) - _river_width(x)
		var setback := _rng.randf_range(2.9, 4.6)
		var foot := _floor_at(Vector2(x, bank_z - setback))
		var height := _rng.randf_range(1.1, 2.35) + maxf(0.0, sin(x * 0.29)) * 0.48
		var width := _rng.randf_range(6.3, 9.1)
		ledges.append(_placement(foot, Vector3(width, height, 4.8), _rng.randf_range(-0.26, 0.26)))
		if i in [2, 8, 13, 19]:
			continue
		var upper := foot + Vector3(_rng.randf_range(-1.45, 1.45), height * 0.65, -1.95)
		var rise := _rng.randf_range(1.05, 2.0)
		ledges.append(_placement(upper, Vector3(_rng.randf_range(4.8, 6.5), rise, 3.95), _rng.randf_range(-0.28, 0.28)))
		_cliff_trees.append(upper + Vector3(0.0, rise * 0.94, -0.12))

	# Broken outcrops on the near bank leave views of the river between them.
	var outcrops := PackedFloat32Array([-44, -38, -32, -23, -19, -3, 2, 8, 18, 23, 38, 43])
	for x: float in outcrops:
		var z := _river_center(x) + _river_width(x) + _rng.randf_range(2.65, 3.7)
		var foot := _floor_at(Vector2(x, z))
		var height := _rng.randf_range(0.65, 1.55)
		var yaw := _rng.randf_range(-0.5, 0.5)
		ledges.append(_placement(foot, Vector3(_rng.randf_range(3.7, 5.6), height, 3.05), yaw))
		ledges.append(_placement(foot + Vector3(1.3, -0.03, 1.02), Vector3(2.6, height * 0.56, 2.0), yaw - 0.39))
	_add_batch("CliffTerraces", rock, stone, ledges)


func _build_lane_dressing(rock: Mesh, stone: Material) -> void:
	var curbs: Array[Transform3D] = []
	var flags: Array[Transform3D] = []
	var fences: Array[Transform3D] = []
	var lanterns: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		var x := -19.7
		while x < 19.8:
			if _rng.randf() < 0.21:
				x += _rng.randf_range(0.41, 1.08)
				continue
			var z := _lane_edge(x, side) + side * _rng.randf_range(0.35, 0.57)
			var width := _rng.randf_range(0.52, 1.31)
			var size := Vector3(width, _rng.randf_range(0.14, 0.34), _rng.randf_range(0.44, 0.8))
			var yaw := _rng.randf_range(-0.22, 0.22)
			curbs.append(_placement(_floor_at(Vector2(x, z)), size, yaw))
			x += width * _rng.randf_range(0.87, 1.16)

		for post_x: float in [-14.3, -7.7, 5.6, 12.9]:
			var offset := post_x + side * 1.2
			var z := _lane_edge(offset, side) + side * 0.86
			fences.append(_placement(_floor_at(Vector2(offset, z)), Vector3.ONE * _rng.randf_range(0.81, 1.12), _rng.randf_range(-0.27, 0.27)))
		for lantern_x: float in [-19.5, -7.2, 7.1, 19.5]:
			var z := _lane_edge(lantern_x, side) + side * 0.88
			lanterns.append(_placement(_floor_at(Vector2(lantern_x, z)), Vector3.ONE * _rng.randf_range(0.85, 1.12), side * 0.13))

	for i: int in range(45):
		var x := _rng.randf_range(-20.6, 20.6)
		var z := _lane_edge(x, -1.0 if i % 2 == 0 else 1.0) * _rng.randf_range(0.65, 0.91)
		var width := _rng.randf_range(0.24, 0.95)
		flags.append(_placement(Vector3(x, LANE_Y - 0.027, z), Vector3(width, _rng.randf_range(0.047, 0.079), width * 0.67), _rng.randf_range(-0.65, 0.65)))

	_add_batch("MossStoneCurbs", rock, stone, curbs)
	var flagstone := _shader_material(STONE)
	flagstone.set_shader_parameter("slate", Color("#a49072"))
	flagstone.set_shader_parameter("moss_coverage", 0.18)
	_add_batch("InsetSandstone", rock, flagstone, flags, false)
	_add_batch("WoodenFenceSections", _fence_mesh(), _painted_material(), fences)
	_build_temple_lanterns(lanterns)


func _build_temple_lanterns(lanterns: Array[Transform3D]) -> void:
	_add_batch("TempleLanterns", _lantern_mesh(), _painted_material(), lanterns)
	var flame := SphereMesh.new()
	flame.radius = 0.10
	flame.height = 0.255
	flame.radial_segments = 7
	flame.rings = 3
	var ember_cores: Array[Transform3D] = []
	var sanctuary_cores: Array[Transform3D] = []
	for lantern: Transform3D in lanterns:
		var core := lantern.translated_local(Vector3(0.0, 0.687, 0.0))
		var group := ember_cores if lantern.origin.x < 0.0 else sanctuary_cores
		group.append(core)

		var light := OmniLight3D.new()
		light.name = "TempleLamp%d" % (_lantern_lights.size() + 1)
		light.position = core.origin
		light.shadow_enabled = false
		light.light_bake_mode = Light3D.BAKE_DISABLED
		light.light_specular = 0.20
		light.omni_range = 4.0 if absf(light.position.x) > 15.0 else 3.25
		light.omni_attenuation = 1.4
		add_child(light)
		_lantern_lights.append(light)

	_lantern_flames = [_flame_material(EMBER_GOLD), _flame_material(SANCTUARY_GOLD)]
	_add_batch("KataragamaEmberGold", flame, _lantern_flames[0], ember_cores, false)
	_add_batch("KelaniyaSanctuaryGold", flame, _lantern_flames[1], sanctuary_cores, false)
	set_lantern_mood(0.0)


func _flame_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 3.5
	return material


func set_lantern_mood(twilight: float) -> void:
	for light: OmniLight3D in _lantern_lights:
		var gold := EMBER_GOLD if light.position.x < 0.0 else SANCTUARY_GOLD
		light.light_color = gold.lerp(RAIN_AMBER, twilight)
		light.light_energy = lerpf(0.68, 1.95, twilight)
	for material: StandardMaterial3D in _lantern_flames:
		material.emission = material.albedo_color.lerp(RAIN_AMBER, twilight)


func _build_boulders(rock: Mesh, stone: Material) -> void:
	var boulders: Array[Transform3D] = []
	var foreground: Array[Vector2] = [
		Vector2(-9.6, 11.7), Vector2(-13.3, 15.4), Vector2(9.2, 10.8), Vector2(13.3, 14.6)
	]
	for center: Vector2 in foreground:
		for i: int in range(3):
			var point := center + _random_disc(1.4)
			var size := _rng.randf_range(0.68, 1.22) * (1.65 if i == 0 else 1.0)
			boulders.append(_placement(_floor_at(point), Vector3(size * 1.65, size * 0.54, size), _rng.randf() * TAU))
			_boulder_centers.append(point)
	for attempt: int in range(BOULDER_COUNT * 8):
		if boulders.size() == BOULDER_COUNT:
			break
		var point := Vector2(_rng.randf_range(-40.0, 40.0), _rng.randf_range(-35.0, 14.0))
		if boulders.size() < 35:
			var x := _rng.randf_range(-22.0, 22.0)
			var side := -1.0 if attempt % 2 == 0 else 1.0
			point = Vector2(x, _lane_edge(x, side) + side * _rng.randf_range(1.35, 3.0))
		if _path_distance(point) < 1.15 or _bank_distance(point) < -0.14:
			continue
		var size := _rng.randf_range(0.52, 1.75)
		var shape := Vector3(size * 1.39, size * _rng.randf_range(0.32, 0.57), size)
		boulders.append(_placement(_floor_at(point), shape, _rng.randf() * TAU))
		_boulder_centers.append(point)
	_add_batch("MossyBoulders", rock, stone, boulders)
	var markers: Array[Transform3D] = []
	for point: Vector2 in [Vector2(-21.0, -4.3), Vector2(21.0, -4.6), Vector2(-10.4, 11.2), Vector2(10.3, 11.9)]:
		markers.append(_placement(_floor_at(point), Vector3.ONE * _rng.randf_range(0.82, 1.21), _rng.randf_range(-0.47, 0.47)))
	_add_batch("CarvedWaysideStones", _wayside_stone_mesh(), _painted_material(), markers)


func _build_forest() -> void:
	var broadleaf: Array[Transform3D] = []
	var conifers: Array[Transform3D] = []
	var centers: Array[Vector2] = [
		Vector2(-30.0, 5.8), Vector2(32.0, 6.2), Vector2(-32.0, -6.2), Vector2(28.0, -6.4),
		Vector2(-12.0, -12.4), Vector2(-3.7, -11.3), Vector2(14.0, -9.2),
		Vector2(-36.0, -23.0), Vector2(-14.0, -33.0), Vector2(13.0, -29.0), Vector2(36.0, -25.0),
		Vector2(-26.0, -39.0), Vector2(3.0, -40.0), Vector2(23.0, -39.0)
	]
	for attempt: int in range(650):
		if broadleaf.size() == BROADLEAF_COUNT:
			break
		var drift := centers[attempt % centers.size()]
		var point := drift + _random_disc(5.0)
		if not _tree_site_is_clear(point, broadleaf):
			continue
		var size := _rng.randf_range(0.75, 1.38)
		broadleaf.append(_placement(_floor_at(point), Vector3(size, size * _rng.randf_range(0.91, 1.18), size), _rng.randf() * TAU))

	for i: int in range(_cliff_trees.size()):
		if i % 3 == 1:
			continue
		var height := _rng.randf_range(0.82, 1.54)
		conifers.append(_placement(_cliff_trees[i], Vector3(height * 0.82, height, height * 0.82), _rng.randf() * TAU))
	for attempt: int in range(420):
		if conifers.size() == CONIFER_COUNT:
			break
		var x := _rng.randf_range(-52.0, 52.0)
		var river_side := -1.0 if attempt % 3 == 0 else 1.0
		var z := _river_center(x) + river_side * (_river_width(x) + _rng.randf_range(5.2, 10.8))
		if attempt % 3 == 0:
			z = _rng.randf_range(-48.0, -33.0)
		var point := Vector2(x, z)
		if not _tree_site_is_clear(point, broadleaf) or not _tree_site_is_clear(point, conifers):
			continue
		var height := _rng.randf_range(0.72, 1.4)
		conifers.append(_placement(_floor_at(point), Vector3(height * 0.89, height, height * 0.89), _rng.randf() * TAU))

	var oak := _shader_material(CANOPY)
	oak.set_shader_parameter("leaf_brush", CANOPY_CARDS.bristle_texture(false))
	var pine := _shader_material(CANOPY)
	pine.set_shader_parameter("leaf_brush", CANOPY_CARDS.bristle_texture(true))
	pine.set_shader_parameter("sunlit", Color("#4f7852"))
	pine.set_shader_parameter("underside", Color("#2a4644"))
	pine.set_shader_parameter("autumn_amount", 0.0)
	var bark := _painted_material()
	_add_batch("BroadleafTrunks", _tree_trunk_mesh(false), bark, broadleaf)
	_add_batch("CypressTrunks", _tree_trunk_mesh(true), bark, conifers)
	var oak_crowns := _add_batch("BroadleafGrove", _broadleaf_mesh(), oak, broadleaf)
	var pine_crowns := _add_batch("CypressGrove", _conifer_mesh(), pine, conifers)
	for crowns: MultiMeshInstance3D in [oak_crowns, pine_crowns]:
		crowns.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		crowns.custom_aabb = crowns.multimesh.get_aabb().grow(0.22)


func _tree_site_is_clear(point: Vector2, trees: Array[Transform3D]) -> bool:
	if _path_distance(point) < 4.3 or _bank_distance(point) < 1.18:
		return false
	# Keep the foreground sightline to both bases and moving units open.
	if point.y > 0.0 and absf(point.x) < 24.9 + point.y * 0.47:
		return false
	for tree: Transform3D in trees:
		if Vector2(tree.origin.x, tree.origin.z).distance_squared_to(point) < 5.7:
			return false
	return true


func _build_grass() -> void:
	var grass: Array[Transform3D] = []
	var patches: Array[Vector2] = [
		Vector2(-14.0, 8.7), Vector2(-10.5, 12.0), Vector2(-4.3, 11.4), Vector2(3.1, 13.0),
		Vector2(8.5, 10.9), Vector2(13.5, 15.0), Vector2(-1.0, 16.5), Vector2(5.0, 18.0)
	]
	for i: int in range(60):
		patches.append(Vector2(_rng.randf_range(-43.0, 43.0), _rng.randf_range(-46.0, 21.0)))
	for attempt: int in range(GRASS_COUNT * 9):
		if grass.size() == GRASS_COUNT:
			break
		var point := patches[attempt % patches.size()] + _random_disc(4.3)
		var is_verge := grass.size() < 555
		if is_verge:
			var x := _rng.randf_range(-21.0, 21.0)
			var side := -1.0 if attempt % 2 == 0 else 1.0
			point = Vector2(x, _lane_edge(x, side) + side * _rng.randf_range(0.45, 2.2))
		elif grass.size() < 970:
			var rock_index := attempt % _boulder_centers.size()
			point = _boulder_centers[rock_index] + _random_disc(1.8)
		if _path_distance(point) < 0.33 or _bank_distance(point) < 0.48:
			continue
		var s := _rng.randf_range(0.62, 1.46)
		grass.append(_placement(_floor_at(point) - Vector3(0.0, 0.027, 0.0), Vector3(s, s * _rng.randf_range(0.77, 1.28), s), _rng.randf() * TAU))
	var batch := _add_batch("WindblownGrass", _grass_mesh(), _shader_material(GRASS), grass, false)
	batch.custom_aabb = batch.multimesh.get_aabb().grow(0.3)


func _build_flowers() -> void:
	var flowers: Array[Transform3D] = []
	var patches: Array[Vector2] = [
		Vector2(-21.8, 5.2), Vector2(-15.7, 6.6), Vector2(-10.6, 4.9), Vector2(-7.5, 7.1),
		Vector2(-1.5, 6.1), Vector2(3.7, 5.2), Vector2(9.0, 8.8), Vector2(14.5, 5.3),
		Vector2(22.6, 4.9), Vector2(-22.5, -5.9), Vector2(-17.0, -6.6), Vector2(-12.3, -5.1),
		Vector2(-5.0, -6.1), Vector2(0.7, -5.1), Vector2(8.3, -5.0), Vector2(12.5, -7.1),
		Vector2(17.1, -5.3), Vector2(23.3, -6.0), Vector2(-21.0, -12.8), Vector2(4.5, -13.3),
		Vector2(-10.3, 10.1), Vector2(-6.7, 13.7), Vector2(3.4, 11.8), Vector2(8.9, 12.9)
	]
	for attempt: int in range(FLOWER_COUNT * 3):
		if flowers.size() == FLOWER_COUNT:
			break
		var point := patches[attempt % patches.size()] + _random_disc(1.8)
		if _path_distance(point) < 0.63 or _bank_distance(point) < 0.8:
			continue
		var s := _rng.randf_range(0.69, 1.28)
		flowers.append(_placement(_floor_at(point), Vector3.ONE * s, _rng.randf() * TAU))
	_add_batch("WildflowerDrifts", _flower_mesh(), _painted_material(), flowers, false)


func _rock_mesh() -> ArrayMesh:
	const SIDES := 9
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	for level: int in range(4):
		var ring := PackedVector3Array()
		var radius: float = [0.43, 0.52, 0.41, 0.30][level]
		var elevation: float = [-0.20, 0.22, 0.82, 0.99][level]
		for side: int in range(SIDES):
			var angle := TAU * side / SIDES + level * 0.043
			var uneven := 1.0 + 0.105 * sin(side * 4.72 + level * 0.68)
			var offset := Vector3(0.034, 0.0, -0.047) * level
			ring.append(Vector3(cos(angle) * radius * uneven, elevation + 0.069 * sin(side * 2.32 + level), sin(angle) * radius * uneven) + offset)
		rings.append(ring)

	for level: int in range(3):
		for side: int in range(SIDES):
			var next := (side + 1) % SIDES
			var tint := 0.87 + 0.20 * (0.5 + sin(side * 2.1 + level * 4.3) * 0.5)
			var a := rings[level][side]
			var b := rings[level][next]
			var c := rings[level + 1][next]
			var d := rings[level + 1][side]
			_rock_face(surface, a, b, c, tint)
			_rock_face(surface, a, c, d, tint * 0.96)
	for side: int in range(SIDES):
		_rock_face(surface, Vector3(0.095, 1.01, -0.13), rings[3][side], rings[3][(side + 1) % SIDES], 1.07)
	return surface.commit()


func _rock_face(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: float) -> void:
	var facet := (c - a).cross(b - a).normalized()
	for point: Vector3 in [a, b, c]:
		var rounded := Vector3(point.x, (point.y - 0.31) * 0.85, point.z).normalized()
		surface.set_normal(facet.lerp(rounded, 0.23).normalized())
		surface.set_uv(Vector2(tint, point.y))
		surface.add_vertex(point)


func _grass_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Three crossed ribbon pairs with tapered tips. Their silhouette is all geometry.
	for cross: int in range(3):
		var angle := PI * cross / 3.0
		var across := Vector3(cos(angle), 0.0, sin(angle))
		var forward := Vector3(-across.z, 0.0, across.x)
		for blade: float in [-1.0, 1.0]:
			var foot := across * blade * 0.052 + forward * blade * 0.069
			var height := 0.26 + 0.055 * cross + 0.042 * blade
			var mid := foot + Vector3.UP * height * 0.57 + forward * blade * 0.07
			var tip := foot + Vector3.UP * height + forward * blade * 0.145 + across * blade * 0.078
			var a := foot - across * 0.027
			var b := foot + across * 0.027
			var c := mid + across * 0.019
			var d := mid - across * 0.019
			_grass_vertex(surface, a, 0.0)
			_grass_vertex(surface, b, 0.0)
			_grass_vertex(surface, c, 0.57)
			_grass_vertex(surface, a, 0.0)
			_grass_vertex(surface, c, 0.57)
			_grass_vertex(surface, d, 0.57)
			_grass_vertex(surface, d, 0.57)
			_grass_vertex(surface, c, 0.57)
			_grass_vertex(surface, tip, 1.0)
	surface.index()
	return surface.commit()


func _grass_vertex(surface: SurfaceTool, point: Vector3, height: float) -> void:
	surface.set_normal(Vector3.UP)
	surface.set_uv(Vector2(0.0, height))
	surface.add_vertex(point)


func _broadleaf_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centers: Array[Vector3] = [
		Vector3(-0.70, 1.87, 0.10), Vector3(0.62, 2.02, -0.30), Vector3(0.46, 1.92, 0.67),
		Vector3(-0.44, 2.27, -0.63), Vector3(0.07, 2.65, 0.07), Vector3(0.37, 2.43, -0.56),
		Vector3(-0.26, 2.28, 0.46)
	]
	for i: int in range(centers.size()):
		var radii := Vector3(
			_rng.randf_range(0.73, 0.96), _rng.randf_range(0.58, 0.75), _rng.randf_range(0.70, 0.94)
		)
		CANOPY_CARDS.add_cluster(surface, centers[i], radii, i * 1.26)
	return _finish_surface(surface)


func _conifer_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier: int in range(5):
		var radius := 0.83 - tier * 0.143
		var height := 1.03 + tier * 0.47
		var center := Vector3(sin(tier * 2.19) * 0.07, height, cos(tier * 2.53) * 0.059)
		CANOPY_CARDS.add_cluster(surface, center, Vector3(radius, 0.5, radius * 0.92), tier * 0.71)
		if tier < 3:
			for branch: int in range(3):
				var azimuth := TAU * branch / 3.0 + tier * 0.76
				var offset := Vector3(cos(azimuth) * radius * 0.58, -0.16, sin(azimuth) * radius * 0.58)
				var tuft := Vector3(radius * 0.62, 0.28, radius * 0.52)
				CANOPY_CARDS.add_cluster(surface, center + offset, tuft, azimuth)
	CANOPY_CARDS.add_cluster(surface, Vector3(0.03, 3.04, 0.0), Vector3(0.21, 0.53, 0.22), 0.2)
	return _finish_surface(surface)


func _tree_trunk_mesh(conifer: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if conifer:
		_branch(surface, Vector3.ZERO, Vector3(0.08, 2.82, 0.03), 0.134, 0.035)
	else:
		_branch(surface, Vector3.ZERO, Vector3(-0.08, 0.93, 0.04), 0.192, 0.127)
		_branch(surface, Vector3(-0.08, 0.93, 0.04), Vector3(0.15, 1.91, 0.05), 0.129, 0.072)
		_branch(surface, Vector3(-0.03, 0.79, 0.04), Vector3(-0.57, 1.73, 0.03), 0.081, 0.036)
		_branch(surface, Vector3(0.07, 1.22, 0.055), Vector3(0.59, 1.83, -0.27), 0.079, 0.028)
	return _finish_surface(surface)


func _branch(surface: SurfaceTool, from: Vector3, to: Vector3, start_radius: float, end_radius: float) -> void:
	var segment := CylinderMesh.new()
	var direction := to - from
	segment.height = direction.length()
	segment.bottom_radius = start_radius
	segment.top_radius = end_radius
	segment.radial_segments = 6
	segment.rings = 0
	var basis := Basis(Quaternion(Vector3.UP, direction.normalized()))
	_stamp(surface, segment, Transform3D(basis, (from + to) * 0.5), Color("#694e3c"))


func _flower_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem := CylinderMesh.new()
	stem.radial_segments = 4
	stem.rings = 0
	stem.top_radius = 0.009
	stem.bottom_radius = 0.015
	stem.height = 1.0
	var colors: Array[Color] = [Color("#e5a8c4"), Color("#f4e7cd"), Color("#f2cf76"), Color("#f4dcd5")]
	var heads: Array[Vector3] = [
		Vector3(-0.19, 0.28, 0.12), Vector3(0.06, 0.38, -0.08),
		Vector3(0.24, 0.22, 0.15), Vector3(-0.14, 0.24, -0.18)
	]
	for i: int in range(heads.size()):
		var head := heads[i]
		_stamp(surface, stem, _placement(head * Vector3(1.0, 0.5, 1.0), Vector3(1.0, head.y, 1.0)), Color("#627845"))
		for petal: int in range(5):
			var angle := TAU * petal / 5.0 + i * 1.7
			var out := Vector3(cos(angle), 0.0, sin(angle))
			var tangent := Vector3(-out.z, 0.0, out.x)
			var center := head + out * 0.012
			var left := center + out * 0.052 - tangent * 0.027
			var right := center + out * 0.052 + tangent * 0.027
			var tip := center + out * 0.109 + Vector3.UP * 0.023
			var color := colors[i].lerp(Color("#fff1bf"), petal * 0.038)
			_petal_triangle(surface, center, left, right, color.darkened(0.08))
			_petal_triangle(surface, left, tip, right, color)
		var gold := CylinderMesh.new()
		gold.radial_segments = 5
		gold.rings = 0
		gold.height = 0.028
		gold.top_radius = 0.028
		gold.bottom_radius = 0.038
		_stamp(surface, gold, Transform3D(Basis.IDENTITY, head), Color("#dca84d"))
	return _finish_surface(surface)


func _petal_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	for point: Vector3 in [a, b, c]:
		surface.set_normal(Vector3.UP)
		surface.set_color(color)
		surface.add_vertex(point)


func _fence_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := BoxMesh.new()
	for x: float in [-0.72, 0.69]:
		_stamp(surface, box, _placement(Vector3(x, 0.315, 0.0), Vector3(0.16, 0.75, 0.17), x * 0.15), Color("#674c35"))
		_stamp(surface, box, _placement(Vector3(x, 0.71, 0.0), Vector3(0.21, 0.092, 0.21), x * 0.15), Color("#937149"))
	var upper_rail := Transform3D(Basis(Vector3.FORWARD, 0.045).scaled_local(Vector3(1.48, 0.13, 0.127)), Vector3(0.0, 0.46, 0.03))
	_stamp(surface, box, upper_rail, Color("#886545"))
	_stamp(surface, box, _placement(Vector3(0.0, 0.215, 0.015), Vector3(1.47, 0.089, 0.118)), Color("#755739"))
	return _finish_surface(surface)


func _lantern_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := BoxMesh.new()
	for tier: Vector3 in [Vector3(0.49, 0.13, 0.49), Vector3(0.24, 0.43, 0.24), Vector3(0.46, 0.105, 0.46)]:
		var center_y := 0.045 if tier.x > 0.47 else (0.29 if tier.x < 0.30 else 0.52)
		_stamp(surface, box, _placement(Vector3(0.0, center_y, 0.0), tier), Color("#78827b"))
	for x: float in [-0.149, 0.149]:
		for z: float in [-0.149, 0.149]:
			_stamp(surface, box, _placement(Vector3(x, 0.694, z), Vector3(0.081, 0.28, 0.081)), Color("#667670"))
	_stamp(surface, box, _placement(Vector3(0.0, 0.573, 0.0), Vector3(0.22, 0.063, 0.22)), Color("#765a44"))
	var cap := CylinderMesh.new()
	cap.top_radius = 0.111
	cap.bottom_radius = 0.365
	cap.height = 0.228
	cap.radial_segments = 4
	cap.rings = 0
	_stamp(surface, cap, _placement(Vector3(0.0, 0.926, 0.0), Vector3.ONE, PI * 0.25), Color("#7a8a6a"))
	_stamp(surface, box, _placement(Vector3(0.0, 1.053, 0.0), Vector3(0.126, 0.13, 0.126), PI * 0.25), Color("#a6a67b"))
	return _finish_surface(surface)


func _wayside_stone_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := CylinderMesh.new()
	base.height = 0.18
	base.top_radius = 0.47
	base.bottom_radius = 0.52
	base.radial_segments = 8
	base.rings = 0
	_stamp(surface, base, _placement(Vector3(0.0, 0.064, 0.0), Vector3(1.0, 1.0, 0.63)), Color("#717e6d"))
	var slab := BoxMesh.new()
	_stamp(surface, slab, _placement(Vector3(0.0, 0.318, 0.0), Vector3(0.62, 0.48, 0.31)), Color("#778378"))
	var cap := CylinderMesh.new()
	cap.height = 0.18
	cap.bottom_radius = 0.468
	cap.top_radius = 0.30
	cap.radial_segments = 4
	cap.rings = 0
	_stamp(surface, cap, _placement(Vector3(0.0, 0.62, 0.0), Vector3(1.0, 1.0, 0.57), PI * 0.25), Color("#78915d"))
	var carving := Transform3D(Basis(Vector3.BACK, PI * 0.25).scaled_local(Vector3(0.135, 0.135, 0.012)), Vector3(0.0, 0.36, 0.157))
	_stamp(surface, slab, carving, Color("#45584b"))
	for x: float in [-0.143, 0.143]:
		_stamp(surface, slab, _placement(Vector3(x, 0.34, 0.157), Vector3(0.028, 0.21, 0.012)), Color("#4e6054"))
	return _finish_surface(surface)


func _stamp(surface: SurfaceTool, source: PrimitiveMesh, transform: Transform3D, color: Color) -> void:
	var arrays := source.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normal_basis := transform.basis.inverse().transposed()
	for index: int in indices:
		surface.set_color(color)
		surface.set_normal((normal_basis * normals[index]).normalized())
		surface.add_vertex(transform * vertices[index])


func _finish_surface(surface: SurfaceTool) -> ArrayMesh:
	surface.index()
	return surface.commit()


func _index_quad(surface: SurfaceTool, a: int, b: int, c: int, d: int) -> void:
	surface.add_index(a)
	surface.add_index(b)
	surface.add_index(c)
	surface.add_index(a)
	surface.add_index(c)
	surface.add_index(d)


func _random_disc(radius: float) -> Vector2:
	return Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * radius


func _placement(origin: Vector3, size: Vector3, yaw: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled_local(size), origin)


func _shader_material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


func _painted_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	material.metallic_specular = 0.19
	return material


func _add_mesh(label: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.material_override = material
	add_child(instance)
	return instance


func _add_batch(
	label: String, mesh: Mesh, material: Material, placements: Array[Transform3D],
	casts_shadow: bool = true
) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = placements.size()
	for index: int in range(placements.size()):
		multimesh.set_instance_transform(index, placements[index])
		multimesh.set_instance_custom_data(index, Color(_rng.randf(), _rng.randf(), 0.0, 0.0))
	var instance := MultiMeshInstance3D.new()
	instance.name = label
	instance.multimesh = multimesh
	instance.material_override = material
	if not casts_shadow:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(instance)
	return instance

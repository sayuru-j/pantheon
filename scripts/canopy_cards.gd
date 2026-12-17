extends RefCounted
## Leaf silhouettes and rounded normals for the two instanced tree crowns.

const BRUSH_RESOLUTION := 128
const CARD_DIRECTIONS: Array[Vector3] = [
	Vector3(0.0, 1.0, 0.12),
	Vector3(0.85, 0.56, 0.14), Vector3(-0.85, 0.61, -0.17),
	Vector3(0.19, 0.57, 0.86), Vector3(-0.11, 0.64, -0.80),
	Vector3(0.68, -0.42, 0.66), Vector3(-0.7, -0.43, 0.68),
	Vector3(-0.69, -0.44, -0.67), Vector3(0.63, -0.34, -0.72)
]
const CARD_CORNERS: Array[Vector2] = [
	Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(1.0, 1.0),
	Vector2(-1.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)
]


static func bristle_texture(needle: bool) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1193 if needle else 67165
	var image := Image.create_empty(BRUSH_RESOLUTION, BRUSH_RESOLUTION, false, Image.FORMAT_RGBA8)
	for i: int in range(155 if needle else 122):
		var radial := Vector2.from_angle(rng.randf() * TAU)
		var center := Vector2.ONE * 64.0 + radial * sqrt(rng.randf()) * 46.5
		var angle := radial.angle() + rng.randf_range(-1.15, 1.15)
		var length := rng.randf_range(9.1, 15.6)
		var width := rng.randf_range(2.3, 4.1) if needle else rng.randf_range(4.2, 7.7)
		_paint_leaf(image, center, angle, Vector2(length, width), rng.randf_range(0.37, 0.94))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _paint_leaf(image: Image, center: Vector2, angle: float, radii: Vector2, paint: float) -> void:
	var axis := Vector2.from_angle(angle)
	var side := axis.orthogonal()
	var extent := ceili(radii.x + 1.0)
	var min_x := maxi(0, int(center.x) - extent)
	var max_x := mini(BRUSH_RESOLUTION - 1, int(center.x) + extent)
	var min_y := maxi(0, int(center.y) - extent)
	var max_y := mini(BRUSH_RESOLUTION - 1, int(center.y) + extent)
	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var offset := Vector2(x + 0.5, y + 0.5) - center
			var along := offset.dot(axis) / radii.x
			var across := offset.dot(side) / radii.y
			var width := maxf(0.0, 1.0 - along * along)
			var edge := width - absf(across + along * 0.14)
			if edge <= 0.0:
				continue
			var alpha := smoothstep(0.0, 0.20, edge)
			var previous := image.get_pixel(x, y)
			var vein := (1.0 - smoothstep(0.025, 0.16, absf(across))) * 0.09
			var tone := paint + vein - absf(across) * 0.07 + along * 0.083
			var coverage := alpha + previous.a * (1.0 - alpha)
			var pigments := Vector2(previous.r, previous.g).lerp(
				Vector2(tone, 0.90 - edge * 0.62), alpha / coverage
			)
			image.set_pixel(x, y, Color(pigments.x, pigments.y, 0.0, coverage))


static func add_cluster(surface: SurfaceTool, center: Vector3, radii: Vector3, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	for face: Vector3 in CARD_DIRECTIONS:
		var direction := turn * face.normalized()
		var across := direction.cross(Vector3.FORWARD).normalized()
		var down := direction.cross(across).normalized()
		for corner: Vector2 in CARD_CORNERS:
			var offset := (direction * 0.48 + (across * corner.x + down * corner.y) * 0.83) * radii
			surface.set_normal((offset / (radii * radii)).normalized())
			surface.set_uv(Vector2.ONE * 0.5 + corner * 0.5)
			surface.add_vertex(center + offset)

extends RefCounted

const BUTTON_PLATE := preload("res://ui/game/button_plate.png")


static func pack_texture(entry: Dictionary, key: String) -> Texture2D:
	var ui: Variant = entry.get("ui")
	if ui is Dictionary:
		var path: Variant = ui.get(key)
		if path is String and path.begins_with("res://") and ResourceLoader.exists(path, "Texture2D"):
			return load(path) as Texture2D
	return null


static func image(dimensions: Vector2, texture: Texture2D = null) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.custom_minimum_size = dimensions
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func frame(texture: Texture2D, border: Vector2, padding: Vector2) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = texture
	for side: Side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		var horizontal := side == SIDE_LEFT or side == SIDE_RIGHT
		style.set_texture_margin(side, border.x if horizontal else border.y)
		style.set_content_margin(side, padding.x if horizontal else padding.y)
	return style


static func button_skin(button: Button, active: bool = false) -> void:
	var normal := frame(BUTTON_PLATE, Vector2(18, 13), Vector2(16, 6))
	normal.modulate_color = Color.WHITE if active else Color(0.71, 0.67, 0.61)
	var hover := normal.duplicate() as StyleBoxTexture
	hover.modulate_color = Color(1.10, 1.03, 0.86)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)

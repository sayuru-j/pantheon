extends RefCounted


static func is_touch_device() -> bool:
	return OS.has_feature("mobile") or "--touch-ui" in OS.get_cmdline_user_args()


static func fit_safe_area(control: Control) -> void:
	if not OS.has_feature("mobile"):
		return
	var viewport := control.get_viewport()
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if not safe.has_area():
		return
	var bounds := viewport.get_visible_rect()
	var safe_local := bounds.intersection(viewport.get_screen_transform().affine_inverse() * safe)
	if not safe_local.has_area():
		return
	control.offset_left = safe_local.position.x - bounds.position.x
	control.offset_top = safe_local.position.y - bounds.position.y
	control.offset_right = safe_local.end.x - bounds.end.x
	control.offset_bottom = safe_local.end.y - bounds.end.y

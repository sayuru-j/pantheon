extends Control
## Dark-stone main menu: mode select, data-driven god matchup, start battle.

const MODE_VS_CPU: String = "vs_cpu"
const MODE_LOCAL_2P: String = "local_2p"
const MODE_CPU_VS_CPU: String = "cpu_vs_cpu"
const BATTLE_SCENE: String = "res://scenes/battle_arena.tscn"

const COLOR_BG_TOP: Color = Color(0.09, 0.08, 0.07, 1.0)
const COLOR_BG_BOTTOM: Color = Color(0.05, 0.045, 0.04, 1.0)
const COLOR_STONE: Color = Color(0.16, 0.14, 0.12, 0.92)
const COLOR_STONE_EDGE: Color = Color(0.32, 0.28, 0.22, 1.0)
const COLOR_GOLD: Color = Color(0.86, 0.72, 0.38, 1.0)
const COLOR_GOLD_DIM: Color = Color(0.55, 0.46, 0.28, 1.0)
const COLOR_TEXT: Color = Color(0.93, 0.9, 0.84, 1.0)
const COLOR_MUTED: Color = Color(0.68, 0.64, 0.56, 1.0)
const COLOR_BTN: Color = Color(0.2, 0.17, 0.14, 1.0)
const COLOR_BTN_ACTIVE: Color = Color(0.34, 0.26, 0.14, 1.0)
const COLOR_BTN_HOVER: Color = Color(0.28, 0.23, 0.17, 1.0)

var _gods: Array[Dictionary] = []
var _left_index: int = 0
var _right_index: int = 1
var _mode: String = MODE_VS_CPU

var _mode_buttons: Dictionary = {}
var _left_name_label: Label
var _left_pack_label: Label
var _left_tagline_label: Label
var _left_accent: ColorRect
var _right_name_label: Label
var _right_pack_label: Label
var _right_tagline_label: Label
var _right_accent: ColorRect
var _left_role_label: Label
var _right_role_label: Label
var _quit_button: Button


func _ready() -> void:
	_gods = DataLoader.get_all_gods()
	_mode = MatchConfig.mode
	_left_index = _find_god_index(MatchConfig.left_god_id, 0)
	_right_index = _find_god_index(MatchConfig.right_god_id, mini(1, maxi(_gods.size() - 1, 0)))
	_build_ui()
	_refresh_mode_buttons()
	_refresh_god_cards()
	_refresh_role_labels()


func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = COLOR_BG_TOP
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var gradient := ColorRect.new()
	gradient.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gradient.color = Color(COLOR_BG_BOTTOM.r, COLOR_BG_BOTTOM.g, COLOR_BG_BOTTOM.b, 0.55)
	gradient.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gradient)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = COLOR_STONE
	panel_style.border_color = COLOR_STONE_EDGE
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(6)
	panel_style.content_margin_left = 36
	panel_style.content_margin_right = 36
	panel_style.content_margin_top = 28
	panel_style.content_margin_bottom = 28
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 22)
	panel.add_child(root)

	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	root.add_child(header)

	var title := Label.new()
	title.text = "PANTHEON: THE LANE BATTLE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", COLOR_GOLD)
	header.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "by SudoWorks"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", COLOR_MUTED)
	header.add_child(subtitle)

	var mode_section := VBoxContainer.new()
	mode_section.add_theme_constant_override("separation", 8)
	root.add_child(mode_section)

	var mode_header := Label.new()
	mode_header.text = "MATCH MODE"
	mode_header.add_theme_font_size_override("font_size", 12)
	mode_header.add_theme_color_override("font_color", COLOR_GOLD_DIM)
	mode_section.add_child(mode_header)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_section.add_child(mode_row)

	_mode_buttons[MODE_VS_CPU] = _make_mode_button("1P vs Adaptive CPU", MODE_VS_CPU)
	_mode_buttons[MODE_LOCAL_2P] = _make_mode_button("2P Local (WASD vs Arrows)", MODE_LOCAL_2P)
	_mode_buttons[MODE_CPU_VS_CPU] = _make_mode_button("CPU vs CPU (Sim Mode)", MODE_CPU_VS_CPU)
	for key: String in [MODE_VS_CPU, MODE_LOCAL_2P, MODE_CPU_VS_CPU]:
		mode_row.add_child(_mode_buttons[key])

	var matchup_section := VBoxContainer.new()
	matchup_section.add_theme_constant_override("separation", 8)
	root.add_child(matchup_section)

	var matchup_header := Label.new()
	matchup_header.text = "GOD MATCHUP"
	matchup_header.add_theme_font_size_override("font_size", 12)
	matchup_header.add_theme_color_override("font_color", COLOR_GOLD_DIM)
	matchup_section.add_child(matchup_header)

	var matchup_row := HBoxContainer.new()
	matchup_row.add_theme_constant_override("separation", 16)
	matchup_row.alignment = BoxContainer.ALIGNMENT_CENTER
	matchup_section.add_child(matchup_row)

	var left_card: Dictionary = _make_god_card(true)
	matchup_row.add_child(left_card["root"])
	_left_role_label = left_card["role"]
	_left_name_label = left_card["name"]
	_left_pack_label = left_card["pack"]
	_left_tagline_label = left_card["tagline"]
	_left_accent = left_card["accent"]

	var vs_label := Label.new()
	vs_label.text = "VS"
	vs_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vs_label.add_theme_font_size_override("font_size", 22)
	vs_label.add_theme_color_override("font_color", COLOR_GOLD)
	matchup_row.add_child(vs_label)

	var right_card: Dictionary = _make_god_card(false)
	matchup_row.add_child(right_card["root"])
	_right_role_label = right_card["role"]
	_right_name_label = right_card["name"]
	_right_pack_label = right_card["pack"]
	_right_tagline_label = right_card["tagline"]
	_right_accent = right_card["accent"]

	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	root.add_child(actions)

	var start_btn := _make_action_button("Start Battle", true)
	start_btn.pressed.connect(_on_start_pressed)
	actions.add_child(start_btn)

	_quit_button = _make_action_button("Quit", false)
	_quit_button.pressed.connect(_on_quit_pressed)
	_quit_button.visible = not OS.has_feature("web")
	actions.add_child(_quit_button)


func _make_mode_button(label: String, mode_id: String) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = Vector2(210, 40)
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(func() -> void:
		_mode = mode_id
		_refresh_mode_buttons()
		_refresh_role_labels()
	)
	_style_toggle_button(btn, false)
	return btn


func _make_god_card(is_left: bool) -> Dictionary:
	var root := PanelContainer.new()
	root.custom_minimum_size = Vector2(280, 168)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.1, 0.09, 1.0)
	style.border_color = COLOR_STONE_EDGE
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	root.add_theme_stylebox_override("panel", style)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	root.add_child(col)

	var role := Label.new()
	role.add_theme_font_size_override("font_size", 11)
	role.add_theme_color_override("font_color", COLOR_MUTED)
	col.add_child(role)

	var accent := ColorRect.new()
	accent.custom_minimum_size = Vector2(0, 4)
	accent.color = COLOR_GOLD
	col.add_child(accent)

	var name_label := Label.new()
	name_label.add_theme_font_size_override("font_size", 22)
	name_label.add_theme_color_override("font_color", COLOR_TEXT)
	col.add_child(name_label)

	var pack := Label.new()
	pack.add_theme_font_size_override("font_size", 11)
	pack.add_theme_color_override("font_color", COLOR_GOLD_DIM)
	col.add_child(pack)

	var tagline := Label.new()
	tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tagline.add_theme_font_size_override("font_size", 12)
	tagline.add_theme_color_override("font_color", COLOR_MUTED)
	tagline.custom_minimum_size = Vector2(0, 36)
	col.add_child(tagline)

	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 8)
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(nav)

	var prev_btn := _make_small_button("◀ Prev")
	var next_btn := _make_small_button("Next ▶")
	prev_btn.pressed.connect(func() -> void: _cycle_god(is_left, -1))
	next_btn.pressed.connect(func() -> void: _cycle_god(is_left, 1))
	nav.add_child(prev_btn)
	nav.add_child(next_btn)

	return {
		"root": root,
		"role": role,
		"accent": accent,
		"name": name_label,
		"pack": pack,
		"tagline": tagline,
	}


func _make_small_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(96, 28)
	_style_toggle_button(btn, false)
	return btn


func _make_action_button(text: String, primary: bool) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(0, 44 if primary else 36)
	var normal := StyleBoxFlat.new()
	normal.bg_color = COLOR_BTN_ACTIVE if primary else COLOR_BTN
	normal.border_color = COLOR_GOLD if primary else COLOR_STONE_EDGE
	normal.set_border_width_all(2 if primary else 1)
	normal.set_corner_radius_all(4)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = COLOR_BTN_HOVER
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_color_override("font_color", COLOR_GOLD if primary else COLOR_TEXT)
	btn.add_theme_font_size_override("font_size", 18 if primary else 14)
	return btn


func _style_toggle_button(btn: Button, active: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = COLOR_BTN_ACTIVE if active else COLOR_BTN
	normal.border_color = COLOR_GOLD if active else COLOR_STONE_EDGE
	normal.set_border_width_all(2 if active else 1)
	normal.set_corner_radius_all(4)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = COLOR_BTN_HOVER
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_color_override("font_color", COLOR_GOLD if active else COLOR_TEXT)


func _find_god_index(god_id: String, fallback: int) -> int:
	for i: int in range(_gods.size()):
		if String(_gods[i].get("god_id", "")) == god_id:
			return i
	return fallback


func _cycle_god(is_left: bool, direction: int) -> void:
	if _gods.is_empty():
		return
	if is_left:
		_left_index = posmod(_left_index + direction, _gods.size())
	else:
		_right_index = posmod(_right_index + direction, _gods.size())
	_refresh_god_cards()


func _refresh_mode_buttons() -> void:
	for mode_id: String in _mode_buttons.keys():
		_style_toggle_button(_mode_buttons[mode_id] as Button, mode_id == _mode)


func _refresh_role_labels() -> void:
	match _mode:
		MODE_LOCAL_2P:
			_left_role_label.text = "P1 / Left"
			_right_role_label.text = "P2 / Right"
		MODE_CPU_VS_CPU:
			_left_role_label.text = "Left CPU"
			_right_role_label.text = "Right CPU"
		_:
			_left_role_label.text = "P1 / Left"
			_right_role_label.text = "Right CPU"


func _refresh_god_cards() -> void:
	_apply_god_to_card(
		_god_at(_left_index),
		_left_name_label,
		_left_pack_label,
		_left_tagline_label,
		_left_accent
	)
	_apply_god_to_card(
		_god_at(_right_index),
		_right_name_label,
		_right_pack_label,
		_right_tagline_label,
		_right_accent
	)


func _god_at(index: int) -> Dictionary:
	if _gods.is_empty() or index < 0 or index >= _gods.size():
		return {}
	return _gods[index]


func _apply_god_to_card(
	god: Dictionary,
	name_label: Label,
	pack_label: Label,
	tagline_label: Label,
	accent: ColorRect
) -> void:
	if god.is_empty():
		name_label.text = "—"
		pack_label.text = "No gods found"
		tagline_label.text = "Add a gods.json under data/packs."
		accent.color = COLOR_GOLD_DIM
		return
	name_label.text = String(god.get("display_name", god.get("god_id", "?")))
	pack_label.text = String(god.get("mythology_pack_id", "unknown")).replace("_", " ").capitalize()
	tagline_label.text = String(god.get("tagline", ""))
	accent.color = Color.html(String(god.get("accent_color", "#c9a84a")))


func _on_start_pressed() -> void:
	var left_god: Dictionary = _god_at(_left_index)
	var right_god: Dictionary = _god_at(_right_index)
	MatchConfig.mode = _mode
	MatchConfig.left_god_id = String(left_god.get("god_id", MatchConfig.left_god_id))
	MatchConfig.right_god_id = String(right_god.get("god_id", MatchConfig.right_god_id))
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(BATTLE_SCENE)


func _on_quit_pressed() -> void:
	get_tree().quit()

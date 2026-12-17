extends Control
class_name MatchHud

const ART := preload("res://scripts/ui_art.gd")
const TOUCH := preload("res://scripts/touch_layout.gd")
const TOUCH_CONTROLS := preload("res://scripts/touch_match_controls.gd")
const HUD_BANNER := preload("res://ui/game/hud_banner.png")
const MANA_ICON := preload("res://ui/game/icon_mana.png")
const ARMOUR_ICONS := {
	"light": preload("res://ui/game/icon_armour_light.png"),
	"armoured": preload("res://ui/game/icon_armour_armoured.png"),
	"spell-resistant": preload("res://ui/game/icon_armour_spell_res.png")
}
## Polished in-match HUD: header, command panels, collapsible controls.

signal p1_unit_selected(index: int)
signal p2_unit_selected(index: int)
signal touch_action_requested(action: StringName)
signal touch_speed_selected(speed: float)

const COLOR_PANEL_SOLID: Color = Color(0.071, 0.078, 0.102, 0.85) ## #12141ad9
const COLOR_GOLD: Color = Color(0.788, 0.659, 0.298, 1.0) ## #c9a84c
const COLOR_TEXT: Color = Color(0.93, 0.91, 0.86, 1.0)
const COLOR_MUTED: Color = Color(0.62, 0.6, 0.55, 1.0)
const COLOR_MANA: Color = Color(0.45, 0.82, 0.98, 1.0)
const COLOR_SLOT: Color = Color(0.12, 0.13, 0.16, 0.95)
const COLOR_SLOT_SEL: Color = Color(0.149, 0.173, 0.227, 1.0) ## #262c3a
const COLOR_HP_LEFT: Color = Color(0.78, 0.22, 0.2, 1.0)
const COLOR_HP_RIGHT: Color = Color(0.55, 0.82, 0.78, 1.0)
const COLOR_ARMOUR_LIGHT: Color = Color(0.85, 0.65, 0.28, 1.0)
const COLOR_ARMOUR_ARMOURED: Color = Color(0.45, 0.62, 0.78, 1.0)
const COLOR_ARMOUR_SPELL: Color = Color(0.62, 0.45, 0.82, 1.0)

var _controls_expanded: bool = false

var _header: PanelContainer
var _left_god_label: Label
var _right_god_label: Label
var _left_emblem: TextureRect
var _right_emblem: TextureRect
var _left_hp_bar: ProgressBar
var _right_hp_bar: ProgressBar
var _left_hp_label: Label
var _right_hp_label: Label
var _wave_label: Label
var _wave_timer_label: Label
var _wave_progress: ProgressBar
var _speed_pill: Label
var _mode_pill: Label

var _p1_panel: PanelContainer
var _p2_panel: PanelContainer
var _p1_title: Label
var _p2_title: Label
var _p1_mana_badge: Label
var _p2_mana_badge: Label
var _p1_mana_meta: Label
var _p2_mana_meta: Label
var _p1_slots: VBoxContainer
var _p2_slots: VBoxContainer
var _p1_slot_rows: Array[Dictionary] = []
var _p2_slot_rows: Array[Dictionary] = []
var _touch_mode := false
var _touch_controls: TOUCH_CONTROLS

var _controls_toggle: Button
var _controls_card: PanelContainer
var _controls_body: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_touch_mode = TOUCH.is_touch_device()
	if _touch_mode:
		get_viewport().size_changed.connect(_fit_touch_hud)
		_fit_touch_hud()
	_build_ui()


func _fit_touch_hud() -> void:
	TOUCH.fit_safe_area(self)


func toggle_controls() -> void:
	if _touch_mode:
		_touch_controls.toggle()
		return
	_controls_expanded = not _controls_expanded
	_controls_card.visible = _controls_expanded
	_controls_toggle.text = "[H] Hide Controls" if _controls_expanded else "[H] Controls"


func set_controls_body(text: String) -> void:
	if _controls_body:
		_controls_body.text = text


func apply_faction_art(left_god: Dictionary, right_god: Dictionary) -> void:
	_apply_side_art(left_god, _left_emblem, _p1_panel, Color("#c9382b"))
	_apply_side_art(right_god, _right_emblem, _p2_panel, Color("#e0c26b"))


func _apply_side_art(god: Dictionary, emblem: TextureRect, panel: PanelContainer, fallback: Color) -> void:
	emblem.texture = ART.pack_texture(god, "emblem")
	emblem.visible = emblem.texture != null
	var artwork := ART.pack_texture(god, "hud_panel")
	var style: StyleBox
	if artwork != null:
		style = ART.frame(artwork, Vector2(18, 18), Vector2(16, 14))
	else:
		style = _style_command_panel(COLOR_PANEL_SOLID, Color.from_string(str(god.get("accent_color", "")), fallback))
	panel.add_theme_stylebox_override("panel", style)


func refresh(state: Dictionary) -> void:
	if _left_god_label == null:
		return

	_left_god_label.text = String(state.get("left_god_name", "Left"))
	_right_god_label.text = String(state.get("right_god_name", "Right"))

	var left_hp: int = int(state.get("left_hp", 0))
	var left_max: int = maxi(int(state.get("left_max_hp", 1)), 1)
	var right_hp: int = int(state.get("right_hp", 0))
	var right_max: int = maxi(int(state.get("right_max_hp", 1)), 1)
	_left_hp_bar.max_value = left_max
	_left_hp_bar.value = left_hp
	_left_hp_label.text = "%d / %d" % [left_hp, left_max]
	_right_hp_bar.max_value = right_max
	_right_hp_bar.value = right_hp
	_right_hp_label.text = "%d / %d" % [right_hp, right_max]

	var wave: int = int(state.get("wave_number", 1))
	var timer: float = float(state.get("wave_timer", 0.0))
	var interval: float = maxf(float(state.get("wave_interval", 29.0)), 0.001)
	_wave_label.text = "WAVE %d" % wave
	_wave_timer_label.text = "%.1fs" % timer
	# Fill as countdown depletes.
	_wave_progress.max_value = 1.0
	_wave_progress.value = clampf(1.0 - (timer / interval), 0.0, 1.0)

	_speed_pill.text = "%sx" % String(state.get("speed_text", "1"))
	_mode_pill.text = String(state.get("mode_text", ""))

	_refresh_command_panel(
		true,
		String(state.get("left_god_name", "")),
		String(state.get("left_control", "W/S")),
		int(state.get("p1_mana", 0)),
		int(state.get("income", 0)),
		int(state.get("p1_preview", 0)),
		state.get("left_roster", []) as Array,
		int(state.get("p1_selected", 0)),
		int(state.get("p1_budget", 0)),
		bool(state.get("p1_clickable", true))
	)
	_refresh_command_panel(
		false,
		String(state.get("right_god_name", "")),
		String(state.get("right_control", "CPU")),
		int(state.get("p2_mana", 0)),
		int(state.get("income", 0)),
		int(state.get("p2_preview", 0)),
		state.get("right_roster", []) as Array,
		int(state.get("p2_selected", 0)),
		int(state.get("p2_budget", 0)),
		_touch_mode and bool(state.get("p2_clickable", false))
	)

	set_controls_body(String(state.get("controls_text", "")))
	if _touch_mode:
		_touch_controls.refresh(state)


func _build_ui() -> void:
	_build_header()
	_build_command_panel(true)
	_build_command_panel(false)
	if _touch_mode:
		_touch_controls = TOUCH_CONTROLS.new()
		_touch_controls.action_requested.connect(touch_action_requested.emit)
		_touch_controls.speed_selected.connect(touch_speed_selected.emit)
		add_child(_touch_controls)
	else:
		_build_controls()


func _build_header() -> void:
	var wrap := VBoxContainer.new()
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.set_anchors_preset(Control.PRESET_CENTER_TOP)
	wrap.anchor_left = 0.5
	wrap.anchor_right = 0.5
	wrap.offset_left = -420.0
	wrap.offset_right = 420.0
	wrap.offset_top = 10.0
	wrap.offset_bottom = 110.0
	wrap.add_theme_constant_override("separation", 6)
	add_child(wrap)

	_header = PanelContainer.new()
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.add_theme_stylebox_override("panel", ART.frame(HUD_BANNER, Vector2(48, 20), Vector2(48, 16)))
	wrap.add_child(_header)

	var readout := PanelContainer.new()
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	readout.add_theme_stylebox_override(
		"panel",
		_style_panel(Color(0.085, 0.065, 0.050, 0.83), Color(0.48, 0.34, 0.20, 0.72), 1, 5, 8, 4)
	)
	_header.add_child(readout)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	readout.add_child(row)

	var left_col := _make_header_side(true)
	row.add_child(left_col["root"])
	_left_god_label = left_col["name"]
	_left_emblem = left_col["emblem"]
	_left_hp_bar = left_col["bar"]
	_left_hp_label = left_col["hp"]

	var center := VBoxContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 2)
	row.add_child(center)

	_wave_label = Label.new()
	_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_label.add_theme_font_size_override("font_size", 18)
	_wave_label.add_theme_color_override("font_color", COLOR_GOLD)
	_wave_label.text = "WAVE 1"
	center.add_child(_wave_label)

	_wave_timer_label = Label.new()
	_wave_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_timer_label.add_theme_font_size_override("font_size", 13)
	_wave_timer_label.add_theme_color_override("font_color", COLOR_TEXT)
	_wave_timer_label.text = "29.0s"
	center.add_child(_wave_timer_label)

	_wave_progress = ProgressBar.new()
	_wave_progress.custom_minimum_size = Vector2(0, 6)
	_wave_progress.show_percentage = false
	_wave_progress.max_value = 1.0
	_wave_progress.value = 0.0
	_wave_progress.add_theme_stylebox_override("background", _style_bar_bg())
	_wave_progress.add_theme_stylebox_override("fill", _style_bar_fill(COLOR_GOLD))
	center.add_child(_wave_progress)

	var right_col := _make_header_side(false)
	row.add_child(right_col["root"])
	_right_god_label = right_col["name"]
	_right_emblem = right_col["emblem"]
	_right_hp_bar = right_col["bar"]
	_right_hp_label = right_col["hp"]

	var pills := HBoxContainer.new()
	pills.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pills.alignment = BoxContainer.ALIGNMENT_CENTER
	pills.add_theme_constant_override("separation", 8)
	wrap.add_child(pills)

	_speed_pill = _make_pill("1x")
	_mode_pill = _make_pill("P2: Adaptive CPU [Tab]")
	pills.add_child(_speed_pill.get_meta("shell"))
	pills.add_child(_mode_pill.get_meta("shell"))


func _make_header_side(is_left: bool) -> Dictionary:
	var root := VBoxContainer.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 3)
	root.custom_minimum_size = Vector2(220, 0)

	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", 6)
	root.add_child(heading)
	var emblem := ART.image(Vector2(21, 21))
	emblem.hide()
	if is_left:
		heading.add_child(emblem)
	var name_label := Label.new()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if is_left else HORIZONTAL_ALIGNMENT_RIGHT
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", 14)
	name_label.add_theme_color_override("font_color", COLOR_TEXT)
	heading.add_child(name_label)
	if not is_left:
		heading.add_child(emblem)

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 10)
	bar.show_percentage = false
	bar.max_value = 100
	bar.value = 100
	bar.add_theme_stylebox_override("background", _style_bar_bg())
	bar.add_theme_stylebox_override("fill", _style_bar_fill(COLOR_HP_LEFT if is_left else COLOR_HP_RIGHT))
	root.add_child(bar)

	var hp := Label.new()
	hp.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if is_left else HORIZONTAL_ALIGNMENT_RIGHT
	hp.add_theme_font_size_override("font_size", 11)
	hp.add_theme_color_override("font_color", COLOR_MUTED)
	root.add_child(hp)

	return {"root": root, "name": name_label, "bar": bar, "hp": hp, "emblem": emblem}


func _make_pill(text: String) -> Label:
	var shell := PanelContainer.new()
	shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shell.add_theme_stylebox_override(
		"panel",
		_style_panel(Color(0.07, 0.08, 0.1, 0.75), Color(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, 0.35), 1, 8, 10, 3)
	)
	var pill := Label.new()
	pill.text = text
	pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pill.add_theme_font_size_override("font_size", 11)
	pill.add_theme_color_override("font_color", COLOR_MUTED)
	shell.add_child(pill)
	# Return label; parent wraps it. Caller adds shell via meta.
	pill.set_meta("shell", shell)
	return pill


func _build_command_panel(is_p1: bool) -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP if is_p1 or _touch_mode else Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = Vector2(320, 0)
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT if is_p1 else Control.PRESET_BOTTOM_RIGHT)
	if is_p1:
		panel.anchor_left = 0.0
		panel.anchor_right = 0.0
		panel.anchor_top = 1.0
		panel.anchor_bottom = 1.0
		panel.offset_left = 16.0
		panel.offset_right = 336.0
		panel.offset_top = -351.0 if _touch_mode else -292.0
		panel.offset_bottom = -16.0
	else:
		panel.anchor_left = 1.0
		panel.anchor_right = 1.0
		panel.anchor_top = 1.0
		panel.anchor_bottom = 1.0
		panel.offset_left = -336.0
		panel.offset_right = -16.0
		panel.offset_top = -351.0 if _touch_mode else -292.0
		panel.offset_bottom = -16.0
	add_child(panel)

	var accent := COLOR_GOLD
	panel.add_theme_stylebox_override(
		"panel",
		_style_command_panel(COLOR_PANEL_SOLID, accent)
	)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	col.add_child(header)

	var title := Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", COLOR_TEXT)
	header.add_child(title)

	var mana_col := VBoxContainer.new()
	mana_col.add_theme_constant_override("separation", 0)
	header.add_child(mana_col)

	var mana_row := HBoxContainer.new()
	mana_row.alignment = BoxContainer.ALIGNMENT_END
	mana_row.add_theme_constant_override("separation", 4)
	mana_col.add_child(mana_row)
	mana_row.add_child(ART.image(Vector2(16, 16), MANA_ICON))
	var mana_badge := Label.new()
	mana_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mana_badge.add_theme_font_size_override("font_size", 13)
	mana_badge.add_theme_color_override("font_color", COLOR_MANA)
	mana_row.add_child(mana_badge)

	var mana_meta := Label.new()
	mana_meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mana_meta.add_theme_font_size_override("font_size", 10)
	mana_meta.add_theme_color_override("font_color", COLOR_MUTED)
	mana_col.add_child(mana_meta)

	var slots := VBoxContainer.new()
	slots.add_theme_constant_override("separation", 4)
	col.add_child(slots)

	if is_p1:
		_p1_panel = panel
		_p1_title = title
		_p1_mana_badge = mana_badge
		_p1_mana_meta = mana_meta
		_p1_slots = slots
	else:
		_p2_panel = panel
		_p2_title = title
		_p2_mana_badge = mana_badge
		_p2_mana_meta = mana_meta
		_p2_slots = slots


func _build_controls() -> void:
	_controls_toggle = Button.new()
	_controls_toggle.text = "[H] Controls"
	_controls_toggle.focus_mode = Control.FOCUS_NONE
	_controls_toggle.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_controls_toggle.offset_left = 16.0
	_controls_toggle.offset_top = 12.0
	_controls_toggle.offset_right = 130.0
	_controls_toggle.offset_bottom = 36.0
	_style_toggle_button(_controls_toggle)
	_controls_toggle.pressed.connect(toggle_controls)
	add_child(_controls_toggle)

	_controls_card = PanelContainer.new()
	_controls_card.visible = false
	_controls_card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_controls_card.offset_left = 16.0
	_controls_card.offset_top = 42.0
	_controls_card.offset_right = 340.0
	_controls_card.offset_bottom = 220.0
	_controls_card.add_theme_stylebox_override(
		"panel",
		_style_panel(COLOR_PANEL_SOLID, COLOR_GOLD, 1, 10, 14, 12)
	)
	_controls_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_controls_card)

	_controls_body = Label.new()
	_controls_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_controls_body.add_theme_font_size_override("font_size", 12)
	_controls_body.add_theme_color_override("font_color", COLOR_TEXT)
	_controls_card.add_child(_controls_body)


func _refresh_command_panel(
	is_p1: bool,
	god_name: String,
	control: String,
	mana: int,
	income: int,
	preview: int,
	roster: Array,
	selected: int,
	budget: int,
	clickable: bool
) -> void:
	var title: Label = _p1_title if is_p1 else _p2_title
	var mana_badge: Label = _p1_mana_badge if is_p1 else _p2_mana_badge
	var mana_meta: Label = _p1_mana_meta if is_p1 else _p2_mana_meta
	var slots: VBoxContainer = _p1_slots if is_p1 else _p2_slots
	var rows: Array[Dictionary] = _p1_slot_rows if is_p1 else _p2_slot_rows

	title.text = "%s  ·  %s" % [god_name, control]
	mana_badge.text = "Mana: %d" % mana
	mana_meta.text = "+%d/wave   Next: ×%d" % [income, preview]

	while rows.size() < roster.size():
		var idx: int = rows.size()
		var row: Dictionary = _make_unit_slot_row(is_p1, idx)
		slots.add_child(row["root"])
		rows.append(row)

	for i: int in range(rows.size()):
		var row: Dictionary = rows[i]
		var root: Control = row["root"]
		if i >= roster.size():
			root.visible = false
			continue
		root.visible = true
		var data: Variant = roster[i]
		if typeof(data) != TYPE_DICTIONARY:
			continue
		row["selectable"] = clickable
		_paint_unit_slot(row, data as Dictionary, i == selected, budget)

	if is_p1:
		_p1_slot_rows = rows
	else:
		_p2_slot_rows = rows


func _on_p1_slot_pressed(index: int) -> void:
	p1_unit_selected.emit(index)


func _make_unit_slot_row(is_p1: bool, index: int) -> Dictionary:
	var root := PanelContainer.new()
	root.custom_minimum_size = Vector2(0, 46 if _touch_mode else 34)
	root.mouse_filter = Control.MOUSE_FILTER_STOP if is_p1 or _touch_mode else Control.MOUSE_FILTER_IGNORE

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(row)

	var tier := Label.new()
	tier.custom_minimum_size = Vector2(19, 0)
	tier.add_theme_font_size_override("font_size", 11)
	tier.add_theme_color_override("font_color", COLOR_GOLD)
	row.add_child(tier)

	var portrait := ART.image(Vector2(25, 25))
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.hide()
	row.add_child(portrait)

	var name_label := Label.new()
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", 13 if _touch_mode else 12)
	name_label.add_theme_color_override("font_color", COLOR_TEXT)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(name_label)

	var armour_icon := ART.image(Vector2(15, 15))
	armour_icon.hide()
	row.add_child(armour_icon)
	var armour_badge := Label.new()
	armour_badge.add_theme_font_size_override("font_size", 10)
	row.add_child(armour_badge)

	var special_dot := Panel.new()
	special_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	special_dot.custom_minimum_size = Vector2(5, 5)
	special_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	special_dot.add_theme_stylebox_override("panel", _style_panel(COLOR_GOLD, COLOR_GOLD, 0, 3, 0, 0))
	special_dot.visible = false
	row.add_child(special_dot)

	var cost_label := Label.new()
	cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cost_label.custom_minimum_size = Vector2(27, 0)
	cost_label.add_theme_font_size_override("font_size", 12)
	cost_label.add_theme_color_override("font_color", COLOR_MANA)
	row.add_child(cost_label)

	var slot := {
		"root": root,
		"tier": tier,
		"portrait": portrait,
		"name": name_label,
		"armour": armour_badge,
		"armour_icon": armour_icon,
		"special": special_dot,
		"cost": cost_label,
		"selectable": false
	}
	if is_p1 or _touch_mode:
		root.gui_input.connect(func(event: InputEvent) -> void:
			var mouse_click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
			var finger_tap: bool = event is InputEventScreenTouch and event.pressed and not event.canceled
			if _touch_mode and mouse_click and event.device == InputEvent.DEVICE_ID_EMULATION:
				return
			if (mouse_click or finger_tap) and slot["selectable"]:
				if is_p1:
					_on_p1_slot_pressed(index)
				else:
					p2_unit_selected.emit(index)
				root.accept_event()
		)
	return slot


func _paint_unit_slot(
	row: Dictionary,
	data: Dictionary,
	selected: bool,
	budget: int
) -> void:
	var root: PanelContainer = row["root"]
	var cost: int = int(data.get("cost", 0))
	var affordable: bool = cost <= budget
	var armour: String = String(data.get("armour_type", "light"))
	var special_raw: Variant = data.get("special_ability", null)
	var has_special: bool = special_raw != null and str(special_raw) != ""

	var unit_id := str(data.get("unit_id", ""))
	if row.get("portrait_unit") != unit_id:
		var portrait: TextureRect = row["portrait"]
		portrait.texture = ART.pack_texture(data, "portrait")
		portrait.visible = portrait.texture != null
		row["portrait_unit"] = unit_id
	var armour_icon: TextureRect = row["armour_icon"]
	armour_icon.texture = ARMOUR_ICONS.get(armour)
	armour_icon.visible = armour_icon.texture != null

	(row["tier"] as Label).text = "T%d" % int(data.get("tier", 0))
	var unit_name := String(data.get("display_name", data.get("unit_id", "?")))
	(row["name"] as Label).text = unit_name
	root.tooltip_text = unit_name
	(row["cost"] as Label).text = str(cost)
	(row["special"] as Control).visible = has_special

	var armour_label: Label = row["armour"]
	armour_label.text = _armour_short(armour)
	armour_label.add_theme_color_override("font_color", _armour_color(armour))

	var fill: Color = COLOR_SLOT_SEL if selected else COLOR_SLOT
	var border: Color = COLOR_GOLD if selected else Color(0.28, 0.3, 0.34, 1.0)
	var border_w: int = 2 if selected else 1
	root.add_theme_stylebox_override("panel", _style_panel(fill, border, border_w, 6, 8, 4))
	root.modulate = Color(1, 1, 1, 1) if affordable else Color(1, 1, 1, 0.5)

	var name_color: Color = COLOR_GOLD if selected else COLOR_TEXT
	(row["name"] as Label).add_theme_color_override("font_color", name_color)


func _armour_short(armour: String) -> String:
	match armour:
		"armoured":
			return "Armoured"
		"spell-resistant":
			return "Spell-Res"
		_:
			return "Light"


func _armour_color(armour: String) -> Color:
	match armour:
		"armoured":
			return COLOR_ARMOUR_ARMOURED
		"spell-resistant":
			return COLOR_ARMOUR_SPELL
		_:
			return COLOR_ARMOUR_LIGHT


func _style_panel(
	bg: Color,
	border: Color,
	border_w: int,
	radius: int,
	pad_h: int,
	pad_v: int
) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	return s


func _style_command_panel(bg: Color, accent: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = accent
	s.border_width_left = 3
	s.border_width_top = 3
	s.border_width_right = 1
	s.border_width_bottom = 1
	s.set_corner_radius_all(10)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s


func _style_bar_bg() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.08, 0.09, 0.11, 0.9)
	s.set_corner_radius_all(4)
	return s


func _style_bar_fill(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(4)
	return s


func _style_toggle_button(btn: Button) -> void:
	var normal := _style_panel(COLOR_PANEL_SOLID, Color(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, 0.55), 1, 8, 10, 4)
	var hover := _style_panel(COLOR_SLOT_SEL, COLOR_GOLD, 1, 8, 10, 4)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_color_override("font_color", COLOR_MUTED)
	btn.add_theme_color_override("font_hover_color", COLOR_GOLD)
	btn.add_theme_font_size_override("font_size", 11)

extends CanvasLayer
class_name GameUI

## Native Control/CanvasLayer UI for Surfers Kaka's Edition V2 (1080x2400 Portrait).
## Manages:
##   - user://save.cfg persistence (selected character, best score, best distance)
##   - 3D Start Menu with 5-friend selector (Kito, Carlos, Miguel, Joaquin, Cartes)
##   - In-game HUD with score/meters/speed, active Power-Up timer bar, shield badge & Pause button
##   - Pause overlay (Reanudar / Reiniciar / Salir al Menú Inicial)
##   - Game Over overlay (score, meters, "¡NUEVO RÉCORD!" badge, Reintentar / Salir al Menú)
##   - Animated "PRUEBA DE COLEGIO 7,0" notebook card with red circled 7,0
##   - Unified Los Kaka's callout banner

signal play_pressed
signal character_changed(char_index: int)
signal pause_pressed
signal resume_pressed
signal restart_pressed
signal exit_to_menu_pressed

const SAVE_PATH: String = "user://save.cfg"


## Lightweight custom Control that renders notebook ruled lines, red margin, and a bold hand-circled "7,0".
class GradeSevenSheetDrawer extends Control:
	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		# Subtle notebook horizontal blue ruled lines
		var line_col := Color(0.56, 0.74, 0.94, 0.55)
		var y: float = 54.0
		while y < rect.size.y - 14.0:
			draw_line(Vector2(14.0, y), Vector2(rect.size.x - 14.0, y), line_col, 2.0, true)
			y += 28.0
		# Vertical red notebook margin line on left
		draw_line(Vector2(38.0, 10.0), Vector2(38.0, rect.size.y - 10.0), Color(0.88, 0.34, 0.34, 0.55), 2.5, true)
		# Thick red hand-drawn style circle around top-right "7,0" grade
		var center := Vector2(rect.size.x - 74.0, 68.0)
		draw_arc(center, 50.0, 0.0, TAU, 40, Color(0.88, 0.08, 0.10, 0.96), 6.0, true)
		draw_arc(center + Vector2(2.0, -1.5), 46.5, 0.3, TAU - 0.15, 36, Color(0.88, 0.08, 0.10, 0.58), 3.0, true)


var _selected_char_idx: int = 0
var _best_score: int = 0
var _best_distance: int = 0
var _save_loaded: bool = false

var _root_control: Control
var _menu_root: Control
var _hud_root: Control
var _pause_root: Control
var _gameover_root: Control

# Menu controls
var _menu_record_label: Label
var _char_name_label: Label
var _char_passive_label: Label
var _char_accent_bar: ColorRect
var _play_button: Button
var _char_dots: Array[ColorRect] = []

# HUD controls
var _hud_score_label: Label
var _hud_meta_label: Label
var _hud_shield_badge: PanelContainer
var _powerup_panel: PanelContainer
var _powerup_label: Label
var _powerup_bar: ProgressBar
var _powerup_fill_style: StyleBoxFlat
var _powerup_panel_style: StyleBoxFlat

# Game Over controls
var _go_subtitle_label: Label
var _go_record_badge: PanelContainer
var _go_score_label: Label
var _go_best_label: Label

# Grade 7,0 animated card
var _grade_card: PanelContainer
var _grade_card_tween: Tween

# Unified callout banner
var _callout_panel: PanelContainer
var _callout_panel_style: StyleBoxFlat
var _callout_label: Label
var _callout_tween: Tween


func _ready() -> void:
	_ensure_save_loaded()

	# Hide legacy static TopBar from scenes/Main.tscn if present so GameUI owns the HUD cleanly
	var legacy_bar: Node = get_node_or_null("TopBar")
	if legacy_bar is Control:
		(legacy_bar as Control).visible = false

	_build_ui_hierarchy()
	_refresh_menu_character_card()
	show_menu()


# ==============================================================================
# SAVE / LOAD PERSISTENCE (user://save.cfg)
# ==============================================================================

func _ensure_save_loaded() -> void:
	if _save_loaded:
		return
	_save_loaded = true
	_load_save()


func _load_save() -> void:
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(SAVE_PATH)
	if err == OK:
		var saved_id: String = String(cfg.get_value("player", "selected_character_id", "kito"))
		_selected_char_idx = CharactersConfig.find_index_by_id(saved_id)
		_best_score = int(cfg.get_value("player", "best_score", 0))
		_best_distance = int(cfg.get_value("player", "best_distance", 0))
	else:
		_selected_char_idx = 0
		_best_score = 0
		_best_distance = 0


func _write_save() -> void:
	var cfg := ConfigFile.new()
	var char_data: Dictionary = CharactersConfig.get_character(_selected_char_idx)
	cfg.set_value("player", "selected_character_id", String(char_data["id"]))
	cfg.set_value("player", "best_score", _best_score)
	cfg.set_value("player", "best_distance", _best_distance)
	cfg.save(SAVE_PATH)


func get_selected_character_index() -> int:
	_ensure_save_loaded()
	return _selected_char_idx


func get_best_score() -> int:
	_ensure_save_loaded()
	return _best_score


func get_best_distance() -> int:
	_ensure_save_loaded()
	return _best_distance


func record_run_result(score: int, distance_m: int) -> bool:
	_ensure_save_loaded()
	var is_new_record: bool = false
	if score > _best_score:
		_best_score = score
		is_new_record = true
	if distance_m > _best_distance:
		_best_distance = distance_m
		is_new_record = true
	if is_new_record:
		_write_save()
	_refresh_record_labels()
	return is_new_record


# ==============================================================================
# PUBLIC STATE & HUD UPDATES
# ==============================================================================

func show_menu() -> void:
	if _menu_root == null:
		return
	_menu_root.visible = true
	_hud_root.visible = false
	_pause_root.visible = false
	_gameover_root.visible = false
	hide_grade_seven_card()
	_refresh_record_labels()
	_refresh_menu_character_card()


func show_playing() -> void:
	if _menu_root == null:
		return
	_menu_root.visible = false
	_hud_root.visible = true
	_pause_root.visible = false
	_gameover_root.visible = false


func show_pause() -> void:
	if _menu_root == null:
		return
	_menu_root.visible = false
	_hud_root.visible = true
	_pause_root.visible = true
	_gameover_root.visible = false


func show_game_over(score: int, distance_m: int, is_new_record: bool, crash_callout: String) -> void:
	if _menu_root == null:
		return
	_menu_root.visible = false
	_hud_root.visible = false
	_pause_root.visible = false
	_gameover_root.visible = true
	hide_grade_seven_card()

	var char_data: Dictionary = CharactersConfig.get_character(_selected_char_idx)
	_go_subtitle_label.text = "%s · %s #%d" % [crash_callout, String(char_data["name"]), int(char_data["number"])]
	_go_record_badge.visible = is_new_record
	_go_score_label.text = "%d PTS   ·   %d m" % [score, distance_m]
	_go_best_label.text = "RÉCORD: %d PTS · %d m" % [_best_score, _best_distance]


func update_hud(
	score: int,
	distance_m: int,
	speed_ms: float,
	char_data: Dictionary,
	has_shield: bool,
	powerup_name: String,
	powerup_ratio: float,
	powerup_color: Color
) -> void:
	if _hud_score_label == null:
		return
	_hud_score_label.text = "%d PTS" % score
	_hud_meta_label.text = "%d m · %d m/s · %s #%d" % [
		distance_m,
		int(roundf(speed_ms)),
		String(char_data.get("name", "KITO")),
		int(char_data.get("number", 10)),
	]
	_hud_shield_badge.visible = has_shield

	if powerup_name != "" and powerup_ratio > 0.0:
		_powerup_panel.visible = true
		_powerup_label.text = powerup_name
		_powerup_label.add_theme_color_override("font_color", powerup_color.lightened(0.35))
		_powerup_bar.value = clampf(powerup_ratio * 100.0, 0.0, 100.0)
		_powerup_fill_style.bg_color = powerup_color
		_powerup_panel_style.border_color = powerup_color
	else:
		_powerup_panel.visible = false


func show_callout(phrase: String, accent_color: Color = Color("#F5C542")) -> void:
	if _callout_panel == null or _callout_label == null:
		return
	if _callout_tween != null and _callout_tween.is_valid():
		_callout_tween.kill()

	_callout_label.text = phrase
	_callout_label.add_theme_color_override("font_color", accent_color.lightened(0.28))
	_callout_panel_style.border_color = accent_color
	_callout_panel.reset_size()

	var vp_size: Vector2 = _get_viewport_size()
	var panel_size: Vector2 = _callout_panel.get_combined_minimum_size()
	_callout_panel.size = panel_size
	_callout_panel.pivot_offset = panel_size * 0.5
	var base_y: float = vp_size.y * 0.23
	_callout_panel.position = Vector2((vp_size.x - panel_size.x) * 0.5, base_y)
	_callout_panel.scale = Vector2(0.35, 0.35)
	_callout_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_callout_panel.visible = true

	_callout_tween = create_tween()
	_callout_tween.tween_property(_callout_panel, "scale", Vector2(1.12, 1.12), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_callout_tween.tween_property(_callout_panel, "scale", Vector2(1.0, 1.0), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_callout_tween.tween_interval(0.75)
	_callout_tween.tween_property(_callout_panel, "position:y", base_y - 36.0, 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_callout_tween.parallel().tween_property(_callout_panel, "modulate:a", 0.0, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_callout_tween.tween_callback(func() -> void:
		_callout_panel.visible = false
	)


func show_grade_seven_card(duration: float = 5.0) -> void:
	if _grade_card == null:
		return
	if _grade_card_tween != null and _grade_card_tween.is_valid():
		_grade_card_tween.kill()

	var vp_size: Vector2 = _get_viewport_size()
	var card_w: float = 340.0
	var card_h: float = 210.0
	var safe_top: float = _get_safe_top_px()
	_grade_card.size = Vector2(card_w, card_h)
	_grade_card.pivot_offset = Vector2(card_w * 0.5, card_h * 0.5)
	# Positioned in upper-right side area so it NEVER obstructs the 3 central track lanes
	_grade_card.position = Vector2(vp_size.x - card_w - 28.0, safe_top + 126.0)
	_grade_card.rotation_degrees = -14.0
	_grade_card.scale = Vector2(0.18, 0.18)
	_grade_card.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_grade_card.visible = true

	var hold_t: float = maxf(0.6, duration - 0.72)
	_grade_card_tween = create_tween()
	_grade_card_tween.set_parallel(true)
	_grade_card_tween.tween_property(_grade_card, "scale", Vector2(1.06, 1.06), 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_grade_card_tween.tween_property(_grade_card, "rotation_degrees", -5.5, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_grade_card_tween.chain().tween_property(_grade_card, "scale", Vector2(1.0, 1.0), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_grade_card_tween.chain().tween_property(_grade_card, "rotation_degrees", -3.0, hold_t * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_grade_card_tween.chain().tween_property(_grade_card, "rotation_degrees", -6.5, hold_t * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_grade_card_tween.chain().tween_property(_grade_card, "scale", Vector2(0.75, 0.75), 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_grade_card_tween.parallel().tween_property(_grade_card, "modulate:a", 0.0, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_grade_card_tween.chain().tween_callback(func() -> void:
		_grade_card.visible = false
	)


func hide_grade_seven_card() -> void:
	if _grade_card_tween != null and _grade_card_tween.is_valid():
		_grade_card_tween.kill()
	if _grade_card != null:
		_grade_card.visible = false


# ==============================================================================
# UI CONSTRUCTION (1080x2400 PORTRAIT + SAFE AREA)
# ==============================================================================

func _build_ui_hierarchy() -> void:
	var safe_top: float = _get_safe_top_px()

	_root_control = Control.new()
	_root_control.name = "GameUIRoot"
	_root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_control)

	_build_menu_ui(safe_top)
	_build_hud_ui(safe_top)
	_build_pause_ui()
	_build_gameover_ui()
	_build_grade_seven_card()
	_build_callout_banner()


func _build_menu_ui(safe_top: float) -> void:
	_menu_root = Control.new()
	_menu_root.name = "StartMenu"
	_menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(_menu_root)

	# Top Title + Record header (keeps center 3D hero runner completely unobstructed)
	var header_margin := MarginContainer.new()
	header_margin.set_anchors_preset(Control.PRESET_TOP_WIDE)
	header_margin.offset_top = safe_top + 18.0
	header_margin.offset_bottom = safe_top + 280.0
	header_margin.add_theme_constant_override("margin_left", 42)
	header_margin.add_theme_constant_override("margin_right", 42)
	header_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(header_margin)

	var header_box := VBoxContainer.new()
	header_box.alignment = BoxContainer.ALIGNMENT_CENTER
	header_box.add_theme_constant_override("separation", 10)
	header_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_margin.add_child(header_box)

	var title_lbl := Label.new()
	title_lbl.text = "SURFERS KAKA'S EDITION"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 60)
	title_lbl.add_theme_color_override("font_color", Color("#F5C542"))
	title_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.08, 0.16, 0.96))
	title_lbl.add_theme_constant_override("outline_size", 12)
	header_box.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "EDICIÓN LOS KAKA'S · BARÇA & VOLEY"
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", 26)
	sub_lbl.add_theme_color_override("font_color", Color(0.90, 0.95, 1.0, 0.95))
	sub_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.09, 0.18, 0.92))
	sub_lbl.add_theme_constant_override("outline_size", 6)
	header_box.add_child(sub_lbl)

	var rec_pill := PanelContainer.new()
	rec_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rec_pill.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.11, 0.22, 0.80), Color("#F5C542"), 20, 24, 10))
	header_box.add_child(rec_pill)

	_menu_record_label = Label.new()
	_menu_record_label.text = "RÉCORD: 0 PTS · 0 m"
	_menu_record_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_record_label.add_theme_font_size_override("font_size", 28)
	_menu_record_label.add_theme_color_override("font_color", Color(1.0, 0.93, 0.65, 1.0))
	rec_pill.add_child(_menu_record_label)

	# Bottom Character Selector + Play CTA
	var bottom_margin := MarginContainer.new()
	bottom_margin.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_margin.offset_top = -540.0
	bottom_margin.offset_bottom = -56.0
	bottom_margin.add_theme_constant_override("margin_left", 44)
	bottom_margin.add_theme_constant_override("margin_right", 44)
	_menu_root.add_child(bottom_margin)

	var bottom_vbox := VBoxContainer.new()
	bottom_vbox.alignment = BoxContainer.ALIGNMENT_END
	bottom_vbox.add_theme_constant_override("separation", 22)
	bottom_margin.add_child(bottom_vbox)

	# Character card with Left / Right arrows
	var selector_card := PanelContainer.new()
	selector_card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.10, 0.19, 0.86), Color(0.85, 0.90, 0.98, 0.35), 24, 24, 20))
	bottom_vbox.add_child(selector_card)

	var card_vbox := VBoxContainer.new()
	card_vbox.add_theme_constant_override("separation", 14)
	selector_card.add_child(card_vbox)

	_char_accent_bar = ColorRect.new()
	_char_accent_bar.custom_minimum_size = Vector2(0.0, 8.0)
	_char_accent_bar.color = Color("#5A8FE0")
	card_vbox.add_child(_char_accent_bar)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	card_vbox.add_child(row)

	var prev_btn := _make_styled_button("<", Color(0.14, 0.22, 0.38, 0.95), Color("#F5C542"), 46, Vector2(96.0, 96.0))
	prev_btn.pressed.connect(func() -> void: _cycle_character(-1))
	row.add_child(prev_btn)

	var info_box := VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.alignment = BoxContainer.ALIGNMENT_CENTER
	info_box.add_theme_constant_override("separation", 6)
	row.add_child(info_box)

	_char_name_label = Label.new()
	_char_name_label.text = "KITO #10"
	_char_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_char_name_label.add_theme_font_size_override("font_size", 46)
	_char_name_label.add_theme_color_override("font_color", Color.WHITE)
	info_box.add_child(_char_name_label)

	_char_passive_label = Label.new()
	_char_passive_label.text = "Imán +35% en ítems y racha rápida"
	_char_passive_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_char_passive_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_char_passive_label.add_theme_font_size_override("font_size", 26)
	_char_passive_label.add_theme_color_override("font_color", Color(0.84, 0.92, 1.0, 0.95))
	info_box.add_child(_char_passive_label)

	var next_btn := _make_styled_button(">", Color(0.14, 0.22, 0.38, 0.95), Color("#F5C542"), 46, Vector2(96.0, 96.0))
	next_btn.pressed.connect(func() -> void: _cycle_character(1))
	row.add_child(next_btn)

	# 5 character indicator dots
	var dots_row := HBoxContainer.new()
	dots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dots_row.add_theme_constant_override("separation", 14)
	card_vbox.add_child(dots_row)
	_char_dots.clear()
	for _i in range(CharactersConfig.get_count()):
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(22.0, 10.0)
		dot.color = Color(0.45, 0.52, 0.65, 0.55)
		dots_row.add_child(dot)
		_char_dots.append(dot)

	# Big "JUGAR" button
	_play_button = _make_styled_button("JUGAR", Color("#004D98"), Color("#F5C542"), 48, Vector2(0.0, 122.0))
	_play_button.pressed.connect(func() -> void: play_pressed.emit())
	bottom_vbox.add_child(_play_button)


func _build_hud_ui(safe_top: float) -> void:
	_hud_root = Control.new()
	_hud_root.name = "GameplayHUD"
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(_hud_root)

	# Top-left telemetry card
	var top_left := PanelContainer.new()
	top_left.position = Vector2(30.0, safe_top + 14.0)
	top_left.custom_minimum_size = Vector2(540.0, 104.0)
	top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.09, 0.18, 0.78), Color("#F5C542"), 18, 22, 12))
	_hud_root.add_child(top_left)

	var tl_vbox := VBoxContainer.new()
	tl_vbox.add_theme_constant_override("separation", 2)
	tl_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_child(tl_vbox)

	_hud_score_label = Label.new()
	_hud_score_label.text = "0 PTS"
	_hud_score_label.add_theme_font_size_override("font_size", 42)
	_hud_score_label.add_theme_color_override("font_color", Color("#F5C542"))
	tl_vbox.add_child(_hud_score_label)

	_hud_meta_label = Label.new()
	_hud_meta_label.text = "0 m · 18 m/s · KITO #10"
	_hud_meta_label.add_theme_font_size_override("font_size", 24)
	_hud_meta_label.add_theme_color_override("font_color", Color(0.88, 0.94, 1.0, 0.95))
	tl_vbox.add_child(_hud_meta_label)

	# Active shield indicator pill (Miguel #9)
	_hud_shield_badge = PanelContainer.new()
	_hud_shield_badge.position = Vector2(30.0, safe_top + 132.0)
	_hud_shield_badge.visible = false
	_hud_shield_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_shield_badge.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.25, 0.45, 0.88), Color("#38BDF8"), 14, 18, 6))
	_hud_root.add_child(_hud_shield_badge)

	var sh_lbl := Label.new()
	sh_lbl.text = "ESCUDO ACTIVO"
	sh_lbl.add_theme_font_size_override("font_size", 22)
	sh_lbl.add_theme_color_override("font_color", Color("#BAE6FD"))
	_hud_shield_badge.add_child(sh_lbl)

	# Top-right Pause touch button (||)
	var pause_btn := _make_styled_button("||", Color(0.07, 0.12, 0.24, 0.86), Color("#F5C542"), 38, Vector2(96.0, 96.0))
	pause_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_btn.offset_left = -126.0
	pause_btn.offset_right = -30.0
	pause_btn.offset_top = safe_top + 16.0
	pause_btn.offset_bottom = safe_top + 112.0
	pause_btn.pressed.connect(func() -> void: pause_pressed.emit())
	_hud_root.add_child(pause_btn)

	# Active Power-Up progress bar (orange / cyan / gold)
	_powerup_panel = PanelContainer.new()
	_powerup_panel.position = Vector2(30.0, safe_top + 188.0)
	_powerup_panel.custom_minimum_size = Vector2(460.0, 74.0)
	_powerup_panel.visible = false
	_powerup_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_powerup_panel_style = _make_panel_style(Color(0.06, 0.09, 0.16, 0.86), Color("#FF7A1A"), 16, 18, 10)
	_powerup_panel.add_theme_stylebox_override("panel", _powerup_panel_style)
	_hud_root.add_child(_powerup_panel)

	var pu_vbox := VBoxContainer.new()
	pu_vbox.add_theme_constant_override("separation", 6)
	pu_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_powerup_panel.add_child(pu_vbox)

	_powerup_label = Label.new()
	_powerup_label.text = "MODO EN LLAMAS"
	_powerup_label.add_theme_font_size_override("font_size", 24)
	_powerup_label.add_theme_color_override("font_color", Color.WHITE)
	pu_vbox.add_child(_powerup_label)

	_powerup_bar = ProgressBar.new()
	_powerup_bar.min_value = 0.0
	_powerup_bar.max_value = 100.0
	_powerup_bar.value = 100.0
	_powerup_bar.show_percentage = false
	_powerup_bar.custom_minimum_size = Vector2(420.0, 18.0)

	var bg_bar := StyleBoxFlat.new()
	bg_bar.bg_color = Color(0.14, 0.18, 0.26, 0.90)
	bg_bar.corner_radius_top_left = 8
	bg_bar.corner_radius_top_right = 8
	bg_bar.corner_radius_bottom_right = 8
	bg_bar.corner_radius_bottom_left = 8

	_powerup_fill_style = StyleBoxFlat.new()
	_powerup_fill_style.bg_color = Color("#FF7A1A")
	_powerup_fill_style.corner_radius_top_left = 8
	_powerup_fill_style.corner_radius_top_right = 8
	_powerup_fill_style.corner_radius_bottom_right = 8
	_powerup_fill_style.corner_radius_bottom_left = 8

	_powerup_bar.add_theme_stylebox_override("background", bg_bar)
	_powerup_bar.add_theme_stylebox_override("fill", _powerup_fill_style)
	pu_vbox.add_child(_powerup_bar)


func _build_pause_ui() -> void:
	_pause_root = ColorRect.new()
	_pause_root.name = "PauseOverlay"
	_pause_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_root.color = Color(0.03, 0.06, 0.12, 0.74)
	_pause_root.visible = false
	_root_control.add_child(_pause_root)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_root.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(760.0, 0.0)
	card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.10, 0.19, 0.96), Color("#F5C542"), 28, 42, 40))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 22)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "PAUSA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", Color("#F5C542"))
	vbox.add_child(title)

	var btn_resume := _make_styled_button("REANUDAR", Color("#004D98"), Color("#F5C542"), 36, Vector2(0.0, 96.0))
	btn_resume.pressed.connect(func() -> void: resume_pressed.emit())
	vbox.add_child(btn_resume)

	var btn_restart := _make_styled_button("REINICIAR", Color("#A50044"), Color("#F5C542"), 36, Vector2(0.0, 96.0))
	btn_restart.pressed.connect(func() -> void: restart_pressed.emit())
	vbox.add_child(btn_restart)

	var btn_menu := _make_styled_button("SALIR AL MENÚ INICIAL", Color(0.18, 0.23, 0.32, 0.96), Color(0.75, 0.82, 0.92, 0.8), 32, Vector2(0.0, 92.0))
	btn_menu.pressed.connect(func() -> void: exit_to_menu_pressed.emit())
	vbox.add_child(btn_menu)


func _build_gameover_ui() -> void:
	_gameover_root = ColorRect.new()
	_gameover_root.name = "GameOverOverlay"
	_gameover_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gameover_root.color = Color(0.04, 0.05, 0.10, 0.80)
	_gameover_root.visible = false
	_root_control.add_child(_gameover_root)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gameover_root.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(820.0, 0.0)
	card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.07, 0.10, 0.18, 0.97), Color("#E84A4A"), 28, 42, 40))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "GAME OVER"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 58)
	title.add_theme_color_override("font_color", Color("#F87171"))
	vbox.add_child(title)

	_go_subtitle_label = Label.new()
	_go_subtitle_label.text = "¡WASHED! · KITO #10"
	_go_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_go_subtitle_label.add_theme_font_size_override("font_size", 32)
	_go_subtitle_label.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0, 0.95))
	vbox.add_child(_go_subtitle_label)

	_go_record_badge = PanelContainer.new()
	_go_record_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_go_record_badge.visible = false
	_go_record_badge.add_theme_stylebox_override("panel", _make_panel_style(Color(0.55, 0.36, 0.02, 0.95), Color("#FDE047"), 18, 28, 10))
	vbox.add_child(_go_record_badge)

	var rec_lbl := Label.new()
	rec_lbl.text = "¡NUEVO RÉCORD!"
	rec_lbl.add_theme_font_size_override("font_size", 32)
	rec_lbl.add_theme_color_override("font_color", Color("#FEF08A"))
	_go_record_badge.add_child(rec_lbl)

	_go_score_label = Label.new()
	_go_score_label.text = "0 PTS   ·   0 m"
	_go_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_go_score_label.add_theme_font_size_override("font_size", 46)
	_go_score_label.add_theme_color_override("font_color", Color("#F5C542"))
	vbox.add_child(_go_score_label)

	_go_best_label = Label.new()
	_go_best_label.text = "RÉCORD: 0 PTS · 0 m"
	_go_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_go_best_label.add_theme_font_size_override("font_size", 26)
	_go_best_label.add_theme_color_override("font_color", Color(0.76, 0.84, 0.95, 0.92))
	vbox.add_child(_go_best_label)

	var btn_retry := _make_styled_button("REINTENTAR", Color("#004D98"), Color("#F5C542"), 38, Vector2(0.0, 102.0))
	btn_retry.pressed.connect(func() -> void: restart_pressed.emit())
	vbox.add_child(btn_retry)

	var btn_menu := _make_styled_button("SALIR AL MENÚ INICIAL", Color(0.18, 0.23, 0.32, 0.96), Color(0.75, 0.82, 0.92, 0.8), 32, Vector2(0.0, 92.0))
	btn_menu.pressed.connect(func() -> void: exit_to_menu_pressed.emit())
	vbox.add_child(btn_menu)


func _build_grade_seven_card() -> void:
	_grade_card = PanelContainer.new()
	_grade_card.name = "GradeSevenNotebookCard"
	_grade_card.visible = false
	_grade_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grade_card.custom_minimum_size = Vector2(340.0, 210.0)

	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(0.985, 0.98, 0.955, 0.98)
	paper.border_width_left = 3
	paper.border_width_top = 3
	paper.border_width_right = 3
	paper.border_width_bottom = 3
	paper.border_color = Color(0.72, 0.76, 0.84, 1.0)
	paper.corner_radius_top_left = 10
	paper.corner_radius_top_right = 10
	paper.corner_radius_bottom_right = 10
	paper.corner_radius_bottom_left = 10
	paper.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	paper.shadow_size = 14
	paper.shadow_offset = Vector2(4.0, 8.0)
	_grade_card.add_theme_stylebox_override("panel", paper)

	var sheet := Control.new()
	sheet.custom_minimum_size = Vector2(334.0, 204.0)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grade_card.add_child(sheet)

	var drawer := GradeSevenSheetDrawer.new()
	drawer.set_anchors_preset(Control.PRESET_FULL_RECT)
	drawer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.add_child(drawer)

	var header := Label.new()
	header.text = "PRUEBA · LOS KAKA'S"
	header.position = Vector2(46.0, 16.0)
	header.add_theme_font_size_override("font_size", 19)
	header.add_theme_color_override("font_color", Color(0.10, 0.16, 0.30, 1.0))
	sheet.add_child(header)

	var sub_note := Label.new()
	sub_note.text = "1) Fútbol Barça ... OK\n2) Voley & Pizza .. OK\n¡PURO CRACK!"
	sub_note.position = Vector2(48.0, 62.0)
	sub_note.add_theme_font_size_override("font_size", 18)
	sub_note.add_theme_color_override("font_color", Color(0.18, 0.28, 0.48, 0.92))
	sheet.add_child(sub_note)

	# Big red "7,0" inside the red circle top-right
	var grade_lbl := Label.new()
	grade_lbl.text = "7,0"
	grade_lbl.position = Vector2(214.0, 32.0)
	grade_lbl.custom_minimum_size = Vector2(92.0, 72.0)
	grade_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	grade_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grade_lbl.add_theme_font_size_override("font_size", 50)
	grade_lbl.add_theme_color_override("font_color", Color(0.88, 0.08, 0.10, 1.0))
	grade_lbl.add_theme_color_override("font_outline_color", Color(1.0, 0.96, 0.92, 0.95))
	grade_lbl.add_theme_constant_override("outline_size", 4)
	sheet.add_child(grade_lbl)

	var bonus_lbl := Label.new()
	bonus_lbl.text = "+200 PTS · LLUVIA DE MONEDAS"
	bonus_lbl.position = Vector2(46.0, 166.0)
	bonus_lbl.add_theme_font_size_override("font_size", 16)
	bonus_lbl.add_theme_color_override("font_color", Color(0.76, 0.45, 0.02, 1.0))
	sheet.add_child(bonus_lbl)

	_root_control.add_child(_grade_card)


func _build_callout_banner() -> void:
	_callout_panel = PanelContainer.new()
	_callout_panel.name = "UnifiedCalloutBanner"
	_callout_panel.visible = false
	_callout_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_callout_panel_style = _make_panel_style(Color(0.05, 0.10, 0.22, 0.92), Color("#F5C542"), 20, 30, 14)
	_callout_panel.add_theme_stylebox_override("panel", _callout_panel_style)

	_callout_label = Label.new()
	_callout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout_label.add_theme_font_size_override("font_size", 42)
	_callout_label.add_theme_color_override("font_color", Color("#FDE047"))
	_callout_label.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.12, 0.98))
	_callout_label.add_theme_constant_override("outline_size", 8)
	_callout_panel.add_child(_callout_label)

	_root_control.add_child(_callout_panel)


# ==============================================================================
# INTERNAL HELPERS
# ==============================================================================

func _cycle_character(step: int) -> void:
	_selected_char_idx = posmod(_selected_char_idx + step, CharactersConfig.get_count())
	_write_save()
	_refresh_menu_character_card()
	character_changed.emit(_selected_char_idx)


func _refresh_record_labels() -> void:
	if _menu_record_label != null:
		_menu_record_label.text = "RÉCORD: %d PTS · %d m" % [_best_score, _best_distance]


func _refresh_menu_character_card() -> void:
	var char_data: Dictionary = CharactersConfig.get_character(_selected_char_idx)
	var primary: Color = char_data["primary_color"]
	var secondary: Color = char_data["secondary_color"]
	if _char_name_label != null:
		_char_name_label.text = "%s #%d" % [String(char_data["name"]), int(char_data["number"])]
	if _char_passive_label != null:
		_char_passive_label.text = String(char_data["passive_title"])
	if _char_accent_bar != null:
		_char_accent_bar.color = primary
	if _play_button != null:
		_play_button.add_theme_stylebox_override("normal", _make_panel_style(primary.darkened(0.18), secondary, 22, 24, 16))
		_play_button.add_theme_stylebox_override("hover", _make_panel_style(primary, secondary, 22, 24, 16))
		_play_button.add_theme_stylebox_override("pressed", _make_panel_style(primary.darkened(0.32), secondary, 22, 24, 16))
	for i in range(_char_dots.size()):
		_char_dots[i].color = secondary if (i == _selected_char_idx) else Color(0.45, 0.52, 0.65, 0.45)


func _make_panel_style(
	bg: Color,
	border: Color,
	radius: int,
	pad_x: int,
	pad_y: int
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.border_color = border
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_right = radius
	sb.corner_radius_bottom_left = radius
	sb.content_margin_left = float(pad_x)
	sb.content_margin_right = float(pad_x)
	sb.content_margin_top = float(pad_y)
	sb.content_margin_bottom = float(pad_y)
	return sb


func _make_styled_button(
	text: String,
	bg: Color,
	border: Color,
	font_size: int,
	min_size: Vector2
) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color("#FEF08A"))
	btn.add_theme_stylebox_override("normal", _make_panel_style(bg, border, 20, 22, 12))
	btn.add_theme_stylebox_override("hover", _make_panel_style(bg.lightened(0.12), border, 20, 22, 12))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(bg.darkened(0.18), border, 20, 22, 12))
	return btn


func _get_viewport_size() -> Vector2:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x < 10.0 or vp.y < 10.0:
		return Vector2(1080.0, 2400.0)
	return vp


func _get_safe_top_px() -> float:
	var safe_rect: Rect2i = DisplayServer.get_display_safe_area()
	var win_size: Vector2i = DisplayServer.window_get_size()
	var vp_size: Vector2 = _get_viewport_size()
	if win_size.y > 0 and safe_rect.position.y > 0:
		var scaled_top: float = float(safe_rect.position.y) * (vp_size.y / float(win_size.y))
		return clampf(scaled_top, 56.0, 160.0)
	return 68.0

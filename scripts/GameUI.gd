extends CanvasLayer
class_name GameUI

## Native Control/CanvasLayer UI for Surfers Kaka's Edition V2 (1080x2400 Portrait).
## Manages:
##   - user://save.cfg persistence (selected character, best score, best distance)
##   - 3D Start Menu with 5-friend selector (Kito, Carlos, Miguel, Joaquin, Cartes)
##   - In-game HUD with score/meters/speed, active Power-Up timer bar, shield badge & Pause button
##   - Pause overlay (Reanudar / Reiniciar / Salir al Menú Inicial)
##   - "WASHED" Game Over overlay with rotating Los Kaka's quotes, score, record & CTA buttons
##   - Pooled upper-HUD animated school exam sheets burst (2.6 s) for Grade 7 Power-Up
##     (German/Spanish subjects centered top + red circled "7,0" top-right)
##   - Unified Los Kaka's callout banner ("¡LA GORDA!", "¡ME DA UNA PORFA!", "Frau Claudia me llamo yo!")

signal play_pressed
signal character_changed(char_index: int)
signal pause_pressed
signal resume_pressed
signal restart_pressed
signal exit_to_menu_pressed

const SAVE_PATH: String = "user://save.cfg"

## Alternating German / Spanish school subjects (first 3 guaranteed: Deutsch, Lenguaje, Mathematik).
const EXAM_SUBJECTS: PackedStringArray = [
	"Deutsch",
	"Lenguaje",
	"Mathematik",
	"Historia",
	"Geschichte",
	"Ciencias",
	"Biologie",
]

const EXAM_BURST_CARDS: int = 3
const EXAM_BURST_DURATION: float = 2.6


## Lightweight custom Control that renders ruled school-exam paper lines, red margin,
## and a bold hand-drawn red circle in the top-right corner for the "7,0" grade.
class GradeSevenSheetDrawer extends Control:
	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		# Fine blue horizontal ruled exam lines
		var line_col := Color(0.54, 0.72, 0.93, 0.56)
		var y: float = 56.0
		while y < rect.size.y - 12.0:
			draw_line(Vector2(10.0, y), Vector2(rect.size.x - 10.0, y), line_col, 1.8, true)
			y += 24.0
		# Subtle vertical red margin rule on left
		draw_line(Vector2(26.0, 8.0), Vector2(26.0, rect.size.y - 8.0), Color(0.88, 0.34, 0.34, 0.50), 2.0, true)
		# Bold red hand-drawn circle at top-right enclosing the red "7,0" grade
		var center := Vector2(rect.size.x - 46.0, 44.0)
		draw_arc(center, 33.0, 0.0, TAU, 36, Color(0.90, 0.07, 0.09, 0.98), 5.0, true)
		draw_arc(center + Vector2(1.8, -1.2), 30.0, 0.28, TAU - 0.14, 32, Color(0.90, 0.07, 0.09, 0.58), 2.5, true)


## Lightweight CanvasLayer overlay rendering pulsing golden Fiebre Kaka's x2 border
## and perimeter arcade speed lines (strictly around edges, never blocking the center).
class FeverEffectsOverlay extends Control:
	var fever_active: bool = false
	var speed_intensity: float = 0.0
	var _phase: float = 0.0

	func _process(delta: float) -> void:
		if not visible:
			return
		if not fever_active and speed_intensity <= 0.02:
			return
		_phase += delta
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 10.0 or h < 10.0:
			return

		# 1. Pulsing golden screen border during Fiebre Kaka's x2
		if fever_active:
			var pulse: float = 0.65 + 0.35 * sin(_phase * 9.5)
			var outer_col := Color(1.0, 0.82, 0.14, 0.78 * pulse)
			var inner_col := Color(1.0, 0.74, 0.08, 0.26 * pulse)
			var t_out: float = 12.0 + 4.0 * pulse
			var t_in: float = 28.0 + 8.0 * pulse
			# Outer crisp golden frame
			draw_rect(Rect2(0.0, 0.0, w, t_out), outer_col, true)
			draw_rect(Rect2(0.0, h - t_out, w, t_out), outer_col, true)
			draw_rect(Rect2(0.0, t_out, t_out, h - t_out * 2.0), outer_col, true)
			draw_rect(Rect2(w - t_out, t_out, t_out, h - t_out * 2.0), outer_col, true)
			# Soft inner golden rim glow
			draw_rect(Rect2(t_out, t_out, w - t_out * 2.0, t_in), inner_col, true)
			draw_rect(Rect2(t_out, h - t_out - t_in, w - t_out * 2.0, t_in), inner_col, true)
			draw_rect(Rect2(t_out, t_out + t_in, t_in, h - (t_out + t_in) * 2.0), inner_col, true)
			draw_rect(Rect2(w - t_out - t_in, t_out + t_in, t_in, h - (t_out + t_in) * 2.0), inner_col, true)

		# 2. Arcade radial edge speed lines around outer perimeter only
		var line_strength: float = maxf(speed_intensity, 0.92 if fever_active else 0.0)
		if line_strength > 0.02:
			var center := Vector2(w * 0.5, h * 0.46)
			var rx: float = w * 0.56
			var ry: float = h * 0.54
			var line_count: int = 24
			for i in range(line_count):
				var angle: float = (float(i) / float(line_count)) * TAU + sin(float(i) * 1.7) * 0.06
				var dir := Vector2(cos(angle), sin(angle))
				var cycle: float = fposmod(_phase * (3.6 if fever_active else 2.4) + float(i) * 0.37, 1.0)
				# Start well outside the center (>= 72% radius) so visibility of tracks & obstacles is 100% clear
				var r0: float = lerpf(0.72, 0.88, cycle)
				var r1: float = minf(1.16, r0 + (0.24 if fever_active else 0.16))
				var p0 := center + Vector2(dir.x * rx * r0, dir.y * ry * r0)
				var p1 := center + Vector2(dir.x * rx * r1, dir.y * ry * r1)
				var alpha: float = sin(cycle * PI) * line_strength * (0.62 if fever_active else 0.32)
				var lcol: Color = Color(1.0, 0.88, 0.32, alpha) if fever_active else Color(0.95, 0.98, 1.0, alpha)
				draw_line(p0, p1, lcol, 4.2 if fever_active else 2.6, true)


var _selected_char_idx: int = 0
var _best_score: int = 0
var _best_distance: int = 0
var _save_loaded: bool = false

var _root_control: Control
var _menu_root: Control
var _hud_root: Control
var _pause_root: Control
var _gameover_root: Control
var _fever_overlay: FeverEffectsOverlay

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

# Adrenaline HUD controls (Fever x2, Biome Banner, Near-Miss, Sky Phrases)
var _fever_panel: PanelContainer
var _fever_panel_style: StyleBoxFlat
var _fever_label: Label
var _fever_bar: ProgressBar
var _fever_fill_style: StyleBoxFlat
var _biome_panel: PanelContainer
var _biome_panel_style: StyleBoxFlat
var _biome_label: Label
var _biome_tween: Tween
var _near_miss_panel: PanelContainer
var _near_miss_label: Label
var _near_miss_tween: Tween
var _sky_phrase_label: Label
var _sky_phrase_tween: Tween
var _sky_rng := RandomNumberGenerator.new()

# Game Over controls
var _go_quote_label: Label
var _go_char_label: Label
var _go_record_badge: PanelContainer
var _go_score_label: Label
var _go_best_label: Label
var _go_quote_rotation_idx: int = 0

# Pooled Grade 7,0 school exam sheet burst controls (reused cleanly without re-instantiating)
var _exam_burst_container: Control
var _exam_card_pool: Array[Dictionary] = []
var _exam_subject_cursor: int = 0
var _exam_burst_active: bool = false

# Unified callout banner
var _callout_panel: PanelContainer
var _callout_panel_style: StyleBoxFlat
var _callout_label: Label
var _callout_tween: Tween


func _ready() -> void:
	_sky_rng.randomize()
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
	if _fever_overlay != null:
		_fever_overlay.fever_active = false
		_fever_overlay.speed_intensity = 0.0
		_fever_overlay.visible = false
	hide_grade_seven_card()
	_hide_callout()
	_hide_adrenaline_popups()
	_refresh_record_labels()
	_refresh_menu_character_card()


func show_playing() -> void:
	if _menu_root == null:
		return
	_menu_root.visible = false
	_hud_root.visible = true
	_pause_root.visible = false
	_gameover_root.visible = false
	if _fever_overlay != null:
		_fever_overlay.visible = true


func show_pause() -> void:
	if _menu_root == null:
		return
	_menu_root.visible = false
	_hud_root.visible = true
	_pause_root.visible = true
	_gameover_root.visible = false


func show_game_over(score: int, distance_m: int, is_new_record: bool, crash_callout: String = "") -> void:
	if _menu_root == null:
		return
	_menu_root.visible = false
	_hud_root.visible = false
	_pause_root.visible = false
	_gameover_root.visible = true
	if _fever_overlay != null:
		_fever_overlay.fever_active = false
		_fever_overlay.speed_intensity = 0.0
		_fever_overlay.visible = false
	hide_grade_seven_card()
	_hide_callout()
	_hide_adrenaline_popups()

	var quote: String = crash_callout.strip_edges()
	if quote == "" or quote.to_upper().contains("WASHED"):
		quote = CharactersConfig.get_game_over_quote(_go_quote_rotation_idx)
		_go_quote_rotation_idx += 1

	var char_data: Dictionary = CharactersConfig.get_character(_selected_char_idx)
	_go_quote_label.text = quote
	_go_char_label.text = "%s #%d" % [String(char_data["name"]), int(char_data["number"])]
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


## Updates the Fiebre Kaka's x2 meter, pulsing golden border, and edge speed lines.
func update_fever_hud(
	fever_active: bool,
	fever_ratio: float,
	streak_count: int,
	streak_target: int,
	speed_intensity: float
) -> void:
	if _fever_overlay != null:
		var was_drawing: bool = _fever_overlay.fever_active or _fever_overlay.speed_intensity > 0.02
		_fever_overlay.fever_active = fever_active
		_fever_overlay.speed_intensity = clampf(speed_intensity, 0.0, 1.0)
		if was_drawing and not fever_active and speed_intensity <= 0.02:
			_fever_overlay.queue_redraw()

	if _fever_panel == null:
		return
	if fever_active:
		_fever_panel.visible = true
		_fever_label.text = "FIEBRE KAKA'S x2"
		_fever_label.add_theme_color_override("font_color", Color("#FEF08A"))
		_fever_bar.value = clampf(fever_ratio * 100.0, 0.0, 100.0)
		_fever_fill_style.bg_color = Color("#F5C542")
		_fever_panel_style.border_color = Color("#FDE047")
	elif streak_count > 0:
		_fever_panel.visible = true
		_fever_label.text = "FIEBRE %d/%d" % [mini(streak_count, streak_target), maxi(streak_target, 1)]
		_fever_label.add_theme_color_override("font_color", Color(0.88, 0.94, 1.0, 0.95))
		_fever_bar.value = clampf((float(streak_count) / float(maxi(streak_target, 1))) * 100.0, 0.0, 100.0)
		_fever_fill_style.bg_color = Color("#38BDF8")
		_fever_panel_style.border_color = Color("#38BDF8")
	else:
		_fever_panel.visible = false


## Briefly announces a dynamic biome shift in the upper HUD ("TÚNEL METRO", "PUENTE ELEVADO", "AVENIDA CENTRAL").
func show_biome_banner(biome_name: String, accent_color: Color = Color("#F5C542")) -> void:
	if _biome_panel == null or _biome_label == null:
		return
	if _biome_tween != null and _biome_tween.is_valid():
		_biome_tween.kill()

	_biome_label.text = biome_name
	_biome_label.add_theme_color_override("font_color", accent_color.lightened(0.32))
	_biome_panel_style.border_color = accent_color
	_biome_panel.reset_size()

	var vp_size: Vector2 = _get_viewport_size()
	var safe_top: float = _get_safe_top_px()
	var p_size: Vector2 = _biome_panel.get_combined_minimum_size()
	_biome_panel.size = p_size
	_biome_panel.pivot_offset = p_size * 0.5
	var target_y: float = safe_top + 126.0
	_biome_panel.position = Vector2((vp_size.x - p_size.x) * 0.5, target_y - 26.0)
	_biome_panel.scale = Vector2(0.82, 0.82)
	_biome_panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_biome_panel.visible = true

	_biome_tween = create_tween()
	_biome_tween.set_parallel(true)
	_biome_tween.tween_property(_biome_panel, "position:y", target_y, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_biome_tween.tween_property(_biome_panel, "scale", Vector2(1.0, 1.0), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_biome_tween.tween_property(_biome_panel, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_biome_tween.chain().tween_interval(1.75)
	_biome_tween.chain().set_parallel(true)
	_biome_tween.tween_property(_biome_panel, "position:y", target_y - 22.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_biome_tween.tween_property(_biome_panel, "modulate:a", 0.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_biome_tween.chain().tween_callback(func() -> void:
		_biome_panel.visible = false
	)


## Shows the animated Near-Miss bonus popup ("¡POR POCO! +25").
func show_near_miss_popup(text: String = "¡POR POCO! +25") -> void:
	if _near_miss_panel == null or _near_miss_label == null:
		return
	if _near_miss_tween != null and _near_miss_tween.is_valid():
		_near_miss_tween.kill()

	_near_miss_label.text = text
	_near_miss_panel.reset_size()
	var vp_size: Vector2 = _get_viewport_size()
	var p_size: Vector2 = _near_miss_panel.get_combined_minimum_size()
	_near_miss_panel.size = p_size
	_near_miss_panel.pivot_offset = p_size * 0.5
	var base_y: float = vp_size.y * 0.30
	_near_miss_panel.position = Vector2((vp_size.x - p_size.x) * 0.5, base_y + 18.0)
	_near_miss_panel.rotation_degrees = _sky_rng.randf_range(-4.5, 4.5)
	_near_miss_panel.scale = Vector2(0.45, 0.45)
	_near_miss_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_near_miss_panel.visible = true

	_near_miss_tween = create_tween()
	_near_miss_tween.set_parallel(true)
	_near_miss_tween.tween_property(_near_miss_panel, "scale", Vector2(1.14, 1.14), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_near_miss_tween.tween_property(_near_miss_panel, "position:y", base_y, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_near_miss_tween.chain().tween_property(_near_miss_panel, "scale", Vector2(1.0, 1.0), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_near_miss_tween.chain().tween_interval(0.55)
	_near_miss_tween.chain().set_parallel(true)
	_near_miss_tween.tween_property(_near_miss_panel, "position:y", base_y - 42.0, 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_near_miss_tween.tween_property(_near_miss_panel, "modulate:a", 0.0, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_near_miss_tween.chain().tween_callback(func() -> void:
		_near_miss_panel.visible = false
	)


## Launches an animated bouncy, tilted Los Kaka's phrase high in the upper sky zone.
func show_sky_phrase(phrase: String, accent_color: Color = Color("#FDE047")) -> void:
	if _sky_phrase_label == null or _exam_burst_active:
		return
	if _sky_phrase_tween != null and _sky_phrase_tween.is_valid():
		_sky_phrase_tween.kill()

	_sky_phrase_label.text = phrase
	_sky_phrase_label.add_theme_color_override("font_color", accent_color)
	_sky_phrase_label.reset_size()

	var vp_size: Vector2 = _get_viewport_size()
	var safe_top: float = _get_safe_top_px()
	var lbl_size: Vector2 = _sky_phrase_label.get_combined_minimum_size()
	lbl_size.x = minf(lbl_size.x + 24.0, vp_size.x - 64.0)
	_sky_phrase_label.size = lbl_size
	_sky_phrase_label.pivot_offset = lbl_size * 0.5

	var x_jitter: float = _sky_rng.randf_range(-56.0, 56.0)
	var base_x: float = clampf((vp_size.x - lbl_size.x) * 0.5 + x_jitter, 32.0, vp_size.x - lbl_size.x - 32.0)
	var base_y: float = safe_top + _sky_rng.randf_range(168.0, 215.0)
	var tilt: float = _sky_rng.randf_range(-7.5, 7.5)
	if absf(tilt) < 2.2:
		tilt = 4.5 if tilt >= 0.0 else -4.5

	_sky_phrase_label.position = Vector2(base_x, base_y + 24.0)
	_sky_phrase_label.rotation_degrees = tilt * 1.4
	_sky_phrase_label.scale = Vector2(0.32, 0.32)
	_sky_phrase_label.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_sky_phrase_label.visible = true

	_sky_phrase_tween = create_tween()
	_sky_phrase_tween.set_parallel(true)
	_sky_phrase_tween.tween_property(_sky_phrase_label, "scale", Vector2(1.12, 1.12), 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_sky_phrase_tween.tween_property(_sky_phrase_label, "position:y", base_y, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_sky_phrase_tween.tween_property(_sky_phrase_label, "rotation_degrees", tilt, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_sky_phrase_tween.tween_property(_sky_phrase_label, "modulate:a", 1.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_sky_phrase_tween.chain().tween_property(_sky_phrase_label, "scale", Vector2(1.0, 1.0), 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_sky_phrase_tween.chain().tween_interval(1.05)
	_sky_phrase_tween.chain().set_parallel(true)
	_sky_phrase_tween.tween_property(_sky_phrase_label, "position:y", base_y - 46.0, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_sky_phrase_tween.tween_property(_sky_phrase_label, "modulate:a", 0.0, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_sky_phrase_tween.chain().tween_callback(func() -> void:
		_sky_phrase_label.visible = false
	)


func _hide_adrenaline_popups() -> void:
	if _biome_tween != null and _biome_tween.is_valid():
		_biome_tween.kill()
	if _biome_panel != null:
		_biome_panel.visible = false
	if _near_miss_tween != null and _near_miss_tween.is_valid():
		_near_miss_tween.kill()
	if _near_miss_panel != null:
		_near_miss_panel.visible = false
	if _sky_phrase_tween != null and _sky_phrase_tween.is_valid():
		_sky_phrase_tween.kill()
	if _sky_phrase_label != null:
		_sky_phrase_label.visible = false
	if _fever_panel != null:
		_fever_panel.visible = false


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
	var safe_top: float = _get_safe_top_px()
	var panel_size: Vector2 = _callout_panel.get_combined_minimum_size()
	_callout_panel.size = panel_size
	_callout_panel.pivot_offset = panel_size * 0.5
	# Place neatly below the exam-sheet burst when active so neither banner overlaps the other
	var base_y: float = (safe_top + 496.0) if _exam_burst_active else (vp_size.y * 0.23)
	_callout_panel.position = Vector2((vp_size.x - panel_size.x) * 0.5, base_y)
	_callout_panel.scale = Vector2(0.35, 0.35)
	_callout_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_callout_panel.visible = true

	var hold_s: float = 1.65 if phrase == "Frau Claudia me llamo yo!" else 0.85
	_callout_tween = create_tween()
	_callout_tween.tween_property(_callout_panel, "scale", Vector2(1.10, 1.10), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_callout_tween.tween_property(_callout_panel, "scale", Vector2(1.0, 1.0), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_callout_tween.tween_interval(hold_s)
	_callout_tween.tween_property(_callout_panel, "position:y", base_y - 34.0, 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_callout_tween.parallel().tween_property(_callout_panel, "modulate:a", 0.0, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_callout_tween.tween_callback(func() -> void:
		_callout_panel.visible = false
	)


func _hide_callout() -> void:
	if _callout_tween != null and _callout_tween.is_valid():
		_callout_tween.kill()
	if _callout_panel != null:
		_callout_panel.visible = false


## Triggers the pooled 2.6-second upper-HUD school exam sheet burst (3 fanned sheets alternating
## German & Spanish subjects with a bold red circled "7,0" top-right). Safe to re-trigger cleanly.
func show_grade_seven_exam_burst(duration: float = EXAM_BURST_DURATION) -> void:
	if _exam_card_pool.is_empty():
		return

	# Cleanly kill any active tweens before restarting (zero orphan nodes)
	hide_grade_seven_card()
	_exam_burst_active = true
	if _exam_burst_container != null:
		_exam_burst_container.visible = true

	var burst_dur: float = clampf(duration, 2.3, 2.8)
	var vp_size: Vector2 = _get_viewport_size()
	var safe_top: float = _get_safe_top_px()

	var card_w: float = clampf((vp_size.x - 84.0) / 3.0, 250.0, 324.0)
	var card_h: float = 192.0
	var gap: float = 16.0
	var total_w: float = card_w * 3.0 + gap * 2.0
	var start_x: float = (vp_size.x - total_w) * 0.5
	var base_y: float = safe_top + 278.0

	var target_rots: Array[float] = [-6.5, 1.2, 6.2]
	var y_offsets: Array[float] = [10.0, -8.0, 12.0]
	var staggers: Array[float] = [0.0, 0.13, 0.26]

	for i in range(_exam_card_pool.size()):
		var entry: Dictionary = _exam_card_pool[i]
		var card: PanelContainer = entry["card"]
		var subj_lbl: Label = entry["subject_label"]
		var body_lbl: Label = entry["body_label"]

		var subject_name: String = EXAM_SUBJECTS[posmod(_exam_subject_cursor, EXAM_SUBJECTS.size())]
		_exam_subject_cursor += 1
		subj_lbl.text = subject_name
		var is_german: bool = subject_name in ["Deutsch", "Mathematik", "Geschichte", "Biologie"]
		body_lbl.text = "Klassenarbeit · Sehr gut!\n+200 PTS" if is_german else "Prueba Escolar · ¡Crack!\n+200 PTS"

		var target_pos := Vector2(start_x + float(i) * (card_w + gap), base_y + y_offsets[i])
		var rot_a: float = target_rots[i]
		var rot_b: float = rot_a + (2.6 if i % 2 == 0 else -2.6)

		card.size = Vector2(card_w, card_h)
		card.pivot_offset = Vector2(card_w * 0.5, card_h * 0.5)
		card.position = target_pos + Vector2(0.0, -28.0)
		card.rotation_degrees = rot_a - 10.0
		card.scale = Vector2(0.18, 0.18)
		card.modulate = Color(1.0, 1.0, 1.0, 0.0)
		card.visible = true

		var stagger: float = staggers[i]
		var hold_t: float = maxf(0.55, burst_dur - stagger - 0.72)

		var tw: Tween = create_tween()
		entry["tween"] = tw
		if stagger > 0.0:
			tw.tween_interval(stagger)
		tw.set_parallel(true)
		tw.tween_property(card, "scale", Vector2(1.06, 1.06), 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "position:y", target_pos.y, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "rotation_degrees", rot_a, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

		tw.chain().tween_property(card, "scale", Vector2(1.0, 1.0), 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.chain().tween_property(card, "rotation_degrees", rot_b, hold_t * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.chain().tween_property(card, "rotation_degrees", rot_a, hold_t * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

		tw.chain().set_parallel(true)
		tw.tween_property(card, "position:y", target_pos.y - 26.0, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_property(card, "scale", Vector2(0.82, 0.82), 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_property(card, "modulate:a", 0.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

		var is_last: bool = (i == _exam_card_pool.size() - 1)
		tw.chain().tween_callback(func() -> void:
			card.visible = false
			if is_last:
				_exam_burst_active = false
				if _exam_burst_container != null:
					_exam_burst_container.visible = false
		)


## Backward-compatible wrapper calling the pooled school exam sheet burst.
func show_grade_seven_card(duration: float = EXAM_BURST_DURATION) -> void:
	show_grade_seven_exam_burst(duration)


func hide_grade_seven_card() -> void:
	_exam_burst_active = false
	for entry in _exam_card_pool:
		var tw: Tween = entry.get("tween")
		if tw != null and tw.is_valid():
			tw.kill()
		entry["tween"] = null
		var card: PanelContainer = entry.get("card")
		if card != null:
			card.visible = false
	if _exam_burst_container != null:
		_exam_burst_container.visible = false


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

	# Full-screen non-blocking Fever golden border & perimeter speed-line overlay
	_fever_overlay = FeverEffectsOverlay.new()
	_fever_overlay.name = "FeverEffectsOverlay"
	_fever_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fever_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fever_overlay.visible = false
	_root_control.add_child(_fever_overlay)

	_build_menu_ui(safe_top)
	_build_hud_ui(safe_top)
	_build_pause_ui()
	_build_gameover_ui()
	_build_grade_seven_exam_burst()
	_build_callout_banner()


func _build_menu_ui(safe_top: float) -> void:
	_menu_root = Control.new()
	_menu_root.name = "StartMenu"
	_menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(_menu_root)

	# Top Title + Record header (reads cleanly over open sky with backdrop billboard hidden)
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
	sub_lbl.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 0.98))
	sub_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.09, 0.18, 0.94))
	sub_lbl.add_theme_constant_override("outline_size", 7)
	header_box.add_child(sub_lbl)

	var rec_pill := PanelContainer.new()
	rec_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rec_pill.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.11, 0.22, 0.84), Color("#F5C542"), 20, 24, 10))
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
	_char_accent_bar.color = Color("#004D98")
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
	_hud_meta_label.text = "0 m · 20 m/s · KITO #10"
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

	# Top-right Fiebre Kaka's x2 progress / active pill (anchored cleanly below Pause button)
	_fever_panel = PanelContainer.new()
	_fever_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_fever_panel.offset_left = -350.0
	_fever_panel.offset_right = -30.0
	_fever_panel.offset_top = safe_top + 126.0
	_fever_panel.offset_bottom = safe_top + 198.0
	_fever_panel.visible = false
	_fever_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fever_panel_style = _make_panel_style(Color(0.08, 0.09, 0.16, 0.86), Color("#F5C542"), 16, 16, 8)
	_fever_panel.add_theme_stylebox_override("panel", _fever_panel_style)
	_hud_root.add_child(_fever_panel)

	var fv_vbox := VBoxContainer.new()
	fv_vbox.add_theme_constant_override("separation", 5)
	fv_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fever_panel.add_child(fv_vbox)

	_fever_label = Label.new()
	_fever_label.text = "FIEBRE KAKA'S x2"
	_fever_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fever_label.add_theme_font_size_override("font_size", 22)
	_fever_label.add_theme_color_override("font_color", Color("#FEF08A"))
	fv_vbox.add_child(_fever_label)

	_fever_bar = ProgressBar.new()
	_fever_bar.min_value = 0.0
	_fever_bar.max_value = 100.0
	_fever_bar.value = 0.0
	_fever_bar.show_percentage = false
	_fever_bar.custom_minimum_size = Vector2(280.0, 14.0)

	var fv_bg := StyleBoxFlat.new()
	fv_bg.bg_color = Color(0.14, 0.18, 0.26, 0.90)
	fv_bg.corner_radius_top_left = 7
	fv_bg.corner_radius_top_right = 7
	fv_bg.corner_radius_bottom_right = 7
	fv_bg.corner_radius_bottom_left = 7

	_fever_fill_style = StyleBoxFlat.new()
	_fever_fill_style.bg_color = Color("#F5C542")
	_fever_fill_style.corner_radius_top_left = 7
	_fever_fill_style.corner_radius_top_right = 7
	_fever_fill_style.corner_radius_bottom_right = 7
	_fever_fill_style.corner_radius_bottom_left = 7

	_fever_bar.add_theme_stylebox_override("background", fv_bg)
	_fever_bar.add_theme_stylebox_override("fill", _fever_fill_style)
	fv_vbox.add_child(_fever_bar)

	# Upper HUD Biome transition announcement pill ("TÚNEL METRO", "PUENTE ELEVADO", "AVENIDA CENTRAL")
	_biome_panel = PanelContainer.new()
	_biome_panel.name = "BiomeBanner"
	_biome_panel.visible = false
	_biome_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_biome_panel_style = _make_panel_style(Color(0.05, 0.08, 0.15, 0.88), Color("#F5C542"), 18, 28, 10)
	_biome_panel.add_theme_stylebox_override("panel", _biome_panel_style)
	_hud_root.add_child(_biome_panel)

	_biome_label = Label.new()
	_biome_label.text = "AVENIDA CENTRAL"
	_biome_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_biome_label.add_theme_font_size_override("font_size", 30)
	_biome_label.add_theme_color_override("font_color", Color("#FDE047"))
	_biome_label.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.10, 0.96))
	_biome_label.add_theme_constant_override("outline_size", 6)
	_biome_panel.add_child(_biome_label)

	# Near-Miss popup badge ("¡POR POCO! +25")
	_near_miss_panel = PanelContainer.new()
	_near_miss_panel.name = "NearMissBadge"
	_near_miss_panel.visible = false
	_near_miss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_near_miss_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.45, 0.10, 0.04, 0.92), Color("#FACC15"), 18, 26, 10))
	_hud_root.add_child(_near_miss_panel)

	_near_miss_label = Label.new()
	_near_miss_label.text = "¡POR POCO! +25"
	_near_miss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_near_miss_label.add_theme_font_size_override("font_size", 36)
	_near_miss_label.add_theme_color_override("font_color", Color("#FEF08A"))
	_near_miss_label.add_theme_color_override("font_outline_color", Color(0.18, 0.03, 0.02, 0.98))
	_near_miss_label.add_theme_constant_override("outline_size", 8)
	_near_miss_panel.add_child(_near_miss_label)

	# Animated bouncy/tilted Los Kaka's Sky Phrase label (upper sky zone, non-intrusive)
	_sky_phrase_label = Label.new()
	_sky_phrase_label.name = "SkyPhraseLabel"
	_sky_phrase_label.text = "¡DALE KAKA'S!"
	_sky_phrase_label.visible = false
	_sky_phrase_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky_phrase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sky_phrase_label.add_theme_font_size_override("font_size", 46)
	_sky_phrase_label.add_theme_color_override("font_color", Color("#FDE047"))
	_sky_phrase_label.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.15, 0.98))
	_sky_phrase_label.add_theme_constant_override("outline_size", 11)
	_hud_root.add_child(_sky_phrase_label)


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
	_gameover_root.color = Color(0.04, 0.05, 0.10, 0.82)
	_gameover_root.visible = false
	_root_control.add_child(_gameover_root)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gameover_root.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(820.0, 0.0)
	card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.07, 0.10, 0.18, 0.97), Color("#E84A4A"), 28, 42, 38))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	card.add_child(vbox)

	# Exact high-contrast main Game Over title: "WASHED"
	var title := Label.new()
	title.name = "GameOverTitle"
	title.text = "WASHED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 76)
	title.add_theme_color_override("font_color", Color("#FF4D4D"))
	title.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.08, 0.98))
	title.add_theme_constant_override("outline_size", 12)
	vbox.add_child(title)

	# Short rotating Los Kaka's quote directly below "WASHED"
	_go_quote_label = Label.new()
	_go_quote_label.name = "GameOverQuote"
	_go_quote_label.text = "¡LA GORDA!"
	_go_quote_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_go_quote_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_go_quote_label.add_theme_font_size_override("font_size", 32)
	_go_quote_label.add_theme_color_override("font_color", Color("#FDE047"))
	vbox.add_child(_go_quote_label)

	_go_char_label = Label.new()
	_go_char_label.text = "KITO #10"
	_go_char_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_go_char_label.add_theme_font_size_override("font_size", 24)
	_go_char_label.add_theme_color_override("font_color", Color(0.84, 0.90, 0.98, 0.90))
	vbox.add_child(_go_char_label)

	_go_record_badge = PanelContainer.new()
	_go_record_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_go_record_badge.visible = false
	_go_record_badge.add_theme_stylebox_override("panel", _make_panel_style(Color(0.55, 0.36, 0.02, 0.95), Color("#FDE047"), 18, 28, 10))
	vbox.add_child(_go_record_badge)

	var rec_lbl := Label.new()
	rec_lbl.text = "¡NUEVO RÉCORD!"
	rec_lbl.add_theme_font_size_override("font_size", 30)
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


## Pre-builds a lightweight pool of 3 school exam-sheet Control cards (reused on every Grade 7 pickup).
func _build_grade_seven_exam_burst() -> void:
	_exam_burst_container = Control.new()
	_exam_burst_container.name = "GradeSevenExamBurst"
	_exam_burst_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_exam_burst_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exam_burst_container.visible = false
	_root_control.add_child(_exam_burst_container)

	_exam_card_pool.clear()
	for i in range(EXAM_BURST_CARDS):
		var card := PanelContainer.new()
		card.name = "ExamSheetCard_%d" % i
		card.visible = false
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.custom_minimum_size = Vector2(280.0, 192.0)

		var paper := StyleBoxFlat.new()
		paper.bg_color = Color(0.99, 0.982, 0.945, 0.98)
		paper.border_width_left = 2
		paper.border_width_top = 2
		paper.border_width_right = 2
		paper.border_width_bottom = 2
		paper.border_color = Color(0.70, 0.74, 0.82, 1.0)
		paper.corner_radius_top_left = 8
		paper.corner_radius_top_right = 8
		paper.corner_radius_bottom_right = 8
		paper.corner_radius_bottom_left = 8
		paper.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
		paper.shadow_size = 12
		paper.shadow_offset = Vector2(3.0, 6.0)
		card.add_theme_stylebox_override("panel", paper)

		var sheet := Control.new()
		sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
		sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(sheet)

		var drawer := GradeSevenSheetDrawer.new()
		drawer.set_anchors_preset(Control.PRESET_FULL_RECT)
		drawer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sheet.add_child(drawer)

		# Top-center subject title (Deutsch / Lenguaje / Mathematik / Historia / Geschichte / Ciencias / Biologie)
		var subject_lbl := Label.new()
		subject_lbl.name = "SubjectLabel"
		subject_lbl.text = EXAM_SUBJECTS[i % EXAM_SUBJECTS.size()]
		subject_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
		subject_lbl.offset_left = 28.0
		subject_lbl.offset_right = -82.0
		subject_lbl.offset_top = 12.0
		subject_lbl.offset_bottom = 48.0
		subject_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		subject_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		subject_lbl.add_theme_font_size_override("font_size", 25)
		subject_lbl.add_theme_color_override("font_color", Color(0.08, 0.14, 0.28, 1.0))
		sheet.add_child(subject_lbl)

		# Top-right bold red "7,0" centered inside the hand-drawn red circle
		var grade_lbl := Label.new()
		grade_lbl.name = "GradeSevenLabel"
		grade_lbl.text = "7,0"
		grade_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		grade_lbl.offset_left = -82.0
		grade_lbl.offset_right = -10.0
		grade_lbl.offset_top = 18.0
		grade_lbl.offset_bottom = 70.0
		grade_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		grade_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		grade_lbl.add_theme_font_size_override("font_size", 32)
		grade_lbl.add_theme_color_override("font_color", Color(0.88, 0.06, 0.08, 1.0))
		grade_lbl.add_theme_color_override("font_outline_color", Color(1.0, 0.97, 0.94, 0.95))
		grade_lbl.add_theme_constant_override("outline_size", 3)
		sheet.add_child(grade_lbl)

		# Neat exam body notes on ruled lines
		var body_lbl := Label.new()
		body_lbl.name = "ExamBodyLabel"
		body_lbl.text = "Prueba Escolar · ¡Crack!\n+200 PTS"
		body_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		body_lbl.offset_left = 34.0
		body_lbl.offset_right = -14.0
		body_lbl.offset_top = -112.0
		body_lbl.offset_bottom = -14.0
		body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body_lbl.add_theme_font_size_override("font_size", 17)
		body_lbl.add_theme_color_override("font_color", Color(0.18, 0.28, 0.48, 0.90))
		sheet.add_child(body_lbl)

		_exam_burst_container.add_child(card)
		_exam_card_pool.append({
			"card": card,
			"subject_label": subject_lbl,
			"grade_label": grade_lbl,
			"body_label": body_lbl,
			"tween": null,
		})


func _build_callout_banner() -> void:
	_callout_panel = PanelContainer.new()
	_callout_panel.name = "UnifiedCalloutBanner"
	_callout_panel.visible = false
	_callout_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_callout_panel_style = _make_panel_style(Color(0.05, 0.10, 0.22, 0.92), Color("#F5C542"), 20, 30, 14)
	_callout_panel.add_theme_stylebox_override("panel", _callout_panel_style)

	_callout_label = Label.new()
	_callout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout_label.add_theme_font_size_override("font_size", 40)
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

extends Node3D
class_name RunnerController

## Mixamo FBX runner controller for Surfers Kaka's Edition V2 (Godot 4.8 Mobile Vulkan).
## Features:
##   - Original clean Mixamo runner_run.fbx with 100% solid opaque PBR materials
##     (TRANSPARENCY_DISABLED on body/clothes, ALPHA_SCISSOR 0.45 only on hair/lashes)
##     and optional `model_path` support in CharactersConfig.gd for future Mixamo FBX models
##   - 5 selectable Los Kaka's characters with real passives & character-colored particle trail
##   - Rock-solid MENU / PLAYING / PAUSED / GAME_OVER state machine with clean (0, 0, 0) reset,
##     50 m clear track showcase, subtle <= +/-6 deg front-3/4 menu pan, and warm fill light
##   - Agile 20 -> 36 m/s speed ramp with preserved Fire speed-return fix
##   - Camera Juice (roll +/-3.5 deg, landing impulse, 0.14 s micro-shake), Near-Miss ("¡POR POCO!"),
##     Fiebre Kaka's x2 (12 actions -> 8 s double points + golden border + speed lines + FOV),
##     and randomized animated Los Kaka's phrases in the upper sky.

enum GameState {
	MENU = 0,
	PLAYING = 1,
	PAUSED = 2,
	GAME_OVER = 3,
}

const RUN_FBX_PATH: String = "res://assets/models/runner_run.fbx"
const JUMP_FBX_PATH: String = "res://assets/models/runner_jump.fbx"
const ROLL_FBX_PATH: String = "res://assets/models/runner_roll.fbx"

const TARGET_HEIGHT_M: float = 1.82
const LANE_WIDTH: float = 3.0
const MIN_LANE: int = -1
const MAX_LANE: int = 1

const LANE_LERP_SPEED: float = 17.5
const JUMP_VELOCITY: float = 14.8
const GRAVITY: float = 31.5
const FAST_DROP_GRAVITY: float = 64.0
const ROLL_DURATION: float = 0.68
const SWIPE_THRESHOLD_PX: float = 42.0

const INITIAL_SPEED: float = 20.0
const MAX_SPEED: float = 36.0
const MAX_SPEED_DISTANCE_M: float = 1600.0
const FIRE_SPEED_MULT: float = 1.45
const FIRE_FOV_BONUS: float = 6.0
const FIRE_RECOVERY_DURATION: float = 0.30
const FEVER_DURATION: float = 8.0
const FEVER_BASE_ACTIONS: int = 12
const FEVER_FOV_BONUS: float = 5.5
const RUN_ANIM_SPEED_MIN: float = 1.24
const RUN_ANIM_SPEED_MAX: float = 1.78
const FOV_MIN: float = 68.0
const FOV_MAX: float = 78.0
const FOV_LERP_SPEED: float = 5.5
const PROBE_SYNC_INTERVAL_M: float = 40.0
const PROBE_HEIGHT_Y: float = 11.0
const PROBE_FORWARD_OFFSET_Z: float = -36.0
const SHIELD_INVULN_DURATION: float = 1.2
const MENU_FILL_LIGHT_ENERGY: float = 1.15
const MENU_CAM_RADIUS: float = 4.30
const MENU_CAM_BASE_ANGLE_DEG: float = 15.5
const MENU_CAM_MAX_SWAY_DEG: float = 5.5
const MENU_CAM_HEIGHT_Y: float = 1.38
const MENU_CAM_LOOK_Y: float = 0.78
const CAM_MAX_ROLL_DEG: float = 3.5

@export var world_builder_path: NodePath = NodePath("../WorldBuilder")
@export var camera_path: NodePath = NodePath("../MainCamera")
@export var status_label_path: NodePath = NodePath("../HUD/TopBar/VBox/StatusLabel")
@export var reflection_probe_path: NodePath = NodePath("../ReflectionProbe")
@export var collectibles_path: NodePath = NodePath("../CollectiblesManager")
@export var power_ups_manager_path: NodePath = NodePath("../PowerUpsManager")
@export var game_ui_path: NodePath = NodePath("../HUD")
@export var menu_fill_light_path: NodePath = NodePath("../MenuFrontFillLight")

var camera_override: bool = false

var _world_builder: WorldBuilder
var _camera: Camera3D
var _status_label: Label
var _reflection_probe: ReflectionProbe
var _collectibles: CollectiblesManager
var _powerups: PowerUpsManager
var _game_ui: GameUI
var _menu_fill_light: DirectionalLight3D
var _menu_light_tween: Tween
var _menu_hidden_billboards: Array[Node3D] = []

var _visual_root: Node3D
var _model_root: Node3D
var _loaded_model_path: String = ""
var _anim_player: AnimationPlayer
var _shield_ring: MeshInstance3D
var _accent_trail: GPUParticles3D
var _accent_trail_mat: StandardMaterial3D

# State machine & character data
var _game_state: int = GameState.MENU
var _character_index: int = 0
var _character_data: Dictionary = {}
var _menu_time: float = 0.0
var _crash_callout_idx: int = 0
var _rng := RandomNumberGenerator.new()

var _current_lane: int = 0
var _target_x: float = 0.0
var _vertical_velocity: float = 0.0
var _is_grounded: bool = true
var _is_rolling: bool = false
var _roll_timer: float = 0.0
var _fast_dropping: bool = false
var _bank_angle: float = 0.0
var _current_speed: float = INITIAL_SPEED
var _speed_ramp_origin_dist: float = 0.0
var _fire_active: bool = false
var _fire_speed_mult: float = 1.0
var _fire_recovery_tween: Tween
var _fire_recovery_active: bool = false
var _score: int = 0
var _has_shield: bool = false
var _invuln_timer: float = 0.0
var _last_probe_refresh_dist: float = 0.0
var _last_probe_sync_z: float = 0.0
var _probe_rebake_frames: int = 0

# Adrenaline: Camera juice, Near-Miss, Fiebre Kaka's x2, Sky Phrases
var _cam_roll: float = 0.0
var _cam_landing_dip: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.14
var _shake_intensity: float = 0.0
var _recent_dodge_timer: float = 0.0
var _fever_active: bool = false
var _fever_timer: float = 0.0
var _fever_actions: int = 0
var _sky_phrase_cooldown: float = 2.0
var _last_sky_quote_idx: int = -1

var _touch_active: bool = false
var _touch_start: Vector2 = Vector2.ZERO
var _touch_consumed: bool = false


func _ready() -> void:
	_rng.randomize()

	_world_builder = get_node_or_null(world_builder_path) as WorldBuilder
	_camera = get_node_or_null(camera_path) as Camera3D
	_status_label = get_node_or_null(status_label_path) as Label
	_reflection_probe = get_node_or_null(reflection_probe_path) as ReflectionProbe
	_collectibles = get_node_or_null(collectibles_path) as CollectiblesManager
	_powerups = get_node_or_null(power_ups_manager_path) as PowerUpsManager
	_game_ui = get_node_or_null(game_ui_path) as GameUI
	_menu_fill_light = get_node_or_null(menu_fill_light_path) as DirectionalLight3D

	_visual_root = Node3D.new()
	_visual_root.name = "RunnerVisual"
	# Mixamo FBX faces +Z by default; rotate 180 deg around Y to face -Z down the viaduct
	_visual_root.rotation.y = PI
	add_child(_visual_root)

	_build_shield_ring()
	_build_accent_trail()

	if _world_builder != null and not _world_builder.biome_changed.is_connected(_on_biome_changed):
		_world_builder.biome_changed.connect(_on_biome_changed)

	if _game_ui != null:
		_character_index = _game_ui.get_selected_character_index()
		_game_ui.play_pressed.connect(_on_ui_play_pressed)
		_game_ui.character_changed.connect(_on_ui_character_changed)
		_game_ui.pause_pressed.connect(_on_ui_pause_pressed)
		_game_ui.resume_pressed.connect(_on_ui_resume_pressed)
		_game_ui.restart_pressed.connect(_on_ui_restart_pressed)
		_game_ui.exit_to_menu_pressed.connect(_on_ui_exit_to_menu_pressed)

	apply_character(_character_index)
	_init_reflection_probe_tracking()
	enter_menu_state(true)


# ==============================================================================
# STATE MACHINE (MENU / PLAYING / PAUSED / GAME_OVER)
# ==============================================================================

func get_game_state() -> int:
	return _game_state


func enter_menu_state(snap_camera: bool = true) -> void:
	_game_state = GameState.MENU
	_menu_time = 0.0
	_current_lane = 0
	_target_x = 0.0
	position = Vector3.ZERO
	_vertical_velocity = 0.0
	_is_grounded = true
	_is_rolling = false
	_roll_timer = 0.0
	_fast_dropping = false
	_bank_angle = 0.0
	_cam_roll = 0.0
	_cam_landing_dip = 0.0
	_shake_timer = 0.0
	_shake_intensity = 0.0
	_recent_dodge_timer = 0.0
	_invuln_timer = 0.0
	_fever_active = false
	_fever_timer = 0.0
	_fever_actions = 0
	_reset_fire_speed_state(false, 0.0)
	_has_shield = bool(_character_data.get("starts_with_shield", false))
	_update_shield_visual()
	_update_trail_visual(false)
	_visual_root.position = Vector3.ZERO
	_visual_root.rotation = Vector3(0.0, PI, 0.0)

	# Clean first 50 m of track (Z from +15 to -45) on all 3 lanes & restore Golden Hour showcase
	if _world_builder != null:
		_world_builder.set_scroll_speed(INITIAL_SPEED)
		_world_builder.prepare_menu_showcase()
	if _collectibles != null:
		_collectibles.set_paused(false)
		_collectibles.set_playing(false)
	if _powerups != null:
		_powerups.set_paused(false)
		_powerups.set_playing(false)

	if _anim_player != null:
		_anim_player.speed_scale = 0.72
		_play_anim("Run", 0.08)

	_set_menu_fill_light_active(true, snap_camera)
	_menu_hidden_billboards.clear()
	_set_menu_billboards_hidden(true)

	if _game_ui != null:
		_game_ui.show_menu()

	if snap_camera and not camera_override:
		_snap_menu_camera()


func start_new_run() -> void:
	_rng.randomize()
	_game_state = GameState.PLAYING
	_score = 0
	_current_lane = 0
	_target_x = 0.0
	position = Vector3.ZERO
	_vertical_velocity = 0.0
	_is_grounded = true
	_is_rolling = false
	_roll_timer = 0.0
	_fast_dropping = false
	_bank_angle = 0.0
	_cam_roll = 0.0
	_cam_landing_dip = 0.0
	_shake_timer = 0.0
	_shake_intensity = 0.0
	_recent_dodge_timer = 0.0
	_invuln_timer = 0.0
	_fever_active = false
	_fever_timer = 0.0
	_fever_actions = 0
	_sky_phrase_cooldown = _rng.randf_range(2.2, 3.2)
	_reset_fire_speed_state(false, 0.0)
	_has_shield = bool(_character_data.get("starts_with_shield", false))
	_update_shield_visual()
	_update_trail_visual(true)
	_visual_root.position = Vector3.ZERO
	_visual_root.rotation = Vector3(0.0, PI, 0.0)

	_set_menu_fill_light_active(false, false)
	_set_menu_billboards_hidden(false)

	if _world_builder != null:
		_world_builder.set_scroll_speed(INITIAL_SPEED)
		_world_builder.reset_world_for_new_run()
	if _collectibles != null:
		_collectibles.reset_for_new_run()
	if _powerups != null:
		_powerups.reset_for_new_run()

	if _anim_player != null:
		_anim_player.speed_scale = RUN_ANIM_SPEED_MIN
		_play_anim("Run", 0.10)

	if _camera != null and not camera_override:
		_camera.fov = FOV_MIN
		_camera.position = Vector3(0.0, 2.35, 4.95)
		_camera.look_at(Vector3(0.0, 1.55, -18.0), Vector3.UP)

	if _game_ui != null:
		_game_ui.show_playing()
		_game_ui.update_fever_hud(false, 0.0, 0, _get_fever_target_actions(), 0.0)
		if _has_shield:
			_game_ui.show_callout("¡ESCUDO MIGUEL #9 ACTIVO!", Color("#38BDF8"))


func pause_game() -> void:
	if _game_state != GameState.PLAYING:
		return
	_game_state = GameState.PAUSED
	_update_trail_visual(false)
	if _world_builder != null:
		_world_builder.set_paused(true)
	if _collectibles != null:
		_collectibles.set_paused(true)
	if _powerups != null:
		_powerups.set_paused(true)
	if _anim_player != null:
		_anim_player.pause()
	if _game_ui != null:
		_game_ui.show_pause()


func resume_game() -> void:
	if _game_state != GameState.PAUSED:
		return
	_game_state = GameState.PLAYING
	_update_trail_visual(true)
	if _world_builder != null:
		_world_builder.set_paused(false)
	if _collectibles != null:
		_collectibles.set_paused(false)
	if _powerups != null:
		_powerups.set_paused(false)
	if _anim_player != null:
		_anim_player.play()
	if _game_ui != null:
		_game_ui.show_playing()


func trigger_game_over() -> void:
	if _game_state == GameState.GAME_OVER:
		return
	_game_state = GameState.GAME_OVER
	Input.vibrate_handheld(180)
	_fever_active = false
	_fever_timer = 0.0
	_fever_actions = 0
	_update_trail_visual(false)
	_reset_fire_speed_state(false, 0.0)

	if _world_builder != null:
		_world_builder.set_scroll_speed(INITIAL_SPEED)
		_world_builder.set_scrolling_active(false)
	if _collectibles != null:
		_collectibles.set_playing(false)
	if _powerups != null:
		_powerups.set_playing(false)
	if _anim_player != null:
		_anim_player.speed_scale = RUN_ANIM_SPEED_MIN
		_anim_player.pause()

	var dist_m: int = int(_world_builder.get_distance_traveled()) if _world_builder != null else 0
	var quote: String = CharactersConfig.get_game_over_quote(_crash_callout_idx)
	_crash_callout_idx += 1

	if _game_ui != null:
		var is_new_record: bool = _game_ui.record_run_result(_score, dist_m)
		_game_ui.show_game_over(_score, dist_m, is_new_record, quote)


## Called explicitly by PowerUpsManager when Fire Mode activates or refreshes (never stacks speed).
func on_fire_powerup_started() -> void:
	if _fire_recovery_tween != null and _fire_recovery_tween.is_valid():
		_fire_recovery_tween.kill()
	_fire_recovery_active = false
	_fire_active = true
	_fire_speed_mult = FIRE_SPEED_MULT


## Called explicitly by PowerUpsManager when Fire Mode expires or clears:
## restores exact initial base run speed (INITIAL_SPEED) without stuck speed ramp or boost.
func on_fire_powerup_ended(smooth_recovery: bool = true) -> void:
	var cur_dist: float = _world_builder.get_distance_traveled() if _world_builder != null else 0.0
	_reset_fire_speed_state(smooth_recovery, cur_dist)


func _reset_fire_speed_state(smooth_recovery: bool, ramp_origin_dist: float) -> void:
	if _fire_recovery_tween != null and _fire_recovery_tween.is_valid():
		_fire_recovery_tween.kill()
	_fire_recovery_active = false
	_fire_active = false
	_fire_speed_mult = 1.0
	_speed_ramp_origin_dist = maxf(0.0, ramp_origin_dist)
	_current_speed = INITIAL_SPEED
	if _world_builder != null:
		_world_builder.set_scroll_speed(INITIAL_SPEED)

	if smooth_recovery and _game_state == GameState.PLAYING:
		_fire_recovery_active = true
		_fire_recovery_tween = create_tween()
		_fire_recovery_tween.set_parallel(true)
		if _camera != null and not camera_override:
			_fire_recovery_tween.tween_property(_camera, "fov", FOV_MIN, FIRE_RECOVERY_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if _anim_player != null:
			_fire_recovery_tween.tween_property(_anim_player, "speed_scale", RUN_ANIM_SPEED_MIN, FIRE_RECOVERY_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_fire_recovery_tween.chain().tween_callback(func() -> void:
			_fire_recovery_active = false
		)
	else:
		if _anim_player != null and _game_state == GameState.PLAYING:
			_anim_player.speed_scale = RUN_ANIM_SPEED_MIN


func _set_menu_fill_light_active(active: bool, immediate: bool) -> void:
	if _menu_fill_light == null:
		return
	if _menu_light_tween != null and _menu_light_tween.is_valid():
		_menu_light_tween.kill()
	if immediate:
		_menu_fill_light.visible = active
		_menu_fill_light.light_energy = MENU_FILL_LIGHT_ENERGY if active else 0.0
		return
	if active:
		_menu_fill_light.visible = true
		_menu_light_tween = create_tween()
		_menu_light_tween.tween_property(_menu_fill_light, "light_energy", MENU_FILL_LIGHT_ENERGY, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_menu_light_tween = create_tween()
		_menu_light_tween.tween_property(_menu_fill_light, "light_energy", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_menu_light_tween.tween_callback(func() -> void:
			if _menu_fill_light != null:
				_menu_fill_light.visible = false
		)


## Hides the right-side backdrop billboard ("COPA VOLEY LOS KAKA'S" in Segment_0) during MENU
## so the Start Menu title, subtitle, and RÉCORD badge read 100% cleanly over the sky.
func _set_menu_billboards_hidden(hidden: bool) -> void:
	if _world_builder == null:
		return
	if hidden:
		if _menu_hidden_billboards.is_empty():
			_collect_menu_backdrop_billboards(_world_builder)
		for node in _menu_hidden_billboards:
			if is_instance_valid(node):
				node.visible = false
	else:
		for node in _menu_hidden_billboards:
			if is_instance_valid(node):
				node.visible = true


func _collect_menu_backdrop_billboards(root: Node) -> void:
	for child in root.get_children():
		if child is Label3D:
			var l3 := child as Label3D
			var txt_u: String = l3.text.to_upper()
			var gpos: Vector3 = l3.global_position
			var is_menu_clash: bool = (txt_u.contains("COPA VOLEY") and gpos.z > 0.0) or (gpos.z > 6.0 and gpos.y > 7.5)
			if is_menu_clash:
				var parent_3d: Node3D = l3.get_parent() as Node3D
				var target: Node3D = parent_3d if parent_3d != null else l3
				if not _menu_hidden_billboards.has(target):
					_menu_hidden_billboards.append(target)
		else:
			_collect_menu_backdrop_billboards(child)


func _on_biome_changed(biome_name: String, accent_color: Color) -> void:
	if _game_state == GameState.PLAYING and _game_ui != null:
		_game_ui.show_biome_banner(biome_name, accent_color)


func _on_ui_play_pressed() -> void:
	start_new_run()


func _on_ui_character_changed(char_index: int) -> void:
	apply_character(char_index)


func _on_ui_pause_pressed() -> void:
	pause_game()


func _on_ui_resume_pressed() -> void:
	resume_game()


func _on_ui_restart_pressed() -> void:
	start_new_run()


func _on_ui_exit_to_menu_pressed() -> void:
	# Always snap cleanly back to MENU so camera never flies through trains/walls
	enter_menu_state(true)


# ==============================================================================
# CHARACTER ROSTER, CLEAN MIXAMO FBX LOADING & PASSIVE GETTERS
# ==============================================================================

func apply_character(char_index: int) -> void:
	_character_index = posmod(char_index, CharactersConfig.get_count())
	_character_data = CharactersConfig.get_character(_character_index)
	_has_shield = bool(_character_data.get("starts_with_shield", false))
	_update_shield_visual()

	var desired_model: String = String(_character_data.get("model_path", RUN_FBX_PATH))
	if desired_model == "":
		desired_model = RUN_FBX_PATH
	if _model_root == null or _loaded_model_path != desired_model:
		_load_mixamo_runner(desired_model)

	_update_trail_color()


func get_character_data() -> Dictionary:
	return _character_data


func get_capture_radius_mult() -> float:
	return float(_character_data.get("capture_radius_mult", 1.0))


func get_streak_step_reduction() -> int:
	return int(_character_data.get("streak_step_reduction", 0))


func get_food_points_mult() -> float:
	return float(_character_data.get("food_mult", 1.0))


func get_barca_ball_mult() -> float:
	return float(_character_data.get("barca_ball_mult", 1.0))


func get_voley_ball_mult() -> float:
	return float(_character_data.get("voley_ball_mult", 1.0))


func get_current_speed() -> float:
	return _current_speed


func is_fever_active() -> bool:
	return _fever_active


# ==============================================================================
# INPUT & MAIN LOOP
# ==============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			if key_ev.keycode == KEY_ESCAPE or key_ev.keycode == KEY_P:
				if _game_state == GameState.PLAYING:
					pause_game()
					return
				elif _game_state == GameState.PAUSED:
					resume_game()
					return
			if _game_state != GameState.PLAYING:
				return
			match key_ev.keycode:
				KEY_LEFT, KEY_A:
					_change_lane(-1)
				KEY_RIGHT, KEY_D:
					_change_lane(1)
				KEY_UP, KEY_W, KEY_SPACE:
					_trigger_jump()
				KEY_DOWN, KEY_S:
					_trigger_roll()
	elif _game_state == GameState.PLAYING:
		if event is InputEventScreenTouch:
			var touch_ev := event as InputEventScreenTouch
			if touch_ev.pressed:
				_touch_active = true
				_touch_consumed = false
				_touch_start = touch_ev.position
			else:
				_touch_active = false
				_touch_consumed = false
		elif event is InputEventScreenDrag:
			var drag_ev := event as InputEventScreenDrag
			if _touch_active and not _touch_consumed:
				var delta_vec: Vector2 = drag_ev.position - _touch_start
				if delta_vec.length() >= SWIPE_THRESHOLD_PX:
					_touch_consumed = true
					if absf(delta_vec.x) > absf(delta_vec.y):
						_change_lane(1 if delta_vec.x > 0.0 else -1)
					else:
						if delta_vec.y < 0.0:
							_trigger_jump()
						else:
							_trigger_roll()


func _process(delta: float) -> void:
	match _game_state:
		GameState.MENU:
			_menu_time += delta
			# Very subtle hero breathing angle (strictly <= +/-5 deg) on clean (0, 0, 0) floor
			position = Vector3.ZERO
			_visual_root.rotation.y = PI + sin(_menu_time * 0.55) * deg_to_rad(4.5)
			_visual_root.rotation.z = 0.0
			if not camera_override and _camera != null:
				_update_menu_camera(delta)
			return
		GameState.PAUSED, GameState.GAME_OVER:
			return

	# === PLAYING STATE ===
	if _invuln_timer > 0.0:
		_invuln_timer = maxf(0.0, _invuln_timer - delta)
	if _recent_dodge_timer > 0.0:
		_recent_dodge_timer = maxf(0.0, _recent_dodge_timer - delta)
	if _sky_phrase_cooldown > 0.0:
		_sky_phrase_cooldown = maxf(0.0, _sky_phrase_cooldown - delta)
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)

	# Fiebre Kaka's x2 timer update
	if _fever_active:
		_fever_timer -= delta
		if _fever_timer <= 0.0:
			_fever_active = false
			_fever_timer = 0.0
			_update_trail_color()

	# 0. Progressive agile speed curve (20 -> 36 m/s) with preserved Fire Mode exact return
	var dist_f: float = _world_builder.get_distance_traveled() if _world_builder != null else 0.0
	var pu_fire_now: bool = _powerups != null and _powerups.is_fire_active()
	if pu_fire_now and not _fire_active:
		on_fire_powerup_started()
	elif _fire_active and not pu_fire_now:
		on_fire_powerup_ended(true)

	var ramp_dist: float = maxf(0.0, dist_f - _speed_ramp_origin_dist)
	var dist_t: float = clampf(ramp_dist / MAX_SPEED_DISTANCE_M, 0.0, 1.0)
	var eased_t: float = 1.0 - pow(1.0 - dist_t, 1.45)
	var base_speed: float = lerpf(INITIAL_SPEED, MAX_SPEED, eased_t)
	_fire_speed_mult = FIRE_SPEED_MULT if _fire_active else 1.0
	_current_speed = base_speed * _fire_speed_mult
	if _world_builder != null:
		_world_builder.set_scroll_speed(_current_speed)
	var speed_t: float = clampf((base_speed - INITIAL_SPEED) / (MAX_SPEED - INITIAL_SPEED), 0.0, 1.0)

	# 1. Snappy horizontal lane tracking (Carlos #7 gets +25% lane agility) + body lean + camera roll
	var lane_mult: float = float(_character_data.get("lane_speed_mult", 1.0))
	var prev_x: float = position.x
	position.x = lerpf(position.x, _target_x, 1.0 - exp(-LANE_LERP_SPEED * lane_mult * delta))
	var lateral_vel: float = (position.x - prev_x) / maxf(delta, 0.0001)
	_bank_angle = lerpf(_bank_angle, clampf(-lateral_vel * 0.032, -0.26, 0.26), 1.0 - exp(-14.0 * delta))
	_visual_root.rotation.y = lerpf(_visual_root.rotation.y, PI, 1.0 - exp(-14.0 * delta))
	_visual_root.rotation.z = _bank_angle

	var max_roll_rad: float = deg_to_rad(CAM_MAX_ROLL_DEG)
	var target_roll: float = clampf(-lateral_vel * 0.0065, -max_roll_rad, max_roll_rad)
	_cam_roll = lerpf(_cam_roll, target_roll, 1.0 - exp(-11.0 * delta))
	_cam_landing_dip = lerpf(_cam_landing_dip, 0.0, 1.0 - exp(-10.0 * delta))

	# 2. Query walkable support height (viaduct deck, boarding ramp, or train roof)
	var support_y: float = 0.0
	if _world_builder != null:
		support_y = _world_builder.get_support_height(position.x, position.z, position.y)

	# 3. Vertical jump / roof landing physics + landing camera impulse
	if _is_grounded:
		if support_y < position.y - 0.35:
			_is_grounded = false
			_vertical_velocity = -1.5
		else:
			position.y = lerpf(position.y, support_y, 1.0 - exp(-24.0 * delta))
	else:
		var g: float = FAST_DROP_GRAVITY if _fast_dropping else GRAVITY
		_vertical_velocity -= g * delta
		position.y += _vertical_velocity * delta
		if position.y <= support_y and _vertical_velocity <= 0.0:
			var impact_speed: float = absf(_vertical_velocity)
			position.y = support_y
			_vertical_velocity = 0.0
			_is_grounded = true
			_cam_landing_dip = clampf(-impact_speed * 0.011, -0.22, -0.08)
			var landed_from_fast_drop: bool = _fast_dropping
			_fast_dropping = false
			if landed_from_fast_drop:
				_start_roll()
			elif not _is_rolling:
				_play_anim("Run", 0.09)

	# 4. Roll timer & recovery to Run loop
	if _is_rolling:
		_roll_timer -= delta
		if _roll_timer <= 0.0:
			_is_rolling = false
			if _is_grounded:
				_play_anim("Run", 0.10)

	# 4b. Sync Run animation speed proportionally with forward speed (+turbo boost in Fire Mode)
	if _anim_player != null and not _fire_recovery_active:
		if _is_grounded and not _is_rolling:
			var run_spd: float = lerpf(RUN_ANIM_SPEED_MIN, RUN_ANIM_SPEED_MAX, speed_t)
			if _fire_active:
				run_spd *= 1.28
			elif _fever_active:
				run_spd *= 1.08
			_anim_player.speed_scale = run_spd
		else:
			_anim_player.speed_scale = lerpf(1.16, 1.34, speed_t)

	# 4c. Real obstacle collision check (low/high barriers & train fronts)
	_check_world_collisions(_fire_active)
	if _game_state != GameState.PLAYING:
		return

	# 4d. Thrilling Near-Miss check ("¡POR POCO! +25")
	_check_near_miss_events()

	# 5. Update cinematic chase camera with roll, landing impulse, micro-shake & Fever/Fire FOV
	if not camera_override and _camera != null:
		_update_camera(delta, speed_t, _fire_active)

	# 5b. Keep ReflectionProbe synced to runner Z
	_update_dynamic_reflection_probe(dist_f)

	# 5c. Gently spin Miguel's active shield aura if present
	if _shield_ring != null and _shield_ring.visible:
		_shield_ring.rotation.y += 2.2 * delta

	# 6. Update HUD telemetry, power-up bar & Fiebre Kaka's x2 / speed-lines overlay
	var dist_m: int = int(dist_f)
	if _game_ui != null:
		var pu_name: String = ""
		var pu_ratio: float = 0.0
		var pu_col: Color = Color.WHITE
		if _powerups != null and _powerups.get_active_powerup() != PowerUpsManager.PowerUpType.NONE:
			pu_name = _powerups.get_active_display_name()
			var dur: float = maxf(_powerups.get_active_duration(), 0.01)
			pu_ratio = clampf(_powerups.get_active_time_remaining() / dur, 0.0, 1.0)
			pu_col = _powerups.get_active_accent_color()
		_game_ui.update_hud(_score, dist_m, _current_speed, _character_data, _has_shield, pu_name, pu_ratio, pu_col)

		var fever_ratio: float = clampf(_fever_timer / FEVER_DURATION, 0.0, 1.0) if _fever_active else 0.0
		var speed_lines: float = clampf((_current_speed - 26.0) / 14.0, 0.0, 0.72)
		if _fire_active:
			speed_lines = maxf(speed_lines, 0.85)
		_game_ui.update_fever_hud(_fever_active, fever_ratio, _fever_actions, _get_fever_target_actions(), speed_lines)

	if _status_label != null:
		var lane_name: String = ["LEFT", "CENTER", "RIGHT"][_current_lane + 1]
		var state_name: String = "ROOF" if position.y > 1.5 else ("ROLL" if _is_rolling else ("JUMP" if not _is_grounded else "RUN"))
		_status_label.text = "PTS %d · %d m · %d m/s · %s · %s" % [_score, dist_m, int(roundf(_current_speed)), lane_name, state_name]


func _check_world_collisions(fire_active: bool) -> void:
	if _world_builder == null:
		return
	var hit: Dictionary = _world_builder.check_obstacle_collision(position.x, position.y, position.z, _is_rolling)
	if hit.is_empty():
		return

	var kind: String = String(hit.get("kind", ""))
	var hit_pos: Vector3 = hit.get("world_pos", global_position + Vector3(0.0, 0.9, 0.0))
	var ice_active: bool = _powerups != null and _powerups.is_ice_active()

	if kind == "barrier":
		var barrier_entry: Dictionary = hit.get("barrier", {})
		# Ice Mode, Fire Mode, Miguel's starting shield, or active post-shield invulnerability -> smash cleanly!
		if ice_active or fire_active or _has_shield or _invuln_timer > 0.0:
			_world_builder.break_barrier(barrier_entry)
			var use_ice_shards: bool = ice_active or (not fire_active and _has_shield)
			if _powerups != null:
				_powerups.spawn_barrier_shatter_vfx(hit_pos, use_ice_shards)
			if not ice_active and not fire_active and _has_shield:
				_has_shield = false
				_invuln_timer = SHIELD_INVULN_DURATION
				_update_shield_visual()
			if _collectibles != null:
				_collectibles.add_bonus_points(25, "¡BARRERA REVENTADA!")
			trigger_camera_shake(0.24, 0.14)
			Input.vibrate_handheld(45)
			return
		trigger_game_over()
	elif kind == "train":
		if _invuln_timer > 0.0:
			return
		if _has_shield:
			# Consume Miguel's starting shield with 1.2 s invulnerability and hop safely onto train roof!
			_has_shield = false
			_invuln_timer = SHIELD_INVULN_DURATION
			_update_shield_visual()
			if _powerups != null:
				_powerups.spawn_barrier_shatter_vfx(hit_pos, true)
			if _game_ui != null:
				_game_ui.show_callout("¡ESCUDO SALVADOR!", Color("#38BDF8"))
			trigger_camera_shake(0.26, 0.14)
			_is_grounded = false
			_vertical_velocity = JUMP_VELOCITY * 1.15
			_play_anim("Jump", 0.06)
			Input.vibrate_handheld(60)
			return
		trigger_game_over()


func _check_near_miss_events() -> void:
	if _world_builder == null:
		return
	var nm: Dictionary = _world_builder.check_near_miss(
		position.x,
		position.y,
		position.z,
		_is_rolling,
		_recent_dodge_timer
	)
	if nm.is_empty():
		return

	var base_pts: int = int(nm.get("points", 25))
	var awarded_pts: int = base_pts * 2 if _fever_active else base_pts
	var kind: String = String(nm.get("kind", ""))

	add_score(base_pts)
	trigger_camera_shake(0.22 if kind == "moving_train" else 0.16, 0.14)
	Input.vibrate_handheld(32)
	if _game_ui != null:
		_game_ui.show_near_miss_popup("¡POR POCO! +%d" % awarded_pts)
	_try_trigger_sky_phrase(true)


func trigger_camera_shake(intensity: float = 0.18, duration: float = 0.14) -> void:
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_duration = maxf(duration, 0.05)
	_shake_timer = maxf(_shake_timer, _shake_duration)


func _get_fever_target_actions() -> int:
	return maxi(6, FEVER_BASE_ACTIONS - get_streak_step_reduction())


func _register_fever_action(amount: int = 1) -> void:
	if _fever_active or _game_state != GameState.PLAYING:
		return
	_fever_actions += amount
	if _fever_actions >= _get_fever_target_actions():
		_activate_fever_mode()


func _activate_fever_mode() -> void:
	_fever_active = true
	_fever_timer = FEVER_DURATION
	_fever_actions = 0
	_update_trail_color()
	trigger_camera_shake(0.22, 0.14)
	Input.vibrate_handheld(55)
	if _game_ui != null:
		_game_ui.show_callout("¡FIEBRE KAKA'S x2!", Color("#FACC15"))
	_try_trigger_sky_phrase(true)


func _try_trigger_sky_phrase(force_high_energy: bool = false) -> void:
	if _game_state != GameState.PLAYING or _game_ui == null:
		return
	if _sky_phrase_cooldown > 0.0:
		return
	if not force_high_energy and _rng.randf() > 0.52:
		return

	var count: int = CharactersConfig.SKY_ACTION_QUOTES.size()
	var idx: int = _rng.randi_range(0, count - 1)
	if idx == _last_sky_quote_idx:
		idx = (idx + 1) % count
	_last_sky_quote_idx = idx
	_sky_phrase_cooldown = _rng.randf_range(3.5, 5.0)

	var phrase: String = CharactersConfig.get_sky_action_quote(idx)
	var accent: Color = Color("#FDE047") if _fever_active else (_character_data.get("secondary_color", Color("#FDE047")) as Color).lightened(0.22)
	_game_ui.show_sky_phrase(phrase, accent)


func add_score(points: int) -> int:
	var final_pts: int = points
	if _game_state == GameState.PLAYING and points > 0:
		if _fever_active:
			final_pts = points * 2
		else:
			_register_fever_action(1)
	_score += final_pts
	return _score


func get_score() -> int:
	return _score


func get_chest_world_position() -> Vector3:
	var chest_y: float = 0.56 if _is_rolling else 1.06
	return global_position + Vector3(0.0, chest_y, -0.10)


func is_rolling() -> bool:
	return _is_rolling


func has_shield() -> bool:
	return _has_shield


# ==============================================================================
# ORIGINAL MIXAMO MODEL (100% OPAQUE PBR), SHIELD RING & ACCENT PARTICLE TRAIL
# ==============================================================================

func _build_shield_ring() -> void:
	_shield_ring = MeshInstance3D.new()
	_shield_ring.name = "MiguelShieldRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.58
	torus.outer_radius = 0.65
	torus.rings = 24
	torus.ring_segments = 8
	_shield_ring.mesh = torus
	_shield_ring.position = Vector3(0.0, 0.96, 0.0)
	_shield_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.78, 1.0, 0.55)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shield_ring.material_override = mat
	_shield_ring.visible = false
	add_child(_shield_ring)


func _update_shield_visual() -> void:
	if _shield_ring != null:
		_shield_ring.visible = _has_shield


func _build_accent_trail() -> void:
	_accent_trail = GPUParticles3D.new()
	_accent_trail.name = "CharacterAccentTrail"
	_accent_trail.position = Vector3(0.0, 0.22, 0.35)
	_accent_trail.amount = 22
	_accent_trail.lifetime = 0.36
	_accent_trail.emitting = false
	_accent_trail.local_coords = false

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(0.26, 0.14, 0.12)
	proc.direction = Vector3(0.0, 0.15, 1.0)
	proc.spread = 16.0
	proc.initial_velocity_min = 3.5
	proc.initial_velocity_max = 6.5
	proc.gravity = Vector3(0.0, 0.8, 0.0)
	proc.scale_min = 0.65
	proc.scale_max = 1.25
	_accent_trail.process_material = proc

	var draw_mesh := SphereMesh.new()
	draw_mesh.radius = 0.055
	draw_mesh.height = 0.11
	draw_mesh.radial_segments = 6
	draw_mesh.rings = 4

	_accent_trail_mat = StandardMaterial3D.new()
	_accent_trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_accent_trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_accent_trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_accent_trail_mat.albedo_color = Color(0.0, 0.30, 0.60, 0.72)
	draw_mesh.material = _accent_trail_mat
	_accent_trail.draw_pass_1 = draw_mesh
	_accent_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_accent_trail)


func _update_trail_color() -> void:
	if _accent_trail_mat == null:
		return
	var col: Color
	if _fever_active:
		col = Color(1.0, 0.84, 0.18, 0.88)
	else:
		var primary: Color = _character_data.get("primary_color", Color("#004D98"))
		var secondary: Color = _character_data.get("secondary_color", Color("#EDBB00"))
		col = primary.lerp(secondary, 0.35)
		col.a = 0.72
	_accent_trail_mat.albedo_color = col


func _update_trail_visual(active: bool) -> void:
	if _accent_trail != null:
		_accent_trail.emitting = active


func _load_mixamo_runner(model_path: String = RUN_FBX_PATH) -> void:
	var target_path: String = model_path if ResourceLoader.exists(model_path) else RUN_FBX_PATH
	var run_scene: PackedScene = load(target_path) as PackedScene
	if run_scene == null:
		push_error("RunnerController: Failed to load %s" % target_path)
		return

	if _model_root != null and is_instance_valid(_model_root):
		_model_root.queue_free()
		_model_root = null
		_anim_player = null

	_loaded_model_path = target_path
	_model_root = run_scene.instantiate() as Node3D
	_visual_root.add_child(_model_root)

	# Calibrate exact 1.82 m standing height and plant feet cleanly at y = 0
	var mesh_node: MeshInstance3D = _find_first_mesh(_model_root)
	if mesh_node != null and mesh_node.mesh != null:
		var aabb: AABB = mesh_node.mesh.get_aabb()
		if aabb.size.y > 0.05:
			var uniform_scale: float = TARGET_HEIGHT_M / aabb.size.y
			_model_root.scale = Vector3.ONE * uniform_scale
			_model_root.position.y = -aabb.position.y * uniform_scale

	# Preserve original Mixamo PBR materials enforced 100% solid/opaque (ALPHA_SCISSOR 0.45 only on hair/lashes)
	_configure_runner_materials_recursive(_model_root)

	# Build unified AnimationLibrary ("Run", "Jump", "Roll") on the runner's AnimationPlayer
	_anim_player = _find_animation_player(_model_root)
	if _anim_player == null:
		push_warning("RunnerController: AnimationPlayer not found in %s" % target_path)
		return

	var lib := AnimationLibrary.new()
	var run_clip: Animation = _extract_primary_clip(_anim_player)
	if run_clip != null:
		run_clip.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation("Run", run_clip)

	var jump_clip: Animation = _load_external_clip(JUMP_FBX_PATH)
	if jump_clip != null:
		jump_clip.loop_mode = Animation.LOOP_NONE
		lib.add_animation("Jump", jump_clip)

	var roll_clip: Animation = _load_external_clip(ROLL_FBX_PATH)
	if roll_clip != null:
		roll_clip.loop_mode = Animation.LOOP_NONE
		lib.add_animation("Roll", roll_clip)

	_anim_player.add_animation_library("runner", lib)
	_anim_player.speed_scale = RUN_ANIM_SPEED_MIN
	_play_anim("Run", 0.0)


func _configure_runner_materials_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if mesh_node.mesh != null:
			_configure_runner_materials(mesh_node)
	for child in node.get_children():
		_configure_runner_materials_recursive(child)


func _configure_runner_materials(mesh_node: MeshInstance3D) -> void:
	var mesh_name_l: String = mesh_node.name.to_lower()
	var array_mesh: ArrayMesh = mesh_node.mesh as ArrayMesh
	for surface_idx in range(mesh_node.mesh.get_surface_count()):
		var src_mat: Material = mesh_node.get_active_material(surface_idx)
		if src_mat == null:
			src_mat = mesh_node.mesh.surface_get_material(surface_idx)
		var mat: BaseMaterial3D
		if src_mat is StandardMaterial3D:
			mat = src_mat.duplicate() as StandardMaterial3D
		elif src_mat is BaseMaterial3D:
			mat = src_mat.duplicate() as BaseMaterial3D
		else:
			mat = StandardMaterial3D.new()
		_apply_opaque_rules(mat, mesh_name_l, array_mesh, surface_idx)
		mesh_node.set_surface_override_material(surface_idx, mat)


func _apply_opaque_rules(
	mat: BaseMaterial3D,
	mesh_name_l: String,
	array_mesh: ArrayMesh,
	surface_idx: int
) -> void:
	var mat_name_l: String = mat.resource_name.to_lower()
	var surf_name_l: String = array_mesh.surface_get_name(surface_idx).to_lower() if array_mesh != null else ""
	var combined_name: String = "%s %s %s" % [mesh_name_l, mat_name_l, surf_name_l]
	var is_cutout_hair: bool = (
		combined_name.contains("hair")
		or combined_name.contains("lash")
		or combined_name.contains("brow")
		or combined_name.contains("eyelash")
	)

	if is_cutout_hair:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.45
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	else:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
		mat.cull_mode = BaseMaterial3D.CULL_BACK
		mat.albedo_color.a = 1.0

	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if mat.albedo_texture == null and mat.albedo_color.get_luminance() < 0.25:
		mat.albedo_color = Color(
			mat.albedo_color.lightened(0.28).r,
			mat.albedo_color.lightened(0.28).g,
			mat.albedo_color.lightened(0.28).b,
			1.0 if not is_cutout_hair else mat.albedo_color.a
		)
	mat.roughness = clampf(mat.roughness, 0.35, 0.85)
	mat.metallic = minf(mat.metallic, 0.35)


# ==============================================================================
# REFLECTION PROBE, ANIMATIONS, MOVEMENT & CAMERAS
# ==============================================================================

func _init_reflection_probe_tracking() -> void:
	if _reflection_probe == null:
		return
	_reflection_probe.interior = false
	_reflection_probe.box_projection = true
	_reflection_probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	_reflection_probe.intensity = 1.15
	_reflection_probe.max_distance = 120.0
	_reflection_probe.size = Vector3(72.0, 44.0, 150.0)
	_reflection_probe.position = Vector3(0.0, PROBE_HEIGHT_Y, position.z + PROBE_FORWARD_OFFSET_Z)
	_last_probe_sync_z = position.z
	_last_probe_refresh_dist = _world_builder.get_distance_traveled() if _world_builder != null else 0.0
	_probe_rebake_frames = 0


func _update_dynamic_reflection_probe(dist_f: float) -> void:
	if _reflection_probe == null:
		return
	var target_z: float = position.z + PROBE_FORWARD_OFFSET_Z
	if absf(_reflection_probe.position.z - target_z) > 0.01:
		_reflection_probe.position.z = target_z

	if _probe_rebake_frames > 0:
		_probe_rebake_frames -= 1
		if _probe_rebake_frames == 0:
			_reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
		return

	var dist_delta: float = absf(dist_f - _last_probe_refresh_dist)
	var z_delta: float = absf(position.z - _last_probe_sync_z)
	if dist_delta >= PROBE_SYNC_INTERVAL_M or z_delta >= PROBE_SYNC_INTERVAL_M:
		_last_probe_refresh_dist = dist_f
		_last_probe_sync_z = position.z
		_reflection_probe.position = Vector3(0.0, PROBE_HEIGHT_Y, target_z)
		_reflection_probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
		_probe_rebake_frames = 1


func _extract_primary_clip(ap: AnimationPlayer) -> Animation:
	var preferred: PackedStringArray = ["mixamo_com", "Run", "run"]
	for name_candidate in preferred:
		if ap.has_animation(name_candidate):
			return ap.get_animation(name_candidate).duplicate(true) as Animation
	for anim_name in ap.get_animation_list():
		if anim_name != "RESET" and anim_name != "Take 001":
			return ap.get_animation(anim_name).duplicate(true) as Animation
	if ap.get_animation_list().size() > 0:
		return ap.get_animation(ap.get_animation_list()[0]).duplicate(true) as Animation
	return null


func _load_external_clip(fbx_path: String) -> Animation:
	var packed: PackedScene = load(fbx_path) as PackedScene
	if packed == null:
		return null
	var temp_root: Node = packed.instantiate()
	var temp_ap: AnimationPlayer = _find_animation_player(temp_root)
	var clip: Animation = null
	if temp_ap != null:
		clip = _extract_primary_clip(temp_ap)
	temp_root.free()
	return clip


func _find_first_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found: MeshInstance3D = _find_first_mesh(child)
		if found != null:
			return found
	return null


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found: AnimationPlayer = _find_animation_player(child)
		if found != null:
			return found
	return null


func _play_anim(clip_name: String, blend: float = 0.08) -> void:
	if _anim_player == null:
		return
	var full_name: String = "runner/" + clip_name
	if _anim_player.has_animation(full_name):
		_anim_player.play(full_name, blend)


func _change_lane(delta_lane: int) -> void:
	var next_lane: int = clampi(_current_lane + delta_lane, MIN_LANE, MAX_LANE)
	if next_lane == _current_lane:
		return
	var obstacle_near: bool = _world_builder != null and _world_builder.has_obstacle_close_ahead(position.x, position.z, 15.0)
	_current_lane = next_lane
	_target_x = float(_current_lane) * LANE_WIDTH
	_recent_dodge_timer = 0.45
	if obstacle_near:
		_try_trigger_sky_phrase(false)


func _trigger_jump() -> void:
	if not _is_grounded:
		return
	var obstacle_near: bool = _world_builder != null and _world_builder.has_obstacle_close_ahead(position.x, position.z, 13.0)
	_is_grounded = false
	_is_rolling = false
	_fast_dropping = false
	# Joaquin #8 gets +12% jump height (velocity scaled by sqrt(jump_mult))
	var jump_mult: float = float(_character_data.get("jump_mult", 1.0))
	_vertical_velocity = JUMP_VELOCITY * sqrt(jump_mult)
	_play_anim("Jump", 0.05)
	if obstacle_near:
		_try_trigger_sky_phrase(false)


func _trigger_roll() -> void:
	if not _is_grounded:
		_fast_dropping = true
		_vertical_velocity = minf(_vertical_velocity, -15.5)
		return
	_start_roll()


func _start_roll() -> void:
	_is_rolling = true
	_roll_timer = ROLL_DURATION
	_play_anim("Roll", 0.05)


func _compute_menu_camera_pos(time_sec: float) -> Vector3:
	# Clean front-3/4 angle with subtle pan strictly within +/-5.5 deg (never swinging into walls/trains)
	var angle_rad: float = deg_to_rad(MENU_CAM_BASE_ANGLE_DEG + sin(time_sec * 0.48) * MENU_CAM_MAX_SWAY_DEG)
	return Vector3(
		sin(angle_rad) * MENU_CAM_RADIUS,
		MENU_CAM_HEIGHT_Y,
		-cos(angle_rad) * MENU_CAM_RADIUS
	)


func _snap_menu_camera() -> void:
	if _camera == null:
		return
	_camera.fov = 50.0
	_camera.position = _compute_menu_camera_pos(0.0)
	_camera.look_at(Vector3(0.0, MENU_CAM_LOOK_Y, 0.0), Vector3.UP)


func _update_menu_camera(delta: float) -> void:
	var desired_pos: Vector3 = _compute_menu_camera_pos(_menu_time)
	var desired_look := Vector3(0.0, MENU_CAM_LOOK_Y, 0.0)
	var smooth: float = 1.0 - exp(-6.0 * delta)
	_camera.position = _camera.position.lerp(desired_pos, smooth)
	_camera.fov = lerpf(_camera.fov, 50.0, smooth)
	_camera.look_at(desired_look, Vector3.UP)


func _update_camera(delta: float, speed_t: float, fire_active: bool) -> void:
	var desired_pos := Vector3(
		position.x * 0.58,
		position.y + 2.35 + _cam_landing_dip,
		position.z + 4.95
	)
	var desired_look := Vector3(
		position.x * 0.25,
		position.y + 1.55 + _cam_landing_dip * 0.45,
		position.z - 18.0
	)
	var smooth: float = 1.0 - exp(-8.5 * delta)
	_camera.position = _camera.position.lerp(desired_pos, smooth)

	# Short adrenaline micro-shake (0.14 s) on Near-Miss, oncoming train pass, or barrier smash
	if _shake_timer > 0.0:
		var decay: float = clampf(_shake_timer / maxf(_shake_duration, 0.01), 0.0, 1.0)
		var mag: float = _shake_intensity * decay
		_camera.position += Vector3(
			_rng.randf_range(-mag, mag),
			_rng.randf_range(-mag * 0.85, mag * 0.85),
			0.0
		)

	if not _fire_recovery_active:
		var target_fov: float = lerpf(FOV_MIN, FOV_MAX, speed_t)
		if fire_active:
			target_fov += FIRE_FOV_BONUS
		if _fever_active:
			target_fov += FEVER_FOV_BONUS
		_camera.fov = lerpf(_camera.fov, target_fov, 1.0 - exp(-FOV_LERP_SPEED * delta))

	_camera.look_at(desired_look, Vector3.UP)
	if absf(_cam_roll) > 0.0002:
		_camera.rotate_object_local(Vector3.FORWARD, _cam_roll)

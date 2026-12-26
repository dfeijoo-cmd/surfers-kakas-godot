extends Node3D
class_name RunnerController

## Mixamo FBX runner controller for Surfers Kaka's Edition V2 (Godot 4.8 Mobile Vulkan).
## Supports:
##   - 5 selectable Los Kaka's characters with real-time BoneAttachment3D accessories,
##     opaque PBR outfit accent tinting, Spine2 back dorsal plaques, and unique passives
##   - Clean state machine: MENU (3D hero front-diagonal showcase), PLAYING, PAUSED, GAME_OVER
##   - 3-lane swipe & keyboard controls, roof landings, real barrier/train collisions,
##     Miguel #9 starting shield, and Fire / Ice / Grade 7.0 Power-Up integration.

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

const LANE_LERP_SPEED: float = 14.0
const JUMP_VELOCITY: float = 14.2
const GRAVITY: float = 28.5
const FAST_DROP_GRAVITY: float = 58.0
const ROLL_DURATION: float = 0.78
const SWIPE_THRESHOLD_PX: float = 42.0

const INITIAL_SPEED: float = 18.0
const MAX_SPEED: float = 32.0
const MAX_SPEED_DISTANCE_M: float = 1900.0
const FIRE_SPEED_MULT: float = 1.45
const FIRE_FOV_BONUS: float = 6.0
const RUN_ANIM_SPEED_MIN: float = 1.18
const RUN_ANIM_SPEED_MAX: float = 1.65
const FOV_MIN: float = 68.0
const FOV_MAX: float = 77.0
const FOV_LERP_SPEED: float = 5.0
const PROBE_SYNC_INTERVAL_M: float = 40.0
const PROBE_HEIGHT_Y: float = 11.0
const PROBE_FORWARD_OFFSET_Z: float = -36.0
const SHIELD_INVULN_DURATION: float = 1.2

const CRASH_CALLOUTS: PackedStringArray = [
	"¡WASHED!",
	"¡LA GORDA!",
]

@export var world_builder_path: NodePath = NodePath("../WorldBuilder")
@export var camera_path: NodePath = NodePath("../MainCamera")
@export var status_label_path: NodePath = NodePath("../HUD/TopBar/VBox/StatusLabel")
@export var reflection_probe_path: NodePath = NodePath("../ReflectionProbe")
@export var collectibles_path: NodePath = NodePath("../CollectiblesManager")
@export var power_ups_manager_path: NodePath = NodePath("../PowerUpsManager")
@export var game_ui_path: NodePath = NodePath("../HUD")

var camera_override: bool = false

var _world_builder: WorldBuilder
var _camera: Camera3D
var _status_label: Label
var _reflection_probe: ReflectionProbe
var _collectibles: CollectiblesManager
var _powerups: PowerUpsManager
var _game_ui: GameUI

var _visual_root: Node3D
var _model_root: Node3D
var _skeleton: Skeleton3D
var _anim_player: AnimationPlayer
var _shield_ring: MeshInstance3D

# Cached opaque surface materials + original base colors for clean real-time character tinting
var _tintable_materials: Array[Dictionary] = []

# Dynamic BoneAttachment3D / fallback accessory anchors
var _head_attach: Node3D
var _neck_attach: Node3D
var _spine2_attach: Node3D
var _left_forearm_attach: Node3D
var _right_forearm_attach: Node3D
var _active_accessory_nodes: Array[Node] = []

# State machine & character data
var _game_state: int = GameState.MENU
var _character_index: int = 0
var _character_data: Dictionary = {}
var _menu_time: float = 0.0
var _crash_callout_idx: int = 0

var _current_lane: int = 0
var _target_x: float = 0.0
var _vertical_velocity: float = 0.0
var _is_grounded: bool = true
var _is_rolling: bool = false
var _roll_timer: float = 0.0
var _fast_dropping: bool = false
var _bank_angle: float = 0.0
var _current_speed: float = INITIAL_SPEED
var _score: int = 0
var _has_shield: bool = false
var _invuln_timer: float = 0.0
var _last_probe_refresh_dist: float = 0.0
var _last_probe_sync_z: float = 0.0
var _probe_rebake_frames: int = 0

var _touch_active: bool = false
var _touch_start: Vector2 = Vector2.ZERO
var _touch_consumed: bool = false


func _ready() -> void:
	_world_builder = get_node_or_null(world_builder_path) as WorldBuilder
	_camera = get_node_or_null(camera_path) as Camera3D
	_status_label = get_node_or_null(status_label_path) as Label
	_reflection_probe = get_node_or_null(reflection_probe_path) as ReflectionProbe
	_collectibles = get_node_or_null(collectibles_path) as CollectiblesManager
	_powerups = get_node_or_null(power_ups_manager_path) as PowerUpsManager
	_game_ui = get_node_or_null(game_ui_path) as GameUI

	_visual_root = Node3D.new()
	_visual_root.name = "RunnerVisual"
	# Mixamo FBX faces +Z by default; rotate 180 deg around Y to face -Z down the viaduct
	_visual_root.rotation.y = PI
	add_child(_visual_root)

	_build_shield_ring()
	_load_mixamo_runner()
	_setup_bone_attachments()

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


func enter_menu_state(snap_camera: bool = false) -> void:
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
	_invuln_timer = 0.0
	_current_speed = INITIAL_SPEED
	_has_shield = bool(_character_data.get("starts_with_shield", false))
	_update_shield_visual()
	_visual_root.rotation = Vector3(0.0, PI, 0.0)

	if _world_builder != null:
		_world_builder.set_paused(false)
		_world_builder.set_scrolling_active(false)
	if _collectibles != null:
		_collectibles.set_paused(false)
		_collectibles.set_playing(false)
	if _powerups != null:
		_powerups.set_paused(false)
		_powerups.set_playing(false)

	if _anim_player != null:
		_anim_player.speed_scale = 0.72
		_play_anim("Run", 0.08)

	if _game_ui != null:
		_game_ui.show_menu()

	if snap_camera and not camera_override:
		_snap_menu_camera()


func start_new_run() -> void:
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
	_invuln_timer = 0.0
	_current_speed = INITIAL_SPEED
	_has_shield = bool(_character_data.get("starts_with_shield", false))
	_update_shield_visual()
	_visual_root.rotation = Vector3(0.0, PI, 0.0)

	if _world_builder != null:
		_world_builder.set_scroll_speed(_current_speed)
		_world_builder.reset_world_for_new_run()
	if _collectibles != null:
		_collectibles.reset_for_new_run()
	if _powerups != null:
		_powerups.reset_for_new_run()

	if _anim_player != null:
		_anim_player.speed_scale = RUN_ANIM_SPEED_MIN
		_play_anim("Run", 0.10)

	if _game_ui != null:
		_game_ui.show_playing()
		if _has_shield:
			_game_ui.show_callout("¡ESCUDO MIGUEL #9 ACTIVO!", Color("#38BDF8"))


func pause_game() -> void:
	if _game_state != GameState.PLAYING:
		return
	_game_state = GameState.PAUSED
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

	if _world_builder != null:
		_world_builder.set_scrolling_active(false)
	if _collectibles != null:
		_collectibles.set_playing(false)
	if _powerups != null:
		_powerups.set_playing(false)
	if _anim_player != null:
		_anim_player.pause()

	var dist_m: int = int(_world_builder.get_distance_traveled()) if _world_builder != null else 0
	var callout: String = CRASH_CALLOUTS[_crash_callout_idx % CRASH_CALLOUTS.size()]
	_crash_callout_idx += 1

	if _game_ui != null:
		var is_new_record: bool = _game_ui.record_run_result(_score, dist_m)
		_game_ui.show_callout(callout, Color("#E84A4A"))
		_game_ui.show_game_over(_score, dist_m, is_new_record, callout)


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
	enter_menu_state(false)


# ==============================================================================
# CHARACTER ROSTER, ACCESSORIES & PASSIVE GETTERS
# ==============================================================================

func apply_character(char_index: int) -> void:
	_character_index = posmod(char_index, CharactersConfig.get_count())
	_character_data = CharactersConfig.get_character(_character_index)
	_has_shield = bool(_character_data.get("starts_with_shield", false))
	_update_shield_visual()
	_apply_character_outfit_tint()
	_rebuild_character_accessories()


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
			# Gentle hero turntable sway so accessories & outfit shine in the 3D Start Menu
			_visual_root.rotation.y = PI + sin(_menu_time * 0.72) * 0.36
			_visual_root.rotation.z = 0.0
			if not camera_override and _camera != null:
				_update_menu_camera(delta)
			return
		GameState.PAUSED, GameState.GAME_OVER:
			return

	# === PLAYING STATE ===
	if _invuln_timer > 0.0:
		_invuln_timer = maxf(0.0, _invuln_timer - delta)

	# 0. Smooth progressive forward speed curve (+45% turbo when Fire Mode is active!)
	var dist_f: float = _world_builder.get_distance_traveled() if _world_builder != null else 0.0
	var dist_t: float = clampf(dist_f / MAX_SPEED_DISTANCE_M, 0.0, 1.0)
	var eased_t: float = 1.0 - pow(1.0 - dist_t, 1.6)
	var base_speed: float = lerpf(INITIAL_SPEED, MAX_SPEED, eased_t)
	var fire_active: bool = _powerups != null and _powerups.is_fire_active()
	_current_speed = base_speed * (FIRE_SPEED_MULT if fire_active else 1.0)
	if _world_builder != null:
		_world_builder.set_scroll_speed(_current_speed)
	var speed_t: float = clampf((base_speed - INITIAL_SPEED) / (MAX_SPEED - INITIAL_SPEED), 0.0, 1.0)

	# 1. Smooth horizontal lane tracking (Carlos #7 gets +25% lane agility) + athletic body lean
	var lane_mult: float = float(_character_data.get("lane_speed_mult", 1.0))
	var prev_x: float = position.x
	position.x = lerpf(position.x, _target_x, 1.0 - exp(-LANE_LERP_SPEED * lane_mult * delta))
	var lateral_vel: float = (position.x - prev_x) / maxf(delta, 0.0001)
	_bank_angle = lerpf(_bank_angle, clampf(-lateral_vel * 0.035, -0.26, 0.26), 1.0 - exp(-12.0 * delta))
	_visual_root.rotation.y = lerpf(_visual_root.rotation.y, PI, 1.0 - exp(-12.0 * delta))
	_visual_root.rotation.z = _bank_angle

	# 2. Query walkable support height (viaduct deck, boarding ramp, or train roof)
	var support_y: float = 0.0
	if _world_builder != null:
		support_y = _world_builder.get_support_height(position.x, position.z, position.y)

	# 3. Vertical jump / roof landing physics
	if _is_grounded:
		if support_y < position.y - 0.35:
			_is_grounded = false
			_vertical_velocity = -1.5
		else:
			position.y = lerpf(position.y, support_y, 1.0 - exp(-22.0 * delta))
	else:
		var g: float = FAST_DROP_GRAVITY if _fast_dropping else GRAVITY
		_vertical_velocity -= g * delta
		position.y += _vertical_velocity * delta
		if position.y <= support_y and _vertical_velocity <= 0.0:
			position.y = support_y
			_vertical_velocity = 0.0
			_is_grounded = true
			var landed_from_fast_drop: bool = _fast_dropping
			_fast_dropping = false
			if landed_from_fast_drop:
				_start_roll()
			elif not _is_rolling:
				_play_anim("Run", 0.10)

	# 4. Roll timer & recovery to Run loop
	if _is_rolling:
		_roll_timer -= delta
		if _roll_timer <= 0.0:
			_is_rolling = false
			if _is_grounded:
				_play_anim("Run", 0.12)

	# 4b. Sync Run animation speed proportionally with forward speed (+turbo boost in Fire Mode)
	if _anim_player != null:
		if _is_grounded and not _is_rolling:
			var run_spd: float = lerpf(RUN_ANIM_SPEED_MIN, RUN_ANIM_SPEED_MAX, speed_t)
			if fire_active:
				run_spd *= 1.28
			_anim_player.speed_scale = run_spd
		else:
			_anim_player.speed_scale = lerpf(1.12, 1.28, speed_t)

	# 4c. Real obstacle collision check (low/high barriers & train fronts)
	_check_world_collisions(fire_active)
	if _game_state != GameState.PLAYING:
		return

	# 5. Update cinematic behind-the-shoulders chase camera (+6 deg FOV in Fire Mode)
	if not camera_override and _camera != null:
		_update_camera(delta, speed_t, fire_active)

	# 5b. Keep ReflectionProbe synced to runner Z
	_update_dynamic_reflection_probe(dist_f)

	# 5c. Gently spin Miguel's active shield aura if present
	if _shield_ring != null and _shield_ring.visible:
		_shield_ring.rotation.y += 2.2 * delta

	# 6. Update HUD telemetry & power-up bar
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
			_is_grounded = false
			_vertical_velocity = JUMP_VELOCITY * 1.15
			_play_anim("Jump", 0.06)
			Input.vibrate_handheld(60)
			return
		trigger_game_over()


func add_score(points: int) -> int:
	_score += points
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
# MIXAMO MODEL, OPAQUE PBR TINTING & BONEATTACHMENT3D ACCESSORIES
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


func _load_mixamo_runner() -> void:
	var run_scene: PackedScene = load(RUN_FBX_PATH) as PackedScene
	if run_scene == null:
		push_error("RunnerController: Failed to load %s" % RUN_FBX_PATH)
		return

	_model_root = run_scene.instantiate() as Node3D
	_visual_root.add_child(_model_root)

	# Calibrate exact 1.82 m standing height and plant feet at y = 0
	var mesh_node: MeshInstance3D = _find_first_mesh(_model_root)
	if mesh_node != null and mesh_node.mesh != null:
		var aabb: AABB = mesh_node.mesh.get_aabb()
		if aabb.size.y > 0.05:
			var uniform_scale: float = TARGET_HEIGHT_M / aabb.size.y
			_model_root.scale = Vector3.ONE * uniform_scale
			_model_root.position.y = -aabb.position.y * uniform_scale

	_skeleton = _find_skeleton(_model_root)

	# Recursively enforce 100% solid/opaque materials on every MeshInstance3D surface
	_tintable_materials.clear()
	_configure_runner_materials_recursive(_model_root)

	# Build unified AnimationLibrary ("Run", "Jump", "Roll") on the runner's AnimationPlayer
	_anim_player = _find_animation_player(_model_root)
	if _anim_player == null:
		push_warning("RunnerController: AnimationPlayer not found in runner_run.fbx")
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


func _setup_bone_attachments() -> void:
	_head_attach = _create_bone_anchor("Head", Vector3(0.0, 1.604, -0.011))
	_neck_attach = _create_bone_anchor("Neck", Vector3(0.0, 1.554, -0.030))
	_spine2_attach = _create_bone_anchor("Spine2", Vector3(0.0, 1.378, -0.022))
	_left_forearm_attach = _create_bone_anchor("LeftForeArm", Vector3(0.460, 1.462, -0.043))
	_right_forearm_attach = _create_bone_anchor("RightForeArm", Vector3(-0.460, 1.462, -0.043))


func _create_bone_anchor(keyword: String, fallback_pos: Vector3) -> Node3D:
	if _skeleton != null:
		var bone_name: String = _find_bone_name_matching(_skeleton, keyword)
		if bone_name != "":
			var ba := BoneAttachment3D.new()
			ba.name = "Attach_%s" % keyword
			ba.bone_name = bone_name
			_skeleton.add_child(ba)
			return ba
	# Clean fallback offset node if skeleton bone name differs
	var fallback := Node3D.new()
	fallback.name = "FallbackAttach_%s" % keyword
	fallback.position = fallback_pos
	if _model_root != null:
		_model_root.add_child(fallback)
	else:
		_visual_root.add_child(fallback)
	return fallback


func _find_bone_name_matching(sk: Skeleton3D, keyword: String) -> String:
	var key_l: String = keyword.to_lower()
	# Exact suffix match first (e.g., "mixamorig9_Head" beats "mixamorig9_HeadTop_End")
	for i in range(sk.get_bone_count()):
		var bn: String = sk.get_bone_name(i)
		var bn_l: String = bn.to_lower()
		if bn_l == key_l or bn_l.ends_with("_" + key_l) or bn_l.ends_with(":" + key_l):
			return bn
	# Fallback substring match
	for i in range(sk.get_bone_count()):
		var bn: String = sk.get_bone_name(i)
		if bn.to_lower().contains(key_l):
			return bn
	return ""


func _rebuild_character_accessories() -> void:
	for n in _active_accessory_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_active_accessory_nodes.clear()

	if _head_attach != null:
		var head_acc: Node3D = CharactersConfig.build_head_accessory(_character_data)
		if head_acc != null:
			_head_attach.add_child(head_acc)
			_active_accessory_nodes.append(head_acc)

	if _neck_attach != null:
		var neck_acc: Node3D = CharactersConfig.build_neck_accessory(_character_data)
		if neck_acc != null:
			_neck_attach.add_child(neck_acc)
			_active_accessory_nodes.append(neck_acc)

	if _spine2_attach != null:
		var dorsal: Node3D = CharactersConfig.build_dorsal_plaque(_character_data)
		if dorsal != null:
			_spine2_attach.add_child(dorsal)
			_active_accessory_nodes.append(dorsal)

	if _left_forearm_attach != null:
		var wb_l: Node3D = CharactersConfig.build_wristband_accessory(_character_data)
		if wb_l != null:
			_left_forearm_attach.add_child(wb_l)
			_active_accessory_nodes.append(wb_l)

	if _right_forearm_attach != null:
		var wb_r: Node3D = CharactersConfig.build_wristband_accessory(_character_data)
		if wb_r != null:
			_right_forearm_attach.add_child(wb_r)
			_active_accessory_nodes.append(wb_r)


func _apply_character_outfit_tint() -> void:
	var primary: Color = _character_data.get("primary_color", Color("#5A8FE0"))
	var secondary: Color = _character_data.get("secondary_color", Color("#F5C542"))
	for entry in _tintable_materials:
		var mat: BaseMaterial3D = entry["mat"]
		var base_col: Color = entry["base_color"]
		var is_secondary_surf: bool = bool(entry["is_secondary"])
		var blend_col: Color = primary if not is_secondary_surf else secondary
		var strength: float = 0.28 if is_secondary_surf else 0.16
		var tinted: Color = base_col.lerp(blend_col, strength)
		# Strictly enforce 100% opaque solid materials (NEVER re-enable transparency!)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
		mat.albedo_color = Color(tinted.r, tinted.g, tinted.b, 1.0)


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
		var is_cutout: bool = _apply_opaque_rules(mat, mesh_name_l, array_mesh, surface_idx)
		mesh_node.set_surface_override_material(surface_idx, mat)
		if not is_cutout:
			_tintable_materials.append({
				"mat": mat,
				"base_color": mat.albedo_color,
				"is_secondary": (surface_idx > 0),
			})


func _apply_opaque_rules(
	mat: BaseMaterial3D,
	mesh_name_l: String,
	array_mesh: ArrayMesh,
	surface_idx: int
) -> bool:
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
	return is_cutout_hair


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


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found: Skeleton3D = _find_skeleton(child)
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
	_current_lane = clampi(_current_lane + delta_lane, MIN_LANE, MAX_LANE)
	_target_x = float(_current_lane) * LANE_WIDTH


func _trigger_jump() -> void:
	if not _is_grounded:
		return
	_is_grounded = false
	_is_rolling = false
	_fast_dropping = false
	# Joaquin #8 gets +12% jump height (velocity scaled by sqrt(jump_mult))
	var jump_mult: float = float(_character_data.get("jump_mult", 1.0))
	_vertical_velocity = JUMP_VELOCITY * sqrt(jump_mult)
	_play_anim("Jump", 0.06)


func _trigger_roll() -> void:
	if not _is_grounded:
		_fast_dropping = true
		_vertical_velocity = minf(_vertical_velocity, -14.0)
		return
	_start_roll()


func _start_roll() -> void:
	_is_rolling = true
	_roll_timer = ROLL_DURATION
	_play_anim("Roll", 0.06)


func _snap_menu_camera() -> void:
	if _camera == null:
		return
	_camera.fov = 54.0
	# Heroic front-diagonal portrait framing showcasing the runner's face, accessories & city skyline
	_camera.position = Vector3(1.55, 1.48, -3.15)
	_camera.look_at(Vector3(0.0, 1.08, 0.0), Vector3.UP)


func _update_menu_camera(delta: float) -> void:
	var desired_pos := Vector3(1.55 + sin(_menu_time * 0.45) * 0.25, 1.48, -3.15)
	var desired_look := Vector3(0.0, 1.08, 0.0)
	var smooth: float = 1.0 - exp(-5.0 * delta)
	_camera.position = _camera.position.lerp(desired_pos, smooth)
	_camera.fov = lerpf(_camera.fov, 54.0, smooth)
	_camera.look_at(desired_look, Vector3.UP)


func _update_camera(delta: float, speed_t: float, fire_active: bool) -> void:
	var desired_pos := Vector3(
		position.x * 0.58,
		position.y + 2.35,
		position.z + 4.95
	)
	var desired_look := Vector3(
		position.x * 0.25,
		position.y + 1.55,
		position.z - 18.0
	)
	var smooth: float = 1.0 - exp(-7.5 * delta)
	_camera.position = _camera.position.lerp(desired_pos, smooth)
	var target_fov: float = lerpf(FOV_MIN, FOV_MAX, speed_t) + (FIRE_FOV_BONUS if fire_active else 0.0)
	_camera.fov = lerpf(_camera.fov, target_fov, 1.0 - exp(-FOV_LERP_SPEED * delta))
	_camera.look_at(desired_look, Vector3.UP)

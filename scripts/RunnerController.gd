extends Node3D
class_name RunnerController

## Mixamo FBX runner controller for Surfers Kaka's Edition V2 (Godot 4.8 Mobile Vulkan).
## Supports:
##   - 5 visually distinct Los Kaka's characters via rest-pose zone spatial shaders,
##     cached matte procedural textures, flush fabric dorsals, and BoneAttachment3D accessories
##   - Clean state machine: MENU (front-lit 3D hero showcase without background sign clash),
##     PLAYING, PAUSED, GAME_OVER
##   - 3-lane swipe & keyboard controls, roof landings, real barrier/train collisions,
##     Miguel #9 starting shield, and clean Fire speed-return / Ice / Grade 7.0 integration.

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
const FIRE_RECOVERY_DURATION: float = 0.30
const RUN_ANIM_SPEED_MIN: float = 1.18
const RUN_ANIM_SPEED_MAX: float = 1.65
const FOV_MIN: float = 68.0
const FOV_MAX: float = 77.0
const FOV_LERP_SPEED: float = 5.0
const PROBE_SYNC_INTERVAL_M: float = 40.0
const PROBE_HEIGHT_Y: float = 11.0
const PROBE_FORWARD_OFFSET_Z: float = -36.0
const SHIELD_INVULN_DURATION: float = 1.2
const MENU_FILL_LIGHT_ENERGY: float = 1.08

const BODY_SHADER_CODE: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D orig_albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform sampler2D fabric_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D dorsal_tex : source_color, filter_linear_mipmap, repeat_disable, hint_default_transparent;

uniform int kit_style = 0;
uniform vec3 skin_color : source_color = vec3(0.83, 0.63, 0.48);
uniform vec3 hair_color : source_color = vec3(0.12, 0.08, 0.06);
uniform vec3 shirt_primary : source_color = vec3(0.0, 0.30, 0.60);
uniform vec3 shirt_secondary : source_color = vec3(0.65, 0.0, 0.27);
uniform vec3 shirt_accent : source_color = vec3(0.93, 0.73, 0.0);
uniform vec3 shorts_color : source_color = vec3(0.05, 0.13, 0.25);
uniform vec3 shorts_accent : source_color = vec3(0.93, 0.73, 0.0);
uniform vec3 sock_primary : source_color = vec3(0.0, 0.30, 0.60);
uniform vec3 sock_secondary : source_color = vec3(0.65, 0.0, 0.27);
uniform float sleeve_end_x = 0.35;
uniform float shorts_bottom_y = 0.65;
uniform float socks_top_y = 0.35;
uniform float cloth_roughness = 0.85;
uniform float cloth_specular = 0.22;

varying vec3 v_rest;

void vertex() {
	v_rest = vec3(COLOR.r * 2.0 - 1.0, COLOR.g * 2.0, COLOR.b - 0.5);
}

void fragment() {
	vec3 orig_rgb = texture(orig_albedo_tex, UV).rgb;
	vec3 fab = texture(fabric_tex, vec2(v_rest.x * 9.0 + v_rest.z * 6.0, v_rest.y * 9.0)).rgb;
	float weave_mod = mix(0.92, 1.03, fab.r);

	vec3 col = shirt_primary;
	float rough = clamp(cloth_roughness + (fab.g - 0.86) * 0.45, 0.82, 0.94);
	float spec = cloth_specular;
	bool is_skin = false;
	bool is_shirt_torso = false;

	if (v_rest.y >= 1.595) {
		// Head: distinguish natural hairline/scalp from face skin while preserving eyes & brows
		float hairline_y = 1.736 - 0.012 * cos(v_rest.x * 26.0);
		bool is_hair = (v_rest.y > hairline_y)
			|| (v_rest.z < -0.004 && v_rest.y > 1.630)
			|| (abs(v_rest.x) > 0.068 && v_rest.y > 1.675 && v_rest.z < 0.055);
		if (is_hair) {
			col = hair_color * mix(0.90, 1.06, fab.b);
			rough = 0.86;
			spec = 0.16;
		} else {
			is_skin = true;
			float orig_lum = dot(orig_rgb, vec3(0.299, 0.587, 0.114));
			bool is_eye_zone = (v_rest.y > 1.672 && v_rest.y < 1.724 && v_rest.z > 0.052 && abs(v_rest.x) < 0.056);
			if (is_eye_zone && orig_lum < 0.14) {
				col = orig_rgb * 0.95;
				rough = 0.35;
				spec = 0.42;
			} else if (is_eye_zone && orig_lum > 0.44 && orig_rgb.b > orig_rgb.r * 0.78) {
				col = mix(vec3(0.94, 0.94, 0.95), orig_rgb, 0.35);
				rough = 0.28;
				spec = 0.45;
			} else {
				vec3 rel = clamp(orig_rgb / vec3(0.42, 0.27, 0.21), vec3(0.62), vec3(1.20));
				col = skin_color * mix(vec3(1.0), rel, 0.48);
				rough = 0.60;
				spec = 0.28;
			}
		}
	} else if (v_rest.y >= 1.525 && abs(v_rest.x) < 0.095) {
		// Neck skin
		is_skin = true;
		col = skin_color * 0.95;
		rough = 0.60;
		spec = 0.28;
	} else if (v_rest.y >= 1.005) {
		// Upper body: sleeves, hands, collar, jersey / hoodie / pajama top
		if (abs(v_rest.x) > sleeve_end_x) {
			is_skin = true;
			col = skin_color * mix(0.95, 1.03, fab.r);
			rough = 0.60;
			spec = 0.28;
		} else {
			is_shirt_torso = true;
			if (kit_style == 0) {
				// KITO #10: FC Barcelona vertical blaugrana stripes + golden collar/cuffs + flush chest crest
				float stripe = step(0.5, fract(v_rest.x * 16.0 + 0.25));
				col = mix(shirt_primary, shirt_secondary, stripe);
				if (v_rest.y > 1.500 && abs(v_rest.x) < 0.118) {
					col = shirt_accent;
				}
				if (abs(v_rest.x) > sleeve_end_x - 0.024) {
					col = shirt_accent;
				}
				// Subtle flush printed Barça crest on front left chest (zero floating thickness)
				if (v_rest.z > 0.045 && v_rest.x > 0.040 && v_rest.x < 0.094 && v_rest.y > 1.335 && v_rest.y < 1.398) {
					float bx = (v_rest.x - 0.040) / 0.054;
					float by = (v_rest.y - 1.335) / 0.063;
					bool border = (bx < 0.14 || bx > 0.86 || by < 0.14 || by > 0.86);
					col = border ? shirt_accent : mix(shirt_primary, shirt_secondary, step(0.5, bx));
				}
			} else if (kit_style == 1) {
				// JOAQUÍN #8: Volleyball A — electric blue with crisp white side/shoulder panels & yellow chevron
				col = shirt_primary;
				if (abs(v_rest.x) > 0.112 || (v_rest.y > 1.445 && abs(v_rest.x) > 0.072)) {
					col = shirt_secondary;
				}
				float chev = abs((v_rest.y - 1.31) + abs(v_rest.x) * 0.65);
				if (v_rest.z > 0.02 && chev < 0.026 && abs(v_rest.x) < 0.15) {
					col = shirt_accent;
				}
				if (v_rest.y > 1.502 && abs(v_rest.x) < 0.115) {
					col = shirt_accent;
				}
				if (abs(v_rest.x) > sleeve_end_x - 0.022) {
					col = shirt_accent;
				}
			} else if (kit_style == 2) {
				// CARTES #11: Volleyball B — crimson red with graphite side/shoulder panels & white V-stripe
				col = shirt_primary;
				if (abs(v_rest.x) > 0.108 || (v_rest.y < 1.15 && abs(v_rest.x) < 0.18)) {
					col = shirt_secondary;
				}
				float vband = abs((v_rest.y - 1.35) - abs(v_rest.x) * 0.72);
				if (v_rest.z > 0.02 && vband < 0.024 && abs(v_rest.x) < 0.15) {
					col = shirt_accent;
				}
				if (v_rest.y > 1.502 && abs(v_rest.x) < 0.115) {
					col = shirt_accent;
				}
				if (abs(v_rest.x) > sleeve_end_x - 0.022) {
					col = shirt_secondary;
				}
			} else if (kit_style == 3) {
				// MIGUEL #9: Gamer Xbox — matte charcoal hoodie with Xbox green panels, neon piping & front X
				col = shirt_primary;
				if (abs(v_rest.x) > 0.135 && abs(v_rest.x) < 0.42) {
					col = shirt_secondary;
				}
				if (abs(v_rest.x) > 0.122 && abs(v_rest.x) <= 0.138) {
					col = shirt_accent;
				}
				if (v_rest.y > 1.475 && abs(v_rest.x) < 0.135) {
					col = shirt_secondary;
				}
				if (abs(v_rest.x) > sleeve_end_x - 0.030) {
					col = shirt_accent;
				}
				// Crisp flush Xbox-style green X emblem on chest
				if (v_rest.z > 0.04 && abs(v_rest.x) < 0.068 && v_rest.y > 1.27 && v_rest.y < 1.406) {
					vec2 p = vec2(v_rest.x, v_rest.y - 1.338);
					float r = length(p);
					float d1 = abs(p.x - p.y);
					float d2 = abs(p.x + p.y);
					if (r < 0.056) {
						col = (min(d1, d2) < 0.012 || r > 0.047) ? shirt_accent : vec3(0.08, 0.11, 0.09);
					}
				}
			} else {
				// CARLOS #7: Sky-blue & white vertical striped matte cotton pajama shirt with collar & buttons
				float pstripe = step(0.54, fract(v_rest.x * 24.0 + 0.12));
				col = mix(shirt_primary, shirt_secondary, pstripe);
				// Soft white pajama lapel collar
				if (v_rest.y > 1.472 && abs(v_rest.x) < 0.125) {
					col = shirt_secondary;
				}
				// White sleeve cuffs
				if (abs(v_rest.x) > sleeve_end_x - 0.028) {
					col = shirt_secondary;
				}
				// Front vertical button placket + 4 clear contrasting pajama buttons
				if (v_rest.z > 0.04 && abs(v_rest.x) < 0.017 && v_rest.y < 1.48) {
					col = shirt_secondary;
					for (int bi = 0; bi < 4; bi++) {
						float by = 1.41 - float(bi) * 0.095;
						if (length(vec2(v_rest.x, v_rest.y - by)) < 0.0115) {
							col = shirt_accent;
						}
					}
				}
			}

			// Flush back jersey dorsal (name + number printed straight onto back cloth — zero floating boxes!)
			if (v_rest.z < -0.025 && abs(v_rest.x) < 0.125 && v_rest.y > 1.135 && v_rest.y < 1.465) {
				vec2 d_uv = vec2((0.125 - v_rest.x) / 0.250, (1.465 - v_rest.y) / 0.330);
				vec4 d_sample = texture(dorsal_tex, d_uv);
				col = mix(col, d_sample.rgb, d_sample.a);
			}
			col *= weave_mod;
		}
	} else if (v_rest.y >= shorts_bottom_y) {
		// Shorts / Joggers / Pajama pants
		if (kit_style == 4) {
			// Carlos pajama vertical striped pants with white ankle hem
			float pstripe = step(0.54, fract(v_rest.x * 24.0 + 0.12));
			col = mix(shorts_color, shorts_accent, pstripe);
			if (v_rest.y < shorts_bottom_y + 0.032) {
				col = shorts_accent;
			}
		} else {
			col = shorts_color;
			if (abs(v_rest.x) > 0.155 && abs(v_rest.z) < 0.028) {
				col = shorts_accent;
			}
			if (v_rest.y < shorts_bottom_y + 0.022) {
				col = mix(shorts_color, shorts_accent, 0.85);
			}
		}
		col *= weave_mod;
	} else if (v_rest.y >= socks_top_y) {
		// Bare thighs / knees / calves
		is_skin = true;
		col = skin_color * mix(0.95, 1.03, fab.r);
		rough = 0.60;
		spec = 0.28;
	} else {
		// Athletic socks with crisp upper hoop bands
		col = sock_primary;
		if (v_rest.y > socks_top_y - 0.055 && v_rest.y < socks_top_y - 0.015) {
			col = sock_secondary;
		}
		col *= weave_mod;
	}

	ALBEDO = col;
	METALLIC = 0.0;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
"""

const SHOE_SHADER_CODE: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D fabric_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 shoe_primary : source_color = vec3(0.08, 0.11, 0.16);
uniform vec3 shoe_secondary : source_color = vec3(0.93, 0.73, 0.0);
uniform vec3 shoe_accent : source_color = vec3(0.65, 0.0, 0.27);
uniform vec3 shoe_sole : source_color = vec3(0.06, 0.07, 0.10);
uniform float shoe_roughness = 0.80;
uniform float shoe_specular = 0.22;

varying vec3 v_rest;

void vertex() {
	v_rest = vec3(COLOR.r * 2.0 - 1.0, COLOR.g * 2.0, COLOR.b - 0.5);
}

void fragment() {
	vec3 tex = texture(fabric_tex, vec2(v_rest.x * 12.0 + v_rest.z * 12.0, v_rest.y * 12.0)).rgb;
	vec3 col = shoe_primary;
	float rough = shoe_roughness;

	if (v_rest.y < 0.036) {
		// Distinct outsole (caramel gum, neon Xbox green, light court sole, dark cleat, plush sole)
		col = shoe_sole;
		rough = clamp(shoe_roughness + 0.06, 0.72, 0.96);
	} else if (v_rest.y > 0.062 && v_rest.y < 0.086 && v_rest.z > 0.015) {
		// Side accent stripe / lace detail
		col = shoe_secondary;
	} else if (v_rest.y > 0.118) {
		// Ankle collar trim
		col = shoe_accent;
	}

	col *= mix(0.93, 1.04, tex.r);
	ALBEDO = col;
	METALLIC = 0.0;
	ROUGHNESS = clamp(rough, 0.70, 0.96);
	SPECULAR = shoe_specular;
}
"""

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
var _skeleton: Skeleton3D
var _anim_player: AnimationPlayer
var _shield_ring: MeshInstance3D

# Compiled-once opaque zone shaders for body & footwear
var _body_shader_mat: ShaderMaterial
var _shoe_shader_mat: ShaderMaterial

# Dynamic BoneAttachment3D / fallback accessory anchors
var _head_attach: Node3D
var _neck_attach: Node3D
var _spine2_attach: Node3D
var _left_forearm_attach: Node3D
var _right_forearm_attach: Node3D
var _right_hand_attach: Node3D
var _left_leg_attach: Node3D
var _right_leg_attach: Node3D
var _left_foot_attach: Node3D
var _right_foot_attach: Node3D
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
	_menu_fill_light = get_node_or_null(menu_fill_light_path) as DirectionalLight3D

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
	_reset_fire_speed_state(false, 0.0)
	_has_shield = bool(_character_data.get("starts_with_shield", false))
	_update_shield_visual()
	_visual_root.rotation = Vector3(0.0, PI, 0.0)

	if _world_builder != null:
		_world_builder.set_paused(false)
		_world_builder.set_scrolling_active(false)
		_world_builder.set_scroll_speed(INITIAL_SPEED)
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
	_set_menu_billboards_hidden(true)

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
	_reset_fire_speed_state(false, 0.0)
	_has_shield = bool(_character_data.get("starts_with_shield", false))
	_update_shield_visual()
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
	_apply_character_shader_uniforms()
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


func get_current_speed() -> float:
	return _current_speed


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
			# Gentle hero turntable sway so accessories, matte fabrics & footwear shine in Start Menu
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

	# 0. Progressive forward speed curve with clean Fire Mode boost & exact return to INITIAL_SPEED
	var dist_f: float = _world_builder.get_distance_traveled() if _world_builder != null else 0.0
	var pu_fire_now: bool = _powerups != null and _powerups.is_fire_active()
	if pu_fire_now and not _fire_active:
		on_fire_powerup_started()
	elif _fire_active and not pu_fire_now:
		on_fire_powerup_ended(true)

	var ramp_dist: float = maxf(0.0, dist_f - _speed_ramp_origin_dist)
	var dist_t: float = clampf(ramp_dist / MAX_SPEED_DISTANCE_M, 0.0, 1.0)
	var eased_t: float = 1.0 - pow(1.0 - dist_t, 1.6)
	var base_speed: float = lerpf(INITIAL_SPEED, MAX_SPEED, eased_t)
	_fire_speed_mult = FIRE_SPEED_MULT if _fire_active else 1.0
	_current_speed = base_speed * _fire_speed_mult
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
	if _anim_player != null and not _fire_recovery_active:
		if _is_grounded and not _is_rolling:
			var run_spd: float = lerpf(RUN_ANIM_SPEED_MIN, RUN_ANIM_SPEED_MAX, speed_t)
			if _fire_active:
				run_spd *= 1.28
			_anim_player.speed_scale = run_spd
		else:
			_anim_player.speed_scale = lerpf(1.12, 1.28, speed_t)

	# 4c. Real obstacle collision check (low/high barriers & train fronts)
	_check_world_collisions(_fire_active)
	if _game_state != GameState.PLAYING:
		return

	# 5. Update cinematic behind-the-shoulders chase camera (+6 deg FOV in Fire Mode)
	if not camera_override and _camera != null:
		_update_camera(delta, speed_t, _fire_active)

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
# MIXAMO MODEL, REST-POSE ZONE SHADERS & BONEATTACHMENT3D ACCESSORIES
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

	# Prepare rest-pose encoded mesh copy (preserving 8-bone skinning & removing uniform Mixamo cap)
	# and compile opaque matte zone shaders ONCE
	_init_character_shaders()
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


func _init_character_shaders() -> void:
	var body_sh := Shader.new()
	body_sh.code = BODY_SHADER_CODE
	_body_shader_mat = ShaderMaterial.new()
	_body_shader_mat.shader = body_sh
	_body_shader_mat.set_shader_parameter("fabric_tex", CharactersConfig.get_fabric_weave_texture())

	var shoe_sh := Shader.new()
	shoe_sh.code = SHOE_SHADER_CODE
	_shoe_shader_mat = ShaderMaterial.new()
	_shoe_shader_mat.shader = shoe_sh
	_shoe_shader_mat.set_shader_parameter("fabric_tex", CharactersConfig.get_fabric_weave_texture())


## Clones the skinned ArrayMesh in memory with rest-pose (x, y, z) encoded into ARRAY_COLOR
## while preserving 100% of Skeleton3D 8-bone skinning weights and stripping the uniform cap
## triangles (y > 0.75) from Surface 2 so footwear and character headwear render cleanly.
func _build_rest_encoded_mesh(orig_mesh: ArrayMesh) -> ArrayMesh:
	var new_mesh := ArrayMesh.new()
	for s in range(orig_mesh.get_surface_count()):
		var arrays: Array = orig_mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var cols := PackedColorArray()
		cols.resize(verts.size())
		for i in range(verts.size()):
			var p: Vector3 = verts[i]
			cols[i] = Color(
				clampf((p.x + 1.0) * 0.5, 0.0, 1.0),
				clampf(p.y * 0.5, 0.0, 1.0),
				clampf(p.z + 0.5, 0.0, 1.0),
				1.0
			)
		arrays[Mesh.ARRAY_COLOR] = cols

		var sname_l: String = orig_mesh.surface_get_name(s).to_lower()
		# Surface 2 ("Ch06_body1") contains shoes (y < 0.6) and uniform cap (y > 1.0) with 0 mixed tris.
		# Keep only footwear triangles so Kito has bare hair and each character wears custom headwear.
		if s == 2 or sname_l.contains("body1"):
			var src_idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var shoe_idx := PackedInt32Array()
			for t in range(0, src_idx.size(), 3):
				var i0: int = src_idx[t]
				var i1: int = src_idx[t + 1]
				var i2: int = src_idx[t + 2]
				if verts[i0].y < 0.75 and verts[i1].y < 0.75 and verts[i2].y < 0.75:
					shoe_idx.append(i0)
					shoe_idx.append(i1)
					shoe_idx.append(i2)
			if not shoe_idx.is_empty():
				arrays[Mesh.ARRAY_INDEX] = shoe_idx

		var bone_flags: int = orig_mesh.surface_get_format(s) & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | Mesh.ARRAY_FLAG_USE_2D_VERTICES)
		new_mesh.add_surface_from_arrays(orig_mesh.surface_get_primitive_type(s), arrays, [], {}, bone_flags)
		new_mesh.surface_set_name(s, orig_mesh.surface_get_name(s))
		new_mesh.surface_set_material(s, orig_mesh.surface_get_material(s))
	return new_mesh


func _setup_bone_attachments() -> void:
	_head_attach = _create_bone_anchor("Head", Vector3(0.0, 1.604, -0.011))
	_neck_attach = _create_bone_anchor("Neck", Vector3(0.0, 1.554, -0.030))
	_spine2_attach = _create_bone_anchor("Spine2", Vector3(0.0, 1.378, -0.022))
	_left_forearm_attach = _create_bone_anchor("LeftForeArm", Vector3(0.460, 1.462, -0.043))
	_right_forearm_attach = _create_bone_anchor("RightForeArm", Vector3(-0.460, 1.462, -0.043))
	_right_hand_attach = _create_bone_anchor("RightHand", Vector3(-0.695, 1.471, -0.033))
	_left_leg_attach = _create_bone_anchor("LeftLeg", Vector3(0.131, 0.492, -0.026))
	_right_leg_attach = _create_bone_anchor("RightLeg", Vector3(-0.131, 0.492, -0.029))
	_left_foot_attach = _create_bone_anchor("LeftFoot", Vector3(0.148, 0.139, -0.025))
	_right_foot_attach = _create_bone_anchor("RightFoot", Vector3(-0.148, 0.139, -0.025))


func _create_bone_anchor(keyword: String, fallback_pos: Vector3) -> Node3D:
	if _skeleton != null:
		var bone_name: String = _find_bone_name_matching(_skeleton, keyword)
		if bone_name != "":
			var ba := BoneAttachment3D.new()
			ba.name = "Attach_%s" % keyword
			ba.bone_name = bone_name
			_skeleton.add_child(ba)
			return ba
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
	for i in range(sk.get_bone_count()):
		var bn: String = sk.get_bone_name(i)
		var bn_l: String = bn.to_lower()
		if bn_l == key_l or bn_l.ends_with("_" + key_l) or bn_l.ends_with(":" + key_l):
			return bn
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
		var wb_l: Node3D = CharactersConfig.build_wristband_accessory(_character_data, "left")
		if wb_l != null:
			_left_forearm_attach.add_child(wb_l)
			_active_accessory_nodes.append(wb_l)

	if _right_forearm_attach != null:
		var wb_r: Node3D = CharactersConfig.build_wristband_accessory(_character_data, "right")
		if wb_r != null:
			_right_forearm_attach.add_child(wb_r)
			_active_accessory_nodes.append(wb_r)

	if _right_hand_attach != null:
		var hand_acc: Node3D = CharactersConfig.build_hand_accessory(_character_data)
		if hand_acc != null:
			_right_hand_attach.add_child(hand_acc)
			_active_accessory_nodes.append(hand_acc)

	if _left_leg_attach != null:
		var kp_l: Node3D = CharactersConfig.build_kneepad_accessory(_character_data)
		if kp_l != null:
			_left_leg_attach.add_child(kp_l)
			_active_accessory_nodes.append(kp_l)

	if _right_leg_attach != null:
		var kp_r: Node3D = CharactersConfig.build_kneepad_accessory(_character_data)
		if kp_r != null:
			_right_leg_attach.add_child(kp_r)
			_active_accessory_nodes.append(kp_r)

	if _left_foot_attach != null:
		var ft_l: Node3D = CharactersConfig.build_foot_accessory(_character_data)
		if ft_l != null:
			_left_foot_attach.add_child(ft_l)
			_active_accessory_nodes.append(ft_l)

	if _right_foot_attach != null:
		var ft_r: Node3D = CharactersConfig.build_foot_accessory(_character_data)
		if ft_r != null:
			_right_foot_attach.add_child(ft_r)
			_active_accessory_nodes.append(ft_r)


func _apply_character_shader_uniforms() -> void:
	if _body_shader_mat != null:
		_body_shader_mat.set_shader_parameter("kit_style", int(_character_data.get("kit_style", 0)))
		_body_shader_mat.set_shader_parameter("skin_color", _character_data.get("skin_color", Color("#D4A07A")))
		_body_shader_mat.set_shader_parameter("hair_color", _character_data.get("hair_color", Color("#1E1510")))
		_body_shader_mat.set_shader_parameter("shirt_primary", _character_data.get("shirt_primary", Color("#004D98")))
		_body_shader_mat.set_shader_parameter("shirt_secondary", _character_data.get("shirt_secondary", Color("#A50044")))
		_body_shader_mat.set_shader_parameter("shirt_accent", _character_data.get("shirt_accent", Color("#EDBB00")))
		_body_shader_mat.set_shader_parameter("shorts_color", _character_data.get("shorts_color", Color("#0E2240")))
		_body_shader_mat.set_shader_parameter("shorts_accent", _character_data.get("shorts_accent", Color("#EDBB00")))
		_body_shader_mat.set_shader_parameter("sock_primary", _character_data.get("sock_primary", Color("#004D98")))
		_body_shader_mat.set_shader_parameter("sock_secondary", _character_data.get("sock_secondary", Color("#A50044")))
		_body_shader_mat.set_shader_parameter("sleeve_end_x", float(_character_data.get("sleeve_end_x", 0.35)))
		_body_shader_mat.set_shader_parameter("shorts_bottom_y", float(_character_data.get("shorts_bottom_y", 0.65)))
		_body_shader_mat.set_shader_parameter("socks_top_y", float(_character_data.get("socks_top_y", 0.35)))
		_body_shader_mat.set_shader_parameter("cloth_roughness", float(_character_data.get("cloth_roughness", 0.85)))
		_body_shader_mat.set_shader_parameter("cloth_specular", float(_character_data.get("cloth_specular", 0.22)))
		_body_shader_mat.set_shader_parameter("dorsal_tex", CharactersConfig.get_dorsal_texture(_character_data))

	if _shoe_shader_mat != null:
		var is_plush: bool = String(_character_data.get("accessory_type", "")) == "pijama_sleep"
		_shoe_shader_mat.set_shader_parameter(
			"fabric_tex",
			CharactersConfig.get_plush_texture() if is_plush else CharactersConfig.get_fabric_weave_texture()
		)
		_shoe_shader_mat.set_shader_parameter("shoe_primary", _character_data.get("shoe_primary", Color("#111927")))
		_shoe_shader_mat.set_shader_parameter("shoe_secondary", _character_data.get("shoe_secondary", Color("#EDBB00")))
		_shoe_shader_mat.set_shader_parameter("shoe_accent", _character_data.get("shoe_accent", Color("#A50044")))
		_shoe_shader_mat.set_shader_parameter("shoe_sole", _character_data.get("shoe_sole", Color("#0A0E14")))
		_shoe_shader_mat.set_shader_parameter("shoe_roughness", float(_character_data.get("shoe_roughness", 0.80)))
		_shoe_shader_mat.set_shader_parameter("shoe_specular", float(_character_data.get("shoe_specular", 0.22)))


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
	var orig_mesh: ArrayMesh = mesh_node.mesh as ArrayMesh
	if orig_mesh != null:
		mesh_node.mesh = _build_rest_encoded_mesh(orig_mesh)

	var array_mesh: ArrayMesh = mesh_node.mesh as ArrayMesh
	var mesh_name_l: String = mesh_node.name.to_lower()
	for surface_idx in range(mesh_node.mesh.get_surface_count()):
		var src_mat: Material = mesh_node.get_active_material(surface_idx)
		if src_mat == null:
			src_mat = mesh_node.mesh.surface_get_material(surface_idx)
		var surf_name_l: String = array_mesh.surface_get_name(surface_idx).to_lower() if array_mesh != null else ""
		var mat_name_l: String = src_mat.resource_name.to_lower() if src_mat != null else ""
		var combined: String = "%s %s %s" % [mesh_name_l, mat_name_l, surf_name_l]

		var is_cutout: bool = (
			combined.contains("hair")
			or combined.contains("lash")
			or combined.contains("brow")
			or combined.contains("eyelash")
		)
		if is_cutout:
			var lash_mat: BaseMaterial3D = src_mat.duplicate() as BaseMaterial3D if src_mat is BaseMaterial3D else StandardMaterial3D.new()
			lash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			lash_mat.alpha_scissor_threshold = 0.45
			lash_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
			lash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mesh_node.set_surface_override_material(surface_idx, lash_mat)
		elif surface_idx == 2 or surf_name_l.contains("body1"):
			mesh_node.set_surface_override_material(surface_idx, _shoe_shader_mat)
		else:
			if src_mat is BaseMaterial3D and (src_mat as BaseMaterial3D).albedo_texture != null:
				_body_shader_mat.set_shader_parameter("orig_albedo_tex", (src_mat as BaseMaterial3D).albedo_texture)
			mesh_node.set_surface_override_material(surface_idx, _body_shader_mat)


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
	_camera.fov = 52.0
	# Clean front-3/4 framing keeping top title/RÉCORD over open sky and full runner visible head-to-shoes
	_camera.position = Vector3(1.38, 1.50, -3.28)
	_camera.look_at(Vector3(0.0, 1.04, 0.0), Vector3.UP)


func _update_menu_camera(delta: float) -> void:
	var desired_pos := Vector3(1.38 + sin(_menu_time * 0.45) * 0.20, 1.50, -3.28)
	var desired_look := Vector3(0.0, 1.04, 0.0)
	var smooth: float = 1.0 - exp(-5.0 * delta)
	_camera.position = _camera.position.lerp(desired_pos, smooth)
	_camera.fov = lerpf(_camera.fov, 52.0, smooth)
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
	if not _fire_recovery_active:
		var target_fov: float = lerpf(FOV_MIN, FOV_MAX, speed_t) + (FIRE_FOV_BONUS if fire_active else 0.0)
		_camera.fov = lerpf(_camera.fov, target_fov, 1.0 - exp(-FOV_LERP_SPEED * delta))
	_camera.look_at(desired_look, Vector3.UP)

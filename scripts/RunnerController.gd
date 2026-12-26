extends Node3D
class_name RunnerController

## Mixamo FBX runner controller for Surfers Kaka's Edition (Godot 4.8 Mobile Vulkan).
## Loads runner_run.fbx + Jump/Roll clips, calibrates exact 1.82m height facing -Z,
## handles 3-lane touch swipes & keyboard controls, roof landings, and smooth chase camera.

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

@export var world_builder_path: NodePath = NodePath("../WorldBuilder")
@export var camera_path: NodePath = NodePath("../MainCamera")
@export var status_label_path: NodePath = NodePath("../HUD/TopBar/StatusLabel")

var camera_override: bool = false

var _world_builder: WorldBuilder
var _camera: Camera3D
var _status_label: Label
var _visual_root: Node3D
var _anim_player: AnimationPlayer

var _current_lane: int = 0
var _target_x: float = 0.0
var _vertical_velocity: float = 0.0
var _is_grounded: bool = true
var _is_rolling: bool = false
var _roll_timer: float = 0.0
var _fast_dropping: bool = false
var _bank_angle: float = 0.0

var _touch_active: bool = false
var _touch_start: Vector2 = Vector2.ZERO
var _touch_consumed: bool = false


func _ready() -> void:
	_world_builder = get_node_or_null(world_builder_path) as WorldBuilder
	_camera = get_node_or_null(camera_path) as Camera3D
	_status_label = get_node_or_null(status_label_path) as Label

	_visual_root = Node3D.new()
	_visual_root.name = "RunnerVisual"
	# Mixamo FBX faces +Z by default; rotate 180 deg around Y to face -Z down the viaduct
	_visual_root.rotation.y = PI
	add_child(_visual_root)

	_load_mixamo_runner()
	_snap_camera_immediately()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			match key_ev.keycode:
				KEY_LEFT, KEY_A:
					_change_lane(-1)
				KEY_RIGHT, KEY_D:
					_change_lane(1)
				KEY_UP, KEY_W, KEY_SPACE:
					_trigger_jump()
				KEY_DOWN, KEY_S:
					_trigger_roll()
	elif event is InputEventScreenTouch:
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
	# 1. Smooth horizontal lane tracking + subtle athletic body lean
	var prev_x: float = position.x
	position.x = lerpf(position.x, _target_x, 1.0 - exp(-LANE_LERP_SPEED * delta))
	var lateral_vel: float = (position.x - prev_x) / maxf(delta, 0.0001)
	_bank_angle = lerpf(_bank_angle, clampf(-lateral_vel * 0.035, -0.26, 0.26), 1.0 - exp(-12.0 * delta))
	_visual_root.rotation.z = _bank_angle

	# 2. Query walkable support height (viaduct deck, boarding ramp, or train roof)
	var support_y: float = 0.0
	if _world_builder != null:
		support_y = _world_builder.get_support_height(position.x, position.z, position.y)

	# 3. Vertical jump / roof landing physics
	if _is_grounded:
		if support_y < position.y - 0.35:
			# Stepped off a train roof edge -> fall cleanly back to viaduct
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

	# 5. Update cinematic low behind-the-shoulders camera
	if not camera_override and _camera != null:
		_update_camera(delta)

	# 6. Update minimal HUD telemetry
	if _status_label != null:
		var lane_name: String = ["LEFT", "CENTER", "RIGHT"][_current_lane + 1]
		var state_name: String = "ROOF" if position.y > 1.5 else ("ROLL" if _is_rolling else ("JUMP" if not _is_grounded else "RUN"))
		var dist_m: int = int(_world_builder.get_distance_traveled()) if _world_builder != null else 0
		_status_label.text = "LANE %s · %s · %d m" % [lane_name, state_name, dist_m]


func _load_mixamo_runner() -> void:
	var run_scene: PackedScene = load(RUN_FBX_PATH) as PackedScene
	if run_scene == null:
		push_error("RunnerController: Failed to load %s" % RUN_FBX_PATH)
		return

	var model_root: Node3D = run_scene.instantiate() as Node3D
	_visual_root.add_child(model_root)

	# Calibrate exact 1.82 m standing height and plant feet at y = 0
	var mesh_node: MeshInstance3D = _find_first_mesh(model_root)
	if mesh_node != null and mesh_node.mesh != null:
		var aabb: AABB = mesh_node.mesh.get_aabb()
		if aabb.size.y > 0.05:
			var uniform_scale: float = TARGET_HEIGHT_M / aabb.size.y
			model_root.scale = Vector3.ONE * uniform_scale
			model_root.position.y = -aabb.position.y * uniform_scale
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_configure_runner_materials(mesh_node)

	# Build unified AnimationLibrary ("Run", "Jump", "Roll") on the runner's AnimationPlayer
	_anim_player = _find_animation_player(model_root)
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
	_anim_player.speed_scale = 1.15
	_play_anim("Run", 0.0)


func _configure_runner_materials(mesh_node: MeshInstance3D) -> void:
	for s in range(mesh_node.mesh.get_surface_count()):
		var mat: Material = mesh_node.mesh.surface_get_material(s)
		if mat is BaseMaterial3D:
			var bm := mat as BaseMaterial3D
			bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


func _extract_primary_clip(ap: AnimationPlayer) -> Animation:
	# Mixamo FBX files contain "mixamo_com" (real motion) and sometimes static "Take 001"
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
	_current_lane = clampi(_current_lane + delta_lane, MIN_LANE, MAX_LANE)
	_target_x = float(_current_lane) * LANE_WIDTH


func _trigger_jump() -> void:
	if not _is_grounded:
		return
	_is_grounded = false
	_is_rolling = false
	_fast_dropping = false
	_vertical_velocity = JUMP_VELOCITY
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


func _snap_camera_immediately() -> void:
	if _camera == null:
		return
	_camera.fov = 72.0
	_camera.position = Vector3(position.x * 0.58, position.y + 2.35, position.z + 4.95)
	_camera.look_at(Vector3(position.x * 0.25, position.y + 1.55, position.z - 18.0), Vector3.UP)


func _update_camera(delta: float) -> void:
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
	_camera.look_at(desired_look, Vector3.UP)

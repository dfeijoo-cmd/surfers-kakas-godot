extends Node3D
class_name PowerUpsManager

## Spectacular 3D Power-Ups Manager for Surfers Kaka's Edition V2 (Godot 4.8 Mobile Vulkan).
## Manages balanced ~140-200 m spawning, pickup animation, AAA runner VFX, dynamic OmniLight3D,
## 3D barrier shatter explosions, and 3D golden coin fountain rain for:
##   A) FUEGO ("MODO EN LLAMAS", 6.5 s)
##   B) BOLA DE HIELO ("MODO HIELO ROMPE-BARRERAS", 7.5 s)
##   C) ¡EL SIETE! ("PRUEBA DE COLEGIO 7,0", 5.0 s)

enum PowerUpType {
	NONE = -1,
	FIRE = 0,
	ICE = 1,
	GRADE_SEVEN = 2,
}

const LANE_WIDTH: float = 3.0
const PICKUP_GROUND_Y: float = 1.28
const SPAWN_HORIZON_Z: float = -235.0
const RECYCLE_BEHIND_Z: float = 10.0
const PICKUP_CAPTURE_HALF_X: float = 1.32
const PICKUP_CAPTURE_HALF_Z: float = 1.45

const FIRE_DURATION: float = 6.5
const ICE_DURATION: float = 7.5
const GRADE_SEVEN_DURATION: float = 5.0
const GRADE_SEVEN_TOTAL_COINS: int = 36
const GRADE_SEVEN_TOTAL_POINTS: int = 200

const SPAWN_INTERVALS_M: Array[float] = [148.0, 178.0, 192.0, 156.0, 184.0, 164.0]
const SHATTER_POOL_SIZE: int = 4
const SHATTER_SHARDS_PER_BURST: int = 12
const COIN_POOL_SIZE: int = 40

@export var world_builder_path: NodePath = NodePath("../WorldBuilder")
@export var runner_path: NodePath = NodePath("../Runner")
@export var collectibles_path: NodePath = NodePath("../CollectiblesManager")
@export var game_ui_path: NodePath = NodePath("../HUD")

var _world_builder: WorldBuilder
var _runner: RunnerController
var _collectibles: CollectiblesManager
var _game_ui: GameUI

var _pickups_container: Node3D
var _vfx_container: Node3D
var _coins_container: Node3D
var _runner_vfx_root: Node3D

# Active pickup slot pool (2 slots is plenty for 140-200 m spacing)
var _pickup_pool: Array[Dictionary] = []
var _pickup_meshes: Dictionary = {}
var _aura_mesh: TorusMesh
var _aura_mats: Dictionary = {}

# Runner-attached Fire VFX
var _fire_vfx_root: Node3D
var _fire_flames_gpu: GPUParticles3D
var _fire_embers_gpu: GPUParticles3D
var _fire_feet_gpu: GPUParticles3D
var _fire_light: OmniLight3D

# Runner-attached Ice VFX
var _ice_vfx_root: Node3D
var _ice_armor_pivot: Node3D
var _ice_mist_gpu: GPUParticles3D
var _ice_shards_gpu: GPUParticles3D
var _ice_light: OmniLight3D

# Runner-attached Grade 7 Coin Sparkles + Light
var _seven_vfx_root: Node3D
var _seven_sparkle_gpu: GPUParticles3D
var _seven_light: OmniLight3D

# Pooled 3D barrier shatter explosions
var _shatter_pool: Array[Dictionary] = []
var _shatter_cursor: int = 0
var _shatter_ice_mat: StandardMaterial3D
var _shatter_hazard_mat: StandardMaterial3D
var _shatter_fire_mat: StandardMaterial3D

# Pooled 3D coins for Grade 7 rain/fountain
var _coin_pool: Array[Dictionary] = []
var _coin_mesh: CylinderMesh
var _coin_mat: StandardMaterial3D

# Runtime state
var _is_playing: bool = false
var _is_paused: bool = false
var _elapsed_time: float = 0.0
var _next_spawn_distance: float = 142.0
var _spawn_counter: int = 0

var _active_type: int = PowerUpType.NONE
var _active_time_remaining: float = 0.0
var _active_duration: float = 0.0
var _fire_fade_tween: Tween

var _seven_coins_spawned: int = 0
var _seven_points_awarded: int = 0
var _seven_spawn_accum: float = 0.0
var _grade_seven_pickup_count: int = 0


func _ready() -> void:
	_world_builder = get_node_or_null(world_builder_path) as WorldBuilder
	_runner = get_node_or_null(runner_path) as RunnerController
	_collectibles = get_node_or_null(collectibles_path) as CollectiblesManager
	_game_ui = get_node_or_null(game_ui_path) as GameUI

	_pickups_container = Node3D.new()
	_pickups_container.name = "PowerUpPickups"
	add_child(_pickups_container)

	_vfx_container = Node3D.new()
	_vfx_container.name = "PowerUpShatterVFX"
	add_child(_vfx_container)

	_coins_container = Node3D.new()
	_coins_container.name = "GradeSevenCoins"
	add_child(_coins_container)

	_init_pickup_assets()
	_init_pickup_pool()
	_init_runner_vfx()
	_init_shatter_pool()
	_init_coin_pool()


func set_playing(playing: bool) -> void:
	_is_playing = playing
	if not playing:
		_deactivate_active_powerup(false, false)
		_clear_pickups()
		_clear_coins()


func set_paused(paused: bool) -> void:
	_is_paused = paused
	var p_scale: float = 0.0 if paused else 1.0
	for gpu in [_fire_flames_gpu, _fire_embers_gpu, _fire_feet_gpu, _ice_mist_gpu, _ice_shards_gpu, _seven_sparkle_gpu]:
		if gpu != null:
			gpu.speed_scale = p_scale
	for entry in _shatter_pool:
		var burst_gpu: GPUParticles3D = entry["particles"]
		if burst_gpu != null:
			burst_gpu.speed_scale = p_scale


func reset_for_new_run() -> void:
	_is_paused = false
	_is_playing = true
	_grade_seven_pickup_count = 0
	_deactivate_active_powerup(false, false)
	_clear_pickups()
	_clear_coins()
	_next_spawn_distance = 142.0
	_spawn_counter = 0
	set_paused(false)


func get_active_powerup() -> int:
	return _active_type


func get_active_time_remaining() -> float:
	return _active_time_remaining


func get_active_duration() -> float:
	return _active_duration


func is_fire_active() -> bool:
	return _active_type == PowerUpType.FIRE and _active_time_remaining > 0.0


func is_ice_active() -> bool:
	return _active_type == PowerUpType.ICE and _active_time_remaining > 0.0


func is_grade_seven_active() -> bool:
	return _active_type == PowerUpType.GRADE_SEVEN and _active_time_remaining > 0.0


func get_active_display_name() -> String:
	match _active_type:
		PowerUpType.FIRE:
			return "MODO EN LLAMAS"
		PowerUpType.ICE:
			return "MODO HIELO"
		PowerUpType.GRADE_SEVEN:
			return "PRUEBA 7,0"
		_:
			return ""


func get_active_accent_color() -> Color:
	match _active_type:
		PowerUpType.FIRE:
			return Color("#FF7A1A")
		PowerUpType.ICE:
			return Color("#4DD8FF")
		PowerUpType.GRADE_SEVEN:
			return Color("#F5C542")
		_:
			return Color.WHITE


func _process(delta: float) -> void:
	if _is_paused:
		return

	_elapsed_time += delta
	_update_shatter_bursts(delta)
	_update_coin_rain(delta)

	if not _is_playing:
		return

	# Sync runner-attached VFX root directly to runner position
	if _runner != null and _runner_vfx_root != null:
		_runner_vfx_root.global_position = _runner.global_position

	# 1. Update active power-up timer & dynamic lights/animations
	if _active_type != PowerUpType.NONE:
		_active_time_remaining -= delta
		_update_active_vfx(delta)
		if _active_time_remaining <= 0.0:
			var was_fire: bool = (_active_type == PowerUpType.FIRE)
			_deactivate_active_powerup(true, was_fire)

	# 2. Spawn balanced power-ups every ~140-200 m
	var dist_m: float = _world_builder.get_distance_traveled() if _world_builder != null else 0.0
	if dist_m >= _next_spawn_distance:
		_spawn_next_powerup()
		var interval: float = SPAWN_INTERVALS_M[_spawn_counter % SPAWN_INTERVALS_M.size()]
		_next_spawn_distance = dist_m + interval

	# 3. Scroll and check pickup collision
	var scroll_speed: float = _world_builder.get_scroll_speed() if _world_builder != null else 18.0
	var dz: float = scroll_speed * delta
	var runner_pos: Vector3 = _runner.position if _runner != null else Vector3.ZERO
	var radius_mult: float = _runner.get_capture_radius_mult() if _runner != null else 1.0

	for slot in _pickup_pool:
		if not bool(slot["active"]):
			continue
		var root: Node3D = slot["root"]
		var prev_z: float = root.position.z
		root.position.z += dz
		var cur_z: float = root.position.z

		if cur_z > RECYCLE_BEHIND_Z:
			_deactivate_pickup(slot)
			continue

		var pivot: Node3D = slot["pivot"]
		var aura: MeshInstance3D = slot["aura"]
		var phase: float = float(slot["phase"])
		var bob: float = sin(_elapsed_time * 3.4 + phase) * 0.14
		pivot.position.y = bob
		pivot.rotation.y += 2.35 * delta
		var pulse: float = 0.92 + 0.14 * sin(_elapsed_time * 5.2 + phase)
		aura.scale = Vector3(pulse, 1.0, pulse)
		aura.rotation.y -= 1.8 * delta

		if _runner != null:
			var dx: float = absf(root.position.x - runner_pos.x)
			if dx <= PICKUP_CAPTURE_HALF_X * radius_mult:
				var z_min: float = minf(prev_z, cur_z) - PICKUP_CAPTURE_HALF_Z
				var z_max: float = maxf(prev_z, cur_z) + PICKUP_CAPTURE_HALF_Z
				if runner_pos.z >= z_min and runner_pos.z <= z_max:
					var pickup_y: float = float(slot["base_y"]) + bob
					if pickup_y >= runner_pos.y - 0.55 and pickup_y <= runner_pos.y + 2.55:
						var ptype: int = int(slot["type"])
						_deactivate_pickup(slot)
						activate_powerup(ptype)


func activate_powerup(ptype: int) -> void:
	# Refreshing Fire while already active resets duration cleanly without stacking speed!
	if ptype == PowerUpType.FIRE and _active_type == PowerUpType.FIRE:
		if _fire_fade_tween != null and _fire_fade_tween.is_valid():
			_fire_fade_tween.kill()
		_active_duration = FIRE_DURATION
		_active_time_remaining = FIRE_DURATION
		if _fire_vfx_root != null:
			_fire_vfx_root.visible = true
			_fire_flames_gpu.emitting = true
			_fire_embers_gpu.emitting = true
			_fire_feet_gpu.emitting = true
			_fire_light.visible = true
			_fire_light.light_energy = 4.0
		if _runner != null:
			_runner.on_fire_powerup_started()
		Input.vibrate_handheld(45)
		if _game_ui != null:
			_game_ui.show_callout("¡EN LLAMAS!", Color("#FF7A1A"))
		return

	_deactivate_active_powerup(false, false)
	_active_type = ptype
	Input.vibrate_handheld(45)

	match ptype:
		PowerUpType.FIRE:
			if _fire_fade_tween != null and _fire_fade_tween.is_valid():
				_fire_fade_tween.kill()
			_active_duration = FIRE_DURATION
			_active_time_remaining = FIRE_DURATION
			if _fire_vfx_root != null:
				_fire_vfx_root.visible = true
				_fire_flames_gpu.restart()
				_fire_flames_gpu.emitting = true
				_fire_embers_gpu.restart()
				_fire_embers_gpu.emitting = true
				_fire_feet_gpu.restart()
				_fire_feet_gpu.emitting = true
				_fire_light.visible = true
				_fire_light.light_energy = 4.0
			if _runner != null:
				_runner.on_fire_powerup_started()
			if _game_ui != null:
				_game_ui.show_callout("¡EN LLAMAS!", Color("#FF7A1A"))

		PowerUpType.ICE:
			_active_duration = ICE_DURATION
			_active_time_remaining = ICE_DURATION
			if _ice_vfx_root != null:
				_ice_vfx_root.visible = true
				_ice_mist_gpu.restart()
				_ice_mist_gpu.emitting = true
				_ice_shards_gpu.restart()
				_ice_shards_gpu.emitting = true
				_ice_light.visible = true
				_ice_light.light_energy = 3.0
			if _game_ui != null:
				_game_ui.show_callout("¡MODO HIELO!", Color("#4DD8FF"))

		PowerUpType.GRADE_SEVEN:
			_active_duration = GRADE_SEVEN_DURATION
			_active_time_remaining = GRADE_SEVEN_DURATION
			_seven_coins_spawned = 0
			_seven_points_awarded = 0
			_seven_spawn_accum = 0.0
			if _seven_vfx_root != null:
				_seven_vfx_root.visible = true
				_seven_sparkle_gpu.restart()
				_seven_sparkle_gpu.emitting = true
				_seven_light.visible = true
				_seven_light.light_energy = 2.6
			if _game_ui != null:
				var seven_quote: String = CharactersConfig.get_grade_seven_quote(_grade_seven_pickup_count)
				_grade_seven_pickup_count += 1
				_game_ui.show_grade_seven_exam_burst()
				_game_ui.show_callout(seven_quote, Color("#F5C542"))


func _deactivate_active_powerup(award_remaining_seven: bool, smooth_fire_fade: bool = false) -> void:
	var prev_type: int = _active_type
	if prev_type == PowerUpType.GRADE_SEVEN and award_remaining_seven:
		var leftover: int = GRADE_SEVEN_TOTAL_POINTS - _seven_points_awarded
		if leftover > 0 and _collectibles != null:
			_seven_points_awarded += leftover
			_collectibles.add_bonus_points(leftover, "")

	_active_type = PowerUpType.NONE
	_active_time_remaining = 0.0
	_active_duration = 0.0

	if _fire_fade_tween != null and _fire_fade_tween.is_valid():
		_fire_fade_tween.kill()

	if _fire_vfx_root != null:
		_fire_flames_gpu.emitting = false
		_fire_embers_gpu.emitting = false
		_fire_feet_gpu.emitting = false
		if smooth_fire_fade and prev_type == PowerUpType.FIRE and _fire_light != null:
			_fire_fade_tween = create_tween()
			_fire_fade_tween.tween_property(_fire_light, "light_energy", 0.0, 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_fire_fade_tween.tween_callback(func() -> void:
				if not is_fire_active():
					if _fire_light != null:
						_fire_light.light_energy = 0.0
						_fire_light.visible = false
					if _fire_vfx_root != null:
						_fire_vfx_root.visible = false
			)
		else:
			if _fire_light != null:
				_fire_light.light_energy = 0.0
				_fire_light.visible = false
			_fire_vfx_root.visible = false

	if prev_type == PowerUpType.FIRE and _runner != null:
		_runner.on_fire_powerup_ended(smooth_fire_fade)

	if _ice_vfx_root != null:
		_ice_mist_gpu.emitting = false
		_ice_shards_gpu.emitting = false
		_ice_light.visible = false
		_ice_vfx_root.visible = false

	if _seven_vfx_root != null:
		_seven_sparkle_gpu.emitting = false
		_seven_light.visible = false
		_seven_vfx_root.visible = false

	if not award_remaining_seven and _game_ui != null:
		_game_ui.hide_grade_seven_card()


func _update_active_vfx(delta: float) -> void:
	match _active_type:
		PowerUpType.FIRE:
			if _fire_light != null:
				# Dynamic warm fire flicker oscillating smoothly between ~3.5 and ~4.5
				var flick: float = sin(_elapsed_time * 17.0) * 0.34 + sin(_elapsed_time * 29.0) * 0.18
				_fire_light.light_energy = clampf(4.0 + flick, 3.45, 4.55)
		PowerUpType.ICE:
			if _ice_armor_pivot != null:
				_ice_armor_pivot.rotation.y += 2.6 * delta
				_ice_armor_pivot.position.y = 0.96 + sin(_elapsed_time * 4.5) * 0.06
			if _ice_light != null:
				_ice_light.light_energy = 2.85 + 0.25 * sin(_elapsed_time * 6.0)
		PowerUpType.GRADE_SEVEN:
			if _seven_light != null:
				_seven_light.light_energy = 2.5 + 0.35 * sin(_elapsed_time * 10.0)
			# Continuous 3D coin fountain: 36 coins over ~4.2 s so all land cleanly within 5.0 s
			var spawn_interval: float = (GRADE_SEVEN_DURATION - 0.75) / float(GRADE_SEVEN_TOTAL_COINS)
			_seven_spawn_accum += delta
			while _seven_spawn_accum >= spawn_interval and _seven_coins_spawned < GRADE_SEVEN_TOTAL_COINS:
				_seven_spawn_accum -= spawn_interval
				_spawn_fountain_coin(_seven_coins_spawned)
				_seven_coins_spawned += 1


# ==============================================================================
# BARRIER SHATTER EXPLOSION (3D FLYING ICE / FIRE / SHIELD SHARDS)
# ==============================================================================

func spawn_barrier_shatter_vfx(world_pos: Vector3, is_ice: bool = true) -> void:
	var entry: Dictionary = _shatter_pool[_shatter_cursor]
	_shatter_cursor = (_shatter_cursor + 1) % _shatter_pool.size()

	var root: Node3D = entry["root"]
	var shards: Array = entry["shards"]
	var vels: Array = entry["vels"]
	var spins: Array = entry["spins"]
	var particles: GPUParticles3D = entry["particles"]

	root.global_position = world_pos
	root.visible = true
	entry["active"] = true
	entry["timer"] = 0.92

	var mat: StandardMaterial3D = _shatter_ice_mat if is_ice else (_shatter_fire_mat if is_fire_active() else _shatter_hazard_mat)
	for i in range(shards.size()):
		var mi: MeshInstance3D = shards[i]
		var ang: float = float(i) * TAU / float(shards.size()) + 0.25
		mi.position = Vector3(cos(ang) * 0.45, 0.35 + float(i % 3) * 0.24, sin(ang) * 0.25)
		mi.rotation = Vector3(ang, ang * 1.3, 0.0)
		mi.scale = Vector3.ONE * (0.75 + float(i % 4) * 0.22)
		mi.material_override = mat
		mi.visible = true

		vels[i] = Vector3(
			cos(ang) * (4.2 + float(i % 3) * 1.9),
			4.6 + float(i % 4) * 1.4,
			-6.5 - float(i % 3) * 2.8
		)
		spins[i] = Vector3(6.0 + float(i % 4) * 2.2, 8.0 + float(i % 3) * 2.5, 5.0 + float(i % 2) * 3.0)

	particles.process_material = entry["ppm_ice"] if is_ice else entry["ppm_fire"]
	particles.restart()
	particles.emitting = true


func _update_shatter_bursts(delta: float) -> void:
	for entry in _shatter_pool:
		if not bool(entry["active"]):
			continue
		var t: float = float(entry["timer"]) - delta
		entry["timer"] = t
		var root: Node3D = entry["root"]
		if t <= 0.0:
			entry["active"] = false
			root.visible = false
			continue

		var shards: Array = entry["shards"]
		var vels: Array = entry["vels"]
		var spins: Array = entry["spins"]
		var fade_scale: float = clampf(t / 0.35, 0.0, 1.0)
		for i in range(shards.size()):
			var mi: MeshInstance3D = shards[i]
			var v: Vector3 = vels[i]
			v.y -= 18.5 * delta
			vels[i] = v
			mi.position += v * delta
			var sp: Vector3 = spins[i]
			mi.rotation += sp * delta
			if t < 0.35:
				mi.scale = Vector3.ONE * fade_scale


# ==============================================================================
# GRADE 7.0 FOUNTAIN / RAIN OF 3D GOLDEN COINS (+200 PTS PROGRESSIVE)
# ==============================================================================

func _spawn_fountain_coin(coin_idx: int) -> void:
	for entry in _coin_pool:
		if bool(entry["active"]):
			continue
		var mi: MeshInstance3D = entry["mesh"]
		var runner_pos: Vector3 = _runner.global_position if _runner != null else Vector3.ZERO
		var ang: float = float(coin_idx) * 2.399963 # golden angle distribution
		var spread_r: float = 0.95 + float(coin_idx % 4) * 0.42
		var start_p := runner_pos + Vector3(
			cos(ang) * spread_r,
			1.95 + float(coin_idx % 3) * 0.48,
			-1.45 - float(coin_idx % 5) * 0.55
		)
		var peak_p := runner_pos + Vector3(
			cos(ang) * (spread_r + 0.65),
			3.25 + float(coin_idx % 4) * 0.45,
			-0.65 + sin(ang) * 0.55
		)

		entry["active"] = true
		entry["t"] = 0.0
		entry["duration"] = 0.58 + float(coin_idx % 3) * 0.06
		entry["start"] = start_p
		entry["peak"] = peak_p
		entry["coin_idx"] = coin_idx

		mi.global_position = start_p
		mi.scale = Vector3.ONE
		mi.rotation = Vector3(deg_to_rad(90.0), ang, 0.0)
		mi.visible = true
		return


func _update_coin_rain(delta: float) -> void:
	var chest_pos: Vector3 = _runner.get_chest_world_position() if _runner != null else Vector3(0.0, 1.1, 0.0)
	for entry in _coin_pool:
		if not bool(entry["active"]):
			continue
		var t: float = float(entry["t"]) + delta
		var dur: float = float(entry["duration"])
		var u: float = clampf(t / dur, 0.0, 1.0)
		entry["t"] = t

		var mi: MeshInstance3D = entry["mesh"]
		var p0: Vector3 = entry["start"]
		var p1: Vector3 = entry["peak"]
		var p2: Vector3 = chest_pos

		# Smooth quadratic Bezier parabola erupting upward then curving into the runner
		var omt: float = 1.0 - u
		var pos: Vector3 = (omt * omt) * p0 + (2.0 * omt * u) * p1 + (u * u) * p2
		mi.global_position = pos
		mi.rotation.y += 11.0 * delta
		mi.rotation.z += 5.5 * delta
		var scl: float = 1.0 if u < 0.82 else lerpf(1.0, 0.15, (u - 0.82) / 0.18)
		mi.scale = Vector3.ONE * scl

		if u >= 1.0:
			entry["active"] = false
			mi.visible = false
			_award_coin_tick(int(entry["coin_idx"]))


func _award_coin_tick(coin_idx: int) -> void:
	if not _is_playing:
		return
	var target_total: int = int(roundf(float(coin_idx + 1) * float(GRADE_SEVEN_TOTAL_POINTS) / float(GRADE_SEVEN_TOTAL_COINS)))
	var pts: int = maxi(0, target_total - _seven_points_awarded)
	if pts > 0:
		_seven_points_awarded += pts
		if _collectibles != null:
			var label_tag: String = "" if (coin_idx % 6 != 0) else "+%d" % pts
			_collectibles.add_bonus_points(pts, label_tag)
		if coin_idx % 4 == 0:
			Input.vibrate_handheld(10)


func _clear_coins() -> void:
	for entry in _coin_pool:
		entry["active"] = false
		var mi: MeshInstance3D = entry["mesh"]
		mi.visible = false


# ==============================================================================
# PICKUP SPAWNER & 3D MESHES (~0.95 m HIGH-VISIBILITY POWER-UPS)
# ==============================================================================

func _spawn_next_powerup() -> void:
	var slot: Dictionary = {}
	for candidate in _pickup_pool:
		if not bool(candidate["active"]):
			slot = candidate
			break
	if slot.is_empty():
		return

	var cycle: Array[int] = [PowerUpType.FIRE, PowerUpType.ICE, PowerUpType.GRADE_SEVEN]
	var ptype: int = cycle[_spawn_counter % cycle.size()]
	_spawn_counter += 1

	var spawn_z: float = SPAWN_HORIZON_Z
	var preferred_lanes: Array[int] = [((_spawn_counter % 3) - 1), 0, 1, -1]
	var chosen_lane: int = 0
	for lane in preferred_lanes:
		if _is_lane_clear_for_powerup(lane, spawn_z):
			chosen_lane = lane
			break

	var root: Node3D = slot["root"]
	var pivot: Node3D = slot["pivot"]
	var mi: MeshInstance3D = slot["mesh"]
	var aura: MeshInstance3D = slot["aura"]

	slot["active"] = true
	slot["type"] = ptype
	slot["base_y"] = PICKUP_GROUND_Y

	mi.mesh = _pickup_meshes[ptype]
	aura.material_override = _aura_mats[ptype]

	root.position = Vector3(float(chosen_lane) * LANE_WIDTH, PICKUP_GROUND_Y, spawn_z)
	pivot.position = Vector3.ZERO
	pivot.rotation = Vector3.ZERO
	root.visible = true


func _is_lane_clear_for_powerup(lane_idx: int, target_z: float) -> bool:
	if _world_builder == null:
		return true
	var lane_x: float = float(lane_idx) * LANE_WIDTH
	for entry in _world_builder.get_train_entries():
		var node: Node3D = entry["node"]
		if absf(node.position.x - lane_x) > 1.4:
			continue
		var half_len: float = float(entry["body_length"]) * 0.5
		var t_front: float = node.position.z + half_len + (7.5 if bool(entry["has_ramp"]) else 3.5)
		var t_back: float = node.position.z - half_len - 3.5
		if target_z <= t_front and target_z >= t_back:
			return false
	return _world_builder.is_lane_clear_of_barriers(lane_idx, target_z, 8.0)


func _deactivate_pickup(slot: Dictionary) -> void:
	slot["active"] = false
	var root: Node3D = slot["root"]
	root.visible = false


func _clear_pickups() -> void:
	for slot in _pickup_pool:
		_deactivate_pickup(slot)


func _init_pickup_assets() -> void:
	_pickup_meshes[PowerUpType.FIRE] = _build_fire_orb_mesh()
	_pickup_meshes[PowerUpType.ICE] = _build_ice_sphere_mesh()
	_pickup_meshes[PowerUpType.GRADE_SEVEN] = _build_grade_seven_mesh()

	_aura_mesh = TorusMesh.new()
	_aura_mesh.inner_radius = 0.44
	_aura_mesh.outer_radius = 0.54
	_aura_mesh.rings = 24
	_aura_mesh.ring_segments = 8

	var aura_colors: Dictionary = {
		PowerUpType.FIRE: Color(1.0, 0.46, 0.08, 0.72),
		PowerUpType.ICE: Color(0.28, 0.86, 1.0, 0.72),
		PowerUpType.GRADE_SEVEN: Color(1.0, 0.80, 0.16, 0.76),
	}
	for k in aura_colors.keys():
		var mat := StandardMaterial3D.new()
		mat.albedo_color = aura_colors[k]
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_aura_mats[k] = mat


func _init_pickup_pool() -> void:
	for i in range(2):
		var root := Node3D.new()
		root.name = "PowerUpSlot_%d" % i
		root.visible = false

		var pivot := Node3D.new()
		pivot.name = "Pivot"
		root.add_child(pivot)

		var mi := MeshInstance3D.new()
		mi.name = "Mesh"
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mi)

		var aura := MeshInstance3D.new()
		aura.name = "AuraRing"
		aura.mesh = _aura_mesh
		aura.position = Vector3(0.0, -0.46, 0.0)
		aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(aura)

		_pickups_container.add_child(root)
		_pickup_pool.append({
			"root": root,
			"pivot": pivot,
			"mesh": mi,
			"aura": aura,
			"active": false,
			"type": PowerUpType.FIRE,
			"base_y": PICKUP_GROUND_Y,
			"phase": float(i) * 1.9,
		})


## A) Fire pickup (~0.95 m): incandescent flame orb with white-yellow core & layered orange/red flame tongues.
func _build_fire_orb_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()

	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(1.0, 0.96, 0.78)
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.88, 0.42)
	core_mat.emission_energy_multiplier = 2.4
	core_mat.roughness = 0.20

	var mid_mat := StandardMaterial3D.new()
	mid_mat.albedo_color = Color(1.0, 0.48, 0.08)
	mid_mat.emission_enabled = true
	mid_mat.emission = Color(1.0, 0.38, 0.05)
	mid_mat.emission_energy_multiplier = 1.9
	mid_mat.roughness = 0.25

	var outer_mat := StandardMaterial3D.new()
	outer_mat.albedo_color = Color(0.95, 0.18, 0.04)
	outer_mat.emission_enabled = true
	outer_mat.emission = Color(0.92, 0.16, 0.03)
	outer_mat.emission_energy_multiplier = 1.5
	outer_mat.roughness = 0.30

	var core_sp := SphereMesh.new()
	core_sp.radius = 0.28
	core_sp.height = 0.56
	core_sp.radial_segments = 16
	core_sp.rings = 10
	var st_core := SurfaceTool.new()
	st_core.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_core.set_material(core_mat)
	st_core.append_from(core_sp, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.06, 0.0)))
	st_core.commit(mesh)

	var cone_mid := CylinderMesh.new()
	cone_mid.top_radius = 0.02
	cone_mid.bottom_radius = 0.24
	cone_mid.height = 0.76
	cone_mid.radial_segments = 10
	var st_mid := SurfaceTool.new()
	st_mid.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_mid.set_material(mid_mat)
	st_mid.append_from(cone_mid, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.14, 0.0)))
	for i in range(4):
		var a: float = float(i) * TAU * 0.25
		var b_rot := Basis.from_euler(Vector3(deg_to_rad(18.0), a, 0.0))
		st_mid.append_from(cone_mid, 0, Transform3D(b_rot.scaled(Vector3(0.70, 0.75, 0.70)), Vector3(cos(a) * 0.16, 0.04, sin(a) * 0.16)))
	st_mid.commit(mesh)

	var spark_box := BoxMesh.new()
	spark_box.size = Vector3(0.11, 0.11, 0.11)
	var st_out := SurfaceTool.new()
	st_out.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_out.set_material(outer_mat)
	for i in range(6):
		var a: float = float(i) * TAU / 6.0
		var r_basis := Basis.from_euler(Vector3(0.6, a, 0.8))
		st_out.append_from(spark_box, 0, Transform3D(r_basis, Vector3(cos(a) * 0.36, -0.04 + float(i % 2) * 0.28, sin(a) * 0.36)))
	st_out.commit(mesh)

	return mesh


## B) Ice pickup (~0.95 m): faceted crystalline cyan sphere (clearcoat 1.0, roughness 0.05) + crystal spikes.
func _build_ice_sphere_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()

	var ice_mat := StandardMaterial3D.new()
	ice_mat.albedo_color = Color(0.45, 0.90, 1.0, 1.0)
	ice_mat.roughness = 0.05
	ice_mat.metallic = 0.22
	ice_mat.clearcoat_enabled = true
	ice_mat.clearcoat = 1.0
	ice_mat.clearcoat_roughness = 0.04
	ice_mat.emission_enabled = true
	ice_mat.emission = Color(0.24, 0.78, 1.0)
	ice_mat.emission_energy_multiplier = 0.72

	var frost_mat := StandardMaterial3D.new()
	frost_mat.albedo_color = Color(0.84, 0.97, 1.0, 1.0)
	frost_mat.roughness = 0.08
	frost_mat.metallic = 0.15
	frost_mat.clearcoat_enabled = true
	frost_mat.clearcoat = 1.0
	frost_mat.emission_enabled = true
	frost_mat.emission = Color(0.58, 0.94, 1.0)
	frost_mat.emission_energy_multiplier = 0.95

	# Low-segment faceted sphere for crisp crystalline reflections
	var faceted := SphereMesh.new()
	faceted.radius = 0.36
	faceted.height = 0.72
	faceted.radial_segments = 10
	faceted.rings = 5
	var st_ice := SurfaceTool.new()
	st_ice.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_ice.set_material(ice_mat)
	st_ice.append_from(faceted, 0, Transform3D.IDENTITY)
	st_ice.commit(mesh)

	# Octahedral frost crystal spikes protruding symmetrically
	var spike := CylinderMesh.new()
	spike.top_radius = 0.01
	spike.bottom_radius = 0.10
	spike.height = 0.34
	spike.radial_segments = 5
	var st_fr := SurfaceTool.new()
	st_fr.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_fr.set_material(frost_mat)
	var spike_dirs: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(180.0, 0.0, 0.0),
		Vector3(90.0, 0.0, 0.0),
		Vector3(-90.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 90.0),
		Vector3(0.0, 0.0, -90.0),
	]
	for rot_d in spike_dirs:
		var b := Basis.from_euler(Vector3(deg_to_rad(rot_d.x), deg_to_rad(rot_d.y), deg_to_rad(rot_d.z)))
		st_fr.append_from(spike, 0, Transform3D(b, b * Vector3(0.0, 0.32, 0.0)))
	st_fr.commit(mesh)

	return mesh


## C) Grade 7.0 pickup (~0.95 m): bold 3D red/gold shiny numeral "7" with golden outline bevels.
func _build_grade_seven_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()

	var red_mat := StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.92, 0.10, 0.12, 1.0)
	red_mat.metallic = 0.25
	red_mat.roughness = 0.18
	red_mat.clearcoat_enabled = true
	red_mat.clearcoat = 0.90
	red_mat.emission_enabled = true
	red_mat.emission = Color(0.96, 0.14, 0.10)
	red_mat.emission_energy_multiplier = 0.85

	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(1.0, 0.82, 0.18, 1.0)
	gold_mat.metallic = 0.82
	gold_mat.roughness = 0.18
	gold_mat.clearcoat_enabled = true
	gold_mat.clearcoat = 0.85
	gold_mat.emission_enabled = true
	gold_mat.emission = Color(1.0, 0.78, 0.14)
	gold_mat.emission_energy_multiplier = 0.65

	var st_red := SurfaceTool.new()
	st_red.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_red.set_material(red_mat)

	# Top horizontal bar of "7"
	var top_bar := BoxMesh.new()
	top_bar.size = Vector3(0.62, 0.16, 0.18)
	st_red.append_from(top_bar, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.36, 0.0)))

	# Diagonal stem of "7"
	var stem := BoxMesh.new()
	stem.size = Vector3(0.18, 0.82, 0.18)
	var stem_rot := Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(-23.0)))
	st_red.append_from(stem, 0, Transform3D(stem_rot, Vector3(0.06, -0.02, 0.0)))

	# European crossbar across the middle of the "7" for instant silhouette readability
	var cross := BoxMesh.new()
	cross.size = Vector3(0.38, 0.11, 0.20)
	st_red.append_from(cross, 0, Transform3D(Basis.IDENTITY, Vector3(0.06, 0.02, 0.0)))
	st_red.commit(mesh)

	# Golden backing frame & sparkles around the 7
	var st_gold := SurfaceTool.new()
	st_gold.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_gold.set_material(gold_mat)

	var top_rim := BoxMesh.new()
	top_rim.size = Vector3(0.68, 0.21, 0.11)
	st_gold.append_from(top_rim, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.36, 0.0)))

	var stem_rim := BoxMesh.new()
	stem_rim.size = Vector3(0.24, 0.88, 0.11)
	st_gold.append_from(stem_rim, 0, Transform3D(stem_rot, Vector3(0.06, -0.02, 0.0)))

	var star := BoxMesh.new()
	star.size = Vector3(0.10, 0.10, 0.10)
	var star_rot := Basis.from_euler(Vector3(0.7, 0.7, 0.7))
	for sp in [Vector3(-0.36, 0.44, 0.10), Vector3(0.38, 0.32, -0.08), Vector3(-0.22, -0.32, 0.10)]:
		st_gold.append_from(star, 0, Transform3D(star_rot, sp))
	st_gold.commit(mesh)

	return mesh


# ==============================================================================
# AAA RUNNER VFX (FIRE MULTILAYER + ICE CRYSTAL ARMOR + GRADE 7 SPARKLES)
# ==============================================================================

func _init_runner_vfx() -> void:
	_runner_vfx_root = Node3D.new()
	_runner_vfx_root.name = "RunnerPowerUpVFX"
	add_child(_runner_vfx_root)

	var soft_tex: ImageTexture = _make_soft_glow_texture()
	var star_tex: ImageTexture = _make_diamond_spark_texture()

	# --- A) FIRE MULTILAYER VFX + DYNAMIC OMNILIGHT3D ---
	_fire_vfx_root = Node3D.new()
	_fire_vfx_root.name = "FireModeVFX"
	_fire_vfx_root.visible = false
	_runner_vfx_root.add_child(_fire_vfx_root)

	var flame_quad := QuadMesh.new()
	flame_quad.size = Vector2(0.52, 0.62)
	var flame_mat := StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flame_mat.vertex_color_use_as_albedo = true
	flame_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	flame_mat.albedo_texture = soft_tex
	flame_quad.material = flame_mat

	# Layer 1: Rising incandescent flames (white -> yellow -> orange -> red -> dark smoke)
	var flames_ppm := ParticleProcessMaterial.new()
	flames_ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	flames_ppm.emission_box_extents = Vector3(0.32, 0.52, 0.24)
	flames_ppm.direction = Vector3(0.0, 1.0, 0.25)
	flames_ppm.spread = 22.0
	flames_ppm.initial_velocity_min = 1.6
	flames_ppm.initial_velocity_max = 3.2
	flames_ppm.gravity = Vector3(0.0, 2.4, 2.2)
	flames_ppm.scale_min = 0.75
	flames_ppm.scale_max = 1.35
	flames_ppm.color_ramp = _make_color_ramp([
		Color(1.0, 1.0, 0.94, 0.95),
		Color(1.0, 0.88, 0.22, 0.92),
		Color(1.0, 0.42, 0.05, 0.82),
		Color(0.86, 0.10, 0.02, 0.55),
		Color(0.18, 0.14, 0.14, 0.0),
	], [0.0, 0.22, 0.50, 0.78, 1.0])

	_fire_flames_gpu = GPUParticles3D.new()
	_fire_flames_gpu.name = "FireFlamesLayer"
	_fire_flames_gpu.position = Vector3(0.0, 0.88, 0.0)
	_fire_flames_gpu.amount = 44
	_fire_flames_gpu.lifetime = 0.46
	_fire_flames_gpu.local_coords = false
	_fire_flames_gpu.emitting = false
	_fire_flames_gpu.draw_pass_1 = flame_quad
	_fire_flames_gpu.process_material = flames_ppm
	_fire_vfx_root.add_child(_fire_flames_gpu)

	# Layer 2: Hot embers flying backward behind the sprinting runner
	var ember_quad := QuadMesh.new()
	ember_quad.size = Vector2(0.14, 0.14)
	var ember_mat := StandardMaterial3D.new()
	ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ember_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ember_mat.vertex_color_use_as_albedo = true
	ember_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	ember_mat.albedo_texture = star_tex
	ember_quad.material = ember_mat

	var embers_ppm := ParticleProcessMaterial.new()
	embers_ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	embers_ppm.emission_box_extents = Vector3(0.38, 0.65, 0.22)
	embers_ppm.direction = Vector3(0.0, 0.25, 1.0)
	embers_ppm.spread = 28.0
	embers_ppm.initial_velocity_min = 6.5
	embers_ppm.initial_velocity_max = 12.5
	embers_ppm.gravity = Vector3(0.0, 1.2, 4.0)
	embers_ppm.scale_min = 0.7
	embers_ppm.scale_max = 1.5
	embers_ppm.color_ramp = _make_color_ramp([
		Color(1.0, 0.96, 0.72, 1.0),
		Color(1.0, 0.56, 0.08, 0.95),
		Color(0.90, 0.16, 0.02, 0.0),
	], [0.0, 0.45, 1.0])

	_fire_embers_gpu = GPUParticles3D.new()
	_fire_embers_gpu.name = "FireEmbersLayer"
	_fire_embers_gpu.position = Vector3(0.0, 0.95, 0.18)
	_fire_embers_gpu.amount = 36
	_fire_embers_gpu.lifetime = 0.55
	_fire_embers_gpu.local_coords = false
	_fire_embers_gpu.emitting = false
	_fire_embers_gpu.draw_pass_1 = ember_quad
	_fire_embers_gpu.process_material = embers_ppm
	_fire_vfx_root.add_child(_fire_embers_gpu)

	# Layer 3: Fiery foot trail hugging the tracks behind the runner's shoes
	var feet_ppm := ParticleProcessMaterial.new()
	feet_ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	feet_ppm.emission_box_extents = Vector3(0.28, 0.06, 0.18)
	feet_ppm.direction = Vector3(0.0, 0.18, 1.0)
	feet_ppm.spread = 14.0
	feet_ppm.initial_velocity_min = 7.0
	feet_ppm.initial_velocity_max = 10.5
	feet_ppm.gravity = Vector3(0.0, 0.6, 0.0)
	feet_ppm.scale_min = 0.65
	feet_ppm.scale_max = 1.15
	feet_ppm.color_ramp = flames_ppm.color_ramp

	_fire_feet_gpu = GPUParticles3D.new()
	_fire_feet_gpu.name = "FireFeetTrailLayer"
	_fire_feet_gpu.position = Vector3(0.0, 0.16, 0.22)
	_fire_feet_gpu.amount = 28
	_fire_feet_gpu.lifetime = 0.36
	_fire_feet_gpu.local_coords = false
	_fire_feet_gpu.emitting = false
	_fire_feet_gpu.draw_pass_1 = flame_quad
	_fire_feet_gpu.process_material = feet_ppm
	_fire_vfx_root.add_child(_fire_feet_gpu)

	_fire_light = OmniLight3D.new()
	_fire_light.name = "FireOmniLight"
	_fire_light.position = Vector3(0.0, 1.25, 0.10)
	_fire_light.light_color = Color("#FF7A1A")
	_fire_light.light_energy = 4.0
	_fire_light.omni_range = 9.2
	_fire_light.omni_attenuation = 1.15
	_fire_light.shadow_enabled = false
	_fire_light.visible = false
	_fire_vfx_root.add_child(_fire_light)

	# --- B) ICE ARMOR CRYSTALS + FROST MIST + OMNILIGHT3D ---
	_ice_vfx_root = Node3D.new()
	_ice_vfx_root.name = "IceModeVFX"
	_ice_vfx_root.visible = false
	_runner_vfx_root.add_child(_ice_vfx_root)

	_ice_armor_pivot = Node3D.new()
	_ice_armor_pivot.name = "IceCrystalArmor"
	_ice_armor_pivot.position = Vector3(0.0, 0.96, 0.0)
	_ice_vfx_root.add_child(_ice_armor_pivot)

	# Translucent geometric ice armor shards surrounding (never replacing) the opaque runner body
	var crystal_mat := StandardMaterial3D.new()
	crystal_mat.albedo_color = Color(0.45, 0.92, 1.0, 0.56)
	crystal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	crystal_mat.roughness = 0.06
	crystal_mat.metallic = 0.18
	crystal_mat.clearcoat_enabled = true
	crystal_mat.clearcoat = 1.0
	crystal_mat.emission_enabled = true
	crystal_mat.emission = Color(0.30, 0.85, 1.0)
	crystal_mat.emission_energy_multiplier = 0.88
	crystal_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var shard_mesh := CylinderMesh.new()
	shard_mesh.top_radius = 0.01
	shard_mesh.bottom_radius = 0.095
	shard_mesh.height = 0.42
	shard_mesh.radial_segments = 5

	for i in range(6):
		var ang: float = float(i) * TAU / 6.0
		var shard := MeshInstance3D.new()
		shard.mesh = shard_mesh
		shard.material_override = crystal_mat
		shard.position = Vector3(cos(ang) * 0.62, -0.10 + float(i % 2) * 0.34, sin(ang) * 0.62)
		shard.rotation = Vector3(deg_to_rad(14.0 if i % 2 == 0 else -14.0), -ang, deg_to_rad(18.0))
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ice_armor_pivot.add_child(shard)

	var frost_ring := MeshInstance3D.new()
	var f_torus := TorusMesh.new()
	f_torus.inner_radius = 0.58
	f_torus.outer_radius = 0.65
	f_torus.rings = 18
	f_torus.ring_segments = 6
	frost_ring.mesh = f_torus
	frost_ring.material_override = crystal_mat
	frost_ring.position = Vector3(0.0, -0.18, 0.0)
	frost_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ice_armor_pivot.add_child(frost_ring)

	var mist_ppm := ParticleProcessMaterial.new()
	mist_ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mist_ppm.emission_sphere_radius = 0.58
	mist_ppm.direction = Vector3(0.0, 0.25, 1.0)
	mist_ppm.spread = 45.0
	mist_ppm.initial_velocity_min = 1.8
	mist_ppm.initial_velocity_max = 4.2
	mist_ppm.gravity = Vector3(0.0, -0.6, 2.0)
	mist_ppm.scale_min = 0.85
	mist_ppm.scale_max = 1.45
	mist_ppm.color_ramp = _make_color_ramp([
		Color(0.84, 0.98, 1.0, 0.68),
		Color(0.30, 0.85, 1.0, 0.45),
		Color(0.20, 0.65, 0.95, 0.0),
	], [0.0, 0.48, 1.0])

	_ice_mist_gpu = GPUParticles3D.new()
	_ice_mist_gpu.name = "IceMistLayer"
	_ice_mist_gpu.position = Vector3(0.0, 0.92, 0.0)
	_ice_mist_gpu.amount = 30
	_ice_mist_gpu.lifetime = 0.58
	_ice_mist_gpu.local_coords = false
	_ice_mist_gpu.emitting = false
	_ice_mist_gpu.draw_pass_1 = flame_quad
	_ice_mist_gpu.process_material = mist_ppm
	_ice_vfx_root.add_child(_ice_mist_gpu)

	var ice_spark_ppm := ParticleProcessMaterial.new()
	ice_spark_ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	ice_spark_ppm.emission_sphere_radius = 0.62
	ice_spark_ppm.direction = Vector3(0.0, 0.35, 1.0)
	ice_spark_ppm.spread = 65.0
	ice_spark_ppm.initial_velocity_min = 2.6
	ice_spark_ppm.initial_velocity_max = 6.0
	ice_spark_ppm.gravity = Vector3(0.0, -2.0, 2.4)
	ice_spark_ppm.scale_min = 0.8
	ice_spark_ppm.scale_max = 1.55
	ice_spark_ppm.color_ramp = _make_color_ramp([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(0.30, 0.88, 1.0, 0.92),
		Color(0.20, 0.72, 1.0, 0.0),
	], [0.0, 0.5, 1.0])

	_ice_shards_gpu = GPUParticles3D.new()
	_ice_shards_gpu.name = "IceSparklesLayer"
	_ice_shards_gpu.position = Vector3(0.0, 1.0, 0.0)
	_ice_shards_gpu.amount = 28
	_ice_shards_gpu.lifetime = 0.50
	_ice_shards_gpu.local_coords = false
	_ice_shards_gpu.emitting = false
	_ice_shards_gpu.draw_pass_1 = ember_quad
	_ice_shards_gpu.process_material = ice_spark_ppm
	_ice_vfx_root.add_child(_ice_shards_gpu)

	_ice_light = OmniLight3D.new()
	_ice_light.name = "IceOmniLight"
	_ice_light.position = Vector3(0.0, 1.20, 0.10)
	_ice_light.light_color = Color("#4DD8FF")
	_ice_light.light_energy = 3.0
	_ice_light.omni_range = 8.2
	_ice_light.omni_attenuation = 1.15
	_ice_light.shadow_enabled = false
	_ice_light.visible = false
	_ice_vfx_root.add_child(_ice_light)

	# --- C) GRADE 7.0 GOLDEN SPARKLES + LIGHT ---
	_seven_vfx_root = Node3D.new()
	_seven_vfx_root.name = "GradeSevenVFX"
	_seven_vfx_root.visible = false
	_runner_vfx_root.add_child(_seven_vfx_root)

	var gold_ppm := ParticleProcessMaterial.new()
	gold_ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	gold_ppm.emission_sphere_radius = 0.72
	gold_ppm.direction = Vector3(0.0, 0.9, 0.15)
	gold_ppm.spread = 80.0
	gold_ppm.initial_velocity_min = 2.8
	gold_ppm.initial_velocity_max = 6.2
	gold_ppm.gravity = Vector3(0.0, -3.5, 0.0)
	gold_ppm.scale_min = 0.95
	gold_ppm.scale_max = 1.75
	gold_ppm.color_ramp = _make_color_ramp([
		Color(1.0, 0.98, 0.80, 1.0),
		Color(1.0, 0.80, 0.16, 0.95),
		Color(0.95, 0.25, 0.08, 0.0),
	], [0.0, 0.55, 1.0])

	_seven_sparkle_gpu = GPUParticles3D.new()
	_seven_sparkle_gpu.name = "GradeSevenSparkles"
	_seven_sparkle_gpu.position = Vector3(0.0, 1.15, 0.0)
	_seven_sparkle_gpu.amount = 34
	_seven_sparkle_gpu.lifetime = 0.56
	_seven_sparkle_gpu.local_coords = false
	_seven_sparkle_gpu.emitting = false
	_seven_sparkle_gpu.draw_pass_1 = ember_quad
	_seven_sparkle_gpu.process_material = gold_ppm
	_seven_vfx_root.add_child(_seven_sparkle_gpu)

	_seven_light = OmniLight3D.new()
	_seven_light.name = "GradeSevenLight"
	_seven_light.position = Vector3(0.0, 1.4, 0.15)
	_seven_light.light_color = Color("#F5C542")
	_seven_light.light_energy = 2.6
	_seven_light.omni_range = 7.5
	_seven_light.shadow_enabled = false
	_seven_light.visible = false
	_seven_vfx_root.add_child(_seven_light)


func _init_shatter_pool() -> void:
	_shatter_ice_mat = StandardMaterial3D.new()
	_shatter_ice_mat.albedo_color = Color(0.55, 0.93, 1.0, 1.0)
	_shatter_ice_mat.roughness = 0.08
	_shatter_ice_mat.metallic = 0.22
	_shatter_ice_mat.clearcoat_enabled = true
	_shatter_ice_mat.clearcoat = 1.0
	_shatter_ice_mat.emission_enabled = true
	_shatter_ice_mat.emission = Color(0.28, 0.84, 1.0)
	_shatter_ice_mat.emission_energy_multiplier = 0.65

	_shatter_fire_mat = StandardMaterial3D.new()
	_shatter_fire_mat.albedo_color = Color(1.0, 0.48, 0.10, 1.0)
	_shatter_fire_mat.roughness = 0.24
	_shatter_fire_mat.emission_enabled = true
	_shatter_fire_mat.emission = Color(1.0, 0.42, 0.05)
	_shatter_fire_mat.emission_energy_multiplier = 1.3

	_shatter_hazard_mat = StandardMaterial3D.new()
	_shatter_hazard_mat.albedo_color = Color(0.95, 0.78, 0.12, 1.0)
	_shatter_hazard_mat.roughness = 0.35
	_shatter_hazard_mat.metallic = 0.35

	var chunk_mesh := BoxMesh.new()
	chunk_mesh.size = Vector3(0.28, 0.22, 0.18)

	var spark_quad := QuadMesh.new()
	spark_quad.size = Vector2(0.18, 0.18)
	var sq_mat := StandardMaterial3D.new()
	sq_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sq_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sq_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sq_mat.vertex_color_use_as_albedo = true
	sq_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sq_mat.albedo_texture = _make_diamond_spark_texture()
	spark_quad.material = sq_mat

	var ppm_ice := ParticleProcessMaterial.new()
	ppm_ice.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	ppm_ice.emission_box_extents = Vector3(0.95, 0.55, 0.25)
	ppm_ice.direction = Vector3(0.0, 0.6, -0.6)
	ppm_ice.spread = 110.0
	ppm_ice.initial_velocity_min = 4.5
	ppm_ice.initial_velocity_max = 10.0
	ppm_ice.gravity = Vector3(0.0, -9.8, 0.0)
	ppm_ice.scale_min = 0.9
	ppm_ice.scale_max = 1.9
	ppm_ice.color_ramp = _make_color_ramp([
		Color(0.94, 0.99, 1.0, 1.0),
		Color(0.32, 0.86, 1.0, 0.92),
		Color(0.15, 0.55, 0.90, 0.0),
	], [0.0, 0.45, 1.0])

	var ppm_fire := ParticleProcessMaterial.new()
	ppm_fire.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	ppm_fire.emission_box_extents = Vector3(0.95, 0.55, 0.25)
	ppm_fire.direction = Vector3(0.0, 0.65, -0.6)
	ppm_fire.spread = 115.0
	ppm_fire.initial_velocity_min = 5.0
	ppm_fire.initial_velocity_max = 11.0
	ppm_fire.gravity = Vector3(0.0, -8.5, 0.0)
	ppm_fire.scale_min = 0.9
	ppm_fire.scale_max = 1.9
	ppm_fire.color_ramp = _make_color_ramp([
		Color(1.0, 0.96, 0.72, 1.0),
		Color(1.0, 0.48, 0.08, 0.94),
		Color(0.90, 0.12, 0.02, 0.0),
	], [0.0, 0.45, 1.0])

	for i in range(SHATTER_POOL_SIZE):
		var root := Node3D.new()
		root.name = "ShatterBurst_%d" % i
		root.visible = false
		_vfx_container.add_child(root)

		var shards: Array = []
		var vels: Array = []
		var spins: Array = []
		for s in range(SHATTER_SHARDS_PER_BURST):
			var mi := MeshInstance3D.new()
			mi.mesh = chunk_mesh
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
			shards.append(mi)
			vels.append(Vector3.ZERO)
			spins.append(Vector3.ZERO)

		var gpu := GPUParticles3D.new()
		gpu.name = "BurstParticles"
		gpu.one_shot = true
		gpu.emitting = false
		gpu.explosiveness = 0.94
		gpu.amount = 26
		gpu.lifetime = 0.52
		gpu.local_coords = false
		gpu.draw_pass_1 = spark_quad
		gpu.process_material = ppm_ice
		root.add_child(gpu)

		_shatter_pool.append({
			"root": root,
			"shards": shards,
			"vels": vels,
			"spins": spins,
			"particles": gpu,
			"ppm_ice": ppm_ice,
			"ppm_fire": ppm_fire,
			"active": false,
			"timer": 0.0,
		})


func _init_coin_pool() -> void:
	_coin_mesh = CylinderMesh.new()
	_coin_mesh.top_radius = 0.22
	_coin_mesh.bottom_radius = 0.22
	_coin_mesh.height = 0.055
	_coin_mesh.radial_segments = 16

	_coin_mat = StandardMaterial3D.new()
	_coin_mat.albedo_color = Color(1.0, 0.84, 0.16, 1.0)
	_coin_mat.metallic = 0.88
	_coin_mat.roughness = 0.16
	_coin_mat.clearcoat_enabled = true
	_coin_mat.clearcoat = 0.85
	_coin_mat.emission_enabled = true
	_coin_mat.emission = Color(1.0, 0.78, 0.12)
	_coin_mat.emission_energy_multiplier = 0.55

	for i in range(COIN_POOL_SIZE):
		var mi := MeshInstance3D.new()
		mi.name = "GoldCoin_%d" % i
		mi.mesh = _coin_mesh
		mi.material_override = _coin_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		_coins_container.add_child(mi)
		_coin_pool.append({
			"mesh": mi,
			"active": false,
			"t": 0.0,
			"duration": 0.6,
			"start": Vector3.ZERO,
			"peak": Vector3.ZERO,
			"coin_idx": 0,
		})


func _make_color_ramp(colors: Array[Color], offsets: Array[float]) -> GradientTexture1D:
	var grad := Gradient.new()
	grad.colors = PackedColorArray(colors)
	grad.offsets = PackedFloat32Array(offsets)
	var tex := GradientTexture1D.new()
	tex.gradient = grad
	tex.width = 64
	return tex


func _make_soft_glow_texture() -> ImageTexture:
	var s: int = 32
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var half: float = float(s - 1) * 0.5
	for y in range(s):
		for x in range(s):
			var dx: float = (float(x) - half) / half
			var dy: float = (float(y) - half) / half
			var r: float = sqrt(dx * dx + dy * dy)
			var a: float = pow(clampf(1.0 - r, 0.0, 1.0), 1.75)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func _make_diamond_spark_texture() -> ImageTexture:
	var s: int = 32
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var half: float = float(s - 1) * 0.5
	for y in range(s):
		for x in range(s):
			var dx: float = absf(float(x) - half) / half
			var dy: float = absf(float(y) - half) / half
			var star: float = clampf(1.0 - minf((dx + dy) * 0.85, sqrt(dx * dx + dy * dy) * 1.05), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(star, 1.8)))
	return ImageTexture.create_from_image(img)

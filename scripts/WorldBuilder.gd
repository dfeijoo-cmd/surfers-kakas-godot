extends Node3D
class_name WorldBuilder

## Infinite 3-biome procedural runner world for Surfers Kaka's Edition V2 (Godot 4.8 Mobile Vulkan).
## Features:
##   - 3 rotating dynamic biomes every ~380-450 m with smooth lighting/fog transitions:
##     1) AVENIDA CENTRAL (Golden Hour skyline + traffic)
##     2) TÚNEL METRO (dark concrete vault + rhythmic ceiling LEDs + bright train headlights)
##     3) PUENTE ELEVADO (open panoramic sunset sky + metallic railings + cable-stayed towers)
##   - True per-run RandomNumberGenerator procedural adrenaline patterns (slaloms, jump->roll,
##     chained rooftop ramps, narrow corridors, oncoming express trains)
##   - Progressive oncoming moving trains (25% -> 50% after 600 m) with LED flares & track warnings
##   - Clean 50 m menu showcase clear zone (Z from +15 to -45 free on all 3 lanes)

signal biome_changed(biome_name: String, accent_color: Color)

enum BarrierType {
	LOW = 0,
	HIGH = 1,
}

enum BiomeType {
	GOLDEN_AVENUE = 0,
	SUBWAY_TUNNEL = 1,
	ELEVATED_BRIDGE = 2,
}

const LANE_WIDTH: float = 3.0
const SEGMENT_LENGTH: float = 40.0
const SEGMENT_COUNT: int = 9
const DECK_WIDTH: float = 11.6
const AVENUE_Y: float = -9.0
const TRAIN_WIDTH: float = 2.34
const TRAIN_HEIGHT: float = 3.25
const TRAIN_CAR_LENGTH: float = 15.0
const RAMP_LENGTH: float = 7.0

const LOW_BARRIER_HEIGHT: float = 1.05
const HIGH_BARRIER_CLEARANCE: float = 1.22
const BARRIER_POOL_SIZE: int = 18
const BIOME_MIN_INTERVAL_M: float = 380.0
const BIOME_MAX_INTERVAL_M: float = 450.0
const BIOME_LEAD_OFFSET_M: float = 300.0

const GANTRY_SIGNS: PackedStringArray = [
	"ESTACIÓN LOS KAKA'S",
	"VÍA KITO #10 · BARÇA",
	"CORREDOR CARLOS #7 · MIGUEL #9",
	"PARADERO JOAQUIN #8 · CARTES #11",
]

const URBAN_BILLBOARDS: Array[Dictionary] = [
	{"title": "PIZZERÍA LOS KAKA'S · 2x1", "sub": "HORNO DE PIEDRA · ESTACIÓN SUR", "mat": "sign_face_blaugrana_garnet", "accent": "blaugrana_gold", "size": 72},
	{"title": "VISCA EL BARÇA · CLUB KAKA'S", "sub": "PASIÓN BLAUGRANA · SECTOR 10", "mat": "sign_face_blaugrana_blue", "accent": "blaugrana_garnet", "size": 66},
	{"title": "COPA VOLEY LOS KAKA'S", "sub": "TORNEO METROPOLITANO · CANCHA 8", "mat": "sign_face_blaugrana_blue", "accent": "blaugrana_gold", "size": 72},
	{"title": "BURGER KAKA'S · ¡ME DA UNA PORFA!", "sub": "DOBLE CHEDDAR · VÍA EXPRESA", "mat": "sign_face_dark_slate", "accent": "blaugrana_gold", "size": 54},
	{"title": "LA GORDA EXPRESS", "sub": "RUTA DIRECTA · LOS KAKA'S", "mat": "sign_face_blaugrana_garnet", "accent": "blaugrana_gold", "size": 84},
	{"title": "¿WASHED? ¡NUNCA!", "sub": "LOS KAKA'S EDITION · FULL RITMO", "mat": "sign_face_dark_slate", "accent": "blaugrana_garnet", "size": 86},
]

@export var scroll_speed: float = 20.0
@export var reflection_probe_path: NodePath = NodePath("../ReflectionProbe")
@export var world_environment_path: NodePath = NodePath("../WorldEnvironment")
@export var sun_light_path: NodePath = NodePath("../SunLight")

var _rng := RandomNumberGenerator.new()

var _segments: Array[Node3D] = []
var _segment_meta: Dictionary = {}
var _segment_gantry_labels: Dictionary = {}
var _gantry_cycle_idx: int = 0
var _trains: Array[Dictionary] = []
var _barriers: Array[Dictionary] = []
var _traffic_cars: Array[Dictionary] = []
var _materials: Dictionary = {}
var _meshes: Dictionary = {}
var _box_cache: Dictionary = {}
var _building_mesh_cache: Dictionary = {}
var _train_car_mesh_cache: Dictionary = {}

var _world_container: Node3D
var _train_container: Node3D
var _barrier_container: Node3D
var _traffic_container: Node3D
var _world_env: WorldEnvironment
var _sun_light: DirectionalLight3D

var _distance_traveled: float = 0.0
var _scrolling_active: bool = false
var _is_paused: bool = false
var _next_pattern_z: float = -46.0
var _last_pattern_id: int = -1
var _warning_pulse_time: float = 0.0

# 3-Biome dynamic rotation & smooth transition state
var _spawn_biome: int = BiomeType.GOLDEN_AVENUE
var _active_biome: int = BiomeType.GOLDEN_AVENUE
var _next_biome_spawn_dist: float = 110.0


func _ready() -> void:
	_rng.randomize()

	_world_env = get_node_or_null(world_environment_path) as WorldEnvironment
	_sun_light = get_node_or_null(sun_light_path) as DirectionalLight3D

	_world_container = Node3D.new()
	_world_container.name = "ViaductSegments"
	add_child(_world_container)

	_train_container = Node3D.new()
	_train_container.name = "Trains"
	add_child(_train_container)

	_barrier_container = Node3D.new()
	_barrier_container.name = "RailwayBarriers"
	add_child(_barrier_container)

	_traffic_container = Node3D.new()
	_traffic_container.name = "LowerTraffic"
	add_child(_traffic_container)

	_init_materials()
	_init_shared_meshes()
	_build_initial_segments()
	_init_train_pool()
	_init_barrier_pool()
	_build_lower_traffic()
	_configure_reflection_probe()
	prepare_menu_showcase()


func set_scrolling_active(active: bool) -> void:
	_scrolling_active = active


func set_paused(paused: bool) -> void:
	_is_paused = paused


## Cleans and aligns the world for the Start Menu showcase:
## - First 50+ m of track (Z from +15 to -45) are 100% free of trains and barriers on all 3 lanes
## - Restores Golden Hour Avenue segments and environment lighting immediately
func prepare_menu_showcase() -> void:
	_scrolling_active = false
	_is_paused = false
	_distance_traveled = 0.0
	_spawn_biome = BiomeType.GOLDEN_AVENUE
	_active_biome = BiomeType.GOLDEN_AVENUE
	_next_biome_spawn_dist = 120.0

	# Align segments cleanly and restore Golden Hour Avenue on every segment
	for i in range(_segments.size()):
		var seg: Node3D = _segments[i]
		seg.position.z = 20.0 - float(i) * SEGMENT_LENGTH
		_apply_segment_biome(seg, BiomeType.GOLDEN_AVENUE)

	if _traffic_container != null:
		_traffic_container.visible = true
	_apply_biome_environment(BiomeType.GOLDEN_AVENUE, 1.0)

	# Hide all barriers so the menu frame is 100% unobstructed
	for b in _barriers:
		b["active"] = false
		b["broken"] = false
		b["near_miss_awarded"] = false
		var b_node: Node3D = b["node"]
		b_node.visible = false
		b_node.position = Vector3(0.0, 0.0, 400.0)

	# Clear all trains from Z in [+15, -45] and park 2 scenic distant trains far ahead (Z <= -68)
	var parked_scenic: int = 0
	for entry in _trains:
		_deactivate_train(entry)
		if parked_scenic == 0 and not bool(entry["has_ramp"]):
			_activate_train(entry, -1, -76.0, false, 0.0)
			parked_scenic += 1
		elif parked_scenic == 1 and bool(entry["has_ramp"]):
			_activate_train(entry, 1, -92.0, false, 0.0)
			parked_scenic += 1


func reset_world_for_new_run() -> void:
	_rng.randomize()
	_distance_traveled = 0.0
	_is_paused = false
	_scrolling_active = true
	_last_pattern_id = -1
	_warning_pulse_time = 0.0

	# Start every run in Golden Hour Avenue, scheduling the first biome change at ~380-450 m arrival
	_spawn_biome = BiomeType.GOLDEN_AVENUE
	_active_biome = BiomeType.GOLDEN_AVENUE
	var first_arrival: float = _rng.randf_range(BIOME_MIN_INTERVAL_M, BIOME_MAX_INTERVAL_M)
	_next_biome_spawn_dist = maxf(60.0, first_arrival - BIOME_LEAD_OFFSET_M)

	for i in range(_segments.size()):
		var seg: Node3D = _segments[i]
		seg.position.z = 20.0 - float(i) * SEGMENT_LENGTH
		_apply_segment_biome(seg, BiomeType.GOLDEN_AVENUE)

	if _traffic_container != null:
		_traffic_container.visible = true
	_apply_biome_environment(BiomeType.GOLDEN_AVENUE, 1.0)

	# Clear all pooled obstacles cleanly
	for entry in _trains:
		_deactivate_train(entry)
	for b in _barriers:
		b["active"] = false
		b["broken"] = false
		b["near_miss_awarded"] = false
		var b_node: Node3D = b["node"]
		b_node.visible = false
		b_node.position = Vector3(0.0, 0.0, 400.0)

	# Begin procedural randomized waves safely ahead of runner (first 44 m fair runway)
	_next_pattern_z = -46.0
	_populate_world_to_horizon()


func _process(delta: float) -> void:
	if _is_paused:
		return

	# Keep lower avenue background traffic alive during Golden Hour Avenue (even in Menu)
	var effective_scroll: float = scroll_speed if _scrolling_active else 0.0
	if _traffic_container != null and _traffic_container.visible:
		for car_entry in _traffic_cars:
			var car_node: Node3D = car_entry["node"]
			var dir_speed: float = car_entry["speed"]
			car_node.position.z += (effective_scroll + dir_speed) * delta
			if car_node.position.z > 55.0:
				car_node.position.z -= 280.0
			elif car_node.position.z < -225.0:
				car_node.position.z += 280.0

	if not _scrolling_active:
		return

	var dz: float = scroll_speed * delta
	_distance_traveled += dz
	_warning_pulse_time += delta

	# Advance biome schedule for newly recycled horizon segments (~380-450 m per biome)
	if _distance_traveled >= _next_biome_spawn_dist:
		_spawn_biome = (_spawn_biome + 1) % 3
		_next_biome_spawn_dist += _rng.randf_range(BIOME_MIN_INTERVAL_M, BIOME_MAX_INTERVAL_M)

	# Recycle viaduct segments seamlessly and apply target biome on horizon wrap
	var recycle_z: float = SEGMENT_LENGTH * 1.5
	var total_span: float = SEGMENT_LENGTH * float(SEGMENT_COUNT)
	var runner_seg: Node3D = null
	var min_abs_z: float = 9999.0
	for seg in _segments:
		seg.position.z += dz
		if seg.position.z > recycle_z:
			seg.position.z -= total_span
			_apply_segment_biome(seg, _spawn_biome)
			if _segment_gantry_labels.has(seg):
				var g_lbl: Label3D = _segment_gantry_labels[seg]
				g_lbl.text = GANTRY_SIGNS[_gantry_cycle_idx % GANTRY_SIGNS.size()]
				_gantry_cycle_idx += 1
		var az: float = absf(seg.position.z)
		if az < min_abs_z:
			min_abs_z = az
			runner_seg = seg

	# Detect physical entry into a new biome right when that segment reaches the runner
	if runner_seg != null and _segment_meta.has(runner_seg):
		var cur_seg_biome: int = int(_segment_meta[runner_seg]["biome"])
		if cur_seg_biome != _active_biome:
			_active_biome = cur_seg_biome
			if _traffic_container != null:
				_traffic_container.visible = (_active_biome == BiomeType.GOLDEN_AVENUE)
			biome_changed.emit(get_biome_display_name(_active_biome), get_biome_accent_color(_active_biome))

	# Smoothly blend lighting, sky, fog & deck reflections toward active biome
	_apply_biome_environment(_active_biome, 1.0 - exp(-2.4 * delta))

	# Advance active trains (parked move at scroll_speed; oncoming express trains rush at +14..22 m/s!)
	var warn_pulse: float = 0.55 + 0.45 * sin(_warning_pulse_time * 18.0)
	if _materials.has("rail_warning_hdr"):
		(_materials["rail_warning_hdr"] as StandardMaterial3D).emission_energy_multiplier = 1.6 + warn_pulse * 2.4

	for entry in _trains:
		if not bool(entry["active"]):
			continue
		var node: Node3D = entry["node"]
		var extra_speed: float = float(entry["extra_speed"])
		node.position.z += (scroll_speed + extra_speed) * delta
		var half_len: float = float(entry["body_length"]) * 0.5
		if node.position.z - half_len > 26.0:
			_deactivate_train(entry)

	# Advance active railway barriers
	for b in _barriers:
		if not bool(b["active"]):
			continue
		var b_node: Node3D = b["node"]
		b_node.position.z += dz
		if b_node.position.z > 14.0:
			b["active"] = false
			b["broken"] = false
			b["near_miss_awarded"] = false
			b_node.visible = false
			b_node.position = Vector3(0.0, 0.0, 400.0)

	# Advance procedural wave cursor & keep horizon packed with fresh randomized adrenaline patterns
	_next_pattern_z += dz
	_populate_world_to_horizon()


func get_distance_traveled() -> float:
	return _distance_traveled


func get_scroll_speed() -> float:
	return scroll_speed


func set_scroll_speed(new_speed: float) -> void:
	scroll_speed = new_speed


func get_current_biome() -> int:
	return _active_biome


func get_biome_display_name(biome_id: int) -> String:
	match biome_id:
		BiomeType.SUBWAY_TUNNEL:
			return "TÚNEL METRO"
		BiomeType.ELEVATED_BRIDGE:
			return "PUENTE ELEVADO"
		_:
			return "AVENIDA CENTRAL"


func get_biome_accent_color(biome_id: int) -> Color:
	match biome_id:
		BiomeType.SUBWAY_TUNNEL:
			return Color("#F59E0B")
		BiomeType.ELEVATED_BRIDGE:
			return Color("#FB923C")
		_:
			return Color("#F5C542")


func get_train_entries() -> Array[Dictionary]:
	return _trains


func get_barrier_entries() -> Array[Dictionary]:
	return _barriers


func is_lane_clear_of_barriers(lane_idx: int, target_z: float, half_span: float = 5.0) -> bool:
	for b in _barriers:
		if not bool(b["active"]) or bool(b["broken"]):
			continue
		if int(b["lane"]) != lane_idx:
			continue
		var bz: float = (b["node"] as Node3D).position.z
		if absf(bz - target_z) <= half_span:
			return false
	return true


func break_barrier(entry: Dictionary) -> void:
	if entry.is_empty():
		return
	entry["broken"] = true
	entry["near_miss_awarded"] = true
	var b_node: Node3D = entry.get("node", null)
	if b_node != null:
		b_node.visible = false


## Returns true if there is an active train or barrier in the runner's lane within `ahead_m` ahead.
func has_obstacle_close_ahead(runner_x: float, runner_z: float, ahead_m: float = 14.0) -> bool:
	for b in _barriers:
		if not bool(b["active"]) or bool(b["broken"]):
			continue
		var b_node: Node3D = b["node"]
		if absf(runner_x - b_node.position.x) <= 1.35:
			var dist_z: float = runner_z - b_node.position.z
			if dist_z >= -1.0 and dist_z <= ahead_m:
				return true
	for entry in _trains:
		if not bool(entry["active"]):
			continue
		var node: Node3D = entry["node"]
		if absf(runner_x - node.position.x) <= TRAIN_WIDTH * 0.5 + 0.35:
			var front_z: float = node.position.z + float(entry["body_length"]) * 0.5
			var dist_z: float = runner_z - front_z
			if dist_z >= -1.0 and dist_z <= ahead_m:
				return true
	return false


## Checks real obstacle collisions against low barriers, high overhead barriers, and solid train fronts/bodies
## (respecting boarding ramps and walkable train roofs). Returns empty Dictionary if clear.
func check_obstacle_collision(
	runner_x: float,
	runner_y: float,
	runner_z: float,
	is_rolling: bool
) -> Dictionary:
	# 1. Check railway barriers (low = jump over, high = roll under)
	for b in _barriers:
		if not bool(b["active"]) or bool(b["broken"]):
			continue
		var b_node: Node3D = b["node"]
		if absf(runner_x - b_node.position.x) > 1.12:
			continue
		if absf(runner_z - b_node.position.z) > 0.68:
			continue
		var b_type: int = int(b["type"])
		if b_type == BarrierType.LOW:
			# Low barrier (~1.05 m): safely cleared by jumping (feet >= 0.80 m)
			if runner_y < 0.80:
				return {
					"kind": "barrier",
					"barrier": b,
					"world_pos": b_node.global_position + Vector3(0.0, 0.65, 0.0),
				}
		else:
			# High overhead barrier (~1.22 m bottom clearance): safely passed by rolling (or leaping way over roof)
			if not is_rolling and runner_y < 2.25:
				return {
					"kind": "barrier",
					"barrier": b,
					"world_pos": b_node.global_position + Vector3(0.0, 1.55, 0.0),
				}

	# 2. Check solid train fronts/bodies (respecting inclined boarding ramps & walkable rooftops)
	for entry in _trains:
		if not bool(entry["active"]):
			continue
		var node: Node3D = entry["node"]
		var half_w: float = TRAIN_WIDTH * 0.5 + 0.14
		if absf(runner_x - node.position.x) > half_w:
			continue

		var body_len: float = float(entry["body_length"])
		var has_ramp: bool = bool(entry["has_ramp"])
		var front_z: float = node.position.z + body_len * 0.5
		var back_z: float = node.position.z - body_len * 0.5

		# Safely riding the rooftop
		if runner_y >= TRAIN_HEIGHT - 0.82:
			continue

		if has_ramp:
			# On or climbing the inclined boarding ramp -> never collide!
			if runner_z >= front_z - 0.55 and runner_z <= front_z + RAMP_LENGTH + 0.5:
				continue
			# Side-slamming into the solid train body behind the ramp while at ground level
			if runner_z < front_z - 0.55 and runner_z >= back_z + 0.30 and runner_y < TRAIN_HEIGHT - 0.95:
				return {
					"kind": "train",
					"train": entry,
					"world_pos": Vector3(node.position.x, 1.35, runner_z - 0.4),
				}
		else:
			# Solid front cab (no ramp) or side body impact while below rooftop
			if runner_z <= front_z + 0.55 and runner_z >= back_z + 0.25:
				return {
					"kind": "train",
					"train": entry,
					"world_pos": Vector3(node.position.x, 1.35, front_z),
				}

	return {}


## Detects thrilling Near-Miss events ("¡POR POCO!") when passing within ~2.2 m of an oncoming
## moving train, dodging out of a train/barrier's path at the last moment, or closely leaping/rolling a barrier.
func check_near_miss(
	runner_x: float,
	runner_y: float,
	runner_z: float,
	is_rolling: bool,
	recent_dodge_timer: float
) -> Dictionary:
	# 1. Check oncoming moving trains & last-second train dodges
	for entry in _trains:
		if not bool(entry["active"]) or bool(entry["near_miss_awarded"]):
			continue
		var node: Node3D = entry["node"]
		var body_len: float = float(entry["body_length"])
		var front_z: float = node.position.z + body_len * 0.5
		var dx: float = absf(runner_x - node.position.x)
		var dz: float = runner_z - front_z
		var is_moving: bool = bool(entry["is_moving"])

		# Brushing right past an oncoming express train in adjacent lane or last-second lane dodge (< 2.2 m)
		if runner_y < TRAIN_HEIGHT - 0.55 and dx >= TRAIN_WIDTH * 0.45 and dx <= LANE_WIDTH + 0.45:
			if is_moving and dz >= -2.2 and dz <= 2.2:
				entry["near_miss_awarded"] = true
				return {
					"kind": "moving_train",
					"points": 25,
					"world_pos": Vector3(node.position.x, 1.4, front_z),
				}
			if recent_dodge_timer > 0.0 and not bool(entry["has_ramp"]) and dz >= -2.2 and dz <= 2.0:
				entry["near_miss_awarded"] = true
				return {
					"kind": "train",
					"points": 25,
					"world_pos": Vector3(node.position.x, 1.4, front_z),
				}

	# 2. Check close barrier dodges / clean jump-overs / roll-unders
	for b in _barriers:
		if not bool(b["active"]) or bool(b["broken"]) or bool(b["near_miss_awarded"]):
			continue
		var b_node: Node3D = b["node"]
		var dx: float = absf(runner_x - b_node.position.x)
		var dz: float = runner_z - b_node.position.z
		var b_type: int = int(b["type"])

		# Cleared right over a low barrier or rolled right underneath a high barrier
		if dx <= 1.20 and dz >= -0.35 and dz <= 1.65:
			if (b_type == BarrierType.LOW and runner_y >= 0.80) or (b_type == BarrierType.HIGH and is_rolling):
				b["near_miss_awarded"] = true
				return {
					"kind": "barrier",
					"points": 25,
					"world_pos": b_node.global_position + Vector3(0.0, 1.0, 0.0),
				}

		# Last-second lane dodge passing within ~2.2 m of a barrier
		if recent_dodge_timer > 0.0 and dx > 1.10 and dx <= LANE_WIDTH + 0.45 and absf(dz) <= 2.2:
			b["near_miss_awarded"] = true
			return {
				"kind": "barrier",
				"points": 25,
				"world_pos": b_node.global_position + Vector3(0.0, 1.0, 0.0),
			}

	return {}


## Returns the walkable surface height (0.0 for viaduct deck, 0..3.25 for ramps, 3.25 for train roofs)
## at a given horizontal (x, z) position and current runner height.
func get_support_height(runner_x: float, runner_z: float, current_y: float) -> float:
	var support_y: float = 0.0
	for entry in _trains:
		if not bool(entry["active"]):
			continue
		var node: Node3D = entry["node"]
		var half_w: float = TRAIN_WIDTH * 0.5 + 0.32
		if absf(runner_x - node.position.x) > half_w:
			continue

		var body_len: float = entry["body_length"]
		var has_ramp: bool = entry["has_ramp"]
		# Train node origin is at the center of the train body; front faces +Z toward runner
		var front_z: float = node.position.z + body_len * 0.5
		var back_z: float = node.position.z - body_len * 0.5

		# Check inclined boarding ramp at +Z front
		if has_ramp and runner_z <= front_z + RAMP_LENGTH and runner_z >= front_z - 0.35:
			var t: float = clampf((front_z + RAMP_LENGTH - runner_z) / RAMP_LENGTH, 0.0, 1.0)
			var ramp_y: float = t * TRAIN_HEIGHT
			if current_y >= ramp_y - 0.85:
				support_y = maxf(support_y, ramp_y)

		# Check walkable rooftop of the train cars
		if runner_z <= front_z + 0.35 and runner_z >= back_z - 0.35:
			if current_y >= TRAIN_HEIGHT - 0.95:
				support_y = maxf(support_y, TRAIN_HEIGHT)

	return support_y


func _configure_reflection_probe() -> void:
	var probe: ReflectionProbe = get_node_or_null(reflection_probe_path) as ReflectionProbe
	if probe != null:
		probe.interior = false
		probe.box_projection = true
		probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
		probe.intensity = 1.15
		probe.max_distance = 120.0
		probe.size = Vector3(72.0, 44.0, 150.0)
		probe.update_mode = ReflectionProbe.UPDATE_ONCE


func _load_tex(path: String) -> Texture2D:
	var res: Resource = load(path)
	if res is Texture2D:
		return res as Texture2D
	return null


func _make_pbr_mat(
	folder: String,
	tint: Color,
	uv_scale: Vector3,
	metallic: float,
	roughness: float,
	normal_scale: float = 1.2,
	triplanar: bool = true
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = _load_tex("res://assets/textures/%s/diff.jpg" % folder)
	var nor_tex: Texture2D = _load_tex("res://assets/textures/%s/nor.jpg" % folder)
	if nor_tex != null:
		mat.normal_enabled = true
		mat.normal_texture = nor_tex
		mat.normal_scale = clampf(normal_scale, 1.1, 1.4)
	var rough_tex: Texture2D = _load_tex("res://assets/textures/%s/rough.jpg" % folder)
	if rough_tex != null:
		mat.roughness_texture = rough_tex
	mat.metallic = metallic
	mat.roughness = roughness
	mat.uv1_scale = uv_scale
	mat.uv1_triplanar = triplanar
	mat.uv1_world_triplanar = false
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


func _init_materials() -> void:
	# Concrete & viaduct structural PBR (meter-proportional local triplanar, normal_scale 1.1-1.4)
	_materials["concrete_deck"] = _make_pbr_mat(
		"concrete", Color(0.72, 0.72, 0.70), Vector3(0.18, 0.18, 0.18), 0.04, 0.84, 1.18, true
	)
	_materials["concrete_pier"] = _make_pbr_mat(
		"concrete", Color(0.50, 0.52, 0.55), Vector3(0.22, 0.22, 0.22), 0.04, 0.86, 1.25, true
	)
	_materials["concrete_parapet"] = _make_pbr_mat(
		"concrete", Color(0.64, 0.65, 0.66), Vector3(0.25, 0.25, 0.25), 0.05, 0.82, 1.18, true
	)
	_materials["concrete_plinth"] = _make_pbr_mat(
		"concrete", Color(0.46, 0.48, 0.50), Vector3(0.45, 0.45, 0.45), 0.04, 0.88, 1.30, true
	)

	# 6 diverse realistic architectural facade palettes (varied albedo, roughness & UV scale)
	# 1) Charcoal architectural concrete
	_materials["facade_charcoal_concrete"] = _make_pbr_mat(
		"concrete", Color(0.30, 0.32, 0.35), Vector3(0.16, 0.16, 0.16), 0.06, 0.84, 1.28, true
	)
	# 2) Weathered warm stone / limestone concrete
	_materials["facade_warm_stone"] = _make_pbr_mat(
		"concrete", Color(0.62, 0.57, 0.50), Vector3(0.13, 0.13, 0.13), 0.03, 0.88, 1.32, true
	)
	# 3) Aged sober reddish-brown brick (restrained, never garish orange)
	_materials["facade_aged_brick"] = _make_pbr_mat(
		"brick", Color(0.48, 0.30, 0.25), Vector3(0.19, 0.19, 0.19), 0.03, 0.87, 1.35, true
	)
	# 4) Urban weathered terracotta
	_materials["facade_terracotta"] = _make_pbr_mat(
		"brick", Color(0.58, 0.39, 0.31), Vector3(0.15, 0.15, 0.15), 0.04, 0.83, 1.30, true
	)
	# 5) Industrial ash / slate aged brick
	_materials["facade_slate_brick"] = _make_pbr_mat(
		"brick", Color(0.40, 0.37, 0.35), Vector3(0.21, 0.21, 0.21), 0.05, 0.89, 1.32, true
	)
	# 6) Smoked blue-steel glass tower cladding
	var steel_tower: StandardMaterial3D = _make_pbr_mat(
		"metal", Color(0.20, 0.27, 0.36), Vector3(0.20, 0.20, 0.20), 0.64, 0.32, 1.12, true
	)
	steel_tower.clearcoat_enabled = true
	steel_tower.clearcoat = 0.48
	steel_tower.clearcoat_roughness = 0.18
	_materials["facade_steel_glass_tower"] = steel_tower

	# Grounded architectural trims (replacing flat bright white frames/sills)
	_materials["concrete_trim_charcoal"] = _make_pbr_mat(
		"concrete", Color(0.36, 0.38, 0.42), Vector3(0.24, 0.24, 0.24), 0.06, 0.82, 1.22, true
	)
	_materials["concrete_trim_warm"] = _make_pbr_mat(
		"concrete", Color(0.54, 0.50, 0.45), Vector3(0.22, 0.22, 0.22), 0.04, 0.84, 1.22, true
	)

	# Simulated architectural Ambient Occlusion (contact shadows for Mobile Vulkan without SSAO)
	var ao_shadow: StandardMaterial3D = _make_pbr_mat(
		"concrete", Color(0.075, 0.085, 0.105), Vector3(0.35, 0.35, 0.35), 0.02, 0.96, 1.10, true
	)
	ao_shadow.metallic_specular = 0.12
	_materials["ao_contact_shadow"] = ao_shadow
	_materials["ao_plinth_dark"] = _make_pbr_mat(
		"concrete", Color(0.18, 0.19, 0.21), Vector3(0.38, 0.38, 0.38), 0.04, 0.90, 1.30, true
	)

	# Backward-compatible aliases mapped to the upgraded sober palettes
	_materials["concrete_facade_light"] = _materials["facade_warm_stone"]
	_materials["brick_warm"] = _materials["facade_aged_brick"]
	_materials["brick_dark"] = _materials["facade_slate_brick"]
	_materials["brick_sand"] = _materials["facade_terracotta"]

	# Mostly-dry textured asphalt/trackbed shader (dry ~0.86 roughness, ~21-23% damp patches ~0.26 + clearcoat <=0.40)
	var asphalt_diff: Texture2D = _load_tex("res://assets/textures/asphalt/diff.jpg")
	var asphalt_nor: Texture2D = _load_tex("res://assets/textures/asphalt/nor.jpg")
	var asphalt_rough: Texture2D = _load_tex("res://assets/textures/asphalt/rough.jpg")
	_materials["viaduct_wet_deck"] = CityAssetsBuilder.create_wet_pavement_material(
		asphalt_diff,
		asphalt_nor,
		asphalt_rough,
		Color(0.56, 0.58, 0.60, 1.0),
		0.18,
		1.25,
		0.23,
		0.13,
		1.3
	)
	_materials["asphalt"] = CityAssetsBuilder.create_wet_pavement_material(
		asphalt_diff,
		asphalt_nor,
		asphalt_rough,
		Color(0.48, 0.50, 0.53, 1.0),
		0.14,
		1.25,
		0.21,
		0.09,
		4.7
	)

	# Smooth polished steel rails (no diamond-plate texture) catching sunlight
	_materials["rail_steel"] = CityAssetsBuilder.create_polished_rail_material()
	_materials["sleeper"] = _make_pbr_mat(
		"concrete", Color(0.46, 0.44, 0.42), Vector3(0.50, 0.50, 0.50), 0.03, 0.88, 1.20, true
	)

	# Railway metallic clearcoat paint (metallic 0.58, roughness 0.22, clearcoat 0.88) + brushed PBR normals
	_materials["train_steel"] = CityAssetsBuilder.create_train_metallic_paint_material(
		Color(0.62, 0.66, 0.71, 1.0), 0.58, 0.22, 0.88, 0.08, 0.35
	)
	_materials["train_roof"] = CityAssetsBuilder.create_train_metallic_paint_material(
		Color(0.48, 0.52, 0.57, 1.0), 0.58, 0.26, 0.72, 0.12, 0.35
	)
	_materials["aluminum_trim"] = CityAssetsBuilder.create_train_metallic_paint_material(
		Color(0.74, 0.78, 0.82, 1.0), 0.84, 0.20, 0.82, 0.09, 0.28
	)

	# Dark anodized aluminum (#1D2229) & urban bronze window frames (metallic 0.78, roughness 0.28)
	_materials["aluminum_dark"] = CityAssetsBuilder.create_anodized_frame_material(
		Color(0.113725, 0.133333, 0.160784, 1.0)
	)
	_materials["bronze_urban"] = CityAssetsBuilder.create_anodized_frame_material(
		Color(0.145, 0.129, 0.114, 1.0)
	)

	# Crisp dark door/panel seam gaskets & dark oiled steel bogies/wheels
	var panel_seam := _make_solid_mat(Color(0.06, 0.075, 0.095), 0.20, 0.88)
	panel_seam.metallic_specular = 0.15
	_materials["panel_seam_dark"] = panel_seam
	var metal_nor: Texture2D = _load_tex("res://assets/textures/metal/nor.jpg")
	var metal_rough: Texture2D = _load_tex("res://assets/textures/metal/rough.jpg")
	_materials["oiled_steel_bogie"] = CityAssetsBuilder.create_oiled_steel_material(metal_nor, metal_rough)

	# Diamond-plate metal preserved for boarding ramps & galvanized truss gantries
	_materials["ramp_metal"] = _make_pbr_mat(
		"metal", Color(0.55, 0.58, 0.62), Vector3(0.28, 0.28, 0.28), 0.72, 0.32, 1.20, true
	)
	_materials["gantry_steel"] = _make_pbr_mat(
		"metal", Color(0.361, 0.392, 0.431), Vector3(0.45, 0.45, 0.45), 0.82, 0.32, 1.15, true
	)
	_materials["gantry_steel_dark"] = _make_pbr_mat(
		"metal", Color(0.24, 0.27, 0.31), Vector3(0.45, 0.45, 0.45), 0.80, 0.36, 1.15, true
	)

	# Mirror-dark architectural windows (#0B1624) + sparse warm interiors + mirror train glass
	_materials["glass_dark"] = CityAssetsBuilder.create_reflective_glass_material()
	_materials["glass_warm_interior"] = CityAssetsBuilder.create_warm_interior_glass_material()
	_materials["glass_curtain_tint"] = CityAssetsBuilder.create_curtain_glass_material()
	_materials["train_glass"] = CityAssetsBuilder.create_train_glass_material()
	_materials["train_interior_strip"] = _make_emissive_mat(Color(0.96, 0.82, 0.56), 0.55)

	# Lacquered metallic railway livery finishes (matching clearcoat 0.88 + brushed PBR normals)
	_materials["blaugrana_blue"] = CityAssetsBuilder.create_train_metallic_paint_material(
		Color(0.06, 0.24, 0.54, 1.0), 0.58, 0.22, 0.88, 0.08, 0.30
	)
	_materials["blaugrana_garnet"] = CityAssetsBuilder.create_train_metallic_paint_material(
		Color(0.50, 0.07, 0.19, 1.0), 0.58, 0.22, 0.88, 0.08, 0.30
	)
	_materials["blaugrana_gold"] = CityAssetsBuilder.create_train_metallic_paint_material(
		Color(0.78, 0.61, 0.18, 1.0), 0.66, 0.20, 0.88, 0.08, 0.26
	)
	_materials["road_stripe"] = _make_solid_mat(Color(0.88, 0.88, 0.85), 0.0, 0.78)
	_materials["hazard_yellow"] = _make_solid_mat(Color(0.86, 0.68, 0.14), 0.08, 0.56)
	_materials["hazard_stripe"] = CityAssetsBuilder.create_hazard_stripe_material()
	_materials["wheel_rubber"] = _make_solid_mat(Color(0.12, 0.12, 0.13), 0.08, 0.82)
	_materials["insulator_ceramic"] = _make_solid_mat(Color(0.42, 0.32, 0.26), 0.06, 0.32)

	# Realistic urban signage housings & printed canvas/sheet metal faces
	_materials["billboard_back"] = _make_pbr_mat(
		"metal", Color(0.30, 0.33, 0.37), Vector3(0.40, 0.40, 0.40), 0.78, 0.38, 1.15, true
	)
	_materials["fixture_lamp_off"] = _make_solid_mat(Color(0.72, 0.75, 0.78), 0.45, 0.26)
	_materials["sign_face_railway"] = _make_sign_face_mat(Color(0.10, 0.19, 0.31), 0.0)
	_materials["sign_face_blaugrana_blue"] = _make_sign_face_mat(Color(0.06, 0.25, 0.50), 0.14)
	_materials["sign_face_blaugrana_garnet"] = _make_sign_face_mat(Color(0.48, 0.08, 0.20), 0.14)
	_materials["sign_face_dark_slate"] = _make_sign_face_mat(Color(0.14, 0.18, 0.24), 0.12)

	# Crisp vehicle LED lights (controlled HDR for ACES 1.45 glow threshold)
	_materials["headlight_hdr"] = _make_emissive_mat(Color(1.0, 0.97, 0.90), 3.20)
	_materials["headlight_moving_hdr"] = _make_emissive_mat(Color(1.0, 0.99, 0.92), 5.60)
	_materials["taillight_hdr"] = _make_emissive_mat(Color(1.0, 0.12, 0.08), 2.60)
	_materials["dest_led_amber"] = _make_emissive_mat(Color(1.0, 0.78, 0.18), 1.85)
	_materials["rail_warning_hdr"] = _make_emissive_mat(Color(1.0, 0.56, 0.10), 2.80)

	# Subway tunnel biome dark reinforced concrete & rhythmic LED/amber strip lights
	_materials["tunnel_concrete"] = _make_pbr_mat(
		"concrete", Color(0.14, 0.16, 0.19), Vector3(0.20, 0.20, 0.20), 0.06, 0.88, 1.30, true
	)
	_materials["tunnel_rib"] = _make_pbr_mat(
		"concrete", Color(0.09, 0.11, 0.14), Vector3(0.25, 0.25, 0.25), 0.08, 0.86, 1.25, true
	)
	_materials["tunnel_led_white"] = _make_emissive_mat(Color(0.95, 0.97, 1.0), 3.60)
	_materials["tunnel_led_amber"] = _make_emissive_mat(Color(1.0, 0.68, 0.16), 3.10)

	# Metallic traffic car paints
	_materials["car_silver"] = _make_solid_mat(Color(0.74, 0.77, 0.81), 0.78, 0.22)
	_materials["car_red"] = _make_solid_mat(Color(0.76, 0.15, 0.16), 0.72, 0.24)
	_materials["car_blue"] = _make_solid_mat(Color(0.14, 0.36, 0.72), 0.74, 0.22)
	_materials["car_dark"] = _make_solid_mat(Color(0.20, 0.23, 0.27), 0.74, 0.24)
	_materials["car_taxi"] = _make_solid_mat(Color(0.90, 0.72, 0.14), 0.48, 0.28)


func _make_solid_mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


func _make_sign_face_mat(color: Color, emission_energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.08
	mat.roughness = 0.42
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = minf(emission_energy, 0.25)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


func _make_emissive_mat(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.2
	return mat


func _init_shared_meshes() -> void:
	CityAssetsBuilder._ensure_primitives()
	_meshes["deck"] = _box(Vector3(DECK_WIDTH, 0.5, SEGMENT_LENGTH))
	_meshes["viaduct_walkway"] = _box(Vector3(1.04, 0.16, SEGMENT_LENGTH))
	_meshes["girder"] = _box(Vector3(8.2, 1.35, SEGMENT_LENGTH))
	_meshes["parapet"] = _box(Vector3(0.42, 0.72, SEGMENT_LENGTH))
	_meshes["parapet_stripe"] = _box(Vector3(0.06, 0.14, SEGMENT_LENGTH))
	_meshes["handrail"] = _box(Vector3(0.08, 0.08, SEGMENT_LENGTH))
	_meshes["pier_col"] = _box(Vector3(2.2, 8.2, 1.8))
	_meshes["pier_cap"] = _box(Vector3(9.4, 0.9, 2.2))
	_meshes["avenue"] = _box(Vector3(62.0, 0.4, SEGMENT_LENGTH))
	_meshes["sidewalk"] = _box(Vector3(5.0, 0.35, SEGMENT_LENGTH))

	# Pre-batch repeated per-segment static rails, sleepers & lower road markings into shared ArrayMeshes
	# (slashes ~700 individual MeshInstance3D nodes down to 27 across all 9 segments!)
	var rails_batch := CityAssetsBuilder.MeshBatcher.new()
	var sleepers_batch := CityAssetsBuilder.MeshBatcher.new()
	for lane in [-1, 0, 1]:
		var lx: float = float(lane) * LANE_WIDTH
		rails_batch.add_box(Vector3(lx - 0.72, 0.07, 0.0), Vector3(0.11, 0.14, SEGMENT_LENGTH), _materials["rail_steel"])
		rails_batch.add_box(Vector3(lx + 0.72, 0.07, 0.0), Vector3(0.11, 0.14, SEGMENT_LENGTH), _materials["rail_steel"])
		for s in range(-18, 20, 2):
			sleepers_batch.add_box(Vector3(lx, 0.02, float(s)), Vector3(2.05, 0.08, 0.24), _materials["sleeper"])
	_meshes["segment_rails"] = rails_batch.commit_to_array_mesh()
	_meshes["segment_sleepers"] = sleepers_batch.commit_to_array_mesh()

	var dashes_batch := CityAssetsBuilder.MeshBatcher.new()
	for side in [-1.0, 1.0]:
		for lane_x in [side * 10.5, side * 15.5]:
			for dz_mark in [-14.0, -4.0, 6.0, 16.0]:
				dashes_batch.add_box(Vector3(lane_x, AVENUE_Y + 0.02, dz_mark), Vector3(0.22, 0.04, 4.2), _materials["road_stripe"])
	_meshes["segment_road_dashes"] = dashes_batch.commit_to_array_mesh()

	# Pre-batch overhead galvanized steel truss gantry frame once and share across all gantries
	_meshes["gantry_frame"] = _build_shared_gantry_frame_mesh()

	# Pre-batch Subway Tunnel & Elevated Bridge biome ArrayMeshes once (zero runtime allocation!)
	_meshes["tunnel_vault"] = CityAssetsBuilder.build_subway_tunnel_mesh(SEGMENT_LENGTH, DECK_WIDTH, _materials)
	_meshes["bridge_railing"] = CityAssetsBuilder.build_bridge_railing_mesh(SEGMENT_LENGTH, DECK_WIDTH, _materials)
	_meshes["bridge_pylon"] = CityAssetsBuilder.build_bridge_pylon_mesh(SEGMENT_LENGTH, DECK_WIDTH, _materials)


func _box(size: Vector3) -> BoxMesh:
	var key: String = "%.3f_%.3f_%.3f" % [size.x, size.y, size.z]
	if _box_cache.has(key):
		return _box_cache[key] as BoxMesh
	var mesh := BoxMesh.new()
	mesh.size = size
	_box_cache[key] = mesh
	return mesh


func _add_mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if mat != null:
		mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.position = pos
	if rot_deg != Vector3.ZERO:
		mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _build_initial_segments() -> void:
	for i in range(SEGMENT_COUNT):
		var seg := _build_segment(i)
		# Place segment 0 centered at z = 20, segment 1 at z = -20, etc.
		seg.position.z = 20.0 - float(i) * SEGMENT_LENGTH
		_world_container.add_child(seg)
		_segments.append(seg)


func _build_segment(idx: int) -> Node3D:
	var seg := Node3D.new()
	seg.name = "Segment_%d" % idx

	# 1. Always-present core trackbed deck, box girder, walkways, rails & sleepers
	_add_mesh(seg, _meshes["deck"], _materials["viaduct_wet_deck"], Vector3(0.0, -0.25, 0.0))
	_add_mesh(seg, _meshes["girder"], _materials["concrete_pier"], Vector3(0.0, -1.15, 0.0))
	for side in [-1.0, 1.0]:
		_add_mesh(seg, _meshes["viaduct_walkway"], _materials["concrete_deck"], Vector3(side * 4.87, 0.08, 0.0))
	_add_mesh(seg, _meshes["segment_rails"], null, Vector3.ZERO)
	_add_mesh(seg, _meshes["segment_sleepers"], null, Vector3.ZERO)

	# Concrete T-piers down below deck
	for z_off in [-10.0, 10.0]:
		_add_mesh(seg, _meshes["pier_cap"], _materials["concrete_pier"], Vector3(0.0, -1.9, z_off))
		_add_mesh(seg, _meshes["pier_col"], _materials["concrete_pier"], Vector3(0.0, -5.4, z_off))

	# 2. Concrete side parapets (visible in Golden Avenue & Subway Tunnel; swapped on Elevated Bridge)
	var parapet_group := Node3D.new()
	parapet_group.name = "ParapetGroup"
	seg.add_child(parapet_group)
	for side in [-1.0, 1.0]:
		var px: float = side * (DECK_WIDTH * 0.5 - 0.21)
		_add_mesh(parapet_group, _meshes["parapet"], _materials["concrete_parapet"], Vector3(px, 0.36, 0.0))
		_add_mesh(parapet_group, _meshes["handrail"], _materials["gantry_steel"], Vector3(px, 0.92, 0.0))
		_add_mesh(parapet_group, _meshes["parapet_stripe"], _materials["hazard_yellow"], Vector3(px - side * 0.22, 0.22, 0.0))

	# 3. Biome 1: Golden Hour Avenue (lower avenue, skyscrapers, billboards, overhead gantry)
	var skyline_group := Node3D.new()
	skyline_group.name = "AvenueSkylineGroup"
	seg.add_child(skyline_group)
	_add_mesh(skyline_group, _meshes["avenue"], _materials["asphalt"], Vector3(0.0, AVENUE_Y - 0.2, 0.0))
	for side in [-1.0, 1.0]:
		_add_mesh(skyline_group, _meshes["sidewalk"], _materials["concrete_deck"], Vector3(side * 24.5, AVENUE_Y + 0.12, 0.0))
	_add_mesh(skyline_group, _meshes["segment_road_dashes"], null, Vector3.ZERO)
	if idx % 3 == 1:
		var gantry := _build_railway_gantry(idx, seg)
		gantry.position = Vector3(0.0, 0.0, -6.0)
		skyline_group.add_child(gantry)
	_populate_skyline(skyline_group, idx)

	# 4. Biome 2: Subway Tunnel (dark concrete vault + rhythmic ceiling LEDs)
	var tunnel_group := Node3D.new()
	tunnel_group.name = "SubwayTunnelGroup"
	tunnel_group.visible = false
	seg.add_child(tunnel_group)
	var tunnel_mi := _add_mesh(tunnel_group, _meshes["tunnel_vault"], null, Vector3.ZERO)
	tunnel_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 5. Biome 3: Elevated Cable-Stayed Bridge (open panoramic sky + metallic railings + towers/cables)
	var bridge_group := Node3D.new()
	bridge_group.name = "ElevatedBridgeGroup"
	bridge_group.visible = false
	seg.add_child(bridge_group)
	_add_mesh(bridge_group, _meshes["bridge_railing"], null, Vector3.ZERO)
	if idx % 2 == 0:
		_add_mesh(bridge_group, _meshes["bridge_pylon"], null, Vector3.ZERO)

	_segment_meta[seg] = {
		"biome": BiomeType.GOLDEN_AVENUE,
		"parapet": parapet_group,
		"skyline": skyline_group,
		"tunnel": tunnel_group,
		"bridge": bridge_group,
	}
	return seg


func _apply_segment_biome(seg: Node3D, biome_id: int) -> void:
	if not _segment_meta.has(seg):
		return
	var meta: Dictionary = _segment_meta[seg]
	meta["biome"] = biome_id
	(meta["skyline"] as Node3D).visible = (biome_id == BiomeType.GOLDEN_AVENUE)
	(meta["tunnel"] as Node3D).visible = (biome_id == BiomeType.SUBWAY_TUNNEL)
	(meta["bridge"] as Node3D).visible = (biome_id == BiomeType.ELEVATED_BRIDGE)
	(meta["parapet"] as Node3D).visible = (biome_id != BiomeType.ELEVATED_BRIDGE)


func _apply_biome_environment(biome_id: int, blend: float) -> void:
	var t: float = clampf(blend, 0.0, 1.0)

	# Target lighting & atmosphere presets per biome (strictly Vulkan Mobile, no SSR/SSAO/SSIL/SDFGI)
	var sun_col := Color(1.0, 0.847, 0.659, 1.0)
	var sun_energy: float = 2.85
	var amb_energy: float = 0.36
	var sky_top := Color(0.082, 0.294, 0.722, 1.0)
	var sky_hor := Color(0.961, 0.745, 0.510, 1.0)
	var fog_col := Color(0.70, 0.82, 0.96, 1.0)
	var fog_dens: float = 0.42
	var fog_begin: float = 110.0
	var fog_end: float = 300.0
	var deck_puddle: float = 0.23

	if biome_id == BiomeType.SUBWAY_TUNNEL:
		sun_col = Color(0.55, 0.64, 0.78, 1.0)
		sun_energy = 0.52
		amb_energy = 0.16
		sky_top = Color(0.03, 0.04, 0.07, 1.0)
		sky_hor = Color(0.08, 0.10, 0.14, 1.0)
		fog_col = Color(0.06, 0.08, 0.12, 1.0)
		fog_dens = 0.72
		fog_begin = 28.0
		fog_end = 155.0
		deck_puddle = 0.38
	elif biome_id == BiomeType.ELEVATED_BRIDGE:
		sun_col = Color(1.0, 0.71, 0.42, 1.0)
		sun_energy = 3.25
		amb_energy = 0.44
		sky_top = Color(0.11, 0.22, 0.56, 1.0)
		sky_hor = Color(1.0, 0.54, 0.28, 1.0)
		fog_col = Color(0.96, 0.63, 0.42, 1.0)
		fog_dens = 0.30
		fog_begin = 135.0
		fog_end = 360.0
		deck_puddle = 0.20

	if _sun_light != null:
		_sun_light.light_color = _sun_light.light_color.lerp(sun_col, t)
		_sun_light.light_energy = lerpf(_sun_light.light_energy, sun_energy, t)

	if _world_env != null and _world_env.environment != null:
		var env: Environment = _world_env.environment
		env.ambient_light_energy = lerpf(env.ambient_light_energy, amb_energy, t)
		env.fog_light_color = env.fog_light_color.lerp(fog_col, t)
		env.fog_density = lerpf(env.fog_density, fog_dens, t)
		env.fog_depth_begin = lerpf(env.fog_depth_begin, fog_begin, t)
		env.fog_depth_end = lerpf(env.fog_depth_end, fog_end, t)
		if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
			var psky := env.sky.sky_material as ProceduralSkyMaterial
			psky.sky_top_color = psky.sky_top_color.lerp(sky_top, t)
			psky.sky_horizon_color = psky.sky_horizon_color.lerp(sky_hor, t)

	if _materials.has("viaduct_wet_deck") and _materials["viaduct_wet_deck"] is ShaderMaterial:
		var deck_sh := _materials["viaduct_wet_deck"] as ShaderMaterial
		var cur_puddle: float = float(deck_sh.get_shader_parameter("puddle_amount"))
		deck_sh.set_shader_parameter("puddle_amount", lerpf(cur_puddle, deck_puddle, t))



func _add_strut(
	parent: Node3D,
	p0: Vector3,
	p1: Vector3,
	thickness: float,
	mat: Material
) -> void:
	var dir: Vector3 = p1 - p0
	var length: float = dir.length()
	if length < 0.001:
		return
	var mid: Vector3 = (p0 + p1) * 0.5
	var mi := MeshInstance3D.new()
	mi.mesh = _box(Vector3(thickness, length, thickness))
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.position = mid
	var up_dir: Vector3 = dir / length
	var ref: Vector3 = Vector3.FORWARD if absf(up_dir.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var right_dir: Vector3 = up_dir.cross(ref).normalized()
	var fwd_dir: Vector3 = right_dir.cross(up_dir).normalized()
	mi.basis = Basis(right_dir, up_dir, fwd_dir)
	parent.add_child(mi)


func _build_shared_gantry_frame_mesh() -> ArrayMesh:
	var batch := CityAssetsBuilder.MeshBatcher.new()
	var steel: Material = _materials["gantry_steel"]
	var steel_dark: Material = _materials["gantry_steel_dark"]
	var half_span: float = DECK_WIDTH * 0.5 - 0.12
	var leg_z_half: float = 0.26
	var chord_y_bot: float = 6.20
	var chord_y_top: float = 7.15
	var truss_z_half: float = 0.30

	# Twin braced vertical columns seated on stepped concrete pedestals at each parapet edge
	for side in [-1.0, 1.0]:
		var px: float = side * half_span
		batch.add_box(Vector3(px, 0.55, 0.0), Vector3(0.84, 1.15, 1.05), _materials["concrete_plinth"])
		batch.add_box(Vector3(px, 1.16, 0.0), Vector3(0.62, 0.08, 0.86), steel_dark)

		for zs in [-1.0, 1.0]:
			var pz: float = zs * leg_z_half
			batch.add_box(Vector3(px, 4.25, pz), Vector3(0.18, 6.2, 0.18), steel)

		var levels: Array[float] = [1.45, 2.75, 4.05, 5.35, 6.20, 7.15]
		for i in range(levels.size()):
			var y_lvl: float = levels[i]
			batch.add_strut(Vector3(px, y_lvl, -leg_z_half), Vector3(px, y_lvl, leg_z_half), 0.10, steel_dark)
			if i < levels.size() - 1:
				var y_next: float = levels[i + 1]
				batch.add_strut(Vector3(px, y_lvl, -leg_z_half), Vector3(px, y_next, leg_z_half), 0.075, steel)
				batch.add_strut(Vector3(px, y_lvl, leg_z_half), Vector3(px, y_next, -leg_z_half), 0.075, steel)

	# Four main horizontal truss chords (double upper & lower beams)
	for cy in [chord_y_bot, chord_y_top]:
		for zs in [-1.0, 1.0]:
			batch.add_box(Vector3(0.0, cy, zs * truss_z_half), Vector3(DECK_WIDTH + 0.5, 0.18, 0.18), steel)

	# Warren truss vertical posts, diagonal web braces, & top/bottom lateral cross-ties
	var bay_count: int = 8
	var span_w: float = DECK_WIDTH + 0.24
	var x_start: float = -span_w * 0.5
	var bay_w: float = span_w / float(bay_count)
	for b in range(bay_count + 1):
		var bx: float = x_start + float(b) * bay_w
		for zs in [-1.0, 1.0]:
			var bz: float = zs * truss_z_half
			batch.add_strut(Vector3(bx, chord_y_bot, bz), Vector3(bx, chord_y_top, bz), 0.09, steel)
		for cy in [chord_y_bot, chord_y_top]:
			batch.add_strut(Vector3(bx, cy, -truss_z_half), Vector3(bx, cy, truss_z_half), 0.09, steel_dark)
		if b < bay_count:
			var bx_next: float = bx + bay_w
			var y_a: float = chord_y_bot if (b % 2 == 0) else chord_y_top
			var y_b: float = chord_y_top if (b % 2 == 0) else chord_y_bot
			for zs in [-1.0, 1.0]:
				var bz: float = zs * truss_z_half
				batch.add_strut(Vector3(bx, y_a, bz), Vector3(bx_next, y_b, bz), 0.08, steel)
			batch.add_strut(Vector3(bx, chord_y_top, -truss_z_half), Vector3(bx_next, chord_y_top, truss_z_half), 0.065, steel_dark)

	# Catenary dropper brackets & ceramic insulators over each of the 3 rail lanes
	for lane in [-1, 0, 1]:
		var lx: float = float(lane) * LANE_WIDTH
		batch.add_strut(Vector3(lx, chord_y_bot, 0.0), Vector3(lx, chord_y_bot - 0.58, 0.0), 0.08, steel_dark)
		batch.add_box(Vector3(lx, chord_y_bot - 0.42, 0.0), Vector3(0.20, 0.28, 0.20), _materials["insulator_ceramic"])
		batch.add_box(Vector3(lx, chord_y_bot - 0.60, 0.0), Vector3(0.32, 0.08, 0.08), steel)

	# Physical steel hanger arms & rear gussets connecting sign cabinet to truss chord
	for hx in [-2.3, 2.3]:
		batch.add_strut(Vector3(hx, chord_y_top - 0.06, truss_z_half), Vector3(hx, chord_y_bot - 0.06, truss_z_half + 0.16), 0.08, steel_dark)
		batch.add_strut(Vector3(hx, chord_y_bot, truss_z_half), Vector3(hx, chord_y_bot - 0.36, truss_z_half + 0.16), 0.09, steel_dark)

	return batch.commit_to_array_mesh()


func _build_railway_gantry(idx: int, owner_seg: Node3D) -> Node3D:
	var g := Node3D.new()
	g.name = "RailwayGantry_%d" % idx
	var chord_y_bot: float = 6.20
	var truss_z_half: float = 0.30

	# Reuse single cached Warren-truss steel frame ArrayMesh across all gantries
	_add_mesh(g, _meshes["gantry_frame"], null, Vector3.ZERO)

	# Realistic printed enamel Los Kaka's railway station signage (rotates across all 4 phrases)
	var sign_text: String = GANTRY_SIGNS[_gantry_cycle_idx % GANTRY_SIGNS.size()]
	_gantry_cycle_idx += 1
	var railway_sign := _create_railway_sign(
		sign_text,
		Vector2(7.6, 1.12),
		_materials["sign_face_railway"],
		Color(0.95, 0.97, 0.99),
		46
	)
	railway_sign.position = Vector3(0.0, chord_y_bot - 0.42, truss_z_half + 0.26)
	g.add_child(railway_sign)

	var lbl: Label3D = railway_sign.get_node_or_null("SignLabel") as Label3D
	if lbl != null and owner_seg != null:
		_segment_gantry_labels[owner_seg] = lbl

	return g


func _populate_skyline(seg: Node3D, idx: int) -> void:
	# Reuse cached architectural ArrayMeshes across the 3-segment skyline rhythm
	# (cuts 36 full SurfaceTool building bakes down to <= 10 shared cached meshes!)
	var pattern_idx: int = idx % 3
	for side in [-1.0, 1.0]:
		var side_key: int = 1 if side > 0.0 else 0
		for slot in range(2):
			var has_facade_board: bool = (
				(slot == 0 and side < 0.0 and pattern_idx == 1)
				or (slot == 1 and side > 0.0 and pattern_idx == 1)
				or (slot == 1 and side < 0.0 and pattern_idx == 0)
			)
			var archetype_idx: int = (pattern_idx * 2 + slot + side_key) % 3
			if has_facade_board and archetype_idx == 2:
				archetype_idx = (pattern_idx + slot) % 2

			var variant_idx: int = (pattern_idx + slot) % 2
			var template_seed: int = archetype_idx * 19 + side_key * 11 + variant_idx * 7 + 3
			var b_width: float = 12.6 + float(template_seed % 4) * 1.3
			var b_depth: float = 16.0 + float((template_seed * 3) % 3) * 1.1
			var b_height: float = 32.0 + float((template_seed * 5) % 6) * 3.6
			var bx: float = side * (21.5 + b_width * 0.5)
			var bz: float = -10.0 + float(slot) * 20.0

			var cache_key: String = "%d_%d_%d" % [archetype_idx, side_key, variant_idx]
			if not _building_mesh_cache.has(cache_key):
				_building_mesh_cache[cache_key] = CityAssetsBuilder.build_building_mesh(
					archetype_idx,
					b_width,
					b_depth,
					b_height,
					side,
					template_seed,
					_materials
				)

			var building := Node3D.new()
			building.name = "Building_%d_%d_%d" % [idx, side_key, slot]
			var mi := MeshInstance3D.new()
			mi.name = "BuildingMesh"
			mi.mesh = _building_mesh_cache[cache_key] as ArrayMesh
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			building.add_child(mi)
			building.position = Vector3(bx, AVENUE_Y, bz)
			seg.add_child(building)

			# Physically mounted urban billboards on key buildings (facades & rooftop podiums)
			_attach_building_billboard(building, idx, side, slot, b_width, b_depth, b_height)


func _attach_building_billboard(
	building: Node3D,
	idx: int,
	side: float,
	slot: int,
	b_width: float,
	b_depth: float,
	b_height: float
) -> void:
	var inner_face_x: float = -side * (b_width * 0.5)
	var front_z: float = b_depth * 0.5

	# Rotate all 6 thematic Los Kaka's urban billboards cleanly across facades & rooftops
	if slot == 0 and side < 0.0 and (idx == 1 or idx == 4 or idx == 7):
		var bb: Dictionary = URBAN_BILLBOARDS[(idx / 3) % URBAN_BILLBOARDS.size()]
		var board := _create_urban_billboard(
			String(bb["title"]),
			String(bb["sub"]),
			Vector2(11.0, 3.0),
			_materials[String(bb["mat"])],
			_materials[String(bb["accent"])],
			Color(0.99, 0.92, 0.50),
			int(bb["size"]),
			false
		)
		board.position = Vector3(-side * (b_width * 0.5 - 5.9), minf(20.5, b_height - 3.5), front_z + 0.72)
		building.add_child(board)

	elif slot == 1 and side > 0.0 and (idx == 1 or idx == 4 or idx == 7):
		var bb: Dictionary = URBAN_BILLBOARDS[((idx / 3) + 3) % URBAN_BILLBOARDS.size()]
		var board := _create_urban_billboard(
			String(bb["title"]),
			String(bb["sub"]),
			Vector2(10.8, 2.9),
			_materials[String(bb["mat"])],
			_materials[String(bb["accent"])],
			Color(0.97, 0.96, 0.90),
			int(bb["size"]),
			false
		)
		board.position = Vector3(side * (-b_width * 0.5 + 5.6), minf(19.5, b_height - 3.5), front_z + 0.72)
		building.add_child(board)

	elif slot == 0 and side > 0.0 and (idx == 2 or idx == 5 or idx == 8):
		var bb: Dictionary = URBAN_BILLBOARDS[((idx / 3) * 2 + 1) % URBAN_BILLBOARDS.size()]
		var podium_h: float = 19.0
		var podium_w: float = 12.2
		var podium_d: float = 4.2
		var podium_x: float = inner_face_x - side * (podium_w * 0.25)
		_add_mesh(
			building,
			_box(Vector3(podium_w, podium_h, podium_d)),
			_materials["concrete_parapet"],
			Vector3(podium_x, podium_h * 0.5, front_z - podium_d * 0.5 + 0.4)
		)
		var roof_board := _create_urban_billboard(
			String(bb["title"]),
			String(bb["sub"]),
			Vector2(11.6, 2.9),
			_materials[String(bb["mat"])],
			_materials[String(bb["accent"])],
			Color(0.97, 0.97, 0.99),
			int(bb["size"]),
			true
		)
		roof_board.position = Vector3(podium_x, podium_h + 2.98, front_z - 0.5)
		building.add_child(roof_board)

	elif slot == 1 and side < 0.0 and (idx == 0 or idx == 3 or idx == 6):
		var bb: Dictionary = URBAN_BILLBOARDS[((idx / 3) * 2 + 2) % URBAN_BILLBOARDS.size()]
		var side_board := _create_urban_billboard(
			String(bb["title"]),
			String(bb["sub"]),
			Vector2(11.2, 2.8),
			_materials[String(bb["mat"])],
			_materials[String(bb["accent"])],
			Color(0.97, 0.96, 0.92),
			int(bb["size"]),
			false
		)
		side_board.position = Vector3(inner_face_x - side * 0.72, minf(21.0, b_height - 4.0), 0.0)
		side_board.rotation_degrees = Vector3(0.0, 90.0 if side < 0.0 else -90.0, 0.0)
		building.add_child(side_board)


func _create_railway_sign(
	text: String,
	size: Vector2,
	face_mat: Material,
	text_color: Color,
	font_size: int
) -> Node3D:
	var board := Node3D.new()
	var steel_dark: Material = _materials["gantry_steel_dark"]

	# Industrial rear housing cabinet
	_add_mesh(board, _box(Vector3(size.x + 0.16, size.y + 0.16, 0.22)), steel_dark, Vector3(0.0, 0.0, -0.06))
	# Printed matte enamel front face (sunlit PBR, zero neon glow)
	_add_mesh(board, _box(Vector3(size.x, size.y, 0.05)), face_mat, Vector3(0.0, 0.0, 0.06))

	# Clean thin aluminum perimeter bezel strips
	var frame_t: float = 0.06
	_add_mesh(board, _box(Vector3(size.x + 0.14, frame_t, 0.10)), _materials["gantry_steel"], Vector3(0.0, size.y * 0.5 + 0.03, 0.06))
	_add_mesh(board, _box(Vector3(size.x + 0.14, frame_t, 0.10)), _materials["gantry_steel"], Vector3(0.0, -size.y * 0.5 - 0.03, 0.06))
	_add_mesh(board, _box(Vector3(frame_t, size.y + 0.12, 0.10)), _materials["gantry_steel"], Vector3(-size.x * 0.5 - 0.03, 0.0, 0.06))
	_add_mesh(board, _box(Vector3(frame_t, size.y + 0.12, 0.10)), _materials["gantry_steel"], Vector3(size.x * 0.5 + 0.03, 0.0, 0.06))

	var label := Label3D.new()
	label.name = "SignLabel"
	label.text = text
	label.font_size = font_size
	label.outline_size = 6
	label.outline_modulate = Color(0.04, 0.06, 0.10, 0.85)
	label.modulate = text_color
	label.shaded = true
	label.double_sided = false
	label.pixel_size = 0.0082
	label.position = Vector3(0.0, 0.0, 0.095)
	board.add_child(label)

	return board


func _create_urban_billboard(
	text: String,
	subtitle: String,
	size: Vector2,
	face_mat: Material,
	accent_mat: Material,
	text_color: Color,
	font_size: int,
	is_rooftop: bool
) -> Node3D:
	var board := Node3D.new()
	var steel: Material = _materials["gantry_steel"]
	var steel_dark: Material = _materials["gantry_steel_dark"]

	# Physical steel cabinet / backing frame with structural depth
	_add_mesh(board, _box(Vector3(size.x + 0.28, size.y + 0.28, 0.30)), _materials["billboard_back"], Vector3(0.0, 0.0, -0.06))
	# Painted vinyl / sheet-metal front face (roughness 0.42, metallic 0.08, subtle <=0.25 emission)
	_add_mesh(board, _box(Vector3(size.x, size.y, 0.06)), face_mat, Vector3(0.0, 0.0, 0.10))

	# Recessed physical industrial metal perimeter molding (NO neon glow strips)
	var mold_t: float = 0.13
	_add_mesh(board, _box(Vector3(size.x + 0.36, mold_t, 0.36)), steel_dark, Vector3(0.0, size.y * 0.5 + 0.12, 0.02))
	_add_mesh(board, _box(Vector3(size.x + 0.36, mold_t, 0.36)), steel_dark, Vector3(0.0, -size.y * 0.5 - 0.12, 0.02))
	_add_mesh(board, _box(Vector3(mold_t, size.y + 0.36, 0.36)), steel_dark, Vector3(-size.x * 0.5 - 0.12, 0.0, 0.02))
	_add_mesh(board, _box(Vector3(mold_t, size.y + 0.36, 0.36)), steel_dark, Vector3(size.x * 0.5 + 0.12, 0.0, 0.02))

	# Subtle satin painted club accent pinstripe along bottom inner edge
	_add_mesh(board, _box(Vector3(size.x - 0.16, 0.10, 0.04)), accent_mat, Vector3(0.0, -size.y * 0.5 + 0.14, 0.135))

	# Maintenance catwalk along bottom front edge with brackets & safety railing
	var walk_y: float = -size.y * 0.5 - 0.28
	_add_mesh(board, _box(Vector3(size.x + 0.2, 0.08, 0.58)), steel, Vector3(0.0, walk_y, 0.38))
	_add_mesh(board, _box(Vector3(size.x + 0.2, 0.06, 0.06)), steel_dark, Vector3(0.0, walk_y + 0.72, 0.64))
	for rx in [-size.x * 0.42, -size.x * 0.14, size.x * 0.14, size.x * 0.42]:
		_add_mesh(board, _box(Vector3(0.06, 0.74, 0.06)), steel_dark, Vector3(rx, walk_y + 0.37, 0.64))
		_add_strut(board, Vector3(rx, walk_y - 0.04, 0.58), Vector3(rx, walk_y - 0.32, 0.0), 0.07, steel_dark)

	# Unlit daytime floodlight arms projecting over the top edge
	var lamp_count: int = 3 if size.x < 10.2 else 4
	for i in range(lamp_count):
		var t: float = float(i) / float(max(lamp_count - 1, 1))
		var lx: float = lerpf(-size.x * 0.36, size.x * 0.36, t)
		_add_strut(board, Vector3(lx, size.y * 0.5 + 0.12, 0.10), Vector3(lx, size.y * 0.5 + 0.34, 0.95), 0.06, steel_dark)
		_add_mesh(board, _box(Vector3(0.42, 0.16, 0.22)), _materials["fixture_lamp_off"], Vector3(lx, size.y * 0.5 + 0.28, 1.00), Vector3(26.0, 0.0, 0.0))

	# Real physical structural anchoring
	if is_rooftop:
		# Twin heavy steel A-frame support trusses seated on concrete ballast blocks
		var leg_bot_y: float = -size.y * 0.5 - 1.25
		for sx in [-size.x * 0.34, size.x * 0.34]:
			_add_strut(board, Vector3(sx, size.y * 0.36, -0.22), Vector3(sx, leg_bot_y, -0.22), 0.20, steel)
			_add_strut(board, Vector3(sx, size.y * 0.32, -0.26), Vector3(sx, leg_bot_y, -2.15), 0.16, steel_dark)
			_add_strut(board, Vector3(sx, leg_bot_y + 0.12, -0.22), Vector3(sx, leg_bot_y + 0.12, -2.15), 0.14, steel_dark)
			_add_mesh(board, _box(Vector3(0.75, 0.42, 2.55)), _materials["concrete_plinth"], Vector3(sx, leg_bot_y - 0.12, -1.18))
	else:
		# Four sturdy horizontal steel standoff struts bolted into the building facade behind (-Z)
		for sx in [-size.x * 0.36, size.x * 0.36]:
			for sy in [-size.y * 0.30, size.y * 0.30]:
				_add_mesh(board, _box(Vector3(0.20, 0.20, 0.85)), steel_dark, Vector3(sx, sy, -0.48))

	# Sunlit matte 3D typography (main headline + clean subtle subline)
	var title := Label3D.new()
	title.text = text
	title.font_size = font_size
	title.outline_size = 8
	title.outline_modulate = Color(0.04, 0.06, 0.10, 0.85)
	title.modulate = text_color
	title.shaded = true
	title.double_sided = false
	title.pixel_size = 0.0085
	title.position = Vector3(0.0, 0.26, 0.145)
	board.add_child(title)

	if subtitle != "":
		var sub := Label3D.new()
		sub.text = subtitle
		sub.font_size = int(font_size * 0.44)
		sub.outline_size = 4
		sub.outline_modulate = Color(0.04, 0.06, 0.10, 0.80)
		sub.modulate = Color(0.88, 0.90, 0.94, 0.95)
		sub.shaded = true
		sub.double_sided = false
		sub.pixel_size = 0.0082
		sub.position = Vector3(0.0, -0.56, 0.145)
		board.add_child(sub)

	return board


func _init_train_pool() -> void:
	# Pool of 12 reusable train consists (zero runtime allocation):
	# 4x 1-car solid, 4x 2-car solid (parked or oncoming moving), 4x 2-car with boarding ramp
	var pool_specs: Array[Dictionary] = [
		{"cars": 1, "ramp": false},
		{"cars": 1, "ramp": false},
		{"cars": 1, "ramp": false},
		{"cars": 1, "ramp": false},
		{"cars": 2, "ramp": false},
		{"cars": 2, "ramp": false},
		{"cars": 2, "ramp": false},
		{"cars": 2, "ramp": false},
		{"cars": 2, "ramp": true},
		{"cars": 2, "ramp": true},
		{"cars": 2, "ramp": true},
		{"cars": 2, "ramp": true},
	]

	for i in range(pool_specs.size()):
		var cfg: Dictionary = pool_specs[i]
		var cars: int = int(cfg["cars"])
		var has_ramp: bool = bool(cfg["ramp"])
		var body_len: float = float(cars) * TRAIN_CAR_LENGTH + float(cars - 1) * 0.6
		var train_node := _build_train_consist(cars, has_ramp, i)
		train_node.name = "Train_%d" % i
		train_node.visible = false
		train_node.position = Vector3(0.0, 0.0, 400.0)

		var warning_fx: Node3D = null
		if not has_ramp:
			warning_fx = _build_moving_train_warning_fx(body_len)
			warning_fx.visible = false
			train_node.add_child(warning_fx)

		var front_lbl: Label3D = _find_train_front_label(train_node)
		var default_title: String = front_lbl.text if front_lbl != null else "EXPRESO LOS KAKA'S"

		_train_container.add_child(train_node)
		_trains.append({
			"node": train_node,
			"cars": cars,
			"body_length": body_len,
			"has_ramp": has_ramp,
			"lane": 0,
			"active": false,
			"is_moving": false,
			"extra_speed": 0.0,
			"near_miss_awarded": false,
			"warning_fx": warning_fx,
			"front_label": front_lbl,
			"default_title": default_title,
		})


func _build_moving_train_warning_fx(body_len: float) -> Node3D:
	var fx := Node3D.new()
	fx.name = "MovingWarningFX"
	var front_z: float = body_len * 0.5

	# Enlarged high-intensity LED headlight beams on front cab so oncoming trains stand out instantly
	for hx in [-0.74, 0.74]:
		var flare := _add_mesh(
			fx,
			_box(Vector3(0.46, 0.22, 0.14)),
			_materials["headlight_moving_hdr"],
			Vector3(hx, 1.07, front_z + 0.64)
		)
		flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Subtle pulsing amber rail warning strips projecting ahead on the steel rails
	for rx in [-0.72, 0.72]:
		var rail_glow := _add_mesh(
			fx,
			_box(Vector3(0.18, 0.04, 13.5)),
			_materials["rail_warning_hdr"],
			Vector3(rx, 0.15, front_z + 7.5)
		)
		rail_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Leading cross-bar flash ahead of cowcatcher
	var lead_bar := _add_mesh(
		fx,
		_box(Vector3(1.68, 0.04, 0.36)),
		_materials["rail_warning_hdr"],
		Vector3(0.0, 0.15, front_z + 13.8)
	)
	lead_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return fx


func _find_train_front_label(node: Node) -> Label3D:
	if node is Label3D and node.name == "TrainFrontDestination":
		return node as Label3D
	for child in node.get_children():
		var found: Label3D = _find_train_front_label(child)
		if found != null:
			return found
	return null


func _deactivate_train(entry: Dictionary) -> void:
	entry["active"] = false
	entry["is_moving"] = false
	entry["extra_speed"] = 0.0
	entry["near_miss_awarded"] = false
	var node: Node3D = entry["node"]
	node.visible = false
	node.position = Vector3(0.0, 0.0, 400.0)
	var fx: Node3D = entry.get("warning_fx", null)
	if fx != null:
		fx.visible = false


func _activate_train(entry: Dictionary, lane: int, center_z: float, is_moving: bool, extra_speed: float) -> void:
	var node: Node3D = entry["node"]
	entry["active"] = true
	entry["lane"] = lane
	entry["is_moving"] = is_moving
	entry["extra_speed"] = extra_speed if is_moving else 0.0
	entry["near_miss_awarded"] = false
	node.position = Vector3(float(lane) * LANE_WIDTH, 0.0, center_z)
	node.visible = true
	var fx: Node3D = entry.get("warning_fx", null)
	if fx != null:
		fx.visible = is_moving
	var front_lbl: Label3D = entry.get("front_label", null)
	if front_lbl != null:
		front_lbl.text = "¡EXPRESO! >>>" if is_moving else String(entry.get("default_title", "EXPRESO LOS KAKA'S"))


func _build_train_consist(car_count: int, with_ramp: bool, variant_idx: int = 0) -> Node3D:
	var root := Node3D.new()
	var gap: float = 0.6
	var total_len: float = float(car_count) * TRAIN_CAR_LENGTH + float(car_count - 1) * gap

	for c in range(car_count):
		var z_center: float = total_len * 0.5 - TRAIN_CAR_LENGTH * 0.5 - float(c) * (TRAIN_CAR_LENGTH + gap)
		var is_front: bool = (c == 0)
		var is_rear: bool = (c == car_count - 1)
		var car := _build_train_car(is_front, is_rear, with_ramp and is_front, variant_idx + c)
		car.position.z = z_center
		root.add_child(car)

		# Flexible dark gangway coupler between cars
		if not is_rear:
			_add_mesh(
				root,
				_box(Vector3(1.85, 2.55, gap + 0.15)),
				_materials["gantry_steel_dark"],
				Vector3(0.0, 1.75, z_center - TRAIN_CAR_LENGTH * 0.5 - gap * 0.5)
			)

	# Walkable inclined diamond-plate boarding ramp attached to +Z front
	if with_ramp:
		var ramp_root := Node3D.new()
		var slope_len: float = sqrt(RAMP_LENGTH * RAMP_LENGTH + TRAIN_HEIGHT * TRAIN_HEIGHT)
		var slope_angle: float = rad_to_deg(atan2(TRAIN_HEIGHT, RAMP_LENGTH))
		ramp_root.position = Vector3(0.0, TRAIN_HEIGHT * 0.5, total_len * 0.5 + RAMP_LENGTH * 0.5)
		_add_mesh(
			ramp_root,
			_box(Vector3(TRAIN_WIDTH - 0.1, 0.22, slope_len)),
			_materials["ramp_metal"],
			Vector3.ZERO,
			Vector3(slope_angle, 0.0, 0.0)
		)
		# Hazard yellow side rails on ramp for instant visual affordance
		for side in [-1.0, 1.0]:
			_add_mesh(
				ramp_root,
				_box(Vector3(0.14, 0.34, slope_len)),
				_materials["hazard_yellow"],
				Vector3(side * (TRAIN_WIDTH * 0.5 - 0.08), 0.12, 0.0),
				Vector3(slope_angle, 0.0, 0.0)
			)
		root.add_child(ramp_root)

	return root


func _build_train_car(
	is_front: bool,
	is_rear: bool,
	has_front_ramp: bool = false,
	variant_idx: int = 0
) -> Node3D:
	var cache_key: String = "%s_%s_%s" % [is_front, is_rear, has_front_ramp]
	if not _train_car_mesh_cache.has(cache_key):
		_train_car_mesh_cache[cache_key] = CityAssetsBuilder.build_train_car_mesh(
			is_front,
			is_rear,
			has_front_ramp,
			TRAIN_CAR_LENGTH,
			TRAIN_WIDTH,
			TRAIN_HEIGHT,
			_materials
		)
	var car := Node3D.new()
	car.name = "TrainCar"
	var mi := MeshInstance3D.new()
	mi.name = "TrainCarMesh"
	mi.mesh = _train_car_mesh_cache[cache_key] as ArrayMesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	car.add_child(mi)
	CityAssetsBuilder.attach_train_livery_signage(
		car,
		is_front,
		has_front_ramp,
		TRAIN_CAR_LENGTH,
		TRAIN_WIDTH,
		variant_idx
	)
	return car


# ==============================================================================
# REALISTIC RAILWAY BARRIERS & RANDOMIZED ADRENALINE PATTERN GENERATOR
# ==============================================================================

func _init_barrier_pool() -> void:
	for i in range(BARRIER_POOL_SIZE):
		var b_type: int = BarrierType.LOW if (i % 2 == 0) else BarrierType.HIGH
		var node: Node3D = _build_low_barrier_node() if (b_type == BarrierType.LOW) else _build_high_barrier_node()
		node.name = "Barrier_%d_%s" % [i, "Low" if b_type == BarrierType.LOW else "High"]
		node.visible = false
		node.position = Vector3(0.0, 0.0, 400.0)
		_barrier_container.add_child(node)
		_barriers.append({
			"node": node,
			"type": b_type,
			"lane": 0,
			"active": false,
			"broken": false,
			"near_miss_awarded": false,
		})


func _build_low_barrier_node() -> Node3D:
	# Realistic ~1.05 m railway track barricade with reflective yellow/black hazard board & steel A-legs
	var root := Node3D.new()
	var steel_dark: Material = _materials["gantry_steel_dark"]
	var steel: Material = _materials["gantry_steel"]
	var stripe: Material = _materials["hazard_stripe"]

	# Twin steel A-frame legs anchored to the sleepers
	for side in [-1.0, 1.0]:
		var lx: float = side * 0.96
		_add_mesh(root, _box(Vector3(0.11, 1.02, 0.11)), steel_dark, Vector3(lx, 0.51, 0.0))
		_add_mesh(root, _box(Vector3(0.18, 0.08, 0.72)), steel_dark, Vector3(lx, 0.04, 0.0))
		_add_strut(root, Vector3(lx, 0.92, 0.0), Vector3(lx, 0.08, 0.30), 0.07, steel)
		_add_strut(root, Vector3(lx, 0.92, 0.0), Vector3(lx, 0.08, -0.30), 0.07, steel)

	# Upper reflective yellow/black hazard plank (top sits right at ~1.05 m)
	_add_mesh(root, _box(Vector3(2.26, 0.42, 0.14)), stripe, Vector3(0.0, 0.84, 0.0))
	# Lower steel stabilizer crossbar
	_add_mesh(root, _box(Vector3(2.14, 0.14, 0.09)), steel, Vector3(0.0, 0.36, 0.0))
	# Twin amber railway warning beacons on top corners
	for side in [-1.0, 1.0]:
		_add_mesh(root, _box(Vector3(0.14, 0.12, 0.14)), _materials["dest_led_amber"], Vector3(side * 0.96, 1.09, 0.0))
	return root


func _build_high_barrier_node() -> Node3D:
	# Realistic overhead low railway clearance gantry (~1.22 m clear space below -> pass by Rolling!)
	var root := Node3D.new()
	var steel_dark: Material = _materials["gantry_steel_dark"]
	var steel: Material = _materials["gantry_steel"]
	var stripe: Material = _materials["hazard_stripe"]

	# Side steel support columns outside rail gauge
	for side in [-1.0, 1.0]:
		var lx: float = side * 1.18
		_add_mesh(root, _box(Vector3(0.14, 2.48, 0.16)), steel_dark, Vector3(lx, 1.24, 0.0))
		_add_mesh(root, _box(Vector3(0.26, 0.10, 0.62)), steel_dark, Vector3(lx, 0.05, 0.0))
		_add_strut(root, Vector3(lx, 1.80, 0.0), Vector3(lx, 0.12, -0.28), 0.07, steel)

	# Overhead reflective hazard beam spanning y = 1.24 .. 2.36 m (1.22 m open clearance underneath!)
	_add_mesh(root, _box(Vector3(2.44, 0.56, 0.20)), stripe, Vector3(0.0, 1.54, 0.0))
	_add_mesh(root, _box(Vector3(2.48, 0.46, 0.16)), steel_dark, Vector3(0.0, 2.12, 0.0))
	_add_mesh(root, _box(Vector3(2.40, 0.10, 0.22)), _materials["blaugrana_gold"], Vector3(0.0, 1.85, 0.0))

	# Clean instructional stencil sign on front beam ("RODAR")
	var sign_lbl := Label3D.new()
	sign_lbl.text = "BAJA · RODAR"
	sign_lbl.font_size = 38
	sign_lbl.outline_size = 8
	sign_lbl.outline_modulate = Color(0.04, 0.05, 0.08, 0.95)
	sign_lbl.modulate = Color(1.0, 0.90, 0.28, 1.0)
	sign_lbl.shaded = false
	sign_lbl.double_sided = false
	sign_lbl.pixel_size = 0.0046
	sign_lbl.position = Vector3(0.0, 2.12, 0.11)
	root.add_child(sign_lbl)
	return root


func _shuffled_lanes() -> Array[int]:
	var lanes: Array[int] = [-1, 0, 1]
	for i in range(lanes.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: int = lanes[i]
		lanes[i] = lanes[j]
		lanes[j] = tmp
	return lanes


func _get_moving_train_probability() -> float:
	# Progresses smoothly from 25% at start up to 50% after 600 m
	return lerpf(0.25, 0.50, clampf(_distance_traveled / 600.0, 0.0, 1.0))


func _populate_world_to_horizon() -> void:
	var safety: int = 0
	while _next_pattern_z > -245.0 and safety < 8:
		var span: float = _spawn_random_adrenaline_pattern(_next_pattern_z)
		_next_pattern_z -= span
		safety += 1


func _spawn_random_adrenaline_pattern(start_z: float) -> float:
	# Choose from 5 high-adrenaline patterns (never repeating the exact same pattern back-to-back)
	var pattern_id: int = _rng.randi_range(0, 4)
	if pattern_id == _last_pattern_id:
		pattern_id = (pattern_id + _rng.randi_range(1, 4)) % 5
	_last_pattern_id = pattern_id

	var lanes: Array[int] = _shuffled_lanes()
	var moving_prob: float = _get_moving_train_probability()
	var gap_after: float = _rng.randf_range(16.0, 24.0)

	match pattern_id:
		0:
			# PATTERN 0: Rapid Barrier Slalom (3 staggered barriers forcing brisk weaves / jumps)
			var step_z: float = _rng.randf_range(16.5, 20.5)
			var cur_lane_idx: int = _rng.randi_range(0, 2)
			for k in range(3):
				var b_lane: int = lanes[(cur_lane_idx + k) % 3]
				var b_type: int = BarrierType.LOW if (_rng.randf() < 0.55) else BarrierType.HIGH
				_try_spawn_barrier(b_lane, start_z - float(k) * step_z, b_type)
			# Optional flanking oncoming or parked train on an outer lane if clear
			var side_lane: int = -1 if _rng.randf() < 0.5 else 1
			if _rng.randf() < 0.65:
				var want_mov: bool = _rng.randf() < moving_prob
				_try_spawn_train(side_lane, start_z - step_z * 1.4, false, want_mov, false)
			return step_z * 2.6 + gap_after

		1:
			# PATTERN 1: Jump -> Roll Adrenaline Combo + flanking train
			var combo_lane: int = lanes[0]
			var train_lane: int = lanes[1]
			var free_lane: int = lanes[2]
			var spacing: float = _rng.randf_range(16.0, 19.5)
			_try_spawn_barrier(combo_lane, start_z, BarrierType.LOW)
			_try_spawn_barrier(combo_lane, start_z - spacing, BarrierType.HIGH)
			var want_mov: bool = _rng.randf() < moving_prob
			_try_spawn_train(train_lane, start_z - spacing * 0.7 - 12.0, not want_mov and _rng.randf() < 0.45, want_mov, true)
			if _rng.randf() < 0.55:
				_try_spawn_barrier(free_lane, start_z - spacing * 0.5, BarrierType.LOW)
			return spacing + 28.0 + gap_after

		2:
			# PATTERN 2: Chained Rooftop Ramps (climb train 1 -> leap onto train 2 roof!)
			var ramp_lane: int = lanes[0]
			var chain_lane: int = ramp_lane if (_rng.randf() < 0.5) else (0 if ramp_lane != 0 else (-1 if _rng.randf() < 0.5 else 1))
			var alt_lane: int = -1
			for l in [-1, 0, 1]:
				if l != ramp_lane and l != chain_lane:
					alt_lane = l
					break
			if alt_lane == -1:
				alt_lane = lanes[1]

			var t1: Dictionary = _try_spawn_train(ramp_lane, start_z - 22.0, true, false, true)
			var t1_len: float = float(t1.get("body_length", 30.6))
			# Second train positioned right behind for roof-to-roof jumps
			var t2_z: float = start_z - 22.0 - t1_len - _rng.randf_range(10.0, 14.0)
			_try_spawn_train(chain_lane, t2_z, _rng.randf() < 0.4, false, true)
			# Add tension on open ground lane with moving express or barrier
			if _rng.randf() < moving_prob + 0.15:
				_try_spawn_train(alt_lane, start_z - 36.0, false, true, false)
			else:
				_try_spawn_barrier(alt_lane, start_z - 14.0, BarrierType.HIGH)
				_try_spawn_barrier(alt_lane, start_z - 38.0, BarrierType.LOW)
			return t1_len + 46.0 + gap_after

		3:
			# PATTERN 3: Narrow Corridor (2 flanking trains leaving 1 tight playable alley with barrier)
			var alley_lane: int = lanes[0]
			var wall_a: int = lanes[1]
			var wall_b: int = lanes[2]
			var mov_a: bool = _rng.randf() < moving_prob
			_try_spawn_train(wall_a, start_z - 18.0, not mov_a and _rng.randf() < 0.5, mov_a, true)
			_try_spawn_train(wall_b, start_z - 24.0, _rng.randf() < 0.4, false, _rng.randf() < 0.5)
			var alley_type: int = BarrierType.LOW if (_rng.randf() < 0.5) else BarrierType.HIGH
			_try_spawn_barrier(alley_lane, start_z - 12.0, alley_type)
			if _rng.randf() < 0.65:
				_try_spawn_barrier(alley_lane, start_z - 31.0, BarrierType.HIGH if alley_type == BarrierType.LOW else BarrierType.LOW)
			return 44.0 + gap_after

		_:
			# PATTERN 4: Oncoming Express Ambush (guaranteed oncoming moving train + escape lane!)
			var express_lane: int = lanes[0]
			var second_lane: int = lanes[1]
			var safe_lane: int = lanes[2]
			_try_spawn_train(express_lane, start_z - 28.0, false, true, _rng.randf() < 0.5)
			# At higher distances, chance of a second staggered oncoming express (always leaving safe_lane clear!)
			if _rng.randf() < moving_prob:
				_try_spawn_train(second_lane, start_z - 54.0, false, true, false)
			else:
				_try_spawn_train(second_lane, start_z - 20.0, true, false, true)
			if _rng.randf() < 0.60:
				var safe_type: int = BarrierType.LOW if (_rng.randf() < 0.5) else BarrierType.HIGH
				_try_spawn_barrier(safe_lane, start_z - 16.0, safe_type)
			return 52.0 + gap_after


func _try_spawn_train(
	lane: int,
	center_z: float,
	want_ramp: bool,
	want_moving: bool,
	prefer_two_car: bool
) -> Dictionary:
	var actual_ramp: bool = want_ramp and not want_moving
	var chosen: Dictionary = {}
	var fallback: Dictionary = {}

	for entry in _trains:
		if bool(entry["active"]):
			continue
		if bool(entry["has_ramp"]) != actual_ramp:
			continue
		if fallback.is_empty():
			fallback = entry
		var is_two: bool = int(entry["cars"]) >= 2
		if is_two == prefer_two_car:
			chosen = entry
			break
	if chosen.is_empty():
		chosen = fallback
	if chosen.is_empty():
		return {}

	var half_len: float = float(chosen["body_length"]) * 0.5
	var check_margin: float = 20.0 if want_moving else 11.0
	if not _is_lane_clear_of_trains(lane, center_z, half_len + check_margin):
		return {}

	# Never block all 3 lanes simultaneously with solid non-ramp trains at overlapping Z!
	if not actual_ramp:
		var blocked_other_lanes: int = 0
		for other_l in [-1, 0, 1]:
			if other_l == lane:
				continue
			if not _is_lane_clear_of_trains(other_l, center_z, half_len + 8.0):
				blocked_other_lanes += 1
		if blocked_other_lanes >= 2:
			return {}

	var extra_spd: float = _rng.randf_range(14.0, 22.0) if want_moving else 0.0
	_activate_train(chosen, lane, center_z, want_moving, extra_spd)
	return chosen


func _try_spawn_barrier(lane: int, target_z: float, desired_type: int) -> bool:
	if not _is_lane_clear_of_trains(lane, target_z, 9.0):
		return false
	if not is_lane_clear_of_barriers(lane, target_z, 10.0):
		return false

	var free_slot: Dictionary = {}
	for b in _barriers:
		if not bool(b["active"]) and int(b["type"]) == desired_type:
			free_slot = b
			break
	if free_slot.is_empty():
		return false

	var b_node: Node3D = free_slot["node"]
	free_slot["lane"] = lane
	free_slot["active"] = true
	free_slot["broken"] = false
	free_slot["near_miss_awarded"] = false
	b_node.position = Vector3(float(lane) * LANE_WIDTH, 0.0, target_z)
	b_node.visible = true
	return true


func _is_lane_clear_of_trains(lane_idx: int, target_z: float, margin: float) -> bool:
	var lane_x: float = float(lane_idx) * LANE_WIDTH
	for entry in _trains:
		if not bool(entry["active"]):
			continue
		var node: Node3D = entry["node"]
		if absf(node.position.x - lane_x) > 1.4:
			continue
		var half_len: float = float(entry["body_length"]) * 0.5
		var t_front: float = node.position.z + half_len + (RAMP_LENGTH + margin if bool(entry["has_ramp"]) else margin)
		var t_back: float = node.position.z - half_len - margin
		if target_z <= t_front and target_z >= t_back:
			return false
	return true


func _build_lower_traffic() -> void:
	var car_paints: Array[Material] = [
		_materials["car_silver"],
		_materials["car_red"],
		_materials["car_blue"],
		_materials["car_dark"],
		_materials["car_taxi"],
	]
	# Left & right multi-lane roadways clearly visible below the elevated viaduct
	var lanes: Array[Dictionary] = [
		{"x": -10.5, "dir": 1.0, "speed": 11.0},
		{"x": -15.5, "dir": 1.0, "speed": 14.5},
		{"x": 10.5, "dir": -1.0, "speed": -12.0},
		{"x": 15.5, "dir": -1.0, "speed": -15.5},
	]
	var car_index: int = 0
	for lane_cfg in lanes:
		for k in range(4):
			var paint: Material = car_paints[car_index % car_paints.size()]
			var car_node := _build_traffic_car(paint)
			car_node.name = "TrafficCar_%d" % car_index
			car_node.position = Vector3(
				float(lane_cfg["x"]),
				AVENUE_Y + 0.02,
				-18.0 - float(k) * 52.0 - float(car_index % 3) * 9.0
			)
			if float(lane_cfg["dir"]) < 0.0:
				car_node.rotation.y = PI
			_traffic_container.add_child(car_node)
			_traffic_cars.append({
				"node": car_node,
				"speed": float(lane_cfg["speed"]),
			})
			car_index += 1


func _build_traffic_car(paint_mat: Material) -> Node3D:
	var car := Node3D.new()
	# Lower metallic body
	_add_mesh(car, _box(Vector3(1.92, 0.74, 4.35)), paint_mat, Vector3(0.0, 0.56, 0.0))
	# Reflective glass greenhouse cabin
	_add_mesh(car, _box(Vector3(1.66, 0.58, 2.25)), _materials["glass_dark"], Vector3(0.0, 1.18, -0.15))
	# Roof cap
	_add_mesh(car, _box(Vector3(1.56, 0.08, 1.90)), paint_mat, Vector3(0.0, 1.49, -0.15))
	# Wheels
	for wx in [-0.90, 0.90]:
		for wz in [-1.35, 1.35]:
			_add_mesh(car, _box(Vector3(0.24, 0.52, 0.52)), _materials["wheel_rubber"], Vector3(wx, 0.28, wz))
	# Front HDR headlights (+Z) & rear HDR taillights (-Z)
	for lx in [-0.66, 0.66]:
		_add_mesh(car, _box(Vector3(0.36, 0.16, 0.08)), _materials["headlight_hdr"], Vector3(lx, 0.62, 2.18))
		_add_mesh(car, _box(Vector3(0.38, 0.16, 0.08)), _materials["taillight_hdr"], Vector3(lx, 0.64, -2.18))
	return car

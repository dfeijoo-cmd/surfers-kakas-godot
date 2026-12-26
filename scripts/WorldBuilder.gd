extends Node3D
class_name WorldBuilder

## Infinite elevated viaduct showcase builder for Surfers Kaka's Edition (Godot 4.8 Mobile Vulkan).
## Builds PBR concrete viaduct, dark steel rails, detailed metallic blaugrana trains,
## open lower asphalt avenue with animated traffic, architectural brick/glass skyline,
## and emissive urban billboards.

const LANE_WIDTH: float = 3.0
const SEGMENT_LENGTH: float = 40.0
const SEGMENT_COUNT: int = 8
const DECK_WIDTH: float = 11.6
const AVENUE_Y: float = -9.0
const TRAIN_WIDTH: float = 2.34
const TRAIN_HEIGHT: float = 3.25
const TRAIN_CAR_LENGTH: float = 15.0
const RAMP_LENGTH: float = 7.0

@export var scroll_speed: float = 16.5
@export var reflection_probe_path: NodePath = NodePath("../ReflectionProbe")

var _segments: Array[Node3D] = []
var _trains: Array[Dictionary] = []
var _traffic_cars: Array[Dictionary] = []
var _materials: Dictionary = {}
var _meshes: Dictionary = {}
var _probe_refresh_frames: int = 3

var _world_container: Node3D
var _train_container: Node3D
var _traffic_container: Node3D
var _distance_traveled: float = 0.0


func _ready() -> void:
	_world_container = Node3D.new()
	_world_container.name = "ViaductSegments"
	add_child(_world_container)

	_train_container = Node3D.new()
	_train_container.name = "Trains"
	add_child(_train_container)

	_traffic_container = Node3D.new()
	_traffic_container.name = "LowerTraffic"
	add_child(_traffic_container)

	_init_materials()
	_init_shared_meshes()
	_build_initial_segments()
	_build_showcase_trains()
	_build_lower_traffic()
	_trigger_reflection_probe_bake()


func _process(delta: float) -> void:
	var dz: float = scroll_speed * delta
	_distance_traveled += dz

	# Recycle viaduct + avenue + skyline segments seamlessly
	var recycle_z: float = SEGMENT_LENGTH * 1.5
	var total_span: float = SEGMENT_LENGTH * float(SEGMENT_COUNT)
	for seg in _segments:
		seg.position.z += dz
		if seg.position.z > recycle_z:
			seg.position.z -= total_span

	# Advance trains (stationary relative to deck move at scroll_speed; oncoming move faster)
	for entry in _trains:
		var node: Node3D = entry["node"]
		var extra_speed: float = entry["extra_speed"]
		node.position.z += (scroll_speed + extra_speed) * delta
		if node.position.z > 42.0:
			node.position.z -= 260.0

	# Animate lower avenue traffic in both directions
	for car_entry in _traffic_cars:
		var car_node: Node3D = car_entry["node"]
		var dir_speed: float = car_entry["speed"]
		car_node.position.z += (scroll_speed + dir_speed) * delta
		if car_node.position.z > 55.0:
			car_node.position.z -= 280.0
		elif car_node.position.z < -225.0:
			car_node.position.z += 280.0

	# Settle ReflectionProbe cleanly after initial geometry is rendered
	if _probe_refresh_frames > 0:
		_probe_refresh_frames -= 1
		if _probe_refresh_frames == 0:
			var probe: ReflectionProbe = get_node_or_null(reflection_probe_path) as ReflectionProbe
			if probe != null:
				probe.update_mode = ReflectionProbe.UPDATE_ONCE


func get_distance_traveled() -> float:
	return _distance_traveled


## Returns the walkable surface height (0.0 for viaduct deck, 0..3.25 for ramps, 3.25 for train roofs)
## at a given horizontal (x, z) position and current runner height.
func get_support_height(runner_x: float, runner_z: float, current_y: float) -> float:
	var support_y: float = 0.0
	for entry in _trains:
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


func _trigger_reflection_probe_bake() -> void:
	var probe: ReflectionProbe = get_node_or_null(reflection_probe_path) as ReflectionProbe
	if probe != null:
		probe.box_projection = true
		probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
		_probe_refresh_frames = 3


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
	normal_scale: float = 1.0,
	triplanar: bool = false
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = _load_tex("res://assets/textures/%s/diff.jpg" % folder)
	var nor_tex: Texture2D = _load_tex("res://assets/textures/%s/nor.jpg" % folder)
	if nor_tex != null:
		mat.normal_enabled = true
		mat.normal_texture = nor_tex
		mat.normal_scale = normal_scale
	var rough_tex: Texture2D = _load_tex("res://assets/textures/%s/rough.jpg" % folder)
	if rough_tex != null:
		mat.roughness_texture = rough_tex
	mat.metallic = metallic
	mat.roughness = roughness
	mat.uv1_scale = uv_scale
	mat.uv1_triplanar = triplanar
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


func _init_materials() -> void:
	_materials["concrete_deck"] = _make_pbr_mat(
		"concrete", Color(0.76, 0.78, 0.81), Vector3(3.0, 10.0, 1.0), 0.04, 0.88, 0.85
	)
	_materials["concrete_pier"] = _make_pbr_mat(
		"concrete", Color(0.60, 0.63, 0.68), Vector3(2.0, 3.0, 2.0), 0.05, 0.90, 0.95, true
	)
	_materials["concrete_parapet"] = _make_pbr_mat(
		"concrete", Color(0.68, 0.71, 0.75), Vector3(1.0, 1.0, 10.0), 0.06, 0.84, 0.75
	)
	_materials["asphalt"] = _make_pbr_mat(
		"asphalt", Color(0.45, 0.47, 0.52), Vector3(12.0, 10.0, 1.0), 0.05, 0.84, 0.90
	)
	_materials["rail_steel"] = _make_pbr_mat(
		"metal", Color(0.24, 0.27, 0.32), Vector3(1.0, 16.0, 1.0), 0.88, 0.28, 0.45
	)
	_materials["sleeper"] = _make_pbr_mat(
		"concrete", Color(0.32, 0.31, 0.33), Vector3(1.0, 1.0, 1.0), 0.05, 0.92, 0.65
	)
	_materials["train_gunmetal"] = _make_pbr_mat(
		"metal", Color(0.22, 0.25, 0.30), Vector3(3.0, 1.5, 1.0), 0.82, 0.28, 0.45, true
	)
	_materials["train_roof"] = _make_pbr_mat(
		"metal", Color(0.32, 0.35, 0.40), Vector3(2.0, 6.0, 1.0), 0.72, 0.38, 0.55
	)
	_materials["gantry_steel"] = _make_pbr_mat(
		"metal", Color(0.16, 0.19, 0.24), Vector3(2.0, 2.0, 2.0), 0.84, 0.32, 0.40, true
	)

	# Architectural brick variants for skyscrapers
	_materials["brick_warm"] = _make_pbr_mat(
		"brick", Color(0.76, 0.56, 0.48), Vector3(0.22, 0.22, 0.22), 0.04, 0.86, 1.05, true
	)
	_materials["brick_dark"] = _make_pbr_mat(
		"brick", Color(0.46, 0.42, 0.44), Vector3(0.22, 0.22, 0.22), 0.05, 0.88, 1.05, true
	)
	_materials["brick_sand"] = _make_pbr_mat(
		"brick", Color(0.74, 0.68, 0.60), Vector3(0.22, 0.22, 0.22), 0.04, 0.85, 0.95, true
	)

	# Dark reflective glass for windshields & skyscraper curtain walls
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.05, 0.08, 0.13)
	glass.metallic = 0.90
	glass.roughness = 0.08
	glass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_materials["glass_dark"] = glass

	# Blaugrana train & billboard livery paints
	_materials["blaugrana_blue"] = _make_solid_mat(Color(0.0, 0.30, 0.60), 0.58, 0.24)
	_materials["blaugrana_garnet"] = _make_solid_mat(Color(0.65, 0.0, 0.27), 0.58, 0.24)
	_materials["blaugrana_gold"] = _make_solid_mat(Color(0.93, 0.73, 0.0), 0.70, 0.22)
	_materials["road_stripe"] = _make_solid_mat(Color(0.86, 0.86, 0.84), 0.0, 0.80)
	_materials["hazard_yellow"] = _make_solid_mat(Color(0.92, 0.72, 0.10), 0.25, 0.45)
	_materials["billboard_back"] = _make_solid_mat(Color(0.04, 0.06, 0.11), 0.35, 0.42)
	_materials["wheel_rubber"] = _make_solid_mat(Color(0.08, 0.08, 0.09), 0.05, 0.85)

	# HDR emissives (energy > 1.25 threshold so only LEDs and neon edges bloom)
	_materials["headlight_hdr"] = _make_emissive_mat(Color(1.0, 0.96, 0.86), 3.4)
	_materials["taillight_hdr"] = _make_emissive_mat(Color(1.0, 0.12, 0.08), 3.0)
	_materials["neon_blue_hdr"] = _make_emissive_mat(Color(0.08, 0.52, 1.0), 2.4)
	_materials["neon_garnet_hdr"] = _make_emissive_mat(Color(1.0, 0.08, 0.38), 2.4)
	_materials["neon_gold_hdr"] = _make_emissive_mat(Color(1.0, 0.82, 0.12), 2.3)
	_materials["window_warm_hdr"] = _make_emissive_mat(Color(1.0, 0.84, 0.55), 1.45)

	# Metallic traffic car paints
	_materials["car_silver"] = _make_solid_mat(Color(0.72, 0.75, 0.80), 0.82, 0.22)
	_materials["car_red"] = _make_solid_mat(Color(0.75, 0.12, 0.14), 0.76, 0.24)
	_materials["car_blue"] = _make_solid_mat(Color(0.10, 0.32, 0.72), 0.78, 0.22)
	_materials["car_dark"] = _make_solid_mat(Color(0.14, 0.16, 0.20), 0.80, 0.24)
	_materials["car_taxi"] = _make_solid_mat(Color(0.92, 0.74, 0.10), 0.55, 0.28)


func _make_solid_mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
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
	_meshes["deck"] = _box(Vector3(DECK_WIDTH, 0.5, SEGMENT_LENGTH))
	_meshes["girder"] = _box(Vector3(8.2, 1.35, SEGMENT_LENGTH))
	_meshes["parapet"] = _box(Vector3(0.42, 0.72, SEGMENT_LENGTH))
	_meshes["handrail"] = _box(Vector3(0.08, 0.08, SEGMENT_LENGTH))
	_meshes["rail"] = _box(Vector3(0.11, 0.14, SEGMENT_LENGTH))
	_meshes["sleeper"] = _box(Vector3(2.05, 0.08, 0.24))
	_meshes["pier_col"] = _box(Vector3(2.2, 8.2, 1.8))
	_meshes["pier_cap"] = _box(Vector3(9.4, 0.9, 2.2))
	_meshes["avenue"] = _box(Vector3(62.0, 0.4, SEGMENT_LENGTH))
	_meshes["sidewalk"] = _box(Vector3(5.0, 0.35, SEGMENT_LENGTH))
	_meshes["road_dash"] = _box(Vector3(0.22, 0.04, 4.2))
	_meshes["gantry_post"] = _box(Vector3(0.36, 6.8, 0.36))
	_meshes["gantry_beam"] = _box(Vector3(DECK_WIDTH + 0.6, 0.45, 0.42))


func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _add_mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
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

	# 1. Elevated concrete viaduct deck, box girder, and safety parapets
	_add_mesh(seg, _meshes["deck"], _materials["concrete_deck"], Vector3(0.0, -0.25, 0.0))
	_add_mesh(seg, _meshes["girder"], _materials["concrete_pier"], Vector3(0.0, -1.15, 0.0))

	for side in [-1.0, 1.0]:
		var px: float = side * (DECK_WIDTH * 0.5 - 0.21)
		_add_mesh(seg, _meshes["parapet"], _materials["concrete_parapet"], Vector3(px, 0.36, 0.0))
		_add_mesh(seg, _meshes["handrail"], _materials["gantry_steel"], Vector3(px, 0.92, 0.0))
		# Safety stripe along inner parapet curb
		_add_mesh(
			seg,
			_box(Vector3(0.06, 0.14, SEGMENT_LENGTH)),
			_materials["hazard_yellow"],
			Vector3(px - side * 0.22, 0.18, 0.0)
		)

	# 2. Concrete T-piers down to lower avenue
	for z_off in [-10.0, 10.0]:
		_add_mesh(seg, _meshes["pier_cap"], _materials["concrete_pier"], Vector3(0.0, -1.9, z_off))
		_add_mesh(seg, _meshes["pier_col"], _materials["concrete_pier"], Vector3(0.0, -5.4, z_off))

	# 3. Three lanes of dark steel rails + cross sleepers
	for lane in [-1, 0, 1]:
		var lx: float = float(lane) * LANE_WIDTH
		_add_mesh(seg, _meshes["rail"], _materials["rail_steel"], Vector3(lx - 0.72, 0.07, 0.0))
		_add_mesh(seg, _meshes["rail"], _materials["rail_steel"], Vector3(lx + 0.72, 0.07, 0.0))
		for s in range(-18, 20, 2):
			_add_mesh(seg, _meshes["sleeper"], _materials["sleeper"], Vector3(lx, 0.02, float(s)))

	# 4. Open lower asphalt avenue + sidewalks + lane markings
	_add_mesh(seg, _meshes["avenue"], _materials["asphalt"], Vector3(0.0, AVENUE_Y - 0.2, 0.0))
	for side in [-1.0, 1.0]:
		_add_mesh(seg, _meshes["sidewalk"], _materials["concrete_deck"], Vector3(side * 24.5, AVENUE_Y + 0.12, 0.0))
		# Road lane stripes on flanking roadways
		for lane_x in [side * 10.5, side * 15.5]:
			for dz_mark in [-14.0, -4.0, 6.0, 16.0]:
				_add_mesh(seg, _meshes["road_dash"], _materials["road_stripe"], Vector3(lane_x, AVENUE_Y + 0.02, dz_mark))

	# 5. Overhead steel catenary gantry + hero billboard on key segments
	_add_mesh(seg, _meshes["gantry_post"], _materials["gantry_steel"], Vector3(-DECK_WIDTH * 0.5 + 0.1, 3.4, -6.0))
	_add_mesh(seg, _meshes["gantry_post"], _materials["gantry_steel"], Vector3(DECK_WIDTH * 0.5 - 0.1, 3.4, -6.0))
	_add_mesh(seg, _meshes["gantry_beam"], _materials["gantry_steel"], Vector3(0.0, 6.65, -6.0))
	# Subtle overhead LED lamps on gantry
	for lx_lamp in [-3.2, 0.0, 3.2]:
		_add_mesh(
			seg,
			_box(Vector3(0.65, 0.10, 0.22)),
			_materials["headlight_hdr"],
			Vector3(lx_lamp, 6.38, -6.0)
		)

	if idx % 2 == 1:
		var gantry_sign := _create_billboard(
			"SURFERS KAKA'S EDITION",
			Vector2(10.4, 1.65),
			Color(1.0, 0.94, 0.72),
			_materials["neon_gold_hdr"],
			_materials["neon_blue_hdr"],
			96
		)
		gantry_sign.position = Vector3(0.0, 7.65, -5.75)
		seg.add_child(gantry_sign)

	# 6. Flanking architectural skyscrapers with brick PBR, concrete relief, & reflective glass
	_populate_skyline(seg, idx)

	# 7. Iconic neon facade billboards ("VISCA EL BARÇA", "LOS KAKA'S", "SURFERS KAKA'S EDITION")
	if idx == 1 or idx == 4 or idx == 7:
		var barca_sign := _create_billboard(
			"VISCA EL BARÇA",
			Vector2(10.8, 2.5),
			Color(1.0, 0.88, 0.25),
			_materials["neon_garnet_hdr"],
			_materials["neon_blue_hdr"],
			112
		)
		barca_sign.position = Vector3(-18.2, 10.8, -14.0)
		barca_sign.rotation_degrees = Vector3(0.0, 26.0, 0.0)
		seg.add_child(barca_sign)

		var kakas_sign := _create_billboard(
			"LOS KAKA'S",
			Vector2(9.2, 2.3),
			Color(1.0, 0.96, 0.82),
			_materials["neon_gold_hdr"],
			_materials["neon_garnet_hdr"],
			116
		)
		kakas_sign.position = Vector3(18.2, 9.6, -8.0)
		kakas_sign.rotation_degrees = Vector3(0.0, -26.0, 0.0)
		seg.add_child(kakas_sign)
	elif idx == 2 or idx == 5:
		var side_title := _create_billboard(
			"SURFERS KAKA'S EDITION",
			Vector2(11.6, 2.2),
			Color(0.95, 0.98, 1.0),
			_materials["neon_blue_hdr"],
			_materials["neon_gold_hdr"],
			86
		)
		side_title.position = Vector3(18.5, 13.0, -4.0)
		side_title.rotation_degrees = Vector3(0.0, -24.0, 0.0)
		seg.add_child(side_title)

	return seg


func _populate_skyline(seg: Node3D, idx: int) -> void:
	var brick_mats: Array[Material] = [
		_materials["brick_warm"],
		_materials["brick_dark"],
		_materials["brick_sand"],
		_materials["concrete_pier"],
	]
	for side in [-1.0, 1.0]:
		for slot in range(2):
			var seed_val: int = idx * 17 + slot * 7 + (3 if side > 0.0 else 11)
			var b_width: float = 12.0 + float(seed_val % 5) * 1.4
			var b_depth: float = 15.5 + float((seed_val * 3) % 4) * 1.1
			var b_height: float = 28.0 + float((seed_val * 5) % 9) * 3.4
			var bx: float = side * (21.5 + b_width * 0.5)
			var bz: float = -10.0 + float(slot) * 20.0
			var base_mat: Material = brick_mats[seed_val % brick_mats.size()]

			var building := Node3D.new()
			building.position = Vector3(bx, AVENUE_Y, bz)
			seg.add_child(building)

			# Main architectural tower volume
			_add_mesh(building, _box(Vector3(b_width, b_height, b_depth)), base_mat, Vector3(0.0, b_height * 0.5, 0.0))

			# Upper stepped penthouse / crown tier for silhouette depth
			var crown_h: float = 4.2 + float(seed_val % 3) * 1.8
			_add_mesh(
				building,
				_box(Vector3(b_width * 0.72, crown_h, b_depth * 0.72)),
				_materials["concrete_parapet"],
				Vector3(0.0, b_height + crown_h * 0.5, 0.0)
			)

			# Reflective dark glass curtain-wall bays facing the avenue
			var inner_face_x: float = -side * (b_width * 0.5 + 0.08)
			var glass_h: float = b_height - 5.0
			_add_mesh(
				building,
				_box(Vector3(0.18, glass_h, b_depth * 0.76)),
				_materials["glass_dark"],
				Vector3(inner_face_x, 3.0 + glass_h * 0.5, 0.0)
			)

			# Vertical structural pilasters & horizontal cornice ledges (architectural relief)
			for p_off in [-0.36, -0.12, 0.12, 0.36]:
				_add_mesh(
					building,
					_box(Vector3(0.45, b_height, 0.55)),
					_materials["concrete_parapet"],
					Vector3(inner_face_x - side * 0.16, b_height * 0.5, b_depth * p_off)
				)
			var cornice_step: float = 6.5
			var y_ledge: float = 6.5
			while y_ledge < b_height:
				_add_mesh(
					building,
					_box(Vector3(0.55, 0.42, b_depth + 0.3)),
					_materials["concrete_parapet"],
					Vector3(inner_face_x - side * 0.18, y_ledge, 0.0)
				)
				y_ledge += cornice_step

			# Subtle warm lit office window accents on upper floors
			if seed_val % 2 == 0:
				_add_mesh(
					building,
					_box(Vector3(0.10, 1.35, b_depth * 0.26)),
					_materials["window_warm_hdr"],
					Vector3(inner_face_x - side * 0.06, b_height * 0.62, b_depth * 0.16)
				)
			else:
				_add_mesh(
					building,
					_box(Vector3(0.10, 1.35, b_depth * 0.24)),
					_materials["window_warm_hdr"],
					Vector3(inner_face_x - side * 0.06, b_height * 0.48, -b_depth * 0.18)
				)

			# Rooftop antenna mast
			_add_mesh(
				building,
				_box(Vector3(0.22, 6.5, 0.22)),
				_materials["gantry_steel"],
				Vector3(0.0, b_height + crown_h + 3.25, 0.0)
			)


func _create_billboard(
	text: String,
	size: Vector2,
	text_color: Color,
	top_neon: Material,
	bottom_neon: Material,
	font_size: int
) -> Node3D:
	var board := Node3D.new()
	# Dark metal backing panel
	_add_mesh(board, _box(Vector3(size.x, size.y, 0.24)), _materials["billboard_back"], Vector3.ZERO)
	# Top & bottom glowing HDR neon trim strips
	_add_mesh(board, _box(Vector3(size.x + 0.18, 0.13, 0.30)), top_neon, Vector3(0.0, size.y * 0.5 + 0.05, 0.03))
	_add_mesh(board, _box(Vector3(size.x + 0.18, 0.13, 0.30)), bottom_neon, Vector3(0.0, -size.y * 0.5 - 0.05, 0.03))
	# Blaugrana vertical end-caps
	_add_mesh(board, _box(Vector3(0.16, size.y + 0.2, 0.30)), _materials["blaugrana_blue"], Vector3(-size.x * 0.5 - 0.06, 0.0, 0.03))
	_add_mesh(board, _box(Vector3(0.16, size.y + 0.2, 0.30)), _materials["blaugrana_garnet"], Vector3(size.x * 0.5 + 0.06, 0.0, 0.03))

	# Crisp 3D typography (unshaded HDR-tinted for clean readability & gentle glow)
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.outline_size = 12
	label.outline_modulate = Color(0.02, 0.03, 0.06, 1.0)
	label.modulate = Color(text_color.r * 1.35, text_color.g * 1.35, text_color.b * 1.35, 1.0)
	label.shaded = false
	label.double_sided = true
	label.pixel_size = 0.0085
	label.position = Vector3(0.0, 0.0, 0.16)
	board.add_child(label)

	return board


func _build_showcase_trains() -> void:
	# Carefully composed hero showcase placement:
	# - Left lane (-1): approaching metallic PBR train with glowing HDR headlights & reflective windshield
	# - Right lane (+1): parked 2-car train with inclined boarding ramp right near spawn to test roof running
	# - Center lane (0): clear sightline ahead, then 2-car ramp train further down the track
	var layouts: Array[Dictionary] = [
		{"lane": -1, "z": -22.0, "cars": 2, "ramp": false, "extra_speed": 6.5},
		{"lane": 1, "z": -18.0, "cars": 2, "ramp": true, "extra_speed": 0.0},
		{"lane": 0, "z": -64.0, "cars": 2, "ramp": true, "extra_speed": 0.0},
		{"lane": -1, "z": -108.0, "cars": 2, "ramp": true, "extra_speed": 0.0},
		{"lane": 1, "z": -132.0, "cars": 1, "ramp": false, "extra_speed": 8.0},
		{"lane": 0, "z": -178.0, "cars": 2, "ramp": true, "extra_speed": 0.0},
		{"lane": -1, "z": -212.0, "cars": 2, "ramp": false, "extra_speed": 5.5},
	]

	for i in range(layouts.size()):
		var cfg: Dictionary = layouts[i]
		var cars: int = cfg["cars"]
		var has_ramp: bool = cfg["ramp"]
		var train_node := _build_train_consist(cars, has_ramp)
		train_node.name = "Train_%d" % i
		train_node.position = Vector3(float(cfg["lane"]) * LANE_WIDTH, 0.0, cfg["z"])
		_train_container.add_child(train_node)
		_trains.append({
			"node": train_node,
			"body_length": float(cars) * TRAIN_CAR_LENGTH + float(cars - 1) * 0.6,
			"has_ramp": has_ramp,
			"extra_speed": float(cfg["extra_speed"]),
		})


func _build_train_consist(car_count: int, with_ramp: bool) -> Node3D:
	var root := Node3D.new()
	var gap: float = 0.6
	var total_len: float = float(car_count) * TRAIN_CAR_LENGTH + float(car_count - 1) * gap

	for c in range(car_count):
		var z_center: float = total_len * 0.5 - TRAIN_CAR_LENGTH * 0.5 - float(c) * (TRAIN_CAR_LENGTH + gap)
		var is_front: bool = (c == 0)
		var is_rear: bool = (c == car_count - 1)
		var car := _build_train_car(is_front, is_rear)
		car.position.z = z_center
		root.add_child(car)

		# Flexible dark gangway coupler between cars
		if not is_rear:
			_add_mesh(
				root,
				_box(Vector3(1.85, 2.55, gap + 0.15)),
				_materials["gantry_steel"],
				Vector3(0.0, 1.75, z_center - TRAIN_CAR_LENGTH * 0.5 - gap * 0.5)
			)

	# Walkable inclined boarding ramp attached to +Z front
	if with_ramp:
		var ramp_root := Node3D.new()
		var slope_len: float = sqrt(RAMP_LENGTH * RAMP_LENGTH + TRAIN_HEIGHT * TRAIN_HEIGHT)
		var slope_angle: float = rad_to_deg(atan2(TRAIN_HEIGHT, RAMP_LENGTH))
		ramp_root.position = Vector3(0.0, TRAIN_HEIGHT * 0.5, total_len * 0.5 + RAMP_LENGTH * 0.5)
		_add_mesh(
			ramp_root,
			_box(Vector3(TRAIN_WIDTH - 0.1, 0.22, slope_len)),
			_materials["train_roof"],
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


func _build_train_car(is_front: bool, is_rear: bool) -> Node3D:
	var car := Node3D.new()
	var body_h: float = 2.68
	var body_y: float = 0.52 + body_h * 0.5

	# Undercarriage chassis & twin bogies sitting cleanly on rails
	_add_mesh(car, _box(Vector3(1.95, 0.42, TRAIN_CAR_LENGTH - 0.6)), _materials["gantry_steel"], Vector3(0.0, 0.36, 0.0))
	for bogie_z in [-4.8, 4.8]:
		_add_mesh(car, _box(Vector3(2.10, 0.38, 2.3)), _materials["wheel_rubber"], Vector3(0.0, 0.28, bogie_z))

	# Main gunmetal metallic PBR fuselage
	_add_mesh(
		car,
		_box(Vector3(TRAIN_WIDTH, body_h, TRAIN_CAR_LENGTH)),
		_materials["train_gunmetal"],
		Vector3(0.0, body_y, 0.0)
	)

	# Walkable ribbed metallic roof deck at y = TRAIN_HEIGHT (3.25m)
	_add_mesh(
		car,
		_box(Vector3(TRAIN_WIDTH - 0.12, 0.12, TRAIN_CAR_LENGTH - 0.15)),
		_materials["train_roof"],
		Vector3(0.0, TRAIN_HEIGHT - 0.06, 0.0)
	)
	# Low-profile rooftop HVAC ribs (kept flush so runner feet look clean on roof)
	for hvac_z in [-4.5, 0.0, 4.5]:
		_add_mesh(
			car,
			_box(Vector3(1.45, 0.08, 2.2)),
			_materials["gantry_steel"],
			Vector3(0.0, TRAIN_HEIGHT + 0.02, hvac_z)
		)

	# Iconic Blaugrana livery stripes along both sides (Blue + Garnet + Gold pinstripe)
	for side in [-1.0, 1.0]:
		var sx: float = side * (TRAIN_WIDTH * 0.5 + 0.02)
		_add_mesh(car, _box(Vector3(0.04, 0.42, TRAIN_CAR_LENGTH - 0.1)), _materials["blaugrana_blue"], Vector3(sx, 1.38, 0.0))
		_add_mesh(car, _box(Vector3(0.04, 0.38, TRAIN_CAR_LENGTH - 0.1)), _materials["blaugrana_garnet"], Vector3(sx, 0.96, 0.0))
		_add_mesh(car, _box(Vector3(0.05, 0.09, TRAIN_CAR_LENGTH - 0.05)), _materials["blaugrana_gold"], Vector3(sx, 1.63, 0.0))

		# Continuous reflective dark glass passenger window band
		_add_mesh(
			car,
			_box(Vector3(0.05, 0.92, TRAIN_CAR_LENGTH - 1.4)),
			_materials["glass_dark"],
			Vector3(sx, 2.26, 0.0)
		)
		# Metallic window mullions/pillars for architectural detail
		for wz in [-5.4, -2.7, 0.0, 2.7, 5.4]:
			_add_mesh(
				car,
				_box(Vector3(0.08, 0.98, 0.24)),
				_materials["train_gunmetal"],
				Vector3(sx, 2.26, wz)
			)

	# Front aerodynamic cab facing +Z (toward the camera / runner)
	if is_front:
		var fz: float = TRAIN_CAR_LENGTH * 0.5
		# Sloped dark reflective windshield
		_add_mesh(
			car,
			_box(Vector3(TRAIN_WIDTH - 0.24, 1.15, 0.28)),
			_materials["glass_dark"],
			Vector3(0.0, 2.26, fz + 0.06),
			Vector3(-14.0, 0.0, 0.0)
		)
		# Front metallic nose bumper + Blaugrana chevron bar
		_add_mesh(car, _box(Vector3(TRAIN_WIDTH + 0.04, 0.44, 0.34)), _materials["gantry_steel"], Vector3(0.0, 0.72, fz + 0.14))
		_add_mesh(car, _box(Vector3(TRAIN_WIDTH - 0.16, 0.26, 0.10)), _materials["blaugrana_blue"], Vector3(0.0, 1.46, fz + 0.06))
		_add_mesh(car, _box(Vector3(TRAIN_WIDTH - 0.16, 0.22, 0.10)), _materials["blaugrana_garnet"], Vector3(0.0, 1.22, fz + 0.06))

		# Twin HDR emissive LED headlights (glow cleanly with ACES HDR threshold 1.25)
		for hx in [-0.74, 0.74]:
			_add_mesh(car, _box(Vector3(0.42, 0.22, 0.14)), _materials["headlight_hdr"], Vector3(hx, 1.06, fz + 0.10))
		# Destination LED bar above windshield
		_add_mesh(car, _box(Vector3(1.18, 0.18, 0.10)), _materials["neon_gold_hdr"], Vector3(0.0, 2.98, fz + 0.04))

	# Rear cab taillights facing -Z
	if is_rear:
		var rz: float = -TRAIN_CAR_LENGTH * 0.5
		_add_mesh(car, _box(Vector3(TRAIN_WIDTH - 0.30, 1.05, 0.12)), _materials["glass_dark"], Vector3(0.0, 2.26, rz - 0.04))
		for rx in [-0.74, 0.74]:
			_add_mesh(car, _box(Vector3(0.40, 0.20, 0.12)), _materials["taillight_hdr"], Vector3(rx, 1.08, rz - 0.06))

	return car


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

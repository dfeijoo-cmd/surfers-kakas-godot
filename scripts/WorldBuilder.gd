extends Node3D
class_name WorldBuilder

## Infinite elevated viaduct showcase builder for Surfers Kaka's Edition (Godot 4.8 Mobile Vulkan).
## Builds PBR concrete viaduct, dark steel rails, detailed metallic blaugrana trains,
## open lower asphalt avenue with animated traffic, architectural brick/glass skyline,
## and emissive urban billboards.

const LANE_WIDTH: float = 3.0
const SEGMENT_LENGTH: float = 40.0
const SEGMENT_COUNT: int = 9
const DECK_WIDTH: float = 11.6
const AVENUE_Y: float = -9.0
const TRAIN_WIDTH: float = 2.34
const TRAIN_HEIGHT: float = 3.25
const TRAIN_CAR_LENGTH: float = 15.0
const RAMP_LENGTH: float = 7.0

@export var scroll_speed: float = 18.0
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


func get_scroll_speed() -> float:
	return scroll_speed


func set_scroll_speed(new_speed: float) -> void:
	scroll_speed = new_speed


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
		probe.interior = false
		probe.box_projection = true
		probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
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
	normal_scale: float = 1.1,
	triplanar: bool = true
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
	mat.uv1_world_triplanar = false
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


func _init_materials() -> void:
	# Concrete & viaduct deck (meter-proportional local triplanar prevents stretching)
	_materials["concrete_deck"] = _make_pbr_mat(
		"concrete", Color(0.80, 0.80, 0.78), Vector3(0.18, 0.18, 0.18), 0.04, 0.82, 1.05, true
	)
	_materials["concrete_pier"] = _make_pbr_mat(
		"concrete", Color(0.68, 0.69, 0.71), Vector3(0.22, 0.22, 0.22), 0.04, 0.86, 1.15, true
	)
	_materials["concrete_parapet"] = _make_pbr_mat(
		"concrete", Color(0.76, 0.77, 0.78), Vector3(0.25, 0.25, 0.25), 0.05, 0.80, 1.0, true
	)
	_materials["concrete_plinth"] = _make_pbr_mat(
		"concrete", Color(0.62, 0.63, 0.65), Vector3(0.45, 0.45, 0.45), 0.03, 0.88, 1.2, true
	)
	_materials["concrete_facade_light"] = _make_pbr_mat(
		"concrete", Color(0.78, 0.79, 0.77), Vector3(0.14, 0.14, 0.14), 0.03, 0.80, 1.05, true
	)
	# Natural sunlit asphalt/ballast (not charcoal)
	_materials["asphalt"] = _make_pbr_mat(
		"asphalt", Color(0.54, 0.55, 0.57), Vector3(0.14, 0.14, 0.14), 0.03, 0.78, 1.15, true
	)
	_materials["rail_steel"] = _make_pbr_mat(
		"metal", Color(0.58, 0.61, 0.65), Vector3(0.60, 0.60, 0.60), 0.88, 0.24, 1.0, true
	)
	_materials["sleeper"] = _make_pbr_mat(
		"concrete", Color(0.48, 0.46, 0.44), Vector3(0.50, 0.50, 0.50), 0.03, 0.88, 1.1, true
	)
	# Trains: balanced sunlit metallic steel contrast
	_materials["train_gunmetal"] = _make_pbr_mat(
		"metal", Color(0.46, 0.49, 0.54), Vector3(0.30, 0.30, 0.30), 0.78, 0.28, 1.0, true
	)
	_materials["train_roof"] = _make_pbr_mat(
		"metal", Color(0.55, 0.58, 0.62), Vector3(0.25, 0.25, 0.25), 0.68, 0.34, 1.05, true
	)
	# Industrial galvanized gantry steel (#5C646E)
	_materials["gantry_steel"] = _make_pbr_mat(
		"metal", Color(0.361, 0.392, 0.431), Vector3(0.45, 0.45, 0.45), 0.82, 0.34, 1.1, true
	)
	_materials["gantry_steel_dark"] = _make_pbr_mat(
		"metal", Color(0.24, 0.27, 0.31), Vector3(0.45, 0.45, 0.45), 0.80, 0.38, 1.05, true
	)

	# Architectural brick & concrete facade variants for skyscrapers
	_materials["brick_warm"] = _make_pbr_mat(
		"brick", Color(0.84, 0.62, 0.50), Vector3(0.18, 0.18, 0.18), 0.03, 0.84, 1.25, true
	)
	_materials["brick_dark"] = _make_pbr_mat(
		"brick", Color(0.58, 0.54, 0.52), Vector3(0.18, 0.18, 0.18), 0.04, 0.86, 1.20, true
	)
	_materials["brick_sand"] = _make_pbr_mat(
		"brick", Color(0.82, 0.75, 0.65), Vector3(0.18, 0.18, 0.18), 0.03, 0.82, 1.15, true
	)

	# Reflective dark curtain-wall glass (#1B2838) reflecting the bright daytime sky
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.106, 0.157, 0.220)
	glass.metallic = 0.65
	glass.roughness = 0.12
	glass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_materials["glass_dark"] = glass

	# Realistic painted/livery finishes for trains & markings
	_materials["blaugrana_blue"] = _make_solid_mat(Color(0.05, 0.30, 0.62), 0.48, 0.28)
	_materials["blaugrana_garnet"] = _make_solid_mat(Color(0.62, 0.06, 0.24), 0.48, 0.28)
	_materials["blaugrana_gold"] = _make_solid_mat(Color(0.90, 0.71, 0.12), 0.58, 0.26)
	_materials["road_stripe"] = _make_solid_mat(Color(0.88, 0.88, 0.85), 0.0, 0.78)
	_materials["hazard_yellow"] = _make_solid_mat(Color(0.86, 0.68, 0.14), 0.08, 0.56)
	_materials["wheel_rubber"] = _make_solid_mat(Color(0.13, 0.13, 0.14), 0.04, 0.86)
	_materials["insulator_ceramic"] = _make_solid_mat(Color(0.42, 0.32, 0.26), 0.06, 0.32)

	# Realistic urban signage housings & printed canvas/sheet metal faces
	_materials["billboard_back"] = _make_pbr_mat(
		"metal", Color(0.30, 0.33, 0.37), Vector3(0.40, 0.40, 0.40), 0.78, 0.40, 1.0, true
	)
	_materials["fixture_lamp_off"] = _make_solid_mat(Color(0.72, 0.75, 0.78), 0.45, 0.26)
	_materials["sign_face_railway"] = _make_sign_face_mat(Color(0.10, 0.19, 0.31), 0.0)
	_materials["sign_face_blaugrana_blue"] = _make_sign_face_mat(Color(0.06, 0.25, 0.50), 0.14)
	_materials["sign_face_blaugrana_garnet"] = _make_sign_face_mat(Color(0.48, 0.08, 0.20), 0.14)
	_materials["sign_face_dark_slate"] = _make_sign_face_mat(Color(0.14, 0.18, 0.24), 0.12)

	# Subtle daylight window glass & vehicle lights (controlled HDR for ACES 1.35 threshold)
	_materials["window_accent"] = _make_solid_mat(Color(0.32, 0.40, 0.50), 0.72, 0.16)
	_materials["headlight_hdr"] = _make_emissive_mat(Color(1.0, 0.96, 0.86), 2.1)
	_materials["taillight_hdr"] = _make_emissive_mat(Color(0.95, 0.14, 0.10), 1.9)
	_materials["dest_led_amber"] = _make_emissive_mat(Color(1.0, 0.78, 0.18), 1.45)

	# Metallic traffic car paints
	_materials["car_silver"] = _make_solid_mat(Color(0.74, 0.77, 0.81), 0.78, 0.24)
	_materials["car_red"] = _make_solid_mat(Color(0.76, 0.15, 0.16), 0.72, 0.26)
	_materials["car_blue"] = _make_solid_mat(Color(0.14, 0.36, 0.72), 0.74, 0.24)
	_materials["car_dark"] = _make_solid_mat(Color(0.20, 0.23, 0.27), 0.74, 0.26)
	_materials["car_taxi"] = _make_solid_mat(Color(0.90, 0.72, 0.14), 0.48, 0.30)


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
	_meshes["gantry_post_thin"] = _box(Vector3(0.18, 6.2, 0.18))
	_meshes["gantry_chord"] = _box(Vector3(DECK_WIDTH + 0.5, 0.18, 0.18))
	_meshes["gantry_plinth"] = _box(Vector3(0.84, 1.15, 1.05))
	_meshes["gantry_baseplate"] = _box(Vector3(0.62, 0.08, 0.86))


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

	# 5. Overhead galvanized steel truss gantry spaced every 120 m (SEGMENT_COUNT=9, idx 1/4/7)
	if idx % 3 == 1:
		var gantry := _build_railway_gantry(idx)
		gantry.position = Vector3(0.0, 0.0, -6.0)
		seg.add_child(gantry)

	# 6. Flanking architectural skyscrapers (brick/concrete PBR + reflective glass + anchored billboards)
	_populate_skyline(seg, idx)

	return seg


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
	mi.position = mid
	var up_dir: Vector3 = dir / length
	var ref: Vector3 = Vector3.FORWARD if absf(up_dir.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var right_dir: Vector3 = up_dir.cross(ref).normalized()
	var fwd_dir: Vector3 = right_dir.cross(up_dir).normalized()
	mi.basis = Basis(right_dir, up_dir, fwd_dir)
	parent.add_child(mi)


func _build_railway_gantry(idx: int) -> Node3D:
	var g := Node3D.new()
	g.name = "RailwayGantry_%d" % idx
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
		# Concrete pedestal anchored into the viaduct deck
		_add_mesh(g, _meshes["gantry_plinth"], _materials["concrete_plinth"], Vector3(px, 0.55, 0.0))
		_add_mesh(g, _meshes["gantry_baseplate"], steel_dark, Vector3(px, 1.16, 0.0))

		# Front & rear steel column legs
		for zs in [-1.0, 1.0]:
			var pz: float = zs * leg_z_half
			_add_mesh(g, _meshes["gantry_post_thin"], steel, Vector3(px, 4.25, pz))

		# Horizontal rungs & X-bracing diagonals along column height
		var levels: Array[float] = [1.45, 2.75, 4.05, 5.35, 6.20, 7.15]
		for i in range(levels.size()):
			var y_lvl: float = levels[i]
			_add_strut(g, Vector3(px, y_lvl, -leg_z_half), Vector3(px, y_lvl, leg_z_half), 0.10, steel_dark)
			if i < levels.size() - 1:
				var y_next: float = levels[i + 1]
				_add_strut(g, Vector3(px, y_lvl, -leg_z_half), Vector3(px, y_next, leg_z_half), 0.075, steel)
				_add_strut(g, Vector3(px, y_lvl, leg_z_half), Vector3(px, y_next, -leg_z_half), 0.075, steel)

	# Four main horizontal truss chords (double upper & lower beams)
	for cy in [chord_y_bot, chord_y_top]:
		for zs in [-1.0, 1.0]:
			_add_mesh(g, _meshes["gantry_chord"], steel, Vector3(0.0, cy, zs * truss_z_half))

	# Warren truss vertical posts, diagonal web braces, & top/bottom lateral cross-ties
	var bay_count: int = 8
	var span_w: float = DECK_WIDTH + 0.24
	var x_start: float = -span_w * 0.5
	var bay_w: float = span_w / float(bay_count)
	for b in range(bay_count + 1):
		var bx: float = x_start + float(b) * bay_w
		for zs in [-1.0, 1.0]:
			var bz: float = zs * truss_z_half
			_add_strut(g, Vector3(bx, chord_y_bot, bz), Vector3(bx, chord_y_top, bz), 0.09, steel)
		for cy in [chord_y_bot, chord_y_top]:
			_add_strut(g, Vector3(bx, cy, -truss_z_half), Vector3(bx, cy, truss_z_half), 0.09, steel_dark)
		if b < bay_count:
			var bx_next: float = bx + bay_w
			var y_a: float = chord_y_bot if (b % 2 == 0) else chord_y_top
			var y_b: float = chord_y_top if (b % 2 == 0) else chord_y_bot
			for zs in [-1.0, 1.0]:
				var bz: float = zs * truss_z_half
				_add_strut(g, Vector3(bx, y_a, bz), Vector3(bx_next, y_b, bz), 0.08, steel)
			# Plan-view diagonal bracing across top chord
			_add_strut(g, Vector3(bx, chord_y_top, -truss_z_half), Vector3(bx_next, chord_y_top, truss_z_half), 0.065, steel_dark)

	# Realistic catenary dropper brackets & ceramic insulators over each of the 3 rail lanes
	for lane in [-1, 0, 1]:
		var lx: float = float(lane) * LANE_WIDTH
		_add_strut(g, Vector3(lx, chord_y_bot, 0.0), Vector3(lx, chord_y_bot - 0.58, 0.0), 0.08, steel_dark)
		_add_mesh(g, _box(Vector3(0.20, 0.28, 0.20)), _materials["insulator_ceramic"], Vector3(lx, chord_y_bot - 0.42, 0.0))
		_add_mesh(g, _box(Vector3(0.32, 0.08, 0.08)), steel, Vector3(lx, chord_y_bot - 0.60, 0.0))

	# Clean, restrained railway signage physically suspended from the lower truss chord
	var sign_texts: Array[String] = [
		"VÍA 1-3 · CORREDOR NORTE",
		"LÍNEA K · EXPRESS URBANO",
		"ESTACIÓN CENTRAL · 400 m",
	]
	var sign_idx: int = (idx / 3) % sign_texts.size()
	var railway_sign := _create_railway_sign(
		sign_texts[sign_idx],
		Vector2(6.4, 1.05),
		_materials["sign_face_railway"],
		Color(0.94, 0.96, 0.98),
		52
	)
	railway_sign.position = Vector3(0.0, chord_y_bot - 0.42, truss_z_half + 0.26)
	g.add_child(railway_sign)

	# Physical steel hanger arms & rear gussets connecting sign cabinet to truss chord
	for hx in [-2.3, 2.3]:
		_add_strut(g, Vector3(hx, chord_y_top - 0.06, truss_z_half), Vector3(hx, chord_y_bot - 0.06, truss_z_half + 0.16), 0.08, steel_dark)
		_add_strut(g, Vector3(hx, chord_y_bot, truss_z_half), Vector3(hx, chord_y_bot - 0.36, truss_z_half + 0.16), 0.09, steel_dark)

	return g


func _populate_skyline(seg: Node3D, idx: int) -> void:
	var facade_mats: Array[Material] = [
		_materials["brick_warm"],
		_materials["concrete_facade_light"],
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
			var base_mat: Material = facade_mats[seed_val % facade_mats.size()]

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

			# Reflective sky-mirroring glass curtain-wall bays facing the avenue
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

			# Subtle reflective glazed window spandrel accent (daylight, no fake night glow)
			var accent_y: float = b_height * (0.62 if seed_val % 2 == 0 else 0.48)
			var accent_z: float = b_depth * (0.16 if seed_val % 2 == 0 else -0.18)
			_add_mesh(
				building,
				_box(Vector3(0.10, 1.45, b_depth * 0.25)),
				_materials["window_accent"],
				Vector3(inner_face_x - side * 0.06, accent_y, accent_z)
			)

			# Rooftop antenna mast
			_add_mesh(
				building,
				_box(Vector3(0.22, 6.5, 0.22)),
				_materials["gantry_steel"],
				Vector3(0.0, b_height + crown_h + 3.25, 0.0)
			)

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

	# Large urban brand boards mounted physically onto facade walls (+Z camera-facing corner or inner wall)
	if slot == 0 and side < 0.0 and (idx == 1 or idx == 4 or idx == 7):
		# "VISCA EL BARÇA" on left building front facade (+Z wall, facing approaching camera)
		var barca := _create_urban_billboard(
			"VISCA EL BARÇA",
			"BARCELONA · ESTADIO SUR",
			Vector2(10.6, 3.0),
			_materials["sign_face_blaugrana_garnet"],
			_materials["blaugrana_gold"],
			Color(0.99, 0.90, 0.42),
			86,
			false
		)
		barca.position = Vector3(-side * (b_width * 0.5 - 5.9), minf(20.5, b_height - 3.5), front_z + 0.72)
		building.add_child(barca)

	elif slot == 1 and side > 0.0 and (idx == 1 or idx == 4 or idx == 7):
		# "LOS KAKA'S" on right building front facade (+Z wall)
		var kakas := _create_urban_billboard(
			"LOS KAKA'S",
			"CIRCUITO METROPOLITANO",
			Vector2(9.8, 2.9),
			_materials["sign_face_blaugrana_blue"],
			_materials["blaugrana_garnet"],
			Color(0.97, 0.96, 0.90),
			96,
			false
		)
		kakas.position = Vector3(side * (-b_width * 0.5 + 5.5), minf(19.5, b_height - 3.5), front_z + 0.72)
		building.add_child(kakas)

	elif slot == 0 and side > 0.0 and (idx == 2 or idx == 5 or idx == 8):
		# "SURFERS KAKA'S EDITION" on a sturdy rooftop steel A-frame perched on an attached podium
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
			"SURFERS KAKA'S EDITION",
			"VÍA RÁPIDA · SECTOR 0%d" % ((idx % 3) + 1),
			Vector2(11.4, 2.8),
			_materials["sign_face_dark_slate"],
			_materials["blaugrana_gold"],
			Color(0.96, 0.97, 0.99),
			66,
			true
		)
		roof_board.position = Vector3(podium_x, podium_h + 2.98, front_z - 0.5)
		building.add_child(roof_board)

	elif slot == 1 and side < 0.0 and (idx == 0 or idx == 3 or idx == 6):
		# Side-wall mounted mural billboard flush against left inner facade facing across viaduct
		var side_board := _create_urban_billboard(
			"SURFERS KAKA'S",
			"EDICIÓN URBANA",
			Vector2(10.8, 2.7),
			_materials["sign_face_blaugrana_blue"],
			_materials["blaugrana_gold"],
			Color(0.96, 0.96, 0.94),
			80,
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
	label.text = text
	label.font_size = font_size
	label.outline_size = 6
	label.outline_modulate = Color(0.04, 0.06, 0.10, 0.85)
	label.modulate = text_color
	label.shaded = true
	label.double_sided = false
	label.pixel_size = 0.0085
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
	title.pixel_size = 0.009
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
		sub.pixel_size = 0.0085
		sub.position = Vector3(0.0, -0.56, 0.145)
		board.add_child(sub)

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
		_add_mesh(car, _box(Vector3(1.18, 0.18, 0.10)), _materials["dest_led_amber"], Vector3(0.0, 2.98, fz + 0.04))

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

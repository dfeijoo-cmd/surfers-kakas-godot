extends Node3D
class_name CollectiblesManager

## Los Kaka's Edition collectible system (Godot 4.8 Mobile Vulkan).
## Features 4 custom 3D PBR items scaled to ~1/4 of the 1.82 m runner (~0.42-0.46 m):
##   1. Pizza (+5 pts)
##   2. Hamburguesa (+5 pts)
##   3. Balón de Fútbol Barça (+10 pts)
##   4. Balón de Voley (+10 pts)
## Includes zero-allocation object pooling, breathable 35-55 m group spacing across
## free ground lanes / boarding ramps / train roofs, fluid 0.18 s chest-homing capture
## tween, pooled GPUParticles3D + 0.22 s shockwave ring VFX, HUD popups, Los Kaka's
## streak callouts, and short Android haptic feedback.

enum ItemType {
	PIZZA = 0,
	BURGER = 1,
	SOCCER_BARCA = 2,
	VOLLEYBALL = 3,
}

enum SlotState {
	INACTIVE = 0,
	ACTIVE = 1,
	COLLECTING = 2,
}

const LANE_WIDTH: float = 3.0
const TRAIN_HEIGHT: float = 3.25
const RAMP_LENGTH: float = 7.0

const POOL_SIZE: int = 32
const VFX_POOL_SIZE: int = 8
const FLOAT_LABEL_POOL_SIZE: int = 10

const ITEM_VISUAL_SCALE: float = 2.0
const GROUND_ITEM_Y: float = 1.18
const ROOF_ITEM_Y: float = TRAIN_HEIGHT + 1.18
const SPAWN_HORIZON_Z: float = -238.0
const RECYCLE_BEHIND_Z: float = 8.0

const CAPTURE_HALF_X: float = 1.24
const CAPTURE_HALF_Z: float = 1.32
const CAPTURE_Y_MIN_OFF: float = -0.35
const CAPTURE_Y_MAX_OFF: float = 2.25
const CAPTURE_TWEEN_DURATION: float = 0.18
const SHOCKWAVE_DURATION: float = 0.22

const CALLOUT_PHRASES: PackedStringArray = [
	"¡ME DA UNA PORFA!",
	"¡LA GORDA!",
]
const CALLOUT_INTERVALS: Array[int] = [8, 9, 10]
const GROUP_GAPS_M: Array[float] = [40.0, 46.0, 38.0, 50.0, 44.0, 52.0, 37.0]

@export var world_builder_path: NodePath = NodePath("../WorldBuilder")
@export var runner_path: NodePath = NodePath("../Runner")
@export var camera_path: NodePath = NodePath("../MainCamera")
@export var hud_layer_path: NodePath = NodePath("../HUD")
@export var game_ui_path: NodePath = NodePath("../HUD")

var _world_builder: WorldBuilder
var _runner: RunnerController
var _camera: Camera3D
var _hud_layer: CanvasLayer
var _game_ui: GameUI

var _items_container: Node3D
var _vfx_container: Node3D
var _hud_overlay: Control
var _callout_panel: PanelContainer
var _callout_label: Label
var _callout_tween: Tween

var _item_meshes: Dictionary = {}
var _halo_mesh: TorusMesh
var _halo_materials: Dictionary = {}
var _shockwave_mesh: TorusMesh
var _particle_materials: Dictionary = {}
var _particle_quad_mesh: QuadMesh

var _item_pool: Array[Dictionary] = []
var _vfx_pool: Array[Dictionary] = []
var _vfx_cursor: int = 0
var _float_labels: Array[Dictionary] = []
var _float_label_cursor: int = 0

var _elapsed_time: float = 0.0
var _next_spawn_z: float = -15.0
var _last_group_front_z: float = 25.0
var _group_counter: int = 0
var _streak_counter: int = 0
var _callout_interval_idx: int = 0
var _next_callout_at: int = 8
var _callout_phrase_idx: int = 0
var _total_collected: int = 0
var _is_playing: bool = false
var _is_paused: bool = false


func _ready() -> void:
	_world_builder = get_node_or_null(world_builder_path) as WorldBuilder
	_runner = get_node_or_null(runner_path) as RunnerController
	_camera = get_node_or_null(camera_path) as Camera3D
	_hud_layer = get_node_or_null(hud_layer_path) as CanvasLayer
	_game_ui = get_node_or_null(game_ui_path) as GameUI

	_items_container = Node3D.new()
	_items_container.name = "CollectiblePool"
	add_child(_items_container)

	_vfx_container = Node3D.new()
	_vfx_container.name = "CollectibleVFXPool"
	add_child(_vfx_container)

	_init_shared_assets()
	_init_item_pool()
	_init_vfx_pool()
	_init_hud_feedback()
	_spawn_initial_groups()


func set_playing(playing: bool) -> void:
	_is_playing = playing


func set_paused(paused: bool) -> void:
	_is_paused = paused
	var p_scale: float = 0.0 if paused else 1.0
	for entry in _vfx_pool:
		var gpu: GPUParticles3D = entry["particles"]
		if gpu != null:
			gpu.speed_scale = p_scale


func reset_for_new_run() -> void:
	_is_paused = false
	_is_playing = true
	_total_collected = 0
	_streak_counter = 0
	_callout_interval_idx = 0
	var reduction: int = _runner.get_streak_step_reduction() if _runner != null else 0
	_next_callout_at = maxi(4, CALLOUT_INTERVALS[0] - reduction)
	for slot in _item_pool:
		_deactivate_slot(slot)
	_spawn_initial_groups()
	set_paused(false)


## Adds bonus points (from Power-Ups like Grade 7.0 coins or smashed barriers),
## spawns a floating HUD score popup, and optionally displays a callout banner.
func add_bonus_points(amount: int, label_text: String = "") -> void:
	if amount > 0 and _runner != null:
		_runner.add_score(amount)
		var popup_pos: Vector3 = _runner.get_chest_world_position() + Vector3(0.0, 0.55, 0.0)
		_spawn_floating_score(popup_pos, amount, ItemType.SOCCER_BARCA)
	if label_text != "":
		if label_text.begins_with("+"):
			return
		if _game_ui != null:
			_game_ui.show_callout(label_text, Color("#4DD8FF") if label_text.contains("BARRERA") else Color("#F5C542"))
		else:
			_show_streak_callout(label_text)


func _process(delta: float) -> void:
	if _is_paused:
		return

	_elapsed_time += delta
	if not _is_playing:
		# Still gently spin/bob visible items ahead in Menu preview
		for slot in _item_pool:
			if int(slot["state"]) != SlotState.ACTIVE:
				continue
			var visual_pivot: Node3D = slot["visual_pivot"]
			var phase: float = float(slot["phase"])
			visual_pivot.position.y = sin(_elapsed_time * 3.2 + phase) * 0.08
			visual_pivot.rotation.y += float(slot["spin_speed"]) * delta
		return

	var scroll_speed: float = _world_builder.get_scroll_speed() if _world_builder != null else 18.0
	var dz: float = scroll_speed * delta

	_next_spawn_z += dz
	_last_group_front_z += dz

	var runner_pos: Vector3 = _runner.position if _runner != null else Vector3.ZERO
	var radius_mult: float = _runner.get_capture_radius_mult() if _runner != null else 1.0
	var cap_x: float = CAPTURE_HALF_X * radius_mult
	var cap_z: float = CAPTURE_HALF_Z * radius_mult

	for slot in _item_pool:
		var state: int = slot["state"]
		if state != SlotState.ACTIVE:
			continue

		var root: Node3D = slot["root"]
		var prev_z: float = root.position.z
		root.position.z += dz
		var cur_z: float = root.position.z

		if cur_z > RECYCLE_BEHIND_Z:
			_deactivate_slot(slot)
			continue

		# Smooth Y rotation + gentle sinusoidal hover + pulsing ground/base halo for high-speed readability
		var visual_pivot: Node3D = slot["visual_pivot"]
		var halo: MeshInstance3D = slot["halo"]
		var phase: float = slot["phase"]
		var bob_y: float = sin(_elapsed_time * 3.2 + phase) * 0.085
		visual_pivot.position.y = bob_y
		visual_pivot.rotation.y += float(slot["spin_speed"]) * delta
		var halo_pulse: float = (0.94 + 0.08 * sin(_elapsed_time * 4.6 + phase)) * ITEM_VISUAL_SCALE
		halo.scale = Vector3(halo_pulse, 1.0, halo_pulse)

		# Tunnel-proof swept capture check around the runner (respecting Kito #10's +35% magnet passive)
		if _runner != null:
			var dx: float = absf(root.position.x - runner_pos.x)
			if dx <= cap_x:
				var z_min: float = minf(prev_z, cur_z) - cap_z
				var z_max: float = maxf(prev_z, cur_z) + cap_z
				if runner_pos.z >= z_min and runner_pos.z <= z_max:
					var item_y: float = float(slot["base_y"]) + bob_y
					if item_y >= runner_pos.y + CAPTURE_Y_MIN_OFF and item_y <= runner_pos.y + CAPTURE_Y_MAX_OFF:
						_trigger_collect(slot)

	# Keep breathable spaced groups flowing ahead along the viaduct
	var safety_iters: int = 0
	while _next_spawn_z > SPAWN_HORIZON_Z and safety_iters < 4:
		_spawn_next_group(_next_spawn_z)
		var gap: float = GROUP_GAPS_M[_group_counter % GROUP_GAPS_M.size()]
		_next_spawn_z -= gap
		safety_iters += 1


func get_total_collected() -> int:
	return _total_collected


func _get_item_points(item_type: int) -> int:
	var base_pts: int = 10 if (item_type == ItemType.SOCCER_BARCA or item_type == ItemType.VOLLEYBALL) else 5
	if _runner == null:
		return base_pts
	var mult: float = 1.0
	match item_type:
		ItemType.PIZZA, ItemType.BURGER:
			mult = _runner.get_food_points_mult()
		ItemType.SOCCER_BARCA:
			mult = _runner.get_barca_ball_mult()
		ItemType.VOLLEYBALL:
			mult = _runner.get_voley_ball_mult()
	return int(roundf(float(base_pts) * mult))


func _get_item_accent_color(item_type: int) -> Color:
	match item_type:
		ItemType.PIZZA:
			return Color(1.0, 0.72, 0.16, 1.0)
		ItemType.BURGER:
			return Color(1.0, 0.64, 0.14, 1.0)
		ItemType.SOCCER_BARCA:
			return Color(0.98, 0.80, 0.18, 1.0)
		_:
			return Color(0.28, 0.80, 1.0, 1.0)


func _get_item_hud_color(item_type: int) -> Color:
	match item_type:
		ItemType.PIZZA, ItemType.BURGER:
			return Color(1.0, 0.86, 0.30, 1.0)
		ItemType.SOCCER_BARCA:
			return Color(1.0, 0.84, 0.22, 1.0)
		_:
			return Color(0.46, 0.90, 1.0, 1.0)


# ==============================================================================
# SHARED 3D PBR ASSETS (1/4 body scale ~0.42-0.46 m)
# ==============================================================================

func _init_shared_assets() -> void:
	_item_meshes[ItemType.PIZZA] = _build_pizza_mesh()
	_item_meshes[ItemType.BURGER] = _build_burger_mesh()
	_item_meshes[ItemType.SOCCER_BARCA] = _build_soccer_barca_mesh()
	_item_meshes[ItemType.VOLLEYBALL] = _build_volleyball_mesh()

	# Subtle glowing bottom halo ring (~0.48 m outer span) for high-speed silhouette legibility
	_halo_mesh = TorusMesh.new()
	_halo_mesh.inner_radius = 0.195
	_halo_mesh.outer_radius = 0.235
	_halo_mesh.rings = 16
	_halo_mesh.ring_segments = 6

	for t in [ItemType.PIZZA, ItemType.BURGER, ItemType.SOCCER_BARCA, ItemType.VOLLEYBALL]:
		var halo_mat := StandardMaterial3D.new()
		var col: Color = _get_item_accent_color(t)
		halo_mat.albedo_color = Color(col.r, col.g, col.b, 0.52)
		halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		halo_mat.no_depth_test = false
		_halo_materials[t] = halo_mat

	# Expanding capture shockwave ring mesh
	_shockwave_mesh = TorusMesh.new()
	_shockwave_mesh.inner_radius = 0.20
	_shockwave_mesh.outer_radius = 0.27
	_shockwave_mesh.rings = 20
	_shockwave_mesh.ring_segments = 6

	# Shared particle sparkle draw quad (billboard additive glowing diamond)
	_particle_quad_mesh = QuadMesh.new()
	_particle_quad_mesh.size = Vector2(0.14, 0.14)
	var quad_mat := StandardMaterial3D.new()
	quad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad_mat.vertex_color_use_as_albedo = true
	quad_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad_mat.albedo_texture = _make_sparkle_texture()
	_particle_quad_mesh.material = quad_mat

	# Pre-build thematic GPUParticles3D ParticleProcessMaterials (zero runtime allocs)
	_particle_materials[ItemType.PIZZA] = _make_burst_process_material(
		Color(1.0, 0.86, 0.26, 1.0),
		Color(1.0, 0.44, 0.08, 0.92),
		Color(0.95, 0.20, 0.06, 0.0)
	)
	_particle_materials[ItemType.BURGER] = _make_burst_process_material(
		Color(1.0, 0.82, 0.20, 1.0),
		Color(1.0, 0.48, 0.10, 0.92),
		Color(0.86, 0.26, 0.06, 0.0)
	)
	_particle_materials[ItemType.SOCCER_BARCA] = _make_burst_process_material(
		Color(1.0, 0.84, 0.16, 1.0),
		Color(0.02, 0.36, 0.86, 0.95),
		Color(0.78, 0.04, 0.30, 0.0)
	)
	_particle_materials[ItemType.VOLLEYBALL] = _make_burst_process_material(
		Color(0.32, 0.84, 1.0, 1.0),
		Color(1.0, 0.88, 0.20, 0.95),
		Color(1.0, 1.0, 1.0, 0.0)
	)


func _make_pbr_solid(col: Color, roughness: float, metallic: float = 0.04, clearcoat: float = 0.0, emission_strength: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = roughness
	mat.metallic = metallic
	if clearcoat > 0.0:
		mat.clearcoat_enabled = true
		mat.clearcoat = clearcoat
		mat.clearcoat_roughness = 0.22
	if emission_strength > 0.0:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = emission_strength
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


## 1. Pizza (+5 pts): ~0.44 m triangular 3D slice with golden crust, melted cheese & pepperoni discs.
func _build_pizza_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var tilt := Basis.from_euler(Vector3(deg_to_rad(26.0), 0.0, 0.0))

	var dough_mat := _make_pbr_solid(Color(0.80, 0.56, 0.27), 0.78, 0.02)
	var crust_mat := _make_pbr_solid(Color(0.73, 0.44, 0.16), 0.68, 0.02)
	var sauce_mat := _make_pbr_solid(Color(0.72, 0.14, 0.10), 0.44, 0.02)
	var cheese_mat := _make_pbr_solid(Color(0.97, 0.79, 0.24), 0.34, 0.04, 0.26, 0.12)
	var pep_mat := _make_pbr_solid(Color(0.68, 0.11, 0.10), 0.38, 0.04, 0.20)
	var herb_mat := _make_pbr_solid(Color(0.18, 0.52, 0.20), 0.72, 0.0)

	# Triangular base prism (dough, ~0.44 m visual span)
	var st_dough := SurfaceTool.new()
	st_dough.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_dough.set_material(dough_mat)
	_append_prism_triangle(
		st_dough,
		Vector3(0.0, -0.024, 0.242),
		Vector3(-0.205, -0.024, -0.198),
		Vector3(0.205, -0.024, -0.198),
		0.034,
		tilt
	)
	st_dough.generate_normals()
	st_dough.commit(mesh)

	# Tomato sauce layer
	var st_sauce := SurfaceTool.new()
	st_sauce.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_sauce.set_material(sauce_mat)
	_append_prism_triangle(
		st_sauce,
		Vector3(0.0, 0.009, 0.220),
		Vector3(-0.186, 0.009, -0.174),
		Vector3(0.186, 0.009, -0.174),
		0.015,
		tilt
	)
	st_sauce.generate_normals()
	st_sauce.commit(mesh)

	# Melted golden mozzarella cheese layer
	var st_cheese := SurfaceTool.new()
	st_cheese.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_cheese.set_material(cheese_mat)
	_append_prism_triangle(
		st_cheese,
		Vector3(0.0, 0.020, 0.208),
		Vector3(-0.172, 0.020, -0.160),
		Vector3(0.172, 0.020, -0.160),
		0.020,
		tilt
	)
	st_cheese.generate_normals()
	st_cheese.commit(mesh)

	# Rounded golden-brown crust along rear base edge (-Z)
	var crust_cyl := CylinderMesh.new()
	crust_cyl.top_radius = 0.040
	crust_cyl.bottom_radius = 0.040
	crust_cyl.height = 0.43
	crust_cyl.radial_segments = 12
	crust_cyl.rings = 1
	var st_crust := SurfaceTool.new()
	st_crust.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_crust.set_material(crust_mat)
	var crust_basis := tilt * Basis.from_euler(Vector3(0.0, 0.0, PI * 0.5))
	st_crust.append_from(crust_cyl, 0, Transform3D(crust_basis, tilt * Vector3(0.0, 0.015, -0.202)))
	st_crust.commit(mesh)

	# 4 Pepperoni discs sitting cleanly on the melted cheese
	var pep_cyl := CylinderMesh.new()
	pep_cyl.top_radius = 0.046
	pep_cyl.bottom_radius = 0.048
	pep_cyl.height = 0.018
	pep_cyl.radial_segments = 12
	pep_cyl.rings = 1
	var st_pep := SurfaceTool.new()
	st_pep.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_pep.set_material(pep_mat)
	var pep_offsets: Array[Vector3] = [
		Vector3(0.0, 0.044, 0.094),
		Vector3(-0.075, 0.044, -0.028),
		Vector3(0.075, 0.044, -0.035),
		Vector3(0.0, 0.044, -0.116),
	]
	for p_off in pep_offsets:
		st_pep.append_from(pep_cyl, 0, Transform3D(tilt, tilt * p_off))
	st_pep.commit(mesh)

	# Small basil accents for color contrast
	var herb_box := BoxMesh.new()
	herb_box.size = Vector3(0.040, 0.011, 0.024)
	var st_herb := SurfaceTool.new()
	st_herb.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_herb.set_material(herb_mat)
	for h_off in [Vector3(-0.028, 0.042, 0.016), Vector3(0.046, 0.042, -0.100)]:
		st_herb.append_from(herb_box, 0, Transform3D(tilt, tilt * h_off))
	st_herb.commit(mesh)

	return mesh


func _append_prism_triangle(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	height: float,
	rot: Basis
) -> void:
	var b0: Vector3 = rot * p0
	var b1: Vector3 = rot * p1
	var b2: Vector3 = rot * p2
	var t0: Vector3 = rot * (p0 + Vector3(0.0, height, 0.0))
	var t1: Vector3 = rot * (p1 + Vector3(0.0, height, 0.0))
	var t2: Vector3 = rot * (p2 + Vector3(0.0, height, 0.0))

	# Top face (+Y outward, clockwise looking down in Godot RHS = t0 -> t2 -> t1)
	_push_tri(st, t0, t1, t2)
	# Bottom face (-Y outward)
	_push_tri(st, b0, b2, b1)
	# 3 side quads
	_push_quad(st, b0, b1, t1, t0)
	_push_quad(st, b1, b2, t2, t1)
	_push_quad(st, b2, b0, t0, t2)


func _push_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


func _push_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)


## 2. Hamburguesa (+5 pts): ~0.42 m diameter x 0.30 m tall layered 3D burger with sesame bun,
## grilled beef patty, overhanging cheddar cheese, crisp lettuce & tomato.
func _build_burger_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var tilt := Basis.from_euler(Vector3(deg_to_rad(14.0), 0.0, 0.0))

	var bun_mat := _make_pbr_solid(Color(0.84, 0.54, 0.22), 0.58, 0.02, 0.16, 0.06)
	var patty_mat := _make_pbr_solid(Color(0.32, 0.16, 0.09), 0.80, 0.04)
	var cheese_mat := _make_pbr_solid(Color(0.98, 0.74, 0.10), 0.34, 0.04, 0.22, 0.14)
	var lettuce_mat := _make_pbr_solid(Color(0.28, 0.68, 0.20), 0.62, 0.02, 0.0, 0.06)
	var tomato_mat := _make_pbr_solid(Color(0.82, 0.17, 0.13), 0.36, 0.02, 0.22)
	var sesame_mat := _make_pbr_solid(Color(0.96, 0.90, 0.72), 0.55, 0.02)

	# Bottom bun + domed top bun (layered rounded profile)
	var st_bun := SurfaceTool.new()
	st_bun.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_bun.set_material(bun_mat)
	_append_cyl(st_bun, 0.195, 0.180, 0.058, 16, Vector3(0.0, -0.105, 0.0), tilt)
	_append_cyl(st_bun, 0.188, 0.205, 0.046, 16, Vector3(0.0, 0.088, 0.0), tilt)
	_append_cyl(st_bun, 0.145, 0.188, 0.038, 16, Vector3(0.0, 0.128, 0.0), tilt)
	_append_cyl(st_bun, 0.075, 0.145, 0.024, 16, Vector3(0.0, 0.156, 0.0), tilt)
	st_bun.commit(mesh)

	# Seared beef patty
	var st_patty := SurfaceTool.new()
	st_patty.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_patty.set_material(patty_mat)
	_append_cyl(st_patty, 0.210, 0.210, 0.064, 16, Vector3(0.0, -0.044, 0.0), tilt)
	st_patty.commit(mesh)

	# Overhanging melted cheddar cheese slice (rotated square so corners peek crisply)
	var cheese_box := BoxMesh.new()
	cheese_box.size = Vector3(0.34, 0.022, 0.34)
	var st_cheese := SurfaceTool.new()
	st_cheese.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_cheese.set_material(cheese_mat)
	var cheese_rot := tilt * Basis.from_euler(Vector3(0.0, deg_to_rad(25.0), 0.0))
	st_cheese.append_from(cheese_box, 0, Transform3D(cheese_rot, tilt * Vector3(0.0, -0.004, 0.0)))
	st_cheese.commit(mesh)

	# Crisp lettuce ruffle disc
	var st_lettuce := SurfaceTool.new()
	st_lettuce.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_lettuce.set_material(lettuce_mat)
	_append_cyl(st_lettuce, 0.220, 0.212, 0.028, 12, Vector3(0.0, 0.022, 0.0), tilt)
	st_lettuce.commit(mesh)

	# Tomato slice
	var st_tomato := SurfaceTool.new()
	st_tomato.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_tomato.set_material(tomato_mat)
	_append_cyl(st_tomato, 0.192, 0.192, 0.024, 14, Vector3(0.0, 0.048, 0.0), tilt)
	st_tomato.commit(mesh)

	# Sesame seeds on top crown
	var seed_box := BoxMesh.new()
	seed_box.size = Vector3(0.022, 0.010, 0.014)
	var st_sesame := SurfaceTool.new()
	st_sesame.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_sesame.set_material(sesame_mat)
	for i in range(6):
		var ang: float = float(i) * TAU / 6.0
		var sp := Vector3(cos(ang) * 0.095, 0.154, sin(ang) * 0.095)
		st_sesame.append_from(seed_box, 0, Transform3D(tilt * Basis.from_euler(Vector3(0.0, ang, 0.0)), tilt * sp))
	st_sesame.append_from(seed_box, 0, Transform3D(tilt, tilt * Vector3(0.0, 0.171, 0.0)))
	st_sesame.commit(mesh)

	return mesh


func _append_cyl(
	st: SurfaceTool,
	top_r: float,
	bot_r: float,
	height: float,
	segs: int,
	offset: Vector3,
	rot: Basis
) -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_r
	cyl.bottom_radius = bot_r
	cyl.height = height
	cyl.radial_segments = segs
	cyl.rings = 1
	st.append_from(cyl, 0, Transform3D(rot, rot * offset))


## 3. Balón de Fútbol Barça (+10 pts): 0.44 m sphere with Blaugrana (#004D98 / #A50044) & gold panels.
func _build_soccer_barca_mesh() -> Mesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	sphere.radial_segments = 22
	sphere.rings = 12

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _make_barca_soccer_texture()
	mat.roughness = 0.26
	mat.metallic = 0.10
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.45
	mat.clearcoat_roughness = 0.16
	mat.emission_enabled = true
	mat.emission = Color(0.28, 0.22, 0.08)
	mat.emission_energy_multiplier = 0.16
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	sphere.material = mat
	return sphere


func _make_barca_soccer_texture() -> ImageTexture:
	var w: int = 256
	var h: int = 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)

	var col_blue := Color(0.0, 0.301961, 0.596078, 1.0)    # #004D98
	var col_garnet := Color(0.647059, 0.0, 0.266667, 1.0)  # #A50044
	var col_gold := Color(0.95, 0.76, 0.12, 1.0)           # #F2C21F
	var col_seam := Color(0.06, 0.08, 0.12, 1.0)

	# 12 icosahedron-like vertices for authentic soccer pentagon hubs
	var phi: float = 1.618034
	var dirs: Array[Vector3] = [
		Vector3(0.0, 1.0, phi).normalized(),
		Vector3(0.0, -1.0, phi).normalized(),
		Vector3(0.0, 1.0, -phi).normalized(),
		Vector3(0.0, -1.0, -phi).normalized(),
		Vector3(1.0, phi, 0.0).normalized(),
		Vector3(-1.0, phi, 0.0).normalized(),
		Vector3(1.0, -phi, 0.0).normalized(),
		Vector3(-1.0, -phi, 0.0).normalized(),
		Vector3(phi, 0.0, 1.0).normalized(),
		Vector3(-phi, 0.0, 1.0).normalized(),
		Vector3(phi, 0.0, -1.0).normalized(),
		Vector3(-phi, 0.0, -1.0).normalized(),
	]

	for py in range(h):
		var v: float = (float(py) + 0.5) / float(h)
		var theta: float = v * PI
		var sin_t: float = sin(theta)
		var cos_t: float = cos(theta)
		for px in range(w):
			var u: float = (float(px) + 0.5) / float(w)
			var az: float = u * TAU
			var n := Vector3(sin_t * cos(az), cos_t, sin_t * sin(az))

			# 8 alternating Blaugrana meridian gores
			var gore_f: float = u * 8.0
			var gore_idx: int = int(floor(gore_f))
			var gore_frac: float = fract_f(gore_f)
			var c: Color = col_blue if (gore_idx % 2 == 0) else col_garnet

			# Crisp golden trim along gore seams & equatorial belt
			if gore_frac < 0.055 or gore_frac > 0.945:
				c = col_gold
			if absf(n.y) < 0.085:
				c = col_gold if absf(n.y) < 0.058 else col_seam

			# Golden-rimmed soccer pentagon patches at icosahedral nodes
			var best_dot: float = -1.0
			for d in dirs:
				var dp: float = n.dot(d)
				if dp > best_dot:
					best_dot = dp
			if best_dot > 0.935:
				c = col_gold
			elif best_dot > 0.910:
				c = col_seam

			img.set_pixel(px, py, c)

	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## 4. Balón de Voley (+10 pts): 0.44 m sphere with classic blue, yellow & white 18-panel layout.
func _build_volleyball_mesh() -> Mesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	sphere.radial_segments = 22
	sphere.rings = 12

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _make_volleyball_texture()
	mat.roughness = 0.30
	mat.metallic = 0.04
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.34
	mat.clearcoat_roughness = 0.20
	mat.emission_enabled = true
	mat.emission = Color(0.18, 0.22, 0.26)
	mat.emission_energy_multiplier = 0.14
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	sphere.material = mat
	return sphere


func _make_volleyball_texture() -> ImageTexture:
	var w: int = 256
	var h: int = 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)

	var col_blue := Color(0.05, 0.32, 0.72, 1.0)    # Classic volleyball blue
	var col_yellow := Color(0.98, 0.80, 0.06, 1.0)  # Vibrant gold-yellow
	var col_white := Color(0.95, 0.97, 0.99, 1.0)   # Crisp white
	var col_seam := Color(0.14, 0.18, 0.24, 1.0)

	# True 18-panel cube-projected volleyball geometry (6 faces x 3 parallel strips per face)
	for py in range(h):
		var v: float = (float(py) + 0.5) / float(h)
		var theta: float = v * PI
		var sin_t: float = sin(theta)
		var cos_t: float = cos(theta)
		for px in range(w):
			var u: float = (float(px) + 0.5) / float(w)
			var az: float = u * TAU
			var n := Vector3(sin_t * cos(az), cos_t, sin_t * sin(az))

			var ax: float = absf(n.x)
			var ay: float = absf(n.y)
			var az_abs: float = absf(n.z)

			var face_u: float
			var face_v: float
			var face_id: int
			if ax >= ay and ax >= az_abs:
				face_u = n.y / ax
				face_v = n.z / ax
				face_id = 0 if n.x > 0.0 else 1
			elif ay >= ax and ay >= az_abs:
				face_u = n.z / ay
				face_v = n.x / ay
				face_id = 2 if n.y > 0.0 else 3
			else:
				face_u = n.x / az_abs
				face_v = n.y / az_abs
				face_id = 4 if n.z > 0.0 else 5

			# Slight gentle panel wave for authentic curved volleyball silhouette
			var strip_coord: float = (face_u + 1.0) * 1.5
			var strip_idx: int = clampi(int(floor(strip_coord)), 0, 2)
			var strip_frac: float = fract_f(strip_coord)

			var color_idx: int = (strip_idx + face_id) % 3
			var c: Color
			if color_idx == 0:
				c = col_blue
			elif color_idx == 1:
				c = col_yellow
			else:
				c = col_white

			# Clean thin leather seam lines between panels and cube edges
			var on_cube_edge: bool = absf(face_u) > 0.945 or absf(face_v) > 0.945
			var on_strip_seam: bool = strip_frac < 0.045 or strip_frac > 0.955
			if on_cube_edge or on_strip_seam:
				c = col_seam

			img.set_pixel(px, py, c)

	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _make_sparkle_texture() -> ImageTexture:
	var s: int = 32
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var half: float = float(s - 1) * 0.5
	for y in range(s):
		for x in range(s):
			var dx: float = absf(float(x) - half) / half
			var dy: float = absf(float(y) - half) / half
			# Crisp 4-point star/diamond falloff
			var diamond: float = dx + dy
			var radial: float = sqrt(dx * dx + dy * dy)
			var star: float = clampf(1.0 - minf(diamond * 0.85, radial * 1.05), 0.0, 1.0)
			var a: float = pow(star, 1.8)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func _make_burst_process_material(col_start: Color, col_mid: Color, col_end: Color) -> ParticleProcessMaterial:
	var ppm := ParticleProcessMaterial.new()
	ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	ppm.emission_sphere_radius = 0.14
	ppm.direction = Vector3(0.0, 0.7, 0.0)
	ppm.spread = 180.0
	ppm.initial_velocity_min = 3.2
	ppm.initial_velocity_max = 6.4
	ppm.gravity = Vector3(0.0, -5.2, 0.0)
	ppm.damping_min = 2.4
	ppm.damping_max = 4.0
	ppm.scale_min = 0.8
	ppm.scale_max = 1.6

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([col_start, col_mid, col_end])
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	grad_tex.width = 64
	ppm.color_ramp = grad_tex
	return ppm


func fract_f(val: float) -> float:
	return val - floor(val)


# ==============================================================================
# OBJECT POOLS (ITEMS, GPUPARTICLES3D + SHOCKWAVE RINGS, HUD LABELS)
# ==============================================================================

func _init_item_pool() -> void:
	for i in range(POOL_SIZE):
		var root := Node3D.new()
		root.name = "CollectibleSlot_%d" % i
		root.visible = false

		var visual_pivot := Node3D.new()
		visual_pivot.name = "VisualPivot"
		root.add_child(visual_pivot)

		var mi := MeshInstance3D.new()
		mi.name = "ItemMesh"
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual_pivot.add_child(mi)

		var halo := MeshInstance3D.new()
		halo.name = "GlowHalo"
		halo.mesh = _halo_mesh
		halo.position = Vector3(0.0, -0.50, 0.0)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(halo)

		_items_container.add_child(root)
		_item_pool.append({
			"root": root,
			"visual_pivot": visual_pivot,
			"mesh_instance": mi,
			"halo": halo,
			"state": SlotState.INACTIVE,
			"item_type": ItemType.PIZZA,
			"base_y": GROUND_ITEM_Y,
			"phase": float(i) * 0.55,
			"spin_speed": 2.2,
			"tween": null,
			"scale_tween": null,
		})


func _init_vfx_pool() -> void:
	for i in range(VFX_POOL_SIZE):
		var rig := Node3D.new()
		rig.name = "BurstVFX_%d" % i

		var particles := GPUParticles3D.new()
		particles.name = "Sparkles"
		particles.one_shot = true
		particles.emitting = false
		particles.explosiveness = 0.92
		particles.amount = 18
		particles.lifetime = 0.36
		particles.local_coords = false
		particles.draw_pass_1 = _particle_quad_mesh
		particles.process_material = _particle_materials[ItemType.PIZZA]
		rig.add_child(particles)

		var ring := MeshInstance3D.new()
		ring.name = "ShockwaveRing"
		ring.mesh = _shockwave_mesh
		ring.visible = false
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.rotation_degrees = Vector3(68.0, 0.0, 0.0)
		var ring_mat := StandardMaterial3D.new()
		ring_mat.albedo_color = Color(1.0, 0.85, 0.25, 0.0)
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		ring.material_override = ring_mat
		rig.add_child(ring)

		_vfx_container.add_child(rig)
		_vfx_pool.append({
			"rig": rig,
			"particles": particles,
			"ring": ring,
			"ring_mat": ring_mat,
			"tween": null,
		})


func _init_hud_feedback() -> void:
	if _hud_layer == null:
		return

	_hud_overlay = Control.new()
	_hud_overlay.name = "CollectiblesFeedbackOverlay"
	_hud_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_hud_overlay)

	# Pooled floating "+5" / "+10" labels
	for i in range(FLOAT_LABEL_POOL_SIZE):
		var lbl := Label.new()
		lbl.name = "ScoreFloat_%d" % i
		lbl.visible = false
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.custom_minimum_size = Vector2(140.0, 56.0)
		lbl.pivot_offset = Vector2(70.0, 28.0)
		lbl.add_theme_font_size_override("font_size", 44)
		lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.07, 0.12, 0.95))
		lbl.add_theme_constant_override("outline_size", 8)
		_hud_overlay.add_child(lbl)
		_float_labels.append({
			"label": lbl,
			"tween": null,
		})

	# Los Kaka's streak callout banner ("¡ME DA UNA PORFA!" / "¡LA GORDA!")
	_callout_panel = PanelContainer.new()
	_callout_panel.name = "KakasCalloutBanner"
	_callout_panel.visible = false
	_callout_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.13, 0.28, 0.88)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.border_color = Color(0.98, 0.78, 0.12, 0.95)
	style.corner_radius_top_left = 18
	style.corner_radius_top_right = 18
	style.corner_radius_bottom_right = 18
	style.corner_radius_bottom_left = 18
	style.content_margin_left = 28.0
	style.content_margin_right = 28.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	_callout_panel.add_theme_stylebox_override("panel", style)

	_callout_label = Label.new()
	_callout_label.name = "CalloutText"
	_callout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout_label.add_theme_font_size_override("font_size", 40)
	_callout_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.30, 1.0))
	_callout_label.add_theme_color_override("font_outline_color", Color(0.45, 0.02, 0.16, 0.95))
	_callout_label.add_theme_constant_override("outline_size", 7)
	_callout_panel.add_child(_callout_label)

	_hud_overlay.add_child(_callout_panel)


# ==============================================================================
# STRATEGIC LOW-DENSITY GROUP SPAWNER (3-4 items every 35-55 m)
# ==============================================================================

func _spawn_initial_groups() -> void:
	# Group 0: clean 4-item opening line right ahead in free center lane
	_spawn_ground_line(0, -15.0, 4, ItemType.PIZZA, 3.5)
	_last_group_front_z = -15.0
	_group_counter = 1
	_next_spawn_z = -15.0 - GROUP_GAPS_M[0]

	while _next_spawn_z > SPAWN_HORIZON_Z:
		_spawn_next_group(_next_spawn_z)
		var gap: float = GROUP_GAPS_M[_group_counter % GROUP_GAPS_M.size()]
		_next_spawn_z -= gap


func _spawn_next_group(target_z: float) -> void:
	var item_type: int = _pick_group_item_type(_group_counter)
	var count: int = 3 if (_group_counter % 2 == 1) else 4

	# 1. Prefer an inviting ramp arc or rooftop line on a parked train near target_z
	if _world_builder != null:
		var train_entries: Array[Dictionary] = _world_builder.get_train_entries()
		for entry in train_entries:
			if float(entry["extra_speed"]) > 0.01:
				continue
			var node: Node3D = entry["node"]
			var body_len: float = float(entry["body_length"])
			var has_ramp: bool = bool(entry["has_ramp"])
			var front_z: float = node.position.z + body_len * 0.5
			var back_z: float = node.position.z - body_len * 0.5
			var lane_idx: int = clampi(int(roundf(node.position.x / LANE_WIDTH)), -1, 1)

			# Ramp arc: climbing smoothly up the boarding ramp onto the front roof edge
			if has_ramp:
				var ramp_mid_z: float = front_z + RAMP_LENGTH * 0.5
				if absf(ramp_mid_z - target_z) <= 13.0 and absf(ramp_mid_z - _last_group_front_z) >= 34.0:
					var bonus_type: int = ItemType.SOCCER_BARCA if (_group_counter % 4 < 2) else ItemType.VOLLEYBALL
					_spawn_ramp_arc(lane_idx, front_z, count, bonus_type)
					_last_group_front_z = front_z + RAMP_LENGTH
					_group_counter += 1
					return

			# Rooftop line on parked train
			if target_z <= front_z - 3.0 and target_z >= back_z + 12.0:
				var roof_type: int = ItemType.VOLLEYBALL if (_group_counter % 2 == 0) else ItemType.SOCCER_BARCA
				_spawn_roof_line(lane_idx, target_z, count, roof_type, 3.6)
				_last_group_front_z = target_z
				_group_counter += 1
				return

	# 2. Otherwise spawn a clean ground line on a free lane (no parked/oncoming train overlap)
	var preferred_lanes: Array[int] = [
		((_group_counter % 3) - 1),
		0,
		1,
		-1,
	]
	var chosen_lane: int = 0
	for candidate in preferred_lanes:
		if _is_ground_lane_clear(candidate, target_z, float(count) * 3.5 + 4.0):
			chosen_lane = candidate
			break

	_spawn_ground_line(chosen_lane, target_z, count, item_type, 3.5)
	_last_group_front_z = target_z
	_group_counter += 1


func _pick_group_item_type(group_idx: int) -> int:
	# Balanced showcase of all 4 Los Kaka's collectibles
	var cycle: Array[int] = [
		ItemType.PIZZA,
		ItemType.SOCCER_BARCA,
		ItemType.BURGER,
		ItemType.VOLLEYBALL,
	]
	return cycle[group_idx % cycle.size()]


func _is_ground_lane_clear(lane_idx: int, start_z: float, span_len: float) -> bool:
	if _world_builder == null:
		return true
	var lane_x: float = float(lane_idx) * LANE_WIDTH
	var z_front: float = start_z + 3.0
	var z_back: float = start_z - span_len
	for entry in _world_builder.get_train_entries():
		var node: Node3D = entry["node"]
		if absf(node.position.x - lane_x) > 1.4:
			continue
		var half_len: float = float(entry["body_length"]) * 0.5
		var t_front: float = node.position.z + half_len + (RAMP_LENGTH if bool(entry["has_ramp"]) else 1.5)
		var t_back: float = node.position.z - half_len - 1.5
		if z_back <= t_front and z_front >= t_back:
			return false
	return true


func _spawn_ground_line(lane_idx: int, start_z: float, count: int, item_type: int, spacing: float) -> void:
	var lx: float = float(lane_idx) * LANE_WIDTH
	for i in range(count):
		_activate_slot(item_type, Vector3(lx, GROUND_ITEM_Y, start_z - float(i) * spacing))


func _spawn_roof_line(lane_idx: int, start_z: float, count: int, item_type: int, spacing: float) -> void:
	var lx: float = float(lane_idx) * LANE_WIDTH
	for i in range(count):
		_activate_slot(item_type, Vector3(lx, ROOF_ITEM_Y, start_z - float(i) * spacing))


func _spawn_ramp_arc(lane_idx: int, train_front_z: float, count: int, item_type: int) -> void:
	var lx: float = float(lane_idx) * LANE_WIDTH
	var ramp_start_z: float = train_front_z + RAMP_LENGTH - 0.8
	var ramp_end_z: float = train_front_z - 2.6
	var denom: float = float(max(count - 1, 1))
	for i in range(count):
		var t: float = float(i) / denom
		var z_pos: float = lerpf(ramp_start_z, ramp_end_z, t)
		var ramp_progress: float = clampf((train_front_z + RAMP_LENGTH - z_pos) / RAMP_LENGTH, 0.0, 1.0)
		var arc_boost: float = sin(t * PI) * 0.45
		var y_pos: float = ramp_progress * TRAIN_HEIGHT + 1.22 + arc_boost
		_activate_slot(item_type, Vector3(lx, y_pos, z_pos))


func _activate_slot(item_type: int, pos: Vector3) -> void:
	var slot: Dictionary = _acquire_free_slot()
	if slot.is_empty():
		return

	var prev_tw: Tween = slot["tween"]
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()
		slot["tween"] = null
	var prev_scale_tw: Tween = slot["scale_tween"]
	if prev_scale_tw != null and prev_scale_tw.is_valid():
		prev_scale_tw.kill()
		slot["scale_tween"] = null

	var root: Node3D = slot["root"]
	var visual_pivot: Node3D = slot["visual_pivot"]
	var mi: MeshInstance3D = slot["mesh_instance"]
	var halo: MeshInstance3D = slot["halo"]

	slot["state"] = SlotState.ACTIVE
	slot["item_type"] = item_type
	slot["base_y"] = pos.y
	slot["spin_speed"] = 2.15 if (item_type == ItemType.PIZZA or item_type == ItemType.BURGER) else 2.45

	mi.mesh = _item_meshes[item_type]
	halo.material_override = _halo_materials[item_type]

	root.position = pos
	root.visible = true
	visual_pivot.position = Vector3.ZERO
	visual_pivot.rotation = Vector3(0.0, float(slot["phase"]), 0.0)
	# Double visual scale (~0.44 m -> ~0.88 m) for crisp mobile high-speed legibility
	visual_pivot.scale = Vector3.ONE * ITEM_VISUAL_SCALE
	halo.scale = Vector3(ITEM_VISUAL_SCALE, 1.0, ITEM_VISUAL_SCALE)
	halo.visible = true


func _acquire_free_slot() -> Dictionary:
	for slot in _item_pool:
		if int(slot["state"]) == SlotState.INACTIVE:
			return slot
	return {}


func _deactivate_slot(slot: Dictionary) -> void:
	var tw: Tween = slot["tween"]
	if tw != null and tw.is_valid():
		tw.kill()
	slot["tween"] = null
	var scale_tw: Tween = slot["scale_tween"]
	if scale_tw != null and scale_tw.is_valid():
		scale_tw.kill()
	slot["scale_tween"] = null
	slot["state"] = SlotState.INACTIVE
	var root: Node3D = slot["root"]
	root.visible = false


# ==============================================================================
# FLUID CAPTURE ANIMATION, GPUPARTICLES3D BURST, HUD POPUPS & HAPTICS
# ==============================================================================

func _trigger_collect(slot: Dictionary) -> void:
	slot["state"] = SlotState.COLLECTING
	var item_type: int = int(slot["item_type"])
	var points: int = _get_item_points(item_type)

	_total_collected += 1
	_streak_counter += 1

	if _runner != null:
		_runner.add_score(points)

	# Short crisp haptic tick on Android devices
	Input.vibrate_handheld(18)

	var root: Node3D = slot["root"]
	var visual_pivot: Node3D = slot["visual_pivot"]
	var halo: MeshInstance3D = slot["halo"]
	var start_pos: Vector3 = root.global_position
	var start_yaw: float = visual_pivot.rotation.y

	# 1. Pooled GPUParticles3D sparkle burst + 0.22 s expanding shockwave light ring
	_play_burst_vfx(start_pos, item_type)

	# 2. Floating "+5" / "+10" / "+15" HUD popup near projected runner/item position
	_spawn_floating_score(start_pos + Vector3(0.0, 0.48, 0.0), points, item_type)

	# 3. Every 8-10 items in streak (faster for Kito #10), trigger a punchy Los Kaka's callout banner
	if _streak_counter >= _next_callout_at:
		_streak_counter = 0
		_callout_interval_idx = (_callout_interval_idx + 1) % CALLOUT_INTERVALS.size()
		var reduction: int = _runner.get_streak_step_reduction() if _runner != null else 0
		_next_callout_at = maxi(4, CALLOUT_INTERVALS[_callout_interval_idx] - reduction)
		var phrase: String = CALLOUT_PHRASES[_callout_phrase_idx % CALLOUT_PHRASES.size()]
		_callout_phrase_idx += 1
		if _game_ui != null:
			_game_ui.show_callout(phrase, _get_item_accent_color(item_type))
		else:
			_show_streak_callout(phrase)

	# 4. Fluid 0.18 s chest-homing Tween with rapid Y spin & scale pop (2.0 -> 2.65 -> 0.0)
	var tw: Tween = create_tween()
	slot["tween"] = tw
	tw.set_parallel(true)

	tw.tween_method(
		func(progress: float) -> void:
			if not is_instance_valid(root):
				return
			var chest_pos: Vector3 = _runner.get_chest_world_position() if _runner != null else start_pos
			var eased: float = progress * progress
			var arc_y: float = sin(progress * PI) * 0.26
			root.global_position = start_pos.lerp(chest_pos, eased) + Vector3(0.0, arc_y, 0.0)
			visual_pivot.rotation.y = start_yaw + progress * TAU * 2.6,
		0.0,
		1.0,
		CAPTURE_TWEEN_DURATION
	)

	# Scale pop preserving 2x base scale: 2.0 -> 2.65 (0.06 s) -> 0.0 (0.12 s)
	var scale_tw: Tween = create_tween()
	slot["scale_tween"] = scale_tw
	scale_tw.tween_property(visual_pivot, "scale", Vector3.ONE * (ITEM_VISUAL_SCALE * 1.32), 0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	scale_tw.tween_property(visual_pivot, "scale", Vector3.ZERO, CAPTURE_TWEEN_DURATION - 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	tw.tween_property(halo, "scale", Vector3.ZERO, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	tw.chain().tween_callback(func() -> void:
		_deactivate_slot(slot)
	)


func _play_burst_vfx(world_pos: Vector3, item_type: int) -> void:
	var entry: Dictionary = _vfx_pool[_vfx_cursor]
	_vfx_cursor = (_vfx_cursor + 1) % _vfx_pool.size()

	var prev_tw: Tween = entry["tween"]
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()

	var rig: Node3D = entry["rig"]
	var particles: GPUParticles3D = entry["particles"]
	var ring: MeshInstance3D = entry["ring"]
	var ring_mat: StandardMaterial3D = entry["ring_mat"]

	rig.global_position = world_pos

	particles.process_material = _particle_materials[item_type]
	particles.restart()
	particles.emitting = true

	var col: Color = _get_item_accent_color(item_type)
	ring_mat.albedo_color = Color(col.r, col.g, col.b, 0.90)
	ring.scale = Vector3.ONE * 0.35
	ring.visible = true

	var tw: Tween = create_tween()
	entry["tween"] = tw
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 2.45, SHOCKWAVE_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring_mat, "albedo_color:a", 0.0, SHOCKWAVE_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func() -> void:
		ring.visible = false
	)


func _spawn_floating_score(world_pos: Vector3, points: int, item_type: int) -> void:
	if _hud_overlay == null:
		return

	var entry: Dictionary = _float_labels[_float_label_cursor]
	_float_label_cursor = (_float_label_cursor + 1) % _float_labels.size()

	var prev_tw: Tween = entry["tween"]
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()

	var lbl: Label = entry["label"]
	lbl.text = "+%d" % points
	lbl.add_theme_color_override("font_color", _get_item_hud_color(item_type))

	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if vp_size.x < 10.0 or vp_size.y < 10.0:
		vp_size = Vector2(1080.0, 2400.0)

	var screen_pos := Vector2(vp_size.x * 0.5, vp_size.y * 0.52)
	if _camera != null and not _camera.is_position_behind(world_pos):
		screen_pos = _camera.unproject_position(world_pos)
	screen_pos.x = clampf(screen_pos.x, 110.0, vp_size.x - 110.0)
	screen_pos.y = clampf(screen_pos.y, 260.0, vp_size.y - 260.0)

	lbl.position = screen_pos - lbl.pivot_offset
	lbl.scale = Vector2(0.70, 0.70)
	lbl.modulate = Color(1.0, 1.0, 1.0, 1.0)
	lbl.visible = true

	var tw: Tween = create_tween()
	entry["tween"] = tw
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 118.0, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "scale", Vector2(1.18, 1.18), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "scale", Vector2(0.95, 0.95), 0.48).set_delay(0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.34).set_delay(0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func() -> void:
		lbl.visible = false
	)


func _show_streak_callout(phrase: String) -> void:
	if _callout_panel == null or _callout_label == null:
		return

	if _callout_tween != null and _callout_tween.is_valid():
		_callout_tween.kill()

	_callout_label.text = phrase
	_callout_panel.reset_size()

	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if vp_size.x < 10.0 or vp_size.y < 10.0:
		vp_size = Vector2(1080.0, 2400.0)

	var panel_size: Vector2 = _callout_panel.get_combined_minimum_size()
	_callout_panel.size = panel_size
	_callout_panel.pivot_offset = panel_size * 0.5
	var base_y: float = vp_size.y * 0.22
	_callout_panel.position = Vector2((vp_size.x - panel_size.x) * 0.5, base_y)
	_callout_panel.scale = Vector2(0.40, 0.40)
	_callout_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_callout_panel.visible = true

	_callout_tween = create_tween()
	_callout_tween.tween_property(_callout_panel, "scale", Vector2(1.10, 1.10), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_callout_tween.tween_property(_callout_panel, "scale", Vector2(1.0, 1.0), 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_callout_tween.tween_interval(0.62)
	_callout_tween.tween_property(_callout_panel, "position:y", base_y - 36.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_callout_tween.parallel().tween_property(_callout_panel, "modulate:a", 0.0, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_callout_tween.tween_callback(func() -> void:
		_callout_panel.visible = false
	)

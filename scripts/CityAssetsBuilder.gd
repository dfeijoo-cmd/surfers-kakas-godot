extends RefCounted
class_name CityAssetsBuilder

## Modular 3D architectural buildings, detailed aerodynamic trains, and
## lightweight Mobile Vulkan semi-wet reflective pavement shader builder.
## Uses SurfaceTool mesh batching by shared material to keep draw calls low
## (60 FPS target on Android Vulkan Mobile Renderer).

static var _unit_box: BoxMesh
static var _unit_cyl: CylinderMesh
static var _wet_pavement_shader: Shader


static func _ensure_primitives() -> void:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
		_unit_box.size = Vector3.ONE
	if _unit_cyl == null:
		_unit_cyl = CylinderMesh.new()
		_unit_cyl.top_radius = 0.5
		_unit_cyl.bottom_radius = 0.5
		_unit_cyl.height = 1.0
		_unit_cyl.radial_segments = 12
		_unit_cyl.rings = 1


## Shared lightweight spatial shader for semi-damp asphalt & viaduct trackbed.
## Produces natural dry zones (roughness ~0.82) and reflective puddle patches
## (roughness ~0.08, clearcoat ~0.90) locked to mesh-local coordinates.
static func _get_wet_pavement_shader() -> Shader:
	if _wet_pavement_shader != null:
		return _wet_pavement_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 albedo_tint : source_color = vec4(0.54, 0.56, 0.58, 1.0);
uniform float uv_scale = 0.16;
uniform float normal_scale = 1.2;
uniform float dry_roughness = 0.82;
uniform float wet_roughness = 0.08;
uniform float wet_clearcoat = 0.90;
uniform float puddle_amount = 0.44;
uniform float puddle_scale = 0.11;
uniform float puddle_seed = 0.0;

varying vec3 v_local_pos;
varying vec3 v_local_norm;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_local_pos = VERTEX;
	v_local_norm = NORMAL;
}

void fragment() {
	// Meter-proportional local planar/triplanar UVs keep asphalt crisp with zero stretching
	vec3 an = abs(v_local_norm);
	vec2 p_uv;
	if (an.y >= an.x && an.y >= an.z) {
		p_uv = v_local_pos.xz * uv_scale;
	} else if (an.x >= an.z) {
		p_uv = v_local_pos.zy * uv_scale;
	} else {
		p_uv = v_local_pos.xy * uv_scale;
	}

	vec3 tex_col = texture(albedo_tex, p_uv).rgb * albedo_tint.rgb;
	float rough_tex_val = texture(rough_tex, p_uv).r;
	vec3 nor_tex_val = texture(normal_tex, p_uv).rgb;

	// Lightweight 2-octave procedural moisture/puddle mask on horizontal top surfaces
	vec2 np = v_local_pos.xz * vec2(puddle_scale * 1.15, puddle_scale * 0.72) + vec2(puddle_seed * 7.3, puddle_seed * 3.1);
	float n = vnoise(np) * 0.65 + vnoise(np * 2.35 + vec2(4.7, 9.2)) * 0.35;
	float thresh = 1.0 - clamp(puddle_amount, 0.05, 0.85);
	float top_mask = smoothstep(0.65, 0.92, v_local_norm.y);
	float damp = smoothstep(thresh - 0.14, thresh + 0.04, n) * top_mask;
	float puddle = smoothstep(thresh - 0.02, thresh + 0.10, n) * top_mask;

	// Wet concrete/asphalt darkens smoothly and becomes mirror-reflective in puddles
	vec3 final_col = mix(tex_col, tex_col * 0.58, damp * 0.65 + puddle * 0.35);
	float base_rough = clamp(mix(dry_roughness - 0.06, dry_roughness + 0.08, rough_tex_val), 0.68, 0.94);
	float damp_rough = mix(base_rough, 0.34, damp * 0.75);
	float final_rough = mix(damp_rough, wet_roughness, puddle);

	ALBEDO = final_col;
	ROUGHNESS = final_rough;
	METALLIC = mix(0.03, 0.16, puddle);
	SPECULAR = mix(0.48, 0.92, puddle);
	CLEARCOAT = wet_clearcoat * puddle + 0.25 * damp * (1.0 - puddle);
	CLEARCOAT_ROUGHNESS = mix(0.28, 0.04, puddle);
	NORMAL_MAP = nor_tex_val;
	NORMAL_MAP_DEPTH = mix(normal_scale, 0.06, puddle);
}
"""
	_wet_pavement_shader = sh
	return _wet_pavement_shader


static func create_wet_pavement_material(
	albedo_tex: Texture2D,
	normal_tex: Texture2D,
	rough_tex: Texture2D,
	tint: Color,
	uv_scale: float = 0.16,
	normal_scale: float = 1.2,
	puddle_amount: float = 0.44,
	puddle_scale: float = 0.11,
	puddle_seed: float = 0.0
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _get_wet_pavement_shader()
	if albedo_tex != null:
		mat.set_shader_parameter("albedo_tex", albedo_tex)
	if normal_tex != null:
		mat.set_shader_parameter("normal_tex", normal_tex)
	if rough_tex != null:
		mat.set_shader_parameter("rough_tex", rough_tex)
	mat.set_shader_parameter("albedo_tint", tint)
	mat.set_shader_parameter("uv_scale", uv_scale)
	mat.set_shader_parameter("normal_scale", normal_scale)
	mat.set_shader_parameter("dry_roughness", 0.82)
	mat.set_shader_parameter("wet_roughness", 0.08)
	mat.set_shader_parameter("wet_clearcoat", 0.90)
	mat.set_shader_parameter("puddle_amount", puddle_amount)
	mat.set_shader_parameter("puddle_scale", puddle_scale)
	mat.set_shader_parameter("puddle_seed", puddle_seed)
	return mat


## Highly reflective dark architectural curtain-wall / windshield glass (#0F1C2E).
static func create_reflective_glass_material() -> StandardMaterial3D:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.0588, 0.1098, 0.1804, 1.0)
	glass.metallic = 0.85
	glass.roughness = 0.06
	glass.clearcoat_enabled = true
	glass.clearcoat = 1.0
	glass.clearcoat_roughness = 0.05
	glass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return glass


## Smooth polished steel for rail heads (no diamond-plate texture) catching sunlight.
static func create_polished_rail_material() -> StandardMaterial3D:
	var rail := StandardMaterial3D.new()
	rail.albedo_color = Color(0.66, 0.70, 0.75, 1.0)
	rail.metallic = 0.92
	rail.roughness = 0.18
	rail.clearcoat_enabled = true
	rail.clearcoat = 0.6
	rail.clearcoat_roughness = 0.12
	rail.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return rail


## Lightweight geometry batcher: merges all primitives sharing a Material into
## one surface of a single ArrayMesh, slashing draw calls while preserving detail.
class MeshBatcher:
	var _tools: Dictionary = {}
	var _order: Array[Material] = []

	func _get_st(mat: Material) -> SurfaceTool:
		if not _tools.has(mat):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_material(mat)
			_tools[mat] = st
			_order.append(mat)
		return _tools[mat] as SurfaceTool

	func add_box(pos: Vector3, size: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
		if size.x <= 0.001 or size.y <= 0.001 or size.z <= 0.001:
			return
		var basis := Basis.IDENTITY
		if rot_deg != Vector3.ZERO:
			basis = Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
		basis = basis.scaled_local(size)
		var xform := Transform3D(basis, pos)
		_get_st(mat).append_from(CityAssetsBuilder._unit_box, 0, xform)

	func add_cylinder(pos: Vector3, radius: float, height: float, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
		if radius <= 0.001 or height <= 0.001:
			return
		var basis := Basis.IDENTITY
		if rot_deg != Vector3.ZERO:
			basis = Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
		basis = basis.scaled_local(Vector3(radius * 2.0, height, radius * 2.0))
		var xform := Transform3D(basis, pos)
		_get_st(mat).append_from(CityAssetsBuilder._unit_cyl, 0, xform)

	func add_strut(p0: Vector3, p1: Vector3, thickness: float, mat: Material) -> void:
		var dir: Vector3 = p1 - p0
		var length: float = dir.length()
		if length < 0.001:
			return
		var up_dir: Vector3 = dir / length
		var ref: Vector3 = Vector3.FORWARD if absf(up_dir.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
		var right_dir: Vector3 = up_dir.cross(ref).normalized()
		var fwd_dir: Vector3 = right_dir.cross(up_dir).normalized()
		var basis := Basis(right_dir * thickness, up_dir * length, fwd_dir * thickness)
		var xform := Transform3D(basis, (p0 + p1) * 0.5)
		_get_st(mat).append_from(CityAssetsBuilder._unit_box, 0, xform)

	func commit_to_mesh_instance(node_name: String) -> MeshInstance3D:
		var mesh := ArrayMesh.new()
		for mat in _order:
			var st: SurfaceTool = _tools[mat]
			st.commit(mesh)
		var mi := MeshInstance3D.new()
		mi.name = node_name
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		return mi


## Builds one of 3 detailed 3D architectural building archetypes.
## `side` = -1.0 (left of viaduct, inner face toward +X) or +1.0 (right, inner face toward -X).
static func build_building(
	archetype_idx: int,
	width: float,
	depth: float,
	height: float,
	side: float,
	seed_val: int,
	materials: Dictionary
) -> Node3D:
	_ensure_primitives()
	var root := Node3D.new()
	var batch := MeshBatcher.new()
	var in_dir: float = -side
	var arch: int = posmod(archetype_idx, 3)

	match arch:
		0:
			root.name = "ModernGlassTower_%d" % seed_val
			_build_modern_glass_tower(batch, width, depth, height, in_dir, seed_val, materials)
		1:
			root.name = "BrickLoftBuilding_%d" % seed_val
			_build_brick_loft_building(batch, width, depth, height, in_dir, seed_val, materials)
		_:
			root.name = "SteppedConcreteTower_%d" % seed_val
			_build_stepped_concrete_building(batch, width, depth, height, in_dir, seed_val, materials)

	var mi: MeshInstance3D = batch.commit_to_mesh_instance("BuildingMesh")
	root.add_child(mi)
	return root


## Archetype 1: Modern Glass & Concrete Tower.
## Projecting structural columns, wrap-around floor slabs, deeply recessed
## highly-reflective curtain wall (#0F1C2E), and rooftop technical HVAC + railings.
static func _build_modern_glass_tower(
	b: MeshBatcher,
	w: float,
	d: float,
	h: float,
	in_dir: float,
	seed_val: int,
	mats: Dictionary
) -> void:
	var conc_light: Material = mats["concrete_facade_light"]
	var conc_dark: Material = mats["concrete_pier"]
	var conc_trim: Material = mats["concrete_parapet"]
	var glass: Material = mats["glass_dark"]
	var mullion: Material = mats["aluminum_dark"]
	var steel: Material = mats["gantry_steel"]
	var steel_dark: Material = mats["gantry_steel_dark"]

	var half_w: float = w * 0.5
	var half_d: float = d * 0.5
	var lobby_h: float = 5.4
	var recess: float = 0.58

	# Solid sidewalk plinth + double-height recessed glazed lobby
	b.add_box(Vector3(in_dir * 0.35, 0.24, 0.35), Vector3(w + 0.9, 0.48, d + 0.9), conc_dark)
	b.add_box(Vector3(0.0, lobby_h * 0.5, 0.0), Vector3(w - 1.5, lobby_h, d - 1.5), glass)
	# Projecting lobby canopy along inner avenue face & front +Z face
	b.add_box(Vector3(in_dir * (half_w + 0.65), lobby_h - 0.15, 0.0), Vector3(1.5, 0.32, d - 0.6), steel_dark)
	b.add_box(Vector3(0.0, lobby_h - 0.15, half_d + 0.65), Vector3(w - 0.6, 0.32, 1.5), steel_dark)

	# Recessed reflective glass curtain-wall core (sunk 0.58 m behind outer structural frame)
	var tower_h: float = h - lobby_h
	var tower_y: float = lobby_h + tower_h * 0.5
	b.add_box(Vector3(0.0, tower_y, 0.0), Vector3(w - recess * 2.0, tower_h, d - recess * 2.0), glass)

	# Thick corner structural concrete piers (full height)
	var corner_w: float = 1.35
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			b.add_box(
				Vector3(sx * (half_w - corner_w * 0.5), h * 0.5, sz * (half_d - corner_w * 0.5)),
				Vector3(corner_w, h, corner_w),
				conc_light
			)

	# Projecting vertical structural columns along inner avenue face (facing viaduct)
	var z_bays: int = 4
	for i in range(1, z_bays):
		var z_pos: float = lerpf(-half_d + 1.2, half_d - 1.2, float(i) / float(z_bays))
		b.add_box(Vector3(in_dir * (half_w - 0.25), h * 0.5, z_pos), Vector3(0.78, h, 0.62), conc_light)

	# Secondary dark aluminum vertical mullions framing recessed curtain glass on inner face
	var inner_glass_x: float = in_dir * (half_w - recess + 0.05)
	for i in range(z_bays * 2):
		var z_m: float = lerpf(-half_d + 1.0, half_d - 1.0, (float(i) + 0.5) / float(z_bays * 2))
		b.add_box(Vector3(inner_glass_x, tower_y, z_m), Vector3(0.16, tower_h, 0.12), mullion)

	# Projecting structural columns & mullions on front +Z face (facing approaching camera)
	var x_bays: int = 3
	for i in range(1, x_bays):
		var x_pos: float = lerpf(-half_w + 1.2, half_w - 1.2, float(i) / float(x_bays))
		b.add_box(Vector3(x_pos, h * 0.5, half_d - 0.25), Vector3(0.62, h, 0.78), conc_light)
	var front_glass_z: float = half_d - recess + 0.05
	for i in range(x_bays * 2):
		var x_m: float = lerpf(-half_w + 1.0, half_w - 1.0, (float(i) + 0.5) / float(x_bays * 2))
		b.add_box(Vector3(x_m, tower_y, front_glass_z), Vector3(0.12, tower_h, 0.16), mullion)

	# Projecting horizontal floor slabs & spandrel bands per story
	var floor_h: float = 3.85
	var y_slab: float = lobby_h
	while y_slab <= h + 0.05:
		# Main projecting perimeter floor slab
		b.add_box(Vector3(0.0, y_slab, 0.0), Vector3(w + 0.28, 0.42, d + 0.28), conc_trim)
		# Dark recessed horizontal mullion transom bar mid-floor
		if y_slab + floor_h * 0.55 < h - 0.4:
			var ym: float = y_slab + floor_h * 0.55
			b.add_box(Vector3(inner_glass_x, ym, 0.0), Vector3(0.14, 0.12, d - 1.4), mullion)
			b.add_box(Vector3(0.0, ym, front_glass_z), Vector3(w - 1.4, 0.12, 0.14), mullion)
		y_slab += floor_h

	# Upper architectural crown parapet + metallic safety railing
	b.add_box(Vector3(0.0, h + 0.45, 0.0), Vector3(w + 0.42, 0.65, d + 0.42), conc_light)
	var rail_y: float = h + 1.25
	b.add_box(Vector3(in_dir * (half_w - 0.12), rail_y, 0.0), Vector3(0.08, 0.08, d - 0.4), steel)
	b.add_box(Vector3(0.0, rail_y, half_d - 0.12), Vector3(w - 0.4, 0.08, 0.08), steel)
	for i in range(5):
		var zp: float = lerpf(-half_d + 0.6, half_d - 0.6, float(i) / 4.0)
		b.add_box(Vector3(in_dir * (half_w - 0.12), h + 0.98, zp), Vector3(0.07, 0.62, 0.07), steel_dark)
		var xp: float = lerpf(-half_w + 0.6, half_w - 0.6, float(i) / 4.0)
		b.add_box(Vector3(xp, h + 0.98, half_d - 0.12), Vector3(0.07, 0.62, 0.07), steel_dark)

	# Rooftop mechanical penthouse + 3D HVAC chiller units + exhaust ducts + spire
	var pent_h: float = 3.2 + float(seed_val % 3) * 0.9
	b.add_box(Vector3(-in_dir * w * 0.12, h + 0.78 + pent_h * 0.5, -d * 0.14), Vector3(w * 0.52, pent_h, d * 0.46), conc_dark)
	# Twin HVAC cooling units with dark fan vents
	for k in range(2):
		var hz: float = lerpf(d * 0.12, d * 0.32, float(k))
		var hx: float = in_dir * w * 0.14
		b.add_box(Vector3(hx, h + 1.38, hz), Vector3(2.4, 1.25, 1.8), steel)
		b.add_cylinder(Vector3(hx - 0.45, h + 2.04, hz), 0.44, 0.18, steel_dark)
		b.add_cylinder(Vector3(hx + 0.45, h + 2.04, hz), 0.44, 0.18, steel_dark)
	# Communications antenna mast
	b.add_cylinder(Vector3(-in_dir * w * 0.15, h + 0.78 + pent_h + 3.4, -d * 0.15), 0.12, 6.8, steel)


## Archetype 2: Urban Brick & Steel Loft / Station Building.
## Commercial ground floor with recessed storefronts & steel canopy, upper recessed
## framed windows with concrete sills, projecting steel balconies, bold upper cornice,
## and rooftop water tower / chimneys.
static func _build_brick_loft_building(
	b: MeshBatcher,
	w: float,
	d: float,
	h: float,
	in_dir: float,
	seed_val: int,
	mats: Dictionary
) -> void:
	var brick_choices: Array[Material] = [mats["brick_warm"], mats["brick_dark"], mats["brick_sand"]]
	var brick: Material = brick_choices[seed_val % brick_choices.size()]
	var conc_trim: Material = mats["concrete_parapet"]
	var conc_dark: Material = mats["concrete_pier"]
	var glass: Material = mats["glass_dark"]
	var frame_dark: Material = mats["aluminum_dark"]
	var steel: Material = mats["gantry_steel"]
	var steel_dark: Material = mats["gantry_steel_dark"]

	var half_w: float = w * 0.5
	var half_d: float = d * 0.5
	var ground_h: float = 5.6
	var recess: float = 0.50

	# Sidewalk curb & ground commercial plinth
	b.add_box(Vector3(in_dir * 0.4, 0.25, 0.4), Vector3(w + 1.0, 0.50, d + 1.0), conc_dark)
	# Recessed ground-floor commercial display glass core
	b.add_box(Vector3(0.0, ground_h * 0.5, 0.0), Vector3(w - 1.35, ground_h - 0.3, d - 1.35), glass)
	# Heavy ground-floor masonry piers framing recessed shopfronts
	for i in range(4):
		var zp: float = lerpf(-half_d + 0.65, half_d - 0.65, float(i) / 3.0)
		b.add_box(Vector3(in_dir * (half_w - 0.42), ground_h * 0.5, zp), Vector3(0.95, ground_h, 1.15), conc_dark)
	for i in range(4):
		var xp: float = lerpf(-half_w + 0.65, half_w - 0.65, float(i) / 3.0)
		b.add_box(Vector3(xp, ground_h * 0.5, half_d - 0.42), Vector3(1.15, ground_h, 0.95), conc_dark)
	# Ground-floor projecting metallic awning/marquesina with diagonal steel tie-rods
	var awning_y: float = ground_h - 0.15
	b.add_box(Vector3(in_dir * (half_w + 0.85), awning_y, 0.0), Vector3(1.85, 0.24, d - 0.4), steel_dark)
	b.add_box(Vector3(0.0, awning_y, half_d + 0.85), Vector3(w - 0.4, 0.24, 1.85), steel_dark)
	for rz in [-half_d + 2.0, 0.0, half_d - 2.0]:
		b.add_strut(
			Vector3(in_dir * (half_w + 0.02), awning_y + 1.35, rz),
			Vector3(in_dir * (half_w + 1.55), awning_y + 0.08, rz),
			0.07,
			steel
		)
	for rx in [-half_w + 2.0, 0.0, half_w - 2.0]:
		b.add_strut(
			Vector3(rx, awning_y + 1.35, half_d + 0.02),
			Vector3(rx, awning_y + 0.08, half_d + 1.55),
			0.07,
			steel
		)
	# Concrete beltcourse dividing commercial ground floor from brick upper floors
	b.add_box(Vector3(0.0, ground_h + 0.22, 0.0), Vector3(w + 0.45, 0.46, d + 0.45), conc_trim)

	# Recessed upper glass core behind projecting brick facade piers & spandrels
	var upper_bot: float = ground_h + 0.45
	var upper_h: float = h - upper_bot
	b.add_box(
		Vector3(0.0, upper_bot + upper_h * 0.5, 0.0),
		Vector3(w - recess * 2.0, upper_h, d - recess * 2.0),
		glass
	)
	# Solid rear & outer masonry walls so building is completely enclosed
	b.add_box(Vector3(-in_dir * (half_w - 0.35), upper_bot + upper_h * 0.5, 0.0), Vector3(0.75, upper_h, d), brick)
	b.add_box(Vector3(0.0, upper_bot + upper_h * 0.5, -half_d + 0.35), Vector3(w, upper_h, 0.75), brick)

	# Projecting brick vertical piers on inner avenue face (creating deeply recessed window bays)
	var z_bays: int = 4
	var bay_z: float = (d - 1.6) / float(z_bays)
	for i in range(z_bays + 1):
		var zp: float = -half_d + 0.8 + float(i) * bay_z
		var pier_z_w: float = 1.45 if (i == 0 or i == z_bays) else 1.05
		b.add_box(Vector3(in_dir * (half_w - 0.30), upper_bot + upper_h * 0.5, zp), Vector3(0.66, upper_h, pier_z_w), brick)

	# Projecting brick vertical piers on front +Z face
	var x_bays: int = 3
	var bay_x: float = (w - 1.6) / float(x_bays)
	for i in range(x_bays + 1):
		var xp: float = -half_w + 0.8 + float(i) * bay_x
		var pier_x_w: float = 1.45 if (i == 0 or i == x_bays) else 1.05
		b.add_box(Vector3(xp, upper_bot + upper_h * 0.5, half_d - 0.30), Vector3(pier_x_w, upper_h, 0.66), brick)

	# Floor-by-floor brick spandrels, concrete window sills, dark steel window frames & metallic balconies
	var floor_h: float = 3.9
	var floor_idx: int = 0
	var y_fl: float = upper_bot
	while y_fl + 1.8 < h:
		var spandrel_h: float = 1.35
		var win_bot: float = y_fl + spandrel_h
		var win_h: float = minf(floor_h - spandrel_h, h - win_bot - 0.4)
		# Brick horizontal spandrel panels on inner & front facades
		b.add_box(Vector3(in_dir * (half_w - 0.28), y_fl + spandrel_h * 0.5, 0.0), Vector3(0.62, spandrel_h, d - 0.2), brick)
		b.add_box(Vector3(0.0, y_fl + spandrel_h * 0.5, half_d - 0.28), Vector3(w - 0.2, spandrel_h, 0.62), brick)

		if win_h > 0.8:
			# Projecting concrete sills & lintels + recessed dark loft window mullions on inner face
			var inner_gx: float = in_dir * (half_w - recess + 0.06)
			for i in range(z_bays):
				var zc: float = -half_d + 0.8 + (float(i) + 0.5) * bay_z
				var win_w: float = bay_z - 1.05
				b.add_box(Vector3(in_dir * (half_w + 0.08), win_bot + 0.06, zc), Vector3(0.32, 0.18, win_w + 0.24), conc_trim)
				b.add_box(Vector3(in_dir * (half_w + 0.04), win_bot + win_h - 0.06, zc), Vector3(0.24, 0.22, win_w + 0.20), conc_dark)
				# Loft steel mullion cross (+)
				b.add_box(Vector3(inner_gx, win_bot + win_h * 0.5, zc), Vector3(0.10, win_h, 0.09), frame_dark)
				b.add_box(Vector3(inner_gx, win_bot + win_h * 0.52, zc), Vector3(0.10, 0.09, win_w), frame_dark)
				# Projecting steel balconies with railings on alternating bays/floors
				if (floor_idx % 2 == 1) and ((i + seed_val) % 2 == 0):
					_add_steel_balcony_x(b, in_dir * half_w, win_bot - 0.12, zc, win_w + 0.4, in_dir, steel, steel_dark)

			# Front +Z facade sills, lintels, mullions & occasional balconies
			var front_gz: float = half_d - recess + 0.06
			for i in range(x_bays):
				var xc: float = -half_w + 0.8 + (float(i) + 0.5) * bay_x
				var win_w: float = bay_x - 1.05
				b.add_box(Vector3(xc, win_bot + 0.06, half_d + 0.08), Vector3(win_w + 0.24, 0.18, 0.32), conc_trim)
				b.add_box(Vector3(xc, win_bot + win_h - 0.06, half_d + 0.04), Vector3(win_w + 0.20, 0.22, 0.24), conc_dark)
				b.add_box(Vector3(xc, win_bot + win_h * 0.5, front_gz), Vector3(0.09, win_h, 0.10), frame_dark)
				b.add_box(Vector3(xc, win_bot + win_h * 0.52, front_gz), Vector3(win_w, 0.09, 0.10), frame_dark)
				if (floor_idx % 2 == 0) and (i == 1) and (floor_idx > 0):
					_add_steel_balcony_z(b, xc, win_bot - 0.12, half_d, win_w + 0.4, steel, steel_dark)

		y_fl += floor_h
		floor_idx += 1

	# Pronounced multi-stepped upper cornice & brick parapet crown
	b.add_box(Vector3(0.0, h - 0.25, 0.0), Vector3(w + 0.55, 0.45, d + 0.55), conc_trim)
	b.add_box(Vector3(0.0, h + 0.22, 0.0), Vector3(w + 1.15, 0.52, d + 1.15), conc_trim)
	b.add_box(Vector3(0.0, h + 0.78, 0.0), Vector3(w + 0.20, 0.65, d + 0.20), brick)
	b.add_box(Vector3(0.0, h + 1.15, 0.0), Vector3(w + 0.40, 0.16, d + 0.40), conc_dark)

	# Rooftop details: cylindrical water tank on steel legs, brick chimney, and antenna
	var tank_x: float = in_dir * (w * 0.18)
	var tank_z: float = d * 0.16
	var tank_base_y: float = h + 1.18
	for lx in [-0.85, 0.85]:
		for lz in [-0.85, 0.85]:
			b.add_strut(
				Vector3(tank_x + lx * 1.15, tank_base_y, tank_z + lz * 1.15),
				Vector3(tank_x + lx * 0.85, tank_base_y + 2.2, tank_z + lz * 0.85),
				0.14,
				steel_dark
			)
	b.add_cylinder(Vector3(tank_x, tank_base_y + 3.6, tank_z), 1.45, 2.7, mats["brick_sand"])
	b.add_cylinder(Vector3(tank_x, tank_base_y + 5.15, tank_z), 1.56, 0.42, steel_dark)
	# Twin brick/steel rooftop chimneys
	b.add_box(Vector3(-in_dir * w * 0.22, tank_base_y + 1.9, -d * 0.20), Vector3(1.5, 3.8, 1.5), brick)
	b.add_box(Vector3(-in_dir * w * 0.22, tank_base_y + 3.9, -d * 0.20), Vector3(1.75, 0.28, 1.75), conc_trim)
	b.add_cylinder(Vector3(-in_dir * w * 0.22, tank_base_y + 4.8, -d * 0.20), 0.34, 1.6, steel_dark)
	# Steel rooftop antenna
	b.add_cylinder(Vector3(0.0, tank_base_y + 3.2, -d * 0.12), 0.10, 6.4, steel)


static func _add_steel_balcony_x(
	b: MeshBatcher,
	wall_x: float,
	y_bot: float,
	zc: float,
	length_z: float,
	in_dir: float,
	steel: Material,
	steel_dark: Material
) -> void:
	var depth_x: float = 1.15
	var cx: float = wall_x + in_dir * (depth_x * 0.5)
	var outer_x: float = wall_x + in_dir * depth_x
	# Floor deck + bottom diagonal support brackets
	b.add_box(Vector3(cx, y_bot, zc), Vector3(depth_x, 0.14, length_z), steel_dark)
	for sz in [-length_z * 0.38, length_z * 0.38]:
		b.add_strut(
			Vector3(wall_x, y_bot - 0.65, zc + sz),
			Vector3(outer_x - in_dir * 0.12, y_bot - 0.04, zc + sz),
			0.08,
			steel_dark
		)
	# Top & mid railings + end returns + vertical balusters
	b.add_box(Vector3(outer_x, y_bot + 1.02, zc), Vector3(0.08, 0.08, length_z), steel)
	b.add_box(Vector3(outer_x, y_bot + 0.52, zc), Vector3(0.06, 0.06, length_z), steel_dark)
	for sz in [-length_z * 0.5 + 0.04, length_z * 0.5 - 0.04]:
		b.add_box(Vector3(cx, y_bot + 1.02, zc + sz), Vector3(depth_x, 0.08, 0.08), steel)
	for k in range(5):
		var bz: float = lerpf(zc - length_z * 0.46, zc + length_z * 0.46, float(k) / 4.0)
		b.add_box(Vector3(outer_x, y_bot + 0.54, bz), Vector3(0.06, 0.96, 0.06), steel_dark)


static func _add_steel_balcony_z(
	b: MeshBatcher,
	xc: float,
	y_bot: float,
	wall_z: float,
	length_x: float,
	steel: Material,
	steel_dark: Material
) -> void:
	var depth_z: float = 1.15
	var cz: float = wall_z + depth_z * 0.5
	var outer_z: float = wall_z + depth_z
	b.add_box(Vector3(xc, y_bot, cz), Vector3(length_x, 0.14, depth_z), steel_dark)
	for sx in [-length_x * 0.38, length_x * 0.38]:
		b.add_strut(
			Vector3(xc + sx, y_bot - 0.65, wall_z),
			Vector3(xc + sx, y_bot - 0.04, outer_z - 0.12),
			0.08,
			steel_dark
		)
	b.add_box(Vector3(xc, y_bot + 1.02, outer_z), Vector3(length_x, 0.08, 0.08), steel)
	b.add_box(Vector3(xc, y_bot + 0.52, outer_z), Vector3(length_x, 0.06, 0.06), steel_dark)
	for sx in [-length_x * 0.5 + 0.04, length_x * 0.5 - 0.04]:
		b.add_box(Vector3(xc + sx, y_bot + 1.02, cz), Vector3(0.08, 0.08, depth_z), steel)
	for k in range(5):
		var bx: float = lerpf(xc - length_x * 0.46, xc + length_x * 0.46, float(k) / 4.0)
		b.add_box(Vector3(bx, y_bot + 0.54, outer_z), Vector3(0.06, 0.96, 0.06), steel_dark)


## Archetype 3: Stepped Architectural Concrete Building.
## Multi-tier setback volumes, fluted vertical concrete piers, recessed ribbon windows
## with 3D brise-soleil louvers, and solid base with sidewalk curb (vereda/solera).
static func _build_stepped_concrete_building(
	b: MeshBatcher,
	w: float,
	d: float,
	h: float,
	in_dir: float,
	seed_val: int,
	mats: Dictionary
) -> void:
	var conc_main: Material = mats["concrete_facade_light"] if (seed_val % 2 == 0) else mats["concrete_parapet"]
	var conc_dark: Material = mats["concrete_pier"]
	var conc_plinth: Material = mats["concrete_plinth"]
	var glass: Material = mats["glass_dark"]
	var louver_mat: Material = mats["aluminum_dark"]
	var steel: Material = mats["gantry_steel"]

	var half_w: float = w * 0.5
	var half_d: float = d * 0.5

	# Solid architectural base with raised sidewalk apron & curb (vereda / solera)
	b.add_box(Vector3(in_dir * 0.65, 0.22, 0.65), Vector3(w + 1.6, 0.44, d + 1.6), conc_plinth)
	b.add_box(Vector3(in_dir * 0.35, 0.72, 0.35), Vector3(w + 0.7, 0.58, d + 0.7), conc_dark)
	# Recessed ground-level colonnade loggia
	var podium_base_h: float = 5.0
	b.add_box(Vector3(0.0, podium_base_h * 0.5 + 0.5, 0.0), Vector3(w - 2.2, podium_base_h - 0.5, d - 2.2), glass)
	for i in range(4):
		var zp: float = lerpf(-half_d + 0.9, half_d - 0.9, float(i) / 3.0)
		b.add_box(Vector3(in_dir * (half_w - 0.45), podium_base_h * 0.5 + 0.4, zp), Vector3(0.9, podium_base_h, 0.9), conc_dark)
	for i in range(4):
		var xp: float = lerpf(-half_w + 0.9, half_w - 0.9, float(i) / 3.0)
		b.add_box(Vector3(xp, podium_base_h * 0.5 + 0.4, half_d - 0.45), Vector3(0.9, podium_base_h, 0.9), conc_dark)

	# Three stepped setback tiers with fluted piers and 3D brise-soleil ribbon windows
	var t1_bot: float = podium_base_h
	var t1_top: float = maxf(t1_bot + 7.6, h * 0.46)
	var t2_top: float = maxf(t1_top + 7.6, h * 0.76)
	var t3_top: float = h

	var tiers: Array[Dictionary] = [
		{"y0": t1_bot, "y1": t1_top, "w": w, "d": d, "ox": 0.0, "oz": 0.0},
		{"y0": t1_top, "y1": t2_top, "w": w - 2.2, "d": d - 2.0, "ox": -in_dir * 1.1, "oz": -1.0},
		{"y0": t2_top, "y1": t3_top, "w": w - 4.2, "d": d - 3.8, "ox": -in_dir * 2.1, "oz": -1.9},
	]

	for tier in tiers:
		var y0: float = tier["y0"]
		var y1: float = tier["y1"]
		var th: float = y1 - y0
		if th < 2.5:
			continue
		var tw: float = tier["w"]
		var td: float = tier["d"]
		var ox: float = tier["ox"]
		var oz: float = tier["oz"]
		var thw: float = tw * 0.5
		var thd: float = td * 0.5

		# Recessed ribbon-window reflective glass core
		b.add_box(Vector3(ox, y0 + th * 0.5, oz), Vector3(tw - 1.15, th, td - 1.15), glass)

		# Fluted (triple-ribbed) concrete vertical piers along inner X & front +Z faces
		var z_cols: int = 4
		for i in range(z_cols):
			var zc: float = oz + lerpf(-thd + 0.85, thd - 0.85, float(i) / float(z_cols - 1))
			var px: float = ox + in_dir * (thw - 0.30)
			b.add_box(Vector3(px, y0 + th * 0.5, zc), Vector3(0.75, th, 0.88), conc_main)
			# Fluted vertical accent ribs projecting from each pier
			for rz in [-0.28, 0.0, 0.28]:
				b.add_box(Vector3(px + in_dir * 0.38, y0 + th * 0.5, zc + rz), Vector3(0.18, th, 0.14), conc_dark)

		var x_cols: int = 3
		for i in range(x_cols):
			var xc: float = ox + lerpf(-thw + 0.85, thw - 0.85, float(i) / float(x_cols - 1))
			var pz: float = oz + thd - 0.30
			b.add_box(Vector3(xc, y0 + th * 0.5, pz), Vector3(0.88, th, 0.75), conc_main)
			for rx in [-0.28, 0.0, 0.28]:
				b.add_box(Vector3(xc + rx, y0 + th * 0.5, pz + 0.38), Vector3(0.14, th, 0.18), conc_dark)

		# Horizontal cantilevered floor slabs + 3D brise-soleil louver blades across ribbon windows
		var floor_h: float = 3.8
		var y_cur: float = y0
		while y_cur < y1 - 0.5:
			var band_top: float = minf(y_cur + floor_h, y1)
			var band_h: float = band_top - y_cur
			# Deep cantilevered floor slab & terrace parapet lip
			b.add_box(Vector3(ox, y_cur + 0.28, oz), Vector3(tw + 0.45, 0.56, td + 0.45), conc_main)
			# 3D brise-soleil sunshade fins shading the recessed ribbon glass
			if band_h > 1.8:
				var fin_y: float = y_cur + 0.56 + (band_h - 0.56) * 0.5
				var fin_h: float = band_h - 0.62
				# Horizontal overhang eyebrow fin
				b.add_box(
					Vector3(ox + in_dir * (thw - 0.16), band_top - 0.45, oz),
					Vector3(0.55, 0.10, td - 1.2),
					louver_mat
				)
				b.add_box(
					Vector3(ox, band_top - 0.45, oz + thd - 0.16),
					Vector3(tw - 1.2, 0.10, 0.55),
					louver_mat
				)
				# Vertical 3D brise-soleil blades along inner avenue face
				var fin_count_z: int = 9
				for f in range(fin_count_z):
					var fz: float = oz + lerpf(-thd + 1.4, thd - 1.4, float(f) / float(fin_count_z - 1))
					b.add_box(
						Vector3(ox + in_dir * (thw - 0.28), fin_y, fz),
						Vector3(0.36, fin_h, 0.08),
						louver_mat
					)
				# Vertical 3D brise-soleil blades along front +Z face
				var fin_count_x: int = 7
				for f in range(fin_count_x):
					var fx: float = ox + lerpf(-thw + 1.4, thw - 1.4, float(f) / float(fin_count_x - 1))
					b.add_box(
						Vector3(fx, fin_y, oz + thd - 0.28),
						Vector3(0.08, fin_h, 0.36),
						louver_mat
					)
			y_cur += floor_h

		# Top roof slab & safety railing on each setback terrace
		b.add_box(Vector3(ox, y1 + 0.26, oz), Vector3(tw + 0.55, 0.52, td + 0.55), conc_main)
		b.add_box(Vector3(ox + in_dir * (thw + 0.08), y1 + 0.92, oz), Vector3(0.08, 0.08, td - 0.4), steel)
		b.add_box(Vector3(ox, y1 + 0.92, oz + thd + 0.08), Vector3(tw - 0.4, 0.08, 0.08), steel)

	# Crown mechanical screen + twin architectural spires
	var top_ox: float = -in_dir * 2.1
	var top_oz: float = -1.9
	b.add_box(Vector3(top_ox, h + 1.45, top_oz), Vector3((w - 4.2) * 0.62, 1.9, (d - 3.8) * 0.58), conc_dark)
	b.add_cylinder(Vector3(top_ox - 0.8, h + 4.8, top_oz), 0.11, 5.4, steel)
	b.add_cylinder(Vector3(top_ox + 0.8, h + 4.0, top_oz), 0.09, 3.8, steel)


## Builds a realistic 3D metropolitan train car with beveled aerodynamic cab,
## recessed reflective windshield & side doors/windows with aluminum frames,
## corrugated walkable roof (exact 3.25 m height) + 3D AC units, and bogies/wheels.
static func build_train_car(
	is_front: bool,
	is_rear: bool,
	has_front_ramp: bool,
	car_length: float,
	train_width: float,
	train_height: float,
	materials: Dictionary
) -> Node3D:
	_ensure_primitives()
	var car := Node3D.new()
	car.name = "TrainCar"
	var b := MeshBatcher.new()

	var body_steel: Material = materials["train_steel"]
	var roof_steel: Material = materials["train_roof"]
	var alu_frame: Material = materials["aluminum_trim"]
	var dark_steel: Material = materials["gantry_steel_dark"]
	var wheel_dark: Material = materials["wheel_rubber"]
	var glass: Material = materials["glass_dark"]
	var blue: Material = materials["blaugrana_blue"]
	var garnet: Material = materials["blaugrana_garnet"]
	var gold: Material = materials["blaugrana_gold"]
	var headlight: Material = materials["headlight_hdr"]
	var taillight: Material = materials["taillight_hdr"]
	var dest_led: Material = materials["dest_led_amber"]

	var half_w: float = train_width * 0.5
	var half_l: float = car_length * 0.5

	# 1. Undercarriage chassis, equipment boxes & twin detailed bogies with 8 real wheels
	b.add_box(Vector3(0.0, 0.44, 0.0), Vector3(train_width - 0.34, 0.30, car_length - 0.9), dark_steel)
	# Underfloor traction converter & battery bays
	b.add_box(Vector3(0.0, 0.34, 0.0), Vector3(1.88, 0.34, 4.4), dark_steel)
	b.add_cylinder(Vector3(-0.68, 0.32, 2.85), 0.16, 1.15, alu_frame, Vector3(90.0, 0.0, 0.0))
	b.add_cylinder(Vector3(0.68, 0.32, -2.85), 0.16, 1.15, alu_frame, Vector3(90.0, 0.0, 0.0))

	for bogie_z in [-4.8, 4.8]:
		# Bogie H-frame sidebeams & bolster
		b.add_box(Vector3(0.0, 0.38, bogie_z), Vector3(1.82, 0.24, 2.45), dark_steel)
		for sx in [-0.94, 0.94]:
			b.add_box(Vector3(sx, 0.38, bogie_z), Vector3(0.16, 0.26, 2.35), dark_steel)
		# Two axles with flanged cylindrical wheels sitting cleanly on the steel rails (x = +-0.72)
		for axle_off in [-0.88, 0.88]:
			var az: float = bogie_z + axle_off
			b.add_cylinder(Vector3(0.0, 0.39, az), 0.08, 1.62, dark_steel, Vector3(0.0, 0.0, 90.0))
			for wx in [-0.72, 0.72]:
				b.add_cylinder(Vector3(wx, 0.39, az), 0.34, 0.14, wheel_dark, Vector3(0.0, 0.0, 90.0))
				b.add_cylinder(Vector3(wx, 0.39, az), 0.18, 0.16, alu_frame, Vector3(0.0, 0.0, 90.0))

	# 2. Main fuselage built with genuinely RECESSED side windows & double-door bays
	var main_len: float = car_length - (0.35 if is_front else 0.0) - (0.25 if is_rear else 0.0)
	var main_z_off: float = (-0.175 if is_front else 0.0) + (0.125 if is_rear else 0.0)

	# Lower side skirt (slightly tucked inward) + lower beltline fuselage
	b.add_box(Vector3(0.0, 0.66, main_z_off), Vector3(train_width - 0.16, 0.26, main_len - 0.1), dark_steel)
	b.add_box(Vector3(0.0, 1.24, main_z_off), Vector3(train_width, 0.92, main_len), body_steel)

	# Upper cantrail/header fuselage (above windows, slightly beveled toward roof)
	b.add_box(Vector3(0.0, 2.86, main_z_off), Vector3(train_width - 0.04, 0.44, main_len), body_steel)
	b.add_box(Vector3(0.0, 3.12, main_z_off), Vector3(train_width - 0.20, 0.16, main_len - 0.08), body_steel)

	# Recessed inner glass/window-band core (0.11 m recessed inward on each side)
	b.add_box(Vector3(0.0, 2.18, main_z_off), Vector3(train_width - 0.22, 0.98, main_len - 0.2), glass)

	# Projecting body structural piers between recessed passenger windows & doors
	var door_zs: Array[float] = [-4.4, 0.0, 4.4]
	var pillar_zs: Array[float] = [-6.85, -5.35, -3.45, -1.75, -0.95, 0.95, 1.75, 3.45, 5.35, 6.85]
	for side in [-1.0, 1.0]:
		var wall_x: float = side * (half_w - 0.06)
		var recess_x: float = side * (half_w - 0.10)
		var trim_x: float = side * (half_w - 0.03)

		# Structural outer wall pillars
		for pz in pillar_zs:
			var pw: float = 0.68 if absf(pz) > 6.5 else 0.36
			b.add_box(Vector3(wall_x, 2.18, pz), Vector3(0.12, 0.98, pw), body_steel)

		# Brushed aluminum window frames & horizontal mullions around recessed passenger windows
		var win_spans: Array[Vector2] = [
			Vector2(-6.10, 1.12),
			Vector2(-2.60, 1.32),
			Vector2(2.60, 1.32),
			Vector2(6.10, 1.12),
		]
		for ws in win_spans:
			var wz: float = ws.x
			var wl: float = ws.y
			b.add_box(Vector3(trim_x, 2.65, wz), Vector3(0.06, 0.07, wl + 0.08), alu_frame)
			b.add_box(Vector3(trim_x, 1.72, wz), Vector3(0.06, 0.07, wl + 0.08), alu_frame)
			b.add_box(Vector3(trim_x, 2.18, wz - wl * 0.5), Vector3(0.06, 0.96, 0.07), alu_frame)
			b.add_box(Vector3(trim_x, 2.18, wz + wl * 0.5), Vector3(0.06, 0.96, 0.07), alu_frame)
			# Subtle vertical center mullion
			b.add_box(Vector3(recess_x, 2.18, wz), Vector3(0.05, 0.92, 0.05), dark_steel)

		# 3 recessed sliding double-door bays with aluminum frames & center gasket
		for dz in door_zs:
			# Door perimeter frame (top, left, right, lower threshold step)
			b.add_box(Vector3(trim_x, 2.68, dz), Vector3(0.07, 0.08, 1.54), alu_frame)
			b.add_box(Vector3(trim_x, 1.66, dz - 0.74), Vector3(0.07, 2.02, 0.07), alu_frame)
			b.add_box(Vector3(trim_x, 1.66, dz + 0.74), Vector3(0.07, 2.02, 0.07), alu_frame)
			b.add_box(Vector3(trim_x, 0.68, dz), Vector3(0.09, 0.09, 1.54), alu_frame)
			# Recessed metallic lower door panels + dark vertical center rubber gasket
			b.add_box(Vector3(recess_x, 1.22, dz), Vector3(0.06, 0.94, 1.40), alu_frame)
			b.add_box(Vector3(recess_x + side * 0.02, 1.68, dz), Vector3(0.05, 1.94, 0.06), dark_steel)

		# Modern sober Blaugrana + metallic gold livery bands along beltline
		var livery_x: float = side * (half_w + 0.018)
		b.add_box(Vector3(livery_x, 1.44, main_z_off), Vector3(0.03, 0.28, main_len - 0.12), blue)
		b.add_box(Vector3(livery_x, 1.12, main_z_off), Vector3(0.03, 0.26, main_len - 0.12), garnet)
		b.add_box(Vector3(livery_x + side * 0.006, 1.63, main_z_off), Vector3(0.035, 0.07, main_len - 0.08), gold)
		# Upper metallic cantrail accent pinstripe
		b.add_box(Vector3(side * (half_w - 0.01), 2.86, main_z_off), Vector3(0.03, 0.08, main_len - 0.15), gold)

	# 3. Walkable corrugated metallic roof deck at exact TRAIN_HEIGHT (3.25 m) + 3D AC units
	b.add_box(Vector3(0.0, train_height - 0.05, main_z_off), Vector3(train_width - 0.24, 0.10, main_len - 0.06), roof_steel)
	# Longitudinal roof corrugation ribs (flush at roof height for clean running)
	for rx in [-0.90, -0.54, -0.18, 0.18, 0.54, 0.90]:
		b.add_box(Vector3(rx, train_height + 0.015, main_z_off), Vector3(0.09, 0.035, main_len - 0.30), alu_frame)
	# Low-profile 3D rooftop air-conditioning pods with side louver frames & dark fan grilles
	for ac_z in [-3.6, 3.6]:
		b.add_box(Vector3(0.0, train_height + 0.065, ac_z), Vector3(1.56, 0.13, 2.65), roof_steel)
		b.add_box(Vector3(0.0, train_height + 0.065, ac_z), Vector3(1.62, 0.07, 2.25), dark_steel)
		for fz in [-0.62, 0.62]:
			b.add_cylinder(Vector3(0.0, train_height + 0.132, ac_z + fz), 0.42, 0.03, dark_steel)
		# Sloped front/rear aerodynamic AC fairings
		b.add_box(Vector3(0.0, train_height + 0.05, ac_z + 1.42), Vector3(1.48, 0.10, 0.28), alu_frame, Vector3(22.0, 0.0, 0.0))
		b.add_box(Vector3(0.0, train_height + 0.05, ac_z - 1.42), Vector3(1.48, 0.10, 0.28), alu_frame, Vector3(-22.0, 0.0, 0.0))

	# 4. Aerodynamic beveled front cab facing +Z (toward runner/camera)
	if is_front:
		var fz: float = half_l
		var nose_ext: float = 0.24 if has_front_ramp else 0.52

		# Beveled lower nose body + angled aerodynamic nose wedge
		b.add_box(Vector3(0.0, 1.24, fz - 0.12 + nose_ext * 0.45), Vector3(train_width - 0.12, 0.90, 0.34 + nose_ext), body_steel)
		b.add_box(Vector3(0.0, 1.56, fz + nose_ext * 0.56), Vector3(train_width - 0.26, 0.44, 0.42), body_steel, Vector3(-18.0, 0.0, 0.0))

		# Beveled side cheek fairings tapering forward into the nose
		for side in [-1.0, 1.0]:
			b.add_box(
				Vector3(side * (half_w - 0.12), 2.18, fz - 0.02 + nose_ext * 0.25),
				Vector3(0.22, 1.22, 0.46 + nose_ext * 0.4),
				body_steel,
				Vector3(-18.0, side * -12.0, 0.0)
			)

		# Deeply recessed sloped panoramic windshield (clearcoat = 1.0, roughness = 0.06)
		b.add_box(
			Vector3(0.0, 2.26, fz + nose_ext * 0.24),
			Vector3(train_width - 0.44, 1.12, 0.14),
			glass,
			Vector3(-18.0, 0.0, 0.0)
		)
		# Dark recessed windshield surround + aluminum outer windshield bezel + wiper bar
		b.add_box(
			Vector3(0.0, 2.26, fz + nose_ext * 0.12),
			Vector3(train_width - 0.30, 1.24, 0.16),
			dark_steel,
			Vector3(-18.0, 0.0, 0.0)
		)
		b.add_box(
			Vector3(0.0, 1.74, fz + nose_ext * 0.52),
			Vector3(train_width - 0.46, 0.07, 0.14),
			alu_frame
		)

		# Aerodynamic upper brow visor + recessed amber destination LED display
		b.add_box(Vector3(0.0, 2.94, fz - 0.05 + nose_ext * 0.15), Vector3(train_width - 0.22, 0.34, 0.48), body_steel, Vector3(-14.0, 0.0, 0.0))
		b.add_box(Vector3(0.0, 2.92, fz + 0.16 + nose_ext * 0.18), Vector3(1.26, 0.22, 0.10), dark_steel)
		b.add_box(Vector3(0.0, 2.92, fz + 0.20 + nose_ext * 0.18), Vector3(1.12, 0.15, 0.06), dest_led)

		# Front Blaugrana livery nose stripes
		b.add_box(Vector3(0.0, 1.48, fz + 0.10 + nose_ext * 0.72), Vector3(train_width - 0.32, 0.20, 0.12), blue, Vector3(-14.0, 0.0, 0.0))
		b.add_box(Vector3(0.0, 1.26, fz + 0.14 + nose_ext * 0.78), Vector3(train_width - 0.28, 0.18, 0.12), garnet, Vector3(-8.0, 0.0, 0.0))
		b.add_box(Vector3(0.0, 1.61, fz + 0.07 + nose_ext * 0.68), Vector3(train_width - 0.36, 0.06, 0.10), gold, Vector3(-14.0, 0.0, 0.0))

		# Twin LED headlights seated in dark metallic housings with aluminum trim
		for hx in [-0.74, 0.74]:
			var hz: float = fz + 0.14 + nose_ext * 0.80
			b.add_box(Vector3(hx, 1.04, hz), Vector3(0.48, 0.26, 0.16), dark_steel)
			b.add_box(Vector3(hx, 1.04, hz + 0.05), Vector3(0.38, 0.16, 0.10), headlight)
			b.add_box(Vector3(hx, 1.18, hz + 0.04), Vector3(0.42, 0.04, 0.08), alu_frame)

		# Heavy lower front bumper beam, rail cowcatcher skirt & mechanical coupler head
		b.add_box(Vector3(0.0, 0.72, fz + 0.16 + nose_ext * 0.85), Vector3(train_width + 0.02, 0.32, 0.28), dark_steel)
		b.add_box(Vector3(0.0, 0.44, fz + 0.06 + nose_ext * 0.68), Vector3(train_width - 0.24, 0.30, 0.34), dark_steel, Vector3(18.0, 0.0, 0.0))
		# Central mechanical coupler shaft & head
		b.add_box(Vector3(0.0, 0.64, fz + 0.34 + nose_ext * 0.90), Vector3(0.34, 0.22, 0.38), alu_frame)
		b.add_box(Vector3(0.0, 0.64, fz + 0.50 + nose_ext * 0.90), Vector3(0.44, 0.28, 0.16), dark_steel)

	# 5. Beveled rear cab facing -Z
	if is_rear:
		var rz: float = -half_l
		b.add_box(Vector3(0.0, 1.24, rz + 0.05), Vector3(train_width - 0.12, 0.92, 0.40), body_steel)
		b.add_box(Vector3(0.0, 2.26, rz - 0.06), Vector3(train_width - 0.44, 1.08, 0.14), glass, Vector3(14.0, 0.0, 0.0))
		b.add_box(Vector3(0.0, 2.26, rz + 0.02), Vector3(train_width - 0.30, 1.20, 0.16), dark_steel, Vector3(14.0, 0.0, 0.0))
		b.add_box(Vector3(0.0, 2.92, rz + 0.04), Vector3(train_width - 0.24, 0.34, 0.42), body_steel)
		b.add_box(Vector3(0.0, 0.72, rz - 0.16), Vector3(train_width, 0.32, 0.28), dark_steel)
		b.add_box(Vector3(0.0, 0.64, rz - 0.36), Vector3(0.36, 0.24, 0.30), dark_steel)
		for rx in [-0.74, 0.74]:
			b.add_box(Vector3(rx, 1.06, rz - 0.14), Vector3(0.46, 0.24, 0.14), dark_steel)
			b.add_box(Vector3(rx, 1.06, rz - 0.19), Vector3(0.36, 0.15, 0.08), taillight)

	var mi: MeshInstance3D = b.commit_to_mesh_instance("TrainCarMesh")
	car.add_child(mi)
	return car

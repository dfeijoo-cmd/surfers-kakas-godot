extends RefCounted
class_name CityAssetsBuilder

## Modular 3D architectural buildings, detailed aerodynamic trains, and
## lightweight Mobile Vulkan semi-wet reflective pavement shader builder.
## Uses SurfaceTool mesh batching by shared material to keep draw calls low
## (60 FPS target on Android Vulkan Mobile Renderer).

static var _unit_box: BoxMesh
static var _unit_cyl: CylinderMesh
static var _wet_pavement_shader: Shader
static var _brushed_metal_normal: ImageTexture
static var _brushed_metal_rough: ImageTexture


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


## Generates subtle horizontal brushed-metal normal & roughness textures once at startup
## for sleek railway metallic paint without heavy tread/diamond-plate bump artifacts.
static func _ensure_train_pbr_textures() -> void:
	if _brushed_metal_normal != null and _brushed_metal_rough != null:
		return
	var tex_size: int = 128
	var nor_img := Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	var rough_img := Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	for y in range(tex_size):
		# Fine horizontal brushed grain streaks + subtle sheet-metal lap banding
		var row_hash: float = fposmod(sin(float(y) * 12.9898 + 1.37) * 43758.5453, 1.0)
		var row_wave: float = sin(float(y) * 0.49087) * 0.5 + 0.5
		for x in range(tex_size):
			var micro: float = fposmod(sin(float(x) * 0.17 + float(y) * 7.13) * 19381.23, 1.0)
			var nx: float = clampf(0.5 + (micro - 0.5) * 0.05, 0.0, 1.0)
			var ny: float = clampf(0.5 + (row_hash - 0.5) * 0.16 + (row_wave - 0.5) * 0.06, 0.0, 1.0)
			nor_img.set_pixel(x, y, Color(nx, ny, 0.99, 1.0))
			var rv: float = clampf(0.84 + row_hash * 0.12 + (micro - 0.5) * 0.04, 0.72, 1.0)
			rough_img.set_pixel(x, y, Color(rv, rv, rv, 1.0))
	nor_img.generate_mipmaps()
	rough_img.generate_mipmaps()
	_brushed_metal_normal = ImageTexture.create_from_image(nor_img)
	_brushed_metal_rough = ImageTexture.create_from_image(rough_img)


## Shared lightweight spatial shader for mostly-dry asphalt & viaduct trackbed.
## Predominantly dry textured asphalt (roughness ~0.86) with dispersed ~20-25% damp
## patches (roughness ~0.26, clearcoat <= 0.40) locked to mesh-local coordinates.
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
uniform float dry_roughness = 0.86;
uniform float wet_roughness = 0.26;
uniform float wet_clearcoat = 0.36;
uniform float puddle_amount = 0.22;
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

	// Lightweight 2-octave procedural moisture mask calibrated for ~20-25% dispersed damp patches
	vec2 np = v_local_pos.xz * vec2(puddle_scale * 1.15, puddle_scale * 0.72) + vec2(puddle_seed * 7.3, puddle_seed * 3.1);
	float n = vnoise(np) * 0.65 + vnoise(np * 2.35 + vec2(4.7, 9.2)) * 0.35;
	float thresh = 0.75 - clamp(puddle_amount, 0.05, 0.85) * 0.55;
	float top_mask = smoothstep(0.65, 0.92, v_local_norm.y);
	float damp = smoothstep(thresh - 0.05, thresh + 0.03, n) * top_mask;
	float puddle = smoothstep(thresh, thresh + 0.08, n) * top_mask;

	// Mostly dry textured asphalt with restrained damp darkening & soft sheen (no mirror ice-rink look)
	vec3 final_col = mix(tex_col, tex_col * 0.74, damp * 0.45 + puddle * 0.55);
	float base_rough = clamp(mix(dry_roughness - 0.04, dry_roughness + 0.06, rough_tex_val), 0.78, 0.94);
	float damp_rough = mix(base_rough, 0.50, damp * 0.55);
	float final_rough = mix(damp_rough, wet_roughness, puddle);

	ALBEDO = final_col;
	ROUGHNESS = final_rough;
	METALLIC = mix(0.02, 0.06, puddle);
	SPECULAR = mix(0.42, 0.58, puddle);
	CLEARCOAT = clamp(wet_clearcoat * puddle + 0.10 * damp * (1.0 - puddle), 0.0, 0.40);
	CLEARCOAT_ROUGHNESS = mix(0.44, 0.22, puddle);
	NORMAL_MAP = nor_tex_val;
	NORMAL_MAP_DEPTH = mix(normal_scale, normal_scale * 0.45, puddle);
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
	puddle_amount: float = 0.22,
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
	mat.set_shader_parameter("dry_roughness", 0.86)
	mat.set_shader_parameter("wet_roughness", 0.26)
	mat.set_shader_parameter("wet_clearcoat", 0.36)
	mat.set_shader_parameter("puddle_amount", puddle_amount)
	mat.set_shader_parameter("puddle_scale", puddle_scale)
	mat.set_shader_parameter("puddle_seed", puddle_seed)
	return mat


## Highly reflective dark smoky architectural window glass (#0B1624, mirror clearcoat).
static func create_reflective_glass_material() -> StandardMaterial3D:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.043137, 0.086275, 0.141176, 1.0)
	glass.metallic = 0.90
	glass.roughness = 0.04
	glass.clearcoat_enabled = true
	glass.clearcoat = 1.0
	glass.clearcoat_roughness = 0.04
	glass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return glass


## Subtle warm interior glow behind reflective smoky glass (golden-hour life, zero neon).
static func create_warm_interior_glass_material() -> StandardMaterial3D:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.14, 0.125, 0.105, 1.0)
	glass.metallic = 0.72
	glass.roughness = 0.05
	glass.clearcoat_enabled = true
	glass.clearcoat = 1.0
	glass.clearcoat_roughness = 0.04
	glass.emission_enabled = true
	glass.emission = Color(0.95, 0.74, 0.44, 1.0)
	glass.emission_energy_multiplier = 0.28
	glass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return glass


## Subtle interior curtain/blinds tint behind reflective smoky architectural glass.
static func create_curtain_glass_material() -> StandardMaterial3D:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.11, 0.14, 0.18, 1.0)
	glass.metallic = 0.78
	glass.roughness = 0.06
	glass.clearcoat_enabled = true
	glass.clearcoat = 1.0
	glass.clearcoat_roughness = 0.05
	glass.emission_enabled = true
	glass.emission = Color(0.68, 0.62, 0.54, 1.0)
	glass.emission_energy_multiplier = 0.12
	glass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return glass


## Dark anodized aluminum / urban bronze window frame material (#1D2229).
static func create_anodized_frame_material(tint: Color = Color(0.113725, 0.133333, 0.160784, 1.0)) -> StandardMaterial3D:
	var frame := StandardMaterial3D.new()
	frame.albedo_color = tint
	frame.metallic = 0.78
	frame.roughness = 0.28
	frame.clearcoat_enabled = true
	frame.clearcoat = 0.28
	frame.clearcoat_roughness = 0.22
	frame.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return frame


## Deep mirror-dark train window & windshield glass (metallic 0.92, roughness 0.03, clearcoat 1.0).
static func create_train_glass_material() -> StandardMaterial3D:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.031, 0.062, 0.110, 1.0)
	glass.metallic = 0.92
	glass.roughness = 0.03
	glass.clearcoat_enabled = true
	glass.clearcoat = 1.0
	glass.clearcoat_roughness = 0.03
	glass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return glass


## Railway metallic clearcoat paint with subtle brushed-metal PBR normal & roughness detail.
static func create_train_metallic_paint_material(
	tint: Color,
	metallic: float = 0.58,
	roughness: float = 0.22,
	clearcoat: float = 0.88,
	clearcoat_roughness: float = 0.08,
	normal_scale: float = 0.35
) -> StandardMaterial3D:
	_ensure_train_pbr_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.metallic = metallic
	mat.roughness = roughness
	mat.clearcoat_enabled = true
	mat.clearcoat = clearcoat
	mat.clearcoat_roughness = clearcoat_roughness
	mat.normal_enabled = true
	mat.normal_texture = _brushed_metal_normal
	mat.normal_scale = normal_scale
	mat.roughness_texture = _brushed_metal_rough
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = false
	mat.uv1_scale = Vector3(0.45, 0.45, 0.45)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


## Dark oiled forged steel for train bogies, axles, couplers, and wheels.
static func create_oiled_steel_material(normal_tex: Texture2D = null, rough_tex: Texture2D = null) -> StandardMaterial3D:
	_ensure_train_pbr_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.11, 0.12, 0.14, 1.0)
	mat.metallic = 0.84
	mat.roughness = 0.30
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.42
	mat.clearcoat_roughness = 0.22
	mat.normal_enabled = true
	mat.normal_texture = normal_tex if normal_tex != null else _brushed_metal_normal
	mat.normal_scale = 0.42 if normal_tex != null else 0.55
	mat.roughness_texture = rough_tex if rough_tex != null else _brushed_metal_rough
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = false
	mat.uv1_scale = Vector3(0.55, 0.55, 0.55)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


## Realistic darkened steel for rail heads (#58616B, roughness 0.28, clearcoat 0.25)
## catching sunlight without blowing out into flat white lines.
static func create_polished_rail_material() -> StandardMaterial3D:
	var rail := StandardMaterial3D.new()
	rail.albedo_color = Color(0.345098, 0.380392, 0.419608, 1.0) # #58616B
	rail.metallic = 0.88
	rail.roughness = 0.28
	rail.clearcoat_enabled = true
	rail.clearcoat = 0.25
	rail.clearcoat_roughness = 0.22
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

	func commit_to_array_mesh() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for mat in _order:
			var st: SurfaceTool = _tools[mat]
			st.commit(mesh)
		return mesh

	func commit_to_mesh_instance(node_name: String) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.name = node_name
		mi.mesh = commit_to_array_mesh()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		return mi


## Builds and returns the shared ArrayMesh for one of 3 detailed 3D architectural archetypes.
static func build_building_mesh(
	archetype_idx: int,
	width: float,
	depth: float,
	height: float,
	side: float,
	seed_val: int,
	materials: Dictionary
) -> ArrayMesh:
	_ensure_primitives()
	var batch := MeshBatcher.new()
	var in_dir: float = -side
	var arch: int = posmod(archetype_idx, 3)

	match arch:
		0:
			_build_modern_glass_tower(batch, width, depth, height, in_dir, seed_val, materials)
		1:
			_build_brick_loft_building(batch, width, depth, height, in_dir, seed_val, materials)
		_:
			_build_stepped_concrete_building(batch, width, depth, height, in_dir, seed_val, materials)

	return batch.commit_to_array_mesh()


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
	var root := Node3D.new()
	var arch: int = posmod(archetype_idx, 3)
	match arch:
		0:
			root.name = "ModernGlassTower_%d" % seed_val
		1:
			root.name = "BrickLoftBuilding_%d" % seed_val
		_:
			root.name = "SteppedConcreteTower_%d" % seed_val

	var mi := MeshInstance3D.new()
	mi.name = "BuildingMesh"
	mi.mesh = build_building_mesh(archetype_idx, width, depth, height, side, seed_val, materials)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	return root


## Archetype 1: Modern Glass & Architectural Tower.
## Uses varied palettes (smoked blue-steel glass tower, charcoal concrete, warm weathered stone),
## dark anodized aluminum perimeter frames (#1D2229), simulated AO contact shadows at zócalo /
## canopies / floor slabs / window headers, and mirror smoky glass (#0B1624) with subtle warm interiors.
static func _build_modern_glass_tower(
	b: MeshBatcher,
	w: float,
	d: float,
	h: float,
	in_dir: float,
	seed_val: int,
	mats: Dictionary
) -> void:
	var palette_idx: int = posmod(seed_val, 3)
	var facade_main: Material
	var facade_trim: Material
	if palette_idx == 0:
		facade_main = mats["facade_steel_glass_tower"]
		facade_trim = mats["concrete_trim_charcoal"]
	elif palette_idx == 1:
		facade_main = mats["facade_charcoal_concrete"]
		facade_trim = mats["concrete_trim_charcoal"]
	else:
		facade_main = mats["facade_warm_stone"]
		facade_trim = mats["concrete_trim_warm"]

	var conc_dark: Material = mats["concrete_pier"]
	var ao_shadow: Material = mats["ao_contact_shadow"]
	var ao_plinth: Material = mats["ao_plinth_dark"]
	var glass: Material = mats["glass_dark"]
	var glass_warm: Material = mats["glass_warm_interior"]
	var glass_curtain: Material = mats["glass_curtain_tint"]
	var mullion: Material = mats["aluminum_dark"]
	var steel: Material = mats["gantry_steel"]
	var steel_dark: Material = mats["gantry_steel_dark"]

	var half_w: float = w * 0.5
	var half_d: float = d * 0.5
	var lobby_h: float = 5.4
	var recess: float = 0.62

	# Grounded weathered basalt zócalo + recessed AO contact-shadow collar at sidewalk base
	b.add_box(Vector3(in_dir * 0.35, 0.24, 0.35), Vector3(w + 0.9, 0.48, d + 0.9), ao_plinth)
	b.add_box(Vector3(in_dir * 0.12, 0.62, 0.12), Vector3(w + 0.16, 0.30, d + 0.16), ao_shadow)
	b.add_box(Vector3(0.0, lobby_h * 0.5, 0.0), Vector3(w - 1.5, lobby_h, d - 1.5), glass)
	# Subtle warm lobby glow strip inside ground floor behind reflective glass
	b.add_box(Vector3(in_dir * (half_w - 0.72), 2.5, 0.0), Vector3(0.04, 2.2, d - 3.6), glass_warm)
	b.add_box(Vector3(0.0, 2.5, half_d - 0.72), Vector3(w - 3.6, 2.2, 0.04), glass_warm)

	# Projecting lobby canopy + deep AO underside shadow strip
	b.add_box(Vector3(in_dir * (half_w + 0.65), lobby_h - 0.14, 0.0), Vector3(1.5, 0.30, d - 0.6), steel_dark)
	b.add_box(Vector3(in_dir * (half_w + 0.22), lobby_h - 0.37, 0.0), Vector3(0.62, 0.18, d - 0.7), ao_shadow)
	b.add_box(Vector3(0.0, lobby_h - 0.14, half_d + 0.65), Vector3(w - 0.6, 0.30, 1.5), steel_dark)
	b.add_box(Vector3(0.0, lobby_h - 0.37, half_d + 0.22), Vector3(w - 0.7, 0.18, 0.62), ao_shadow)

	# Recessed mirror-smoky glass curtain-wall core (sunk 0.62 m behind outer structural frame)
	var tower_h: float = h - lobby_h
	var tower_y: float = lobby_h + tower_h * 0.5
	b.add_box(Vector3(0.0, tower_y, 0.0), Vector3(w - recess * 2.0, tower_h, d - recess * 2.0), glass)

	# Thick corner structural piers (full height) + dark weathered base cuffs
	var corner_w: float = 1.35
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var cx: float = sx * (half_w - corner_w * 0.5)
			var cz: float = sz * (half_d - corner_w * 0.5)
			b.add_box(Vector3(cx, h * 0.5, cz), Vector3(corner_w, h, corner_w), facade_main)
			b.add_box(Vector3(cx, 1.05, cz), Vector3(corner_w + 0.06, 1.15, corner_w + 0.06), ao_plinth)

	# Projecting vertical structural columns along inner avenue face (facing viaduct)
	var z_bays: int = 4
	var z_span: float = (d - 2.4) / float(z_bays)
	for i in range(1, z_bays):
		var z_pos: float = -half_d + 1.2 + float(i) * z_span
		b.add_box(Vector3(in_dir * (half_w - 0.25), h * 0.5, z_pos), Vector3(0.78, h, 0.62), facade_main)
		# Dark vertical reveal shadow strip tucked beside column edge
		b.add_box(Vector3(in_dir * (half_w - 0.56), tower_y, z_pos), Vector3(0.14, tower_h, 0.72), ao_shadow)

	# Dark anodized aluminum (#1D2229) vertical mullions & window jambs on inner face
	var inner_glass_x: float = in_dir * (half_w - recess + 0.06)
	for i in range(z_bays * 2):
		var z_m: float = lerpf(-half_d + 1.0, half_d - 1.0, (float(i) + 0.5) / float(z_bays * 2))
		b.add_box(Vector3(inner_glass_x, tower_y, z_m), Vector3(0.16, tower_h, 0.11), mullion)

	# Projecting structural columns & mullions on front +Z face (facing approaching camera)
	var x_bays: int = 3
	var x_span: float = (w - 2.4) / float(x_bays)
	for i in range(1, x_bays):
		var x_pos: float = -half_w + 1.2 + float(i) * x_span
		b.add_box(Vector3(x_pos, h * 0.5, half_d - 0.25), Vector3(0.62, h, 0.78), facade_main)
		b.add_box(Vector3(x_pos, tower_y, half_d - 0.56), Vector3(0.72, tower_h, 0.14), ao_shadow)
	var front_glass_z: float = half_d - recess + 0.06
	for i in range(x_bays * 2):
		var x_m: float = lerpf(-half_w + 1.0, half_w - 1.0, (float(i) + 0.5) / float(x_bays * 2))
		b.add_box(Vector3(x_m, tower_y, front_glass_z), Vector3(0.11, tower_h, 0.16), mullion)

	# Projecting horizontal floor slabs, AO underside contact strips, dark aluminum window sills/headers & lived-in panes
	var floor_h: float = 3.85
	var floor_idx: int = 0
	var y_slab: float = lobby_h
	while y_slab <= h + 0.05:
		# Main projecting perimeter floor slab (grounded architectural trim, never flat white)
		b.add_box(Vector3(0.0, y_slab, 0.0), Vector3(w + 0.28, 0.40, d + 0.28), facade_trim)
		# Dark recessed AO soffit shadow directly beneath every projecting floor slab
		if y_slab > lobby_h + 0.5:
			b.add_box(Vector3(0.0, y_slab - 0.28, 0.0), Vector3(w - 0.08, 0.16, d - 0.08), ao_shadow)

		if y_slab + floor_h <= h + 0.25:
			var win_bot: float = y_slab + 0.26
			var win_top: float = minf(y_slab + floor_h - 0.26, h - 0.25)
			var win_h: float = win_top - win_bot
			if win_h > 0.9:
				# Continuous dark anodized aluminum (#1D2229) bottom/top window rails & mid transom
				var ym: float = win_bot + win_h * 0.56
				b.add_box(Vector3(inner_glass_x, win_bot + 0.06, 0.0), Vector3(0.18, 0.12, d - 1.4), mullion)
				b.add_box(Vector3(inner_glass_x, win_top - 0.06, 0.0), Vector3(0.18, 0.12, d - 1.4), mullion)
				b.add_box(Vector3(inner_glass_x, ym, 0.0), Vector3(0.14, 0.10, d - 1.4), mullion)
				b.add_box(Vector3(0.0, win_bot + 0.06, front_glass_z), Vector3(w - 1.4, 0.12, 0.18), mullion)
				b.add_box(Vector3(0.0, win_top - 0.06, front_glass_z), Vector3(w - 1.4, 0.12, 0.18), mullion)
				b.add_box(Vector3(0.0, ym, front_glass_z), Vector3(w - 1.4, 0.10, 0.14), mullion)

				# Sparse lived-in warm interior & curtain panes recessed right on the glass plane
				var inner_pane_x: float = in_dir * (half_w - recess + 0.025)
				for i in range(z_bays):
					var h_val: int = posmod(seed_val * 17 + floor_idx * 11 + i * 7, 11)
					if h_val == 0 or h_val == 3 or h_val == 7:
						var zc: float = -half_d + 1.2 + (float(i) + 0.5) * z_span
						var pane_mat: Material = glass_warm if (h_val == 0) else glass_curtain
						b.add_box(Vector3(inner_pane_x, win_bot + win_h * 0.5, zc), Vector3(0.04, win_h - 0.16, z_span - 0.78), pane_mat)
				var front_pane_z: float = half_d - recess + 0.025
				for i in range(x_bays):
					var h_val2: int = posmod(seed_val * 23 + floor_idx * 13 + i * 5, 11)
					if h_val2 == 1 or h_val2 == 5:
						var xc: float = -half_w + 1.2 + (float(i) + 0.5) * x_span
						var pane_mat2: Material = glass_warm if (h_val2 == 1) else glass_curtain
						b.add_box(Vector3(xc, win_bot + win_h * 0.5, front_pane_z), Vector3(x_span - 0.78, win_h - 0.16, 0.04), pane_mat2)

		y_slab += floor_h
		floor_idx += 1

	# Upper architectural crown parapet + underside AO crevice + metallic safety railing
	b.add_box(Vector3(0.0, h + 0.06, 0.0), Vector3(w + 0.08, 0.18, d + 0.08), ao_shadow)
	b.add_box(Vector3(0.0, h + 0.45, 0.0), Vector3(w + 0.42, 0.62, d + 0.42), facade_main)
	b.add_box(Vector3(0.0, h + 0.80, 0.0), Vector3(w + 0.48, 0.10, d + 0.48), mullion)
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
	for k in range(2):
		var hz: float = lerpf(d * 0.12, d * 0.32, float(k))
		var hx: float = in_dir * w * 0.14
		b.add_box(Vector3(hx, h + 1.38, hz), Vector3(2.4, 1.25, 1.8), steel)
		b.add_cylinder(Vector3(hx - 0.45, h + 2.04, hz), 0.44, 0.18, steel_dark)
		b.add_cylinder(Vector3(hx + 0.45, h + 2.04, hz), 0.44, 0.18, steel_dark)
	b.add_cylinder(Vector3(-in_dir * w * 0.15, h + 0.78 + pent_h + 3.4, -d * 0.15), 0.12, 6.8, steel)


## Archetype 2: Urban Brick & Steel Loft / Station Building.
## Uses 3 sober weathered brick/terracotta palettes, dark anodized aluminum/bronze window casings
## (zero white frames), deep AO contact shadows under cornices/balconies/lintels/base zócalo,
## and mirror-dark glass with sparse warm interiors.
static func _build_brick_loft_building(
	b: MeshBatcher,
	w: float,
	d: float,
	h: float,
	in_dir: float,
	seed_val: int,
	mats: Dictionary
) -> void:
	var brick_choices: Array[Material] = [
		mats["facade_aged_brick"],
		mats["facade_terracotta"],
		mats["facade_slate_brick"],
	]
	var brick: Material = brick_choices[posmod(seed_val, brick_choices.size())]
	var conc_trim: Material = mats["concrete_trim_warm"] if (posmod(seed_val, 3) != 2) else mats["concrete_trim_charcoal"]
	var conc_dark: Material = mats["concrete_pier"]
	var ao_shadow: Material = mats["ao_contact_shadow"]
	var ao_plinth: Material = mats["ao_plinth_dark"]
	var glass: Material = mats["glass_dark"]
	var glass_warm: Material = mats["glass_warm_interior"]
	var glass_curtain: Material = mats["glass_curtain_tint"]
	var frame_dark: Material = mats["bronze_urban"] if (posmod(seed_val, 2) == 0) else mats["aluminum_dark"]
	var steel: Material = mats["gantry_steel"]
	var steel_dark: Material = mats["gantry_steel_dark"]

	var half_w: float = w * 0.5
	var half_d: float = d * 0.5
	var ground_h: float = 5.6
	var recess: float = 0.54

	# Grounded basalt sidewalk zócalo + recessed AO base shadow band
	b.add_box(Vector3(in_dir * 0.4, 0.25, 0.4), Vector3(w + 1.0, 0.50, d + 1.0), ao_plinth)
	b.add_box(Vector3(in_dir * 0.15, 0.64, 0.15), Vector3(w + 0.18, 0.28, d + 0.18), ao_shadow)

	# Recessed ground-floor commercial display glass core + subtle warm shopfront interior
	b.add_box(Vector3(0.0, ground_h * 0.5, 0.0), Vector3(w - 1.35, ground_h - 0.3, d - 1.35), glass)
	b.add_box(Vector3(in_dir * (half_w - 0.65), 2.4, 0.0), Vector3(0.04, 2.4, d - 3.2), glass_warm)
	b.add_box(Vector3(0.0, 2.4, half_d - 0.65), Vector3(w - 3.2, 2.4, 0.04), glass_warm)

	# Heavy ground-floor dark masonry piers framing recessed shopfronts
	for i in range(4):
		var zp: float = lerpf(-half_d + 0.65, half_d - 0.65, float(i) / 3.0)
		b.add_box(Vector3(in_dir * (half_w - 0.42), ground_h * 0.5, zp), Vector3(0.95, ground_h, 1.15), conc_dark)
		b.add_box(Vector3(in_dir * (half_w - 0.42), 0.95, zp), Vector3(1.02, 1.0, 1.22), ao_plinth)
	for i in range(4):
		var xp: float = lerpf(-half_w + 0.65, half_w - 0.65, float(i) / 3.0)
		b.add_box(Vector3(xp, ground_h * 0.5, half_d - 0.42), Vector3(1.15, ground_h, 0.95), conc_dark)
		b.add_box(Vector3(xp, 0.95, half_d - 0.42), Vector3(1.22, 1.0, 1.02), ao_plinth)

	# Ground-floor projecting metallic awning/marquesina + AO underside shadow strip + steel tie-rods
	var awning_y: float = ground_h - 0.15
	b.add_box(Vector3(in_dir * (half_w + 0.85), awning_y, 0.0), Vector3(1.85, 0.24, d - 0.4), steel_dark)
	b.add_box(Vector3(in_dir * (half_w + 0.25), awning_y - 0.24, 0.0), Vector3(0.68, 0.22, d - 0.5), ao_shadow)
	b.add_box(Vector3(0.0, awning_y, half_d + 0.85), Vector3(w - 0.4, 0.24, 1.85), steel_dark)
	b.add_box(Vector3(0.0, awning_y - 0.24, half_d + 0.25), Vector3(w - 0.5, 0.22, 0.68), ao_shadow)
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

	# Weathered stone beltcourse + AO underside contact band dividing ground floor from brick upper floors
	b.add_box(Vector3(0.0, ground_h - 0.08, 0.0), Vector3(w + 0.16, 0.18, d + 0.16), ao_shadow)
	b.add_box(Vector3(0.0, ground_h + 0.22, 0.0), Vector3(w + 0.45, 0.44, d + 0.45), conc_trim)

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

	# Floor-by-floor brick spandrels, dark anodized window casings & sills, AO reveals, lived-in panes & balconies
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
			var inner_gx: float = in_dir * (half_w - recess + 0.07)
			var inner_pane_x: float = in_dir * (half_w - recess + 0.025)
			for i in range(z_bays):
				var zc: float = -half_d + 0.8 + (float(i) + 0.5) * bay_z
				var win_w: float = bay_z - 1.05
				# Dark anodized urban bronze/aluminum projecting sill & dark masonry lintel (NO white frames)
				b.add_box(Vector3(in_dir * (half_w + 0.05), win_bot + 0.04, zc), Vector3(0.28, 0.14, win_w + 0.22), frame_dark)
				b.add_box(Vector3(in_dir * (half_w + 0.01), win_bot - 0.07, zc), Vector3(0.18, 0.10, win_w + 0.18), ao_shadow)
				b.add_box(Vector3(in_dir * (half_w + 0.03), win_bot + win_h - 0.04, zc), Vector3(0.22, 0.20, win_w + 0.20), conc_dark)
				# Deep window-head AO reveal shadow strip tucked under lintel
				b.add_box(Vector3(in_dir * (half_w - 0.26), win_bot + win_h - 0.18, zc), Vector3(0.46, 0.14, win_w + 0.04), ao_shadow)
				# Full 4-sided dark anodized aluminum/bronze recessed perimeter window frame + loft mullion cross
				b.add_box(Vector3(inner_gx, win_bot + 0.09, zc), Vector3(0.14, 0.10, win_w), frame_dark)
				b.add_box(Vector3(inner_gx, win_bot + win_h - 0.12, zc), Vector3(0.14, 0.10, win_w), frame_dark)
				b.add_box(Vector3(inner_gx, win_bot + win_h * 0.5, zc - win_w * 0.5 + 0.05), Vector3(0.14, win_h, 0.10), frame_dark)
				b.add_box(Vector3(inner_gx, win_bot + win_h * 0.5, zc + win_w * 0.5 - 0.05), Vector3(0.14, win_h, 0.10), frame_dark)
				b.add_box(Vector3(inner_gx, win_bot + win_h * 0.5, zc), Vector3(0.11, win_h, 0.08), frame_dark)
				b.add_box(Vector3(inner_gx, win_bot + win_h * 0.54, zc), Vector3(0.11, 0.08, win_w), frame_dark)

				# Sparse warm interior / curtain window panes
				var h_val: int = posmod(seed_val * 19 + floor_idx * 13 + i * 7, 10)
				if h_val == 0 or h_val == 4:
					var pane_mat: Material = glass_warm if (h_val == 0) else glass_curtain
					b.add_box(Vector3(inner_pane_x, win_bot + win_h * 0.5, zc), Vector3(0.04, win_h - 0.16, win_w - 0.14), pane_mat)

				# Projecting steel balconies with railings & underside AO contact shadow
				if (floor_idx % 2 == 1) and ((i + seed_val) % 2 == 0):
					_add_steel_balcony_x(b, in_dir * half_w, win_bot - 0.12, zc, win_w + 0.4, in_dir, steel, steel_dark, ao_shadow)

			# Front +Z facade dark anodized casings, AO lintel shadows, lived-in panes & balconies
			var front_gz: float = half_d - recess + 0.07
			var front_pane_z: float = half_d - recess + 0.025
			for i in range(x_bays):
				var xc: float = -half_w + 0.8 + (float(i) + 0.5) * bay_x
				var win_w: float = bay_x - 1.05
				b.add_box(Vector3(xc, win_bot + 0.04, half_d + 0.05), Vector3(win_w + 0.22, 0.14, 0.28), frame_dark)
				b.add_box(Vector3(xc, win_bot - 0.07, half_d + 0.01), Vector3(win_w + 0.18, 0.10, 0.18), ao_shadow)
				b.add_box(Vector3(xc, win_bot + win_h - 0.04, half_d + 0.03), Vector3(win_w + 0.20, 0.20, 0.22), conc_dark)
				b.add_box(Vector3(xc, win_bot + win_h - 0.18, half_d - 0.26), Vector3(win_w + 0.04, 0.14, 0.46), ao_shadow)
				b.add_box(Vector3(xc, win_bot + 0.09, front_gz), Vector3(win_w, 0.10, 0.14), frame_dark)
				b.add_box(Vector3(xc, win_bot + win_h - 0.12, front_gz), Vector3(win_w, 0.10, 0.14), frame_dark)
				b.add_box(Vector3(xc - win_w * 0.5 + 0.05, win_bot + win_h * 0.5, front_gz), Vector3(0.10, win_h, 0.14), frame_dark)
				b.add_box(Vector3(xc + win_w * 0.5 - 0.05, win_bot + win_h * 0.5, front_gz), Vector3(0.10, win_h, 0.14), frame_dark)
				b.add_box(Vector3(xc, win_bot + win_h * 0.5, front_gz), Vector3(0.08, win_h, 0.11), frame_dark)
				b.add_box(Vector3(xc, win_bot + win_h * 0.54, front_gz), Vector3(win_w, 0.08, 0.11), frame_dark)

				var h_val2: int = posmod(seed_val * 29 + floor_idx * 11 + i * 5, 10)
				if h_val2 == 2 or h_val2 == 6:
					var pane_mat2: Material = glass_warm if (h_val2 == 2) else glass_curtain
					b.add_box(Vector3(xc, win_bot + win_h * 0.5, front_pane_z), Vector3(win_w - 0.14, win_h - 0.16, 0.04), pane_mat2)

				if (floor_idx % 2 == 0) and (i == 1) and (floor_idx > 0):
					_add_steel_balcony_z(b, xc, win_bot - 0.12, half_d, win_w + 0.4, steel, steel_dark, ao_shadow)

		y_fl += floor_h
		floor_idx += 1

	# Pronounced multi-stepped upper cornice with deep AO shadow crevices + brick parapet crown
	b.add_box(Vector3(0.0, h - 0.55, 0.0), Vector3(w + 0.14, 0.18, d + 0.14), ao_shadow)
	b.add_box(Vector3(0.0, h - 0.25, 0.0), Vector3(w + 0.55, 0.44, d + 0.55), conc_trim)
	b.add_box(Vector3(0.0, h - 0.02, 0.0), Vector3(w + 0.68, 0.14, d + 0.68), ao_shadow)
	b.add_box(Vector3(0.0, h + 0.24, 0.0), Vector3(w + 1.15, 0.50, d + 1.15), conc_trim)
	b.add_box(Vector3(0.0, h + 0.78, 0.0), Vector3(w + 0.20, 0.65, d + 0.20), brick)
	b.add_box(Vector3(0.0, h + 1.15, 0.0), Vector3(w + 0.40, 0.16, d + 0.40), frame_dark)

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
	b.add_cylinder(Vector3(tank_x, tank_base_y + 3.6, tank_z), 1.45, 2.7, mats["facade_warm_stone"])
	b.add_cylinder(Vector3(tank_x, tank_base_y + 5.15, tank_z), 1.56, 0.42, steel_dark)
	b.add_box(Vector3(-in_dir * w * 0.22, tank_base_y + 1.9, -d * 0.20), Vector3(1.5, 3.8, 1.5), brick)
	b.add_box(Vector3(-in_dir * w * 0.22, tank_base_y + 3.9, -d * 0.20), Vector3(1.75, 0.28, 1.75), conc_trim)
	b.add_cylinder(Vector3(-in_dir * w * 0.22, tank_base_y + 4.8, -d * 0.20), 0.34, 1.6, steel_dark)
	b.add_cylinder(Vector3(0.0, tank_base_y + 3.2, -d * 0.12), 0.10, 6.4, steel)


static func _add_steel_balcony_x(
	b: MeshBatcher,
	wall_x: float,
	y_bot: float,
	zc: float,
	length_z: float,
	in_dir: float,
	steel: Material,
	steel_dark: Material,
	ao_shadow: Material
) -> void:
	var depth_x: float = 1.15
	var cx: float = wall_x + in_dir * (depth_x * 0.5)
	var outer_x: float = wall_x + in_dir * depth_x
	# Floor deck + simulated AO underside shadow band along wall & deck soffit
	b.add_box(Vector3(cx, y_bot, zc), Vector3(depth_x, 0.14, length_z), steel_dark)
	b.add_box(Vector3(cx - in_dir * 0.10, y_bot - 0.11, zc), Vector3(depth_x - 0.22, 0.08, length_z - 0.08), ao_shadow)
	b.add_box(Vector3(wall_x + in_dir * 0.04, y_bot - 0.26, zc), Vector3(0.10, 0.34, length_z + 0.08), ao_shadow)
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
	steel_dark: Material,
	ao_shadow: Material
) -> void:
	var depth_z: float = 1.15
	var cz: float = wall_z + depth_z * 0.5
	var outer_z: float = wall_z + depth_z
	b.add_box(Vector3(xc, y_bot, cz), Vector3(length_x, 0.14, depth_z), steel_dark)
	b.add_box(Vector3(xc, y_bot - 0.11, cz - 0.10), Vector3(length_x - 0.08, 0.08, depth_z - 0.22), ao_shadow)
	b.add_box(Vector3(xc, y_bot - 0.26, wall_z + 0.04), Vector3(length_x + 0.08, 0.34, 0.10), ao_shadow)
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


## Archetype 3: Stepped Architectural Concrete / Stone Building.
## Multi-tier setback volumes with 3 varied architectural palettes, fluted vertical piers,
## recessed ribbon windows with dark anodized aluminum (#1D2229) frames + 3D brise-soleil louvers,
## and simulated AO contact shadows under cantilevered slabs, colonnades, and zócalos.
static func _build_stepped_concrete_building(
	b: MeshBatcher,
	w: float,
	d: float,
	h: float,
	in_dir: float,
	seed_val: int,
	mats: Dictionary
) -> void:
	var palette_idx: int = posmod(seed_val, 3)
	var conc_main: Material
	var conc_trim: Material
	if palette_idx == 0:
		conc_main = mats["facade_warm_stone"]
		conc_trim = mats["concrete_trim_warm"]
	elif palette_idx == 1:
		conc_main = mats["facade_charcoal_concrete"]
		conc_trim = mats["concrete_trim_charcoal"]
	else:
		conc_main = mats["facade_terracotta"]
		conc_trim = mats["concrete_trim_warm"]

	var conc_dark: Material = mats["concrete_pier"]
	var ao_shadow: Material = mats["ao_contact_shadow"]
	var ao_plinth: Material = mats["ao_plinth_dark"]
	var glass: Material = mats["glass_dark"]
	var glass_warm: Material = mats["glass_warm_interior"]
	var glass_curtain: Material = mats["glass_curtain_tint"]
	var louver_mat: Material = mats["aluminum_dark"]
	var steel: Material = mats["gantry_steel"]

	var half_w: float = w * 0.5
	var half_d: float = d * 0.5

	# Solid architectural base with raised dark basalt sidewalk apron & AO contact shadow collar
	b.add_box(Vector3(in_dir * 0.65, 0.22, 0.65), Vector3(w + 1.6, 0.44, d + 1.6), ao_plinth)
	b.add_box(Vector3(in_dir * 0.35, 0.72, 0.35), Vector3(w + 0.7, 0.58, d + 0.7), conc_dark)
	b.add_box(Vector3(in_dir * 0.16, 1.12, 0.16), Vector3(w + 0.12, 0.26, d + 0.12), ao_shadow)

	# Recessed ground-level colonnade loggia + AO soffit shadow under podium slab
	var podium_base_h: float = 5.0
	b.add_box(Vector3(0.0, podium_base_h * 0.5 + 0.5, 0.0), Vector3(w - 2.2, podium_base_h - 0.5, d - 2.2), glass)
	b.add_box(Vector3(0.0, podium_base_h - 0.10, 0.0), Vector3(w - 0.18, 0.22, d - 0.18), ao_shadow)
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

	var tier_idx: int = 0
	for tier in tiers:
		var y0: float = tier["y0"]
		var y1: float = tier["y1"]
		var th: float = y1 - y0
		if th < 2.5:
			tier_idx += 1
			continue
		var tw: float = tier["w"]
		var td: float = tier["d"]
		var ox: float = tier["ox"]
		var oz: float = tier["oz"]
		var thw: float = tw * 0.5
		var thd: float = td * 0.5

		# Recessed ribbon-window mirror glass core
		b.add_box(Vector3(ox, y0 + th * 0.5, oz), Vector3(tw - 1.22, th, td - 1.22), glass)

		# Fluted (triple-ribbed) architectural vertical piers along inner X & front +Z faces
		var z_cols: int = 4
		for i in range(z_cols):
			var zc: float = oz + lerpf(-thd + 0.85, thd - 0.85, float(i) / float(z_cols - 1))
			var px: float = ox + in_dir * (thw - 0.30)
			b.add_box(Vector3(px, y0 + th * 0.5, zc), Vector3(0.75, th, 0.88), conc_main)
			for rz in [-0.28, 0.0, 0.28]:
				b.add_box(Vector3(px + in_dir * 0.38, y0 + th * 0.5, zc + rz), Vector3(0.18, th, 0.14), conc_dark)

		var x_cols: int = 3
		for i in range(x_cols):
			var xc: float = ox + lerpf(-thw + 0.85, thw - 0.85, float(i) / float(x_cols - 1))
			var pz: float = oz + thd - 0.30
			b.add_box(Vector3(xc, y0 + th * 0.5, pz), Vector3(0.88, th, 0.75), conc_main)
			for rx in [-0.28, 0.0, 0.28]:
				b.add_box(Vector3(xc + rx, y0 + th * 0.5, pz + 0.38), Vector3(0.14, th, 0.18), conc_dark)

		# Horizontal cantilevered floor slabs + AO underside contact shadows + dark aluminum frames & louvers
		var floor_h: float = 3.8
		var fl_local: int = 0
		var y_cur: float = y0
		while y_cur < y1 - 0.5:
			var band_top: float = minf(y_cur + floor_h, y1)
			var band_h: float = band_top - y_cur
			# Deep cantilevered floor slab & AO contact shadow beneath overhang
			b.add_box(Vector3(ox, y_cur + 0.28, oz), Vector3(tw + 0.45, 0.52, td + 0.45), conc_trim)
			b.add_box(Vector3(ox, y_cur - 0.06, oz), Vector3(tw + 0.04, 0.16, td + 0.04), ao_shadow)
			if band_h > 1.8:
				var fin_y: float = y_cur + 0.56 + (band_h - 0.56) * 0.5
				var fin_h: float = band_h - 0.62
				# Continuous dark anodized aluminum (#1D2229) top/bottom ribbon window rails
				var gx: float = ox + in_dir * (thw - 0.55)
				var gz: float = oz + thd - 0.55
				b.add_box(Vector3(gx, y_cur + 0.60, oz), Vector3(0.16, 0.12, td - 1.2), louver_mat)
				b.add_box(Vector3(gx, band_top - 0.18, oz), Vector3(0.16, 0.12, td - 1.2), louver_mat)
				b.add_box(Vector3(ox, y_cur + 0.60, gz), Vector3(tw - 1.2, 0.12, 0.16), louver_mat)
				b.add_box(Vector3(ox, band_top - 0.18, gz), Vector3(tw - 1.2, 0.12, 0.16), louver_mat)
				# Deep window reveal AO header behind horizontal eyebrow fin
				b.add_box(Vector3(ox + in_dir * (thw - 0.34), band_top - 0.34, oz), Vector3(0.42, 0.16, td - 1.2), ao_shadow)
				b.add_box(Vector3(ox, band_top - 0.34, oz + thd - 0.34), Vector3(tw - 1.2, 0.16, 0.42), ao_shadow)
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
				# Sparse warm interior / curtain panes inside ribbon bays
				var inner_pane_x: float = ox + in_dir * (thw - 0.59)
				var h_val: int = posmod(seed_val * 13 + tier_idx * 7 + fl_local * 5, 6)
				if h_val == 0 or h_val == 3:
					var pane_mat: Material = glass_warm if (h_val == 0) else glass_curtain
					var bay_off: float = lerpf(-thd * 0.35, thd * 0.35, float(posmod(seed_val + fl_local, 3)) * 0.5)
					b.add_box(Vector3(inner_pane_x, fin_y, oz + bay_off), Vector3(0.04, fin_h - 0.18, td * 0.26), pane_mat)
			y_cur += floor_h
			fl_local += 1

		# Top roof slab + underside AO shadow strip & safety railing on each setback terrace
		b.add_box(Vector3(ox, y1 - 0.06, oz), Vector3(tw + 0.12, 0.16, td + 0.12), ao_shadow)
		b.add_box(Vector3(ox, y1 + 0.26, oz), Vector3(tw + 0.55, 0.50, td + 0.55), conc_trim)
		b.add_box(Vector3(ox + in_dir * (thw + 0.08), y1 + 0.92, oz), Vector3(0.08, 0.08, td - 0.4), steel)
		b.add_box(Vector3(ox, y1 + 0.92, oz + thd + 0.08), Vector3(tw - 0.4, 0.08, 0.08), steel)
		tier_idx += 1

	# Crown mechanical screen + twin architectural spires
	var top_ox: float = -in_dir * 2.1
	var top_oz: float = -1.9
	b.add_box(Vector3(top_ox, h + 1.45, top_oz), Vector3((w - 4.2) * 0.62, 1.9, (d - 3.8) * 0.58), conc_dark)
	b.add_cylinder(Vector3(top_ox - 0.8, h + 4.8, top_oz), 0.11, 5.4, steel)
	b.add_cylinder(Vector3(top_ox + 0.8, h + 4.0, top_oz), 0.09, 3.8, steel)


## Builds and returns the shared ArrayMesh for a realistic 3D metropolitan train car
## with lacquered metallic clearcoat bodywork, subtle brushed-metal PBR normals,
## crisp dark door & panel seam lines, mirror-dark windows, LED headlights + DRL, and oiled steel bogies.
static func build_train_car_mesh(
	is_front: bool,
	is_rear: bool,
	has_front_ramp: bool,
	car_length: float,
	train_width: float,
	train_height: float,
	materials: Dictionary
) -> ArrayMesh:
	_ensure_primitives()
	var b := MeshBatcher.new()

	var body_steel: Material = materials["train_steel"]
	var roof_steel: Material = materials["train_roof"]
	var alu_frame: Material = materials["aluminum_trim"]
	var dark_frame: Material = materials["aluminum_dark"]
	var panel_seam: Material = materials["panel_seam_dark"]
	var oiled_steel: Material = materials["oiled_steel_bogie"]
	var glass: Material = materials["train_glass"]
	var cabin_strip: Material = materials["train_interior_strip"]
	var blue: Material = materials["blaugrana_blue"]
	var garnet: Material = materials["blaugrana_garnet"]
	var gold: Material = materials["blaugrana_gold"]
	var headlight: Material = materials["headlight_hdr"]
	var taillight: Material = materials["taillight_hdr"]
	var dest_led: Material = materials["dest_led_amber"]

	var half_w: float = train_width * 0.5
	var half_l: float = car_length * 0.5

	# 1. Undercarriage chassis, equipment bays & twin detailed bogies in dark oiled forged steel
	b.add_box(Vector3(0.0, 0.44, 0.0), Vector3(train_width - 0.34, 0.30, car_length - 0.9), oiled_steel)
	b.add_box(Vector3(0.0, 0.34, 0.0), Vector3(1.88, 0.34, 4.4), oiled_steel)
	b.add_cylinder(Vector3(-0.68, 0.32, 2.85), 0.16, 1.15, alu_frame, Vector3(90.0, 0.0, 0.0))
	b.add_cylinder(Vector3(0.68, 0.32, -2.85), 0.16, 1.15, alu_frame, Vector3(90.0, 0.0, 0.0))

	for bogie_z in [-4.8, 4.8]:
		# Bogie H-frame sidebeams, coil suspension springs & bolster in dark oiled steel
		b.add_box(Vector3(0.0, 0.38, bogie_z), Vector3(1.82, 0.24, 2.45), oiled_steel)
		for sx in [-0.94, 0.94]:
			b.add_box(Vector3(sx, 0.38, bogie_z), Vector3(0.16, 0.26, 2.35), oiled_steel)
			b.add_cylinder(Vector3(sx, 0.52, bogie_z), 0.11, 0.18, dark_frame)
		# Two axles with flanged forged oiled-steel wheels sitting cleanly on the rails (x = +-0.72)
		for axle_off in [-0.88, 0.88]:
			var az: float = bogie_z + axle_off
			b.add_cylinder(Vector3(0.0, 0.39, az), 0.08, 1.62, oiled_steel, Vector3(0.0, 0.0, 90.0))
			for wx in [-0.72, 0.72]:
				b.add_cylinder(Vector3(wx, 0.39, az), 0.34, 0.14, oiled_steel, Vector3(0.0, 0.0, 90.0))
				b.add_cylinder(Vector3(wx, 0.39, az), 0.18, 0.16, alu_frame, Vector3(0.0, 0.0, 90.0))

	# 2. Main metallic clearcoat fuselage with genuinely RECESSED side windows & sliding double-doors
	var main_len: float = car_length - (0.35 if is_front else 0.0) - (0.25 if is_rear else 0.0)
	var main_z_off: float = (-0.175 if is_front else 0.0) + (0.125 if is_rear else 0.0)

	# Lower side skirt (oiled dark steel, tucked inward) + lower metallic fuselage
	b.add_box(Vector3(0.0, 0.66, main_z_off), Vector3(train_width - 0.16, 0.26, main_len - 0.1), oiled_steel)
	b.add_box(Vector3(0.0, 1.24, main_z_off), Vector3(train_width, 0.92, main_len), body_steel)

	# Upper cantrail/header fuselage (above windows, slightly beveled toward roof)
	b.add_box(Vector3(0.0, 2.86, main_z_off), Vector3(train_width - 0.04, 0.44, main_len), body_steel)
	b.add_box(Vector3(0.0, 3.12, main_z_off), Vector3(train_width - 0.20, 0.16, main_len - 0.08), body_steel)

	# Recessed mirror-dark window-band core (0.11 m recessed inward on each side)
	b.add_box(Vector3(0.0, 2.18, main_z_off), Vector3(train_width - 0.22, 0.98, main_len - 0.2), glass)

	# Projecting structural piers, dark panel expansion seams, mirror windows + warm interior strip & doors
	var door_zs: Array[float] = [-4.4, 0.0, 4.4]
	var pillar_zs: Array[float] = [-6.85, -5.35, -3.45, -1.75, -0.95, 0.95, 1.75, 3.45, 5.35, 6.85]
	for side in [-1.0, 1.0]:
		var wall_x: float = side * (half_w - 0.06)
		var recess_x: float = side * (half_w - 0.10)
		var trim_x: float = side * (half_w - 0.03)
		var seam_x: float = side * (half_w + 0.008)

		# Structural outer wall pillars + vertical dark panel seam lines on lower & upper fuselage
		for pz in pillar_zs:
			var pw: float = 0.68 if absf(pz) > 6.5 else 0.36
			b.add_box(Vector3(wall_x, 2.18, pz), Vector3(0.12, 0.98, pw), body_steel)
			# Crisp dark vertical panel joint grooves running along lower skirt & upper cantrail
			b.add_box(Vector3(seam_x, 1.24, pz), Vector3(0.025, 0.92, 0.03), panel_seam)
			b.add_box(Vector3(side * (half_w - 0.012), 2.86, pz), Vector3(0.025, 0.44, 0.03), panel_seam)

		# Horizontal dark body-panel reveal seams below & above the window band
		b.add_box(Vector3(seam_x, 0.80, main_z_off), Vector3(0.025, 0.03, main_len - 0.08), panel_seam)
		b.add_box(Vector3(seam_x, 1.69, main_z_off), Vector3(0.025, 0.035, main_len - 0.08), panel_seam)
		b.add_box(Vector3(side * (half_w - 0.012), 2.66, main_z_off), Vector3(0.025, 0.035, main_len - 0.08), panel_seam)

		# Brushed aluminum & dark gasket window frames + subtle warm interior ceiling strip
		var win_spans: Array[Vector2] = [
			Vector2(-6.10, 1.12),
			Vector2(-2.60, 1.32),
			Vector2(2.60, 1.32),
			Vector2(6.10, 1.12),
		]
		for ws in win_spans:
			var wz: float = ws.x
			var wl: float = ws.y
			b.add_box(Vector3(trim_x, 2.65, wz), Vector3(0.06, 0.07, wl + 0.08), dark_frame)
			b.add_box(Vector3(trim_x, 1.72, wz), Vector3(0.06, 0.07, wl + 0.08), alu_frame)
			b.add_box(Vector3(trim_x, 2.18, wz - wl * 0.5), Vector3(0.06, 0.96, 0.07), dark_frame)
			b.add_box(Vector3(trim_x, 2.18, wz + wl * 0.5), Vector3(0.06, 0.96, 0.07), dark_frame)
			# Subtle vertical center mullion + recessed warm cabin ceiling light strip
			b.add_box(Vector3(recess_x, 2.18, wz), Vector3(0.05, 0.92, 0.045), panel_seam)
			b.add_box(Vector3(recess_x - side * 0.004, 2.55, wz), Vector3(0.025, 0.065, wl - 0.14), cabin_strip)

		# 3 recessed sliding double-door bays with dark perimeter gaskets, brushed frames & center seal
		for dz in door_zs:
			# Outer dark rubber door recess seam (pocket shadow around sliding doors)
			b.add_box(Vector3(seam_x, 2.71, dz), Vector3(0.03, 0.045, 1.62), panel_seam)
			b.add_box(Vector3(seam_x, 1.68, dz - 0.78), Vector3(0.03, 2.08, 0.04), panel_seam)
			b.add_box(Vector3(seam_x, 1.68, dz + 0.78), Vector3(0.03, 2.08, 0.04), panel_seam)
			# Brushed steel door frame (top, sides, lower sill threshold)
			b.add_box(Vector3(trim_x, 2.68, dz), Vector3(0.07, 0.08, 1.54), alu_frame)
			b.add_box(Vector3(trim_x, 1.66, dz - 0.74), Vector3(0.07, 2.02, 0.07), alu_frame)
			b.add_box(Vector3(trim_x, 1.66, dz + 0.74), Vector3(0.07, 2.02, 0.07), alu_frame)
			b.add_box(Vector3(trim_x, 0.68, dz), Vector3(0.09, 0.09, 1.54), alu_frame)
			# Recessed metallic lower door panels + dark vertical center rubber gasket + warm top cabin strip
			b.add_box(Vector3(recess_x, 1.22, dz), Vector3(0.06, 0.94, 1.40), alu_frame)
			b.add_box(Vector3(recess_x + side * 0.02, 1.68, dz), Vector3(0.055, 1.96, 0.065), panel_seam)
			b.add_box(Vector3(recess_x - side * 0.004, 2.55, dz), Vector3(0.025, 0.06, 1.32), cabin_strip)

		# Lacquered metallic Blaugrana + sober gold livery bands along beltline
		var livery_x: float = side * (half_w + 0.018)
		b.add_box(Vector3(livery_x, 1.44, main_z_off), Vector3(0.03, 0.28, main_len - 0.12), blue)
		b.add_box(Vector3(livery_x, 1.12, main_z_off), Vector3(0.03, 0.26, main_len - 0.12), garnet)
		b.add_box(Vector3(livery_x + side * 0.006, 1.63, main_z_off), Vector3(0.035, 0.07, main_len - 0.08), gold)
		# Crisp dark divider pinstripe between blue & garnet livery bands
		b.add_box(Vector3(livery_x + side * 0.004, 1.28, main_z_off), Vector3(0.028, 0.025, main_len - 0.10), panel_seam)
		# Upper metallic cantrail accent pinstripe
		b.add_box(Vector3(side * (half_w - 0.01), 2.86, main_z_off), Vector3(0.03, 0.08, main_len - 0.15), gold)

	# 3. Walkable corrugated metallic roof deck at exact TRAIN_HEIGHT (3.25 m) + transverse seams + 3D AC pods
	b.add_box(Vector3(0.0, train_height - 0.05, main_z_off), Vector3(train_width - 0.24, 0.10, main_len - 0.06), roof_steel)
	for rx in [-0.90, -0.54, -0.18, 0.18, 0.54, 0.90]:
		b.add_box(Vector3(rx, train_height + 0.015, main_z_off), Vector3(0.09, 0.035, main_len - 0.30), alu_frame)
	for rz_seam in [-5.4, -1.8, 1.8, 5.4]:
		b.add_box(Vector3(0.0, train_height + 0.008, rz_seam), Vector3(train_width - 0.28, 0.025, 0.04), panel_seam)
	# Low-profile 3D rooftop air-conditioning pods with side louver frames & dark fan grilles
	for ac_z in [-3.6, 3.6]:
		b.add_box(Vector3(0.0, train_height + 0.065, ac_z), Vector3(1.56, 0.13, 2.65), roof_steel)
		b.add_box(Vector3(0.0, train_height + 0.065, ac_z), Vector3(1.62, 0.07, 2.25), dark_frame)
		for fz in [-0.62, 0.62]:
			b.add_cylinder(Vector3(0.0, train_height + 0.132, ac_z + fz), 0.42, 0.03, oiled_steel)
		b.add_box(Vector3(0.0, train_height + 0.05, ac_z + 1.42), Vector3(1.48, 0.10, 0.28), alu_frame, Vector3(22.0, 0.0, 0.0))
		b.add_box(Vector3(0.0, train_height + 0.05, ac_z - 1.42), Vector3(1.48, 0.10, 0.28), alu_frame, Vector3(-22.0, 0.0, 0.0))

	# 4. Aerodynamic beveled front cab facing +Z (toward runner/camera)
	if is_front:
		var fz: float = half_l
		var nose_ext: float = 0.24 if has_front_ramp else 0.52

		# Beveled lower nose body + angled aerodynamic nose wedge + cowl panel seam
		b.add_box(Vector3(0.0, 1.24, fz - 0.12 + nose_ext * 0.45), Vector3(train_width - 0.12, 0.90, 0.34 + nose_ext), body_steel)
		b.add_box(Vector3(0.0, 1.56, fz + nose_ext * 0.56), Vector3(train_width - 0.26, 0.44, 0.42), body_steel, Vector3(-18.0, 0.0, 0.0))
		b.add_box(Vector3(0.0, 1.72, fz + nose_ext * 0.50), Vector3(train_width - 0.28, 0.035, 0.16), panel_seam)

		# Beveled side cheek fairings tapering forward into the nose
		for side in [-1.0, 1.0]:
			b.add_box(
				Vector3(side * (half_w - 0.12), 2.18, fz - 0.02 + nose_ext * 0.25),
				Vector3(0.22, 1.22, 0.46 + nose_ext * 0.4),
				body_steel,
				Vector3(-18.0, side * -12.0, 0.0)
			)

		# Deeply recessed sloped panoramic mirror windshield (roughness = 0.03, metallic = 0.92, clearcoat = 1.0)
		b.add_box(
			Vector3(0.0, 2.26, fz + nose_ext * 0.24),
			Vector3(train_width - 0.44, 1.12, 0.14),
			glass,
			Vector3(-18.0, 0.0, 0.0)
		)
		# Subtle warm cockpit interior top strip behind panoramic windshield
		b.add_box(
			Vector3(0.0, 2.66, fz + nose_ext * 0.14),
			Vector3(train_width - 0.72, 0.06, 0.05),
			cabin_strip,
			Vector3(-18.0, 0.0, 0.0)
		)
		# Dark recessed windshield surround + aluminum outer windshield bezel + twin wiper arms
		b.add_box(
			Vector3(0.0, 2.26, fz + nose_ext * 0.12),
			Vector3(train_width - 0.30, 1.24, 0.16),
			panel_seam,
			Vector3(-18.0, 0.0, 0.0)
		)
		b.add_box(
			Vector3(0.0, 1.74, fz + nose_ext * 0.52),
			Vector3(train_width - 0.46, 0.07, 0.14),
			alu_frame
		)

		# Aerodynamic upper brow visor + recessed amber destination LED display
		b.add_box(Vector3(0.0, 2.94, fz - 0.05 + nose_ext * 0.15), Vector3(train_width - 0.22, 0.34, 0.48), body_steel, Vector3(-14.0, 0.0, 0.0))
		b.add_box(Vector3(0.0, 2.92, fz + 0.16 + nose_ext * 0.18), Vector3(1.26, 0.22, 0.10), panel_seam)
		b.add_box(Vector3(0.0, 2.92, fz + 0.20 + nose_ext * 0.18), Vector3(1.12, 0.15, 0.06), dest_led)

		# Front lacquered metallic Blaugrana livery nose stripes
		b.add_box(Vector3(0.0, 1.48, fz + 0.10 + nose_ext * 0.72), Vector3(train_width - 0.32, 0.20, 0.12), blue, Vector3(-14.0, 0.0, 0.0))
		b.add_box(Vector3(0.0, 1.26, fz + 0.14 + nose_ext * 0.78), Vector3(train_width - 0.28, 0.18, 0.12), garnet, Vector3(-8.0, 0.0, 0.0))
		b.add_box(Vector3(0.0, 1.61, fz + 0.07 + nose_ext * 0.68), Vector3(train_width - 0.36, 0.06, 0.10), gold, Vector3(-14.0, 0.0, 0.0))

		# Crisp twin LED headlights + lower LED daytime-running-light bar in dark anodized housings
		for hx in [-0.74, 0.74]:
			var hz: float = fz + 0.14 + nose_ext * 0.80
			b.add_box(Vector3(hx, 1.04, hz), Vector3(0.50, 0.28, 0.16), dark_frame)
			b.add_box(Vector3(hx, 1.07, hz + 0.055), Vector3(0.38, 0.14, 0.10), headlight)
			b.add_box(Vector3(hx, 0.95, hz + 0.06), Vector3(0.42, 0.04, 0.08), headlight)
			b.add_box(Vector3(hx, 1.19, hz + 0.045), Vector3(0.44, 0.035, 0.08), alu_frame)

		# Heavy lower front bumper beam, rail cowcatcher skirt & mechanical coupler head in oiled steel
		b.add_box(Vector3(0.0, 0.72, fz + 0.16 + nose_ext * 0.85), Vector3(train_width + 0.02, 0.32, 0.28), oiled_steel)
		b.add_box(Vector3(0.0, 0.44, fz + 0.06 + nose_ext * 0.68), Vector3(train_width - 0.24, 0.30, 0.34), oiled_steel, Vector3(18.0, 0.0, 0.0))
		b.add_box(Vector3(0.0, 0.64, fz + 0.34 + nose_ext * 0.90), Vector3(0.34, 0.22, 0.38), alu_frame)
		b.add_box(Vector3(0.0, 0.64, fz + 0.50 + nose_ext * 0.90), Vector3(0.44, 0.28, 0.16), oiled_steel)

	# 5. Beveled rear cab facing -Z
	if is_rear:
		var rz: float = -half_l
		b.add_box(Vector3(0.0, 1.24, rz + 0.05), Vector3(train_width - 0.12, 0.92, 0.40), body_steel)
		b.add_box(Vector3(0.0, 2.26, rz - 0.06), Vector3(train_width - 0.44, 1.08, 0.14), glass, Vector3(14.0, 0.0, 0.0))
		b.add_box(Vector3(0.0, 2.26, rz + 0.02), Vector3(train_width - 0.30, 1.20, 0.16), panel_seam, Vector3(14.0, 0.0, 0.0))
		b.add_box(Vector3(0.0, 2.92, rz + 0.04), Vector3(train_width - 0.24, 0.34, 0.42), body_steel)
		b.add_box(Vector3(0.0, 0.72, rz - 0.16), Vector3(train_width, 0.32, 0.28), oiled_steel)
		b.add_box(Vector3(0.0, 0.64, rz - 0.36), Vector3(0.36, 0.24, 0.30), oiled_steel)
		for rx in [-0.74, 0.74]:
			b.add_box(Vector3(rx, 1.06, rz - 0.14), Vector3(0.46, 0.24, 0.14), dark_frame)
			b.add_box(Vector3(rx, 1.06, rz - 0.19), Vector3(0.36, 0.15, 0.08), taillight)

	return b.commit_to_array_mesh()


static func build_train_car(
	is_front: bool,
	is_rear: bool,
	has_front_ramp: bool,
	car_length: float,
	train_width: float,
	train_height: float,
	materials: Dictionary
) -> Node3D:
	var car := Node3D.new()
	car.name = "TrainCar"
	var mi := MeshInstance3D.new()
	mi.name = "TrainCarMesh"
	mi.mesh = build_train_car_mesh(is_front, is_rear, has_front_ramp, car_length, train_width, train_height, materials)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	car.add_child(mi)
	return car


## Generates a crisp reflective yellow/black diagonal hazard stripe material for railway barriers.
static func create_hazard_stripe_material() -> StandardMaterial3D:
	var w: int = 128
	var h: int = 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var col_yellow := Color(0.96, 0.78, 0.08, 1.0)
	var col_black := Color(0.08, 0.09, 0.11, 1.0)
	for py in range(h):
		for px in range(w):
			var band: int = int(floor(float(px + py) / 24.0))
			img.set_pixel(px, py, col_yellow if (band % 2 == 0) else col_black)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.28
	mat.metallic = 0.14
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.65
	mat.clearcoat_roughness = 0.18
	mat.uv1_scale = Vector3(2.4, 1.0, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


## Attaches sober front destination & side metallic header signage ("EXPRESO LOS KAKA'S" / "LÍNEA BARÇA")
## onto a train car without neon glow, complementing the lacquered Blaugrana & gold livery bands.
static func attach_train_livery_signage(
	car: Node3D,
	is_front: bool,
	has_front_ramp: bool,
	car_length: float,
	train_width: float,
	variant_idx: int
) -> void:
	var half_w: float = train_width * 0.5
	var half_l: float = car_length * 0.5
	var side_title: String = "EXPRESO LOS KAKA'S" if (variant_idx % 2 == 0) else "LÍNEA BARÇA · LOS KAKA'S"
	var front_title: String = "EXPRESO LOS KAKA'S" if (variant_idx % 2 == 0) else "LÍNEA BARÇA"

	# Sober lateral metallic cantrail lettering on both flanks above the windows
	for side in [-1.0, 1.0]:
		var side_lbl := Label3D.new()
		side_lbl.name = "TrainSideSign_%s" % ("R" if side > 0.0 else "L")
		side_lbl.text = side_title
		side_lbl.font_size = 34
		side_lbl.outline_size = 6
		side_lbl.outline_modulate = Color(0.05, 0.08, 0.14, 0.92)
		side_lbl.modulate = Color(0.97, 0.90, 0.54, 1.0)
		side_lbl.shaded = true
		side_lbl.double_sided = false
		side_lbl.pixel_size = 0.0052
		side_lbl.position = Vector3(side * (half_w + 0.025), 2.95, 0.0)
		side_lbl.rotation_degrees = Vector3(0.0, 90.0 if side > 0.0 else -90.0, 0.0)
		car.add_child(side_lbl)

	# Front cab destination brow sign (+Z facing runner/camera)
	if is_front:
		var nose_ext: float = 0.24 if has_front_ramp else 0.52
		var front_lbl := Label3D.new()
		front_lbl.name = "TrainFrontDestination"
		front_lbl.text = front_title
		front_lbl.font_size = 30
		front_lbl.outline_size = 5
		front_lbl.outline_modulate = Color(0.08, 0.06, 0.03, 0.95)
		front_lbl.modulate = Color(1.0, 0.88, 0.38, 1.0)
		front_lbl.shaded = false
		front_lbl.double_sided = false
		front_lbl.pixel_size = 0.0036
		front_lbl.position = Vector3(0.0, 2.92, half_l + 0.245 + nose_ext * 0.18)
		car.add_child(front_lbl)


## Builds a single batched ArrayMesh for the Subway Tunnel biome segment:
## dark concrete vault enclosing all 3 tracks (10.8 m ceiling height so rooftop jumps never clip),
## structural concrete ribs, wall conduits, and rhythmic ceiling LED / amber strips every ~18-20 m.
static func build_subway_tunnel_mesh(
	segment_length: float,
	deck_width: float,
	materials: Dictionary
) -> ArrayMesh:
	_ensure_primitives()
	var b := MeshBatcher.new()

	var wall_conc: Material = materials.get("tunnel_concrete", materials["concrete_pier"])
	var rib_conc: Material = materials.get("tunnel_rib", materials["ao_plinth_dark"])
	var steel_dark: Material = materials["gantry_steel_dark"]
	var led_white: Material = materials.get("tunnel_led_white", materials["headlight_hdr"])
	var led_amber: Material = materials.get("tunnel_led_amber", materials["dest_led_amber"])

	var half_w: float = deck_width * 0.5 + 0.38
	var wall_h: float = 8.4
	var roof_y: float = 10.8

	# Continuous dark concrete side walls, beveled upper haunches & arched ceiling vault
	for side in [-1.0, 1.0]:
		var wx: float = side * half_w
		b.add_box(Vector3(wx, wall_h * 0.5, 0.0), Vector3(0.76, wall_h, segment_length), wall_conc)
		# Lower service walkway ledge + steel conduit pipes running horizontally along wall
		b.add_box(Vector3(wx - side * 0.45, 0.55, 0.0), Vector3(0.45, 1.10, segment_length), rib_conc)
		b.add_box(Vector3(wx - side * 0.44, 2.40, 0.0), Vector3(0.14, 0.14, segment_length), steel_dark)
		b.add_box(Vector3(wx - side * 0.44, 2.85, 0.0), Vector3(0.12, 0.12, segment_length), steel_dark)
		# Beveled upper concrete haunch connecting side wall to high roof slab
		b.add_box(
			Vector3(side * (half_w - 1.35), wall_h + 1.15, 0.0),
			Vector3(3.4, 0.72, segment_length),
			wall_conc,
			Vector3(0.0, 0.0, side * 38.0)
		)

	# Top ceiling slab sealing the tunnel completely from sky light
	b.add_box(Vector3(0.0, roof_y, 0.0), Vector3(deck_width - 2.0, 0.80, segment_length), wall_conc)

	# Heavy structural concrete arch ribs every 10 m for dramatic parallax depth
	for rz in [-15.0, -5.0, 5.0, 15.0]:
		for side in [-1.0, 1.0]:
			b.add_box(Vector3(side * (half_w - 0.52), wall_h * 0.5, rz), Vector3(0.46, wall_h, 0.72), rib_conc)
			b.add_box(
				Vector3(side * (half_w - 1.55), wall_h + 0.95, rz),
				Vector3(3.2, 0.52, 0.72),
				rib_conc,
				Vector3(0.0, 0.0, side * 38.0)
			)
		b.add_box(Vector3(0.0, roof_y - 0.45, rz), Vector3(deck_width - 2.6, 0.56, 0.72), rib_conc)

	# Rhythmic ceiling LED + amber wall safety strips spaced every ~18-20 m (-9.5 m and +9.5 m)
	for lz in [-9.5, 9.5]:
		# Overhead twin luminous LED light bars recessed in dark aluminum housings
		for lx in [-2.6, 2.6]:
			b.add_box(Vector3(lx, roof_y - 0.48, lz), Vector3(0.42, 0.16, 4.4), steel_dark)
			b.add_box(Vector3(lx, roof_y - 0.58, lz), Vector3(0.28, 0.09, 4.1), led_white)
		# Center warm amber metro guidance strip on ceiling
		b.add_box(Vector3(0.0, roof_y - 0.52, lz), Vector3(0.22, 0.10, 3.2), led_amber)
		# Side wall rhythmic amber LED beacon strips reflecting on the steel rails
		for side in [-1.0, 1.0]:
			b.add_box(Vector3(side * (half_w - 0.46), 3.65, lz), Vector3(0.14, 0.26, 2.8), steel_dark)
			b.add_box(Vector3(side * (half_w - 0.54), 3.65, lz), Vector3(0.08, 0.16, 2.5), led_amber)

	return b.commit_to_array_mesh()


## Builds a single batched ArrayMesh for the Elevated Bridge biome metallic railings
## (replaces heavy enclosed walls with open panoramic metallic balustrades & sunset markers).
static func build_bridge_railing_mesh(
	segment_length: float,
	deck_width: float,
	materials: Dictionary
) -> ArrayMesh:
	_ensure_primitives()
	var b := MeshBatcher.new()

	var steel: Material = materials["gantry_steel"]
	var steel_dark: Material = materials["gantry_steel_dark"]
	var alu: Material = materials["aluminum_trim"]
	var amber: Material = materials["dest_led_amber"]

	var rail_x: float = deck_width * 0.5 - 0.16
	for side in [-1.0, 1.0]:
		var rx: float = side * rail_x
		# Sleek continuous top, mid, and lower metallic guardrails
		b.add_box(Vector3(rx, 1.24, 0.0), Vector3(0.12, 0.10, segment_length), alu)
		b.add_box(Vector3(rx, 0.86, 0.0), Vector3(0.08, 0.07, segment_length), steel)
		b.add_box(Vector3(rx, 0.48, 0.0), Vector3(0.10, 0.10, segment_length), steel_dark)
		# Lower structural truss apron hanging under the outer edge of the bridge deck
		b.add_box(Vector3(rx + side * 0.18, -0.58, 0.0), Vector3(0.22, 0.92, segment_length), steel_dark)

		# Vertical stanchion posts every 4 m + warm glowing edge delineator markers
		var post_count: int = 10
		for i in range(post_count):
			var pz: float = -segment_length * 0.5 + 2.0 + float(i) * 4.0
			b.add_box(Vector3(rx, 0.64, pz), Vector3(0.12, 1.28, 0.12), steel_dark)
			if i % 2 == 0:
				b.add_box(Vector3(rx - side * 0.07, 1.12, pz), Vector3(0.06, 0.10, 0.24), amber)

	return b.commit_to_array_mesh()


## Builds a single batched ArrayMesh for an iconic cable-stayed Elevated Bridge pylon tower
## with twin tapered concrete/steel columns, high cross-beams, and fanning stay cables.
static func build_bridge_pylon_mesh(
	_segment_length: float,
	deck_width: float,
	materials: Dictionary
) -> ArrayMesh:
	_ensure_primitives()
	var b := MeshBatcher.new()

	var pylon_conc: Material = materials["concrete_deck"]
	var steel: Material = materials["gantry_steel"]
	var steel_dark: Material = materials["gantry_steel_dark"]
	var cable_mat: Material = materials["aluminum_trim"]
	var beacon: Material = materials["taillight_hdr"]

	var tower_x: float = deck_width * 0.5 + 1.35
	var tower_h: float = 34.0

	for side in [-1.0, 1.0]:
		var tx: float = side * tower_x
		# Heavy pier column rising from below viaduct all the way up to 34 m
		b.add_box(Vector3(tx, 9.5, 0.0), Vector3(1.65, 36.0, 2.15), pylon_conc)
		b.add_box(Vector3(tx, 26.5, 0.0), Vector3(1.25, 16.0, 1.55), pylon_conc)
		# Architectural steel collar bands & red aviation beacon on tower pinnacle
		b.add_box(Vector3(tx, 15.0, 0.0), Vector3(1.82, 0.55, 2.30), steel_dark)
		b.add_box(Vector3(tx, 28.0, 0.0), Vector3(1.42, 0.55, 1.72), steel_dark)
		b.add_box(Vector3(tx, tower_h + 0.65, 0.0), Vector3(0.45, 0.45, 0.45), beacon)

		# Fanning diagonal steel suspension stay cables anchored forward & backward along the deck
		var cable_zs: Array[float] = [-18.5, -13.0, -7.5, 7.5, 13.0, 18.5]
		for ci in range(cable_zs.size()):
			var cz: float = cable_zs[ci]
			var tier: int = ci % 3
			var anchor_y: float = 23.0 + float(tier) * 4.2
			b.add_strut(
				Vector3(tx - side * 0.35, anchor_y, 0.0),
				Vector3(side * (deck_width * 0.5 - 0.12), 1.18, cz),
				0.10,
				cable_mat
			)

	# High overhead portal cross-beams (y = 14.5 m & y = 29.0 m — completely clear of camera!)
	b.add_box(Vector3(0.0, 14.8, 0.0), Vector3(tower_x * 2.0 + 0.8, 1.15, 1.25), pylon_conc)
	b.add_box(Vector3(0.0, 29.2, 0.0), Vector3(tower_x * 2.0 + 0.4, 1.35, 1.15), pylon_conc)
	b.add_strut(Vector3(-tower_x + 0.6, 15.2, 0.0), Vector3(tower_x - 0.6, 28.8, 0.0), 0.22, steel)
	b.add_strut(Vector3(tower_x - 0.6, 15.2, 0.0), Vector3(-tower_x + 0.6, 28.8, 0.0), 0.22, steel)

	return b.commit_to_array_mesh()


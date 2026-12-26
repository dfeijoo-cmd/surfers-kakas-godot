extends RefCounted
class_name CharactersConfig

## Official 5-friend roster, centralized Los Kaka's quotes pool, cached matte procedural
## textures (256x256), and 100% opaque PBR BoneAttachment3D accessories for
## Surfers Kaka's Edition V2 (Godot 4.8 Mobile Vulkan).

const SAVE_PATH: String = "user://save.cfg"

const CLASSIC_QUOTES: PackedStringArray = [
	"¡LA GORDA!",
	"¡ME DA UNA PORFA!",
	"Frau Claudia me llamo yo!",
	"¡VISCA EL BARÇA!",
	"WASHED",
]

const STREAK_EVENT_QUOTES: PackedStringArray = [
	"¡LA GORDA!",
	"¡ME DA UNA PORFA!",
	"Frau Claudia me llamo yo!",
	"¡VISCA EL BARÇA!",
]

const GAME_OVER_QUOTES: PackedStringArray = [
	"¡LA GORDA!",
	"¡ME DA UNA PORFA!",
	"Frau Claudia me llamo yo!",
]

const GRADE_SEVEN_QUOTES: PackedStringArray = [
	"Frau Claudia me llamo yo!",
	"¡LA GORDA!",
	"¡ME DA UNA PORFA!",
	"¡VISCA EL BARÇA!",
]

# Static procedural texture caches (generated ONCE, never per frame)
static var _cached_fabric_tex: ImageTexture = null
static var _cached_plush_tex: ImageTexture = null
static var _cached_dorsal_textures: Dictionary = {}

# Compact 5x7 uppercase/digit bitmap font for flush fabric jersey dorsals
const GLYPHS_5X7: Dictionary = {
	"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
	"C": ["01111", "10000", "10000", "10000", "10000", "10000", "01111"],
	"E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
	"G": ["01111", "10000", "10000", "10111", "10001", "10001", "01110"],
	"I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
	"J": ["00111", "00010", "00010", "00010", "10010", "10010", "01100"],
	"K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
	"L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
	"M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
	"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"Q": ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
	"R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
	"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
	"U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
	"0": ["01110", "10011", "10101", "10101", "11001", "10001", "01110"],
	"1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
	"2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
	"3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
	"4": ["10010", "10010", "10010", "11111", "00010", "00010", "00010"],
	"5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
	"6": ["01110", "10000", "11110", "10001", "10001", "10001", "01110"],
	"7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
	"8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
	"9": ["01110", "10001", "10001", "01111", "00001", "00001", "01110"],
}


static func get_classic_quotes() -> PackedStringArray:
	return CLASSIC_QUOTES


static func get_streak_quote(index: int) -> String:
	return STREAK_EVENT_QUOTES[posmod(index, STREAK_EVENT_QUOTES.size())]


static func get_game_over_quote(index: int) -> String:
	return GAME_OVER_QUOTES[posmod(index, GAME_OVER_QUOTES.size())]


static func get_grade_seven_quote(pickup_index: int) -> String:
	# Always lead with "Frau Claudia me llamo yo!" on the first Grade 7 picked up
	return GRADE_SEVEN_QUOTES[posmod(pickup_index, GRADE_SEVEN_QUOTES.size())]


static func get_roster() -> Array[Dictionary]:
	return [
		{
			"id": "kito",
			"name": "KITO",
			"number": 10,
			"dorsal": "KITO 10",
			"kit_style": 0,
			"primary_color": Color("#004D98"),
			"secondary_color": Color("#EDBB00"),
			"skin_color": Color("#D4A07A"),
			"hair_color": Color("#1E1510"),
			"shirt_primary": Color("#004D98"),
			"shirt_secondary": Color("#A50044"),
			"shirt_accent": Color("#EDBB00"),
			"shorts_color": Color("#0E2240"),
			"shorts_accent": Color("#EDBB00"),
			"sock_primary": Color("#004D98"),
			"sock_secondary": Color("#A50044"),
			"shoe_primary": Color("#111927"),
			"shoe_secondary": Color("#EDBB00"),
			"shoe_accent": Color("#A50044"),
			"shoe_sole": Color("#0A0E14"),
			"shoe_roughness": 0.78,
			"shoe_specular": 0.24,
			"cloth_roughness": 0.85,
			"cloth_specular": 0.22,
			"dorsal_ink": Color("#EDBB00"),
			"dorsal_outline": Color("#071324"),
			"sleeve_end_x": 0.35,
			"shorts_bottom_y": 0.65,
			"socks_top_y": 0.35,
			"accessory_type": "barca_hair",
			"passive_title": "Imán +35% en ítems y racha rápida",
			"capture_radius_mult": 1.35,
			"streak_step_reduction": 2,
			"lane_speed_mult": 1.0,
			"barca_ball_mult": 1.0,
			"starts_with_shield": false,
			"jump_mult": 1.0,
			"voley_ball_mult": 1.0,
			"food_mult": 1.0,
		},
		{
			"id": "carlos",
			"name": "CARLOS",
			"number": 7,
			"dorsal": "CARLOS 7",
			"kit_style": 4,
			"primary_color": Color("#89B4D6"),
			"secondary_color": Color("#F4F7FA"),
			"skin_color": Color("#F0CCB4"),
			"hair_color": Color("#33241A"),
			"shirt_primary": Color("#89B4D6"),
			"shirt_secondary": Color("#F4F7FA"),
			"shirt_accent": Color("#263C5A"),
			"shorts_color": Color("#89B4D6"),
			"shorts_accent": Color("#F4F7FA"),
			"sock_primary": Color("#89B4D6"),
			"sock_secondary": Color("#F4F7FA"),
			"shoe_primary": Color("#DFDCD4"),
			"shoe_secondary": Color("#263C5A"),
			"shoe_accent": Color("#F4F7FA"),
			"shoe_sole": Color("#C9C3B8"),
			"shoe_roughness": 0.95,
			"shoe_specular": 0.14,
			"cloth_roughness": 0.90,
			"cloth_specular": 0.19,
			"dorsal_ink": Color("#213B5C"),
			"dorsal_outline": Color("#F4F7FA"),
			"sleeve_end_x": 0.64,
			"shorts_bottom_y": 0.13,
			"socks_top_y": 0.13,
			"accessory_type": "pijama_sleep",
			"passive_title": "Cambio de carril ágil (+25%) y +50% en balones Barça",
			"capture_radius_mult": 1.0,
			"streak_step_reduction": 0,
			"lane_speed_mult": 1.25,
			"barca_ball_mult": 1.5,
			"starts_with_shield": false,
			"jump_mult": 1.0,
			"voley_ball_mult": 1.0,
			"food_mult": 1.0,
		},
		{
			"id": "miguel",
			"name": "MIGUEL",
			"number": 9,
			"dorsal": "MIGUEL 9",
			"kit_style": 3,
			"primary_color": Color("#107C10"),
			"secondary_color": Color("#52B043"),
			"skin_color": Color("#9E6B47"),
			"hair_color": Color("#141211"),
			"shirt_primary": Color("#1D2220"),
			"shirt_secondary": Color("#107C10"),
			"shirt_accent": Color("#52B043"),
			"shorts_color": Color("#1B201E"),
			"shorts_accent": Color("#52B043"),
			"sock_primary": Color("#141816"),
			"sock_secondary": Color("#52B043"),
			"shoe_primary": Color("#15181B"),
			"shoe_secondary": Color("#F2F4F8"),
			"shoe_accent": Color("#52B043"),
			"shoe_sole": Color("#52B043"),
			"shoe_roughness": 0.80,
			"shoe_specular": 0.24,
			"cloth_roughness": 0.87,
			"cloth_specular": 0.21,
			"dorsal_ink": Color("#52B043"),
			"dorsal_outline": Color("#0C120E"),
			"sleeve_end_x": 0.64,
			"shorts_bottom_y": 0.22,
			"socks_top_y": 0.22,
			"accessory_type": "xbox_gamer",
			"passive_title": "Empieza cada carrera con 1 Escudo activo",
			"capture_radius_mult": 1.0,
			"streak_step_reduction": 0,
			"lane_speed_mult": 1.0,
			"barca_ball_mult": 1.0,
			"starts_with_shield": true,
			"jump_mult": 1.0,
			"voley_ball_mult": 1.0,
			"food_mult": 1.0,
		},
		{
			"id": "joaquin",
			"name": "JOAQUIN",
			"number": 8,
			"dorsal": "JOAQUIN 8",
			"kit_style": 1,
			"primary_color": Color("#0077C8"),
			"secondary_color": Color("#F5C400"),
			"skin_color": Color("#E8BEA0"),
			"hair_color": Color("#3E2A19"),
			"shirt_primary": Color("#0077C8"),
			"shirt_secondary": Color("#F2F4F8"),
			"shirt_accent": Color("#F5C400"),
			"shorts_color": Color("#0B2545"),
			"shorts_accent": Color("#F5C400"),
			"sock_primary": Color("#F2F4F8"),
			"sock_secondary": Color("#0077C8"),
			"shoe_primary": Color("#F2F4F8"),
			"shoe_secondary": Color("#0077C8"),
			"shoe_accent": Color("#F5C400"),
			"shoe_sole": Color("#B87A3D"),
			"shoe_roughness": 0.80,
			"shoe_specular": 0.23,
			"cloth_roughness": 0.84,
			"cloth_specular": 0.22,
			"dorsal_ink": Color("#F5C400"),
			"dorsal_outline": Color("#081B33"),
			"sleeve_end_x": 0.34,
			"shorts_bottom_y": 0.70,
			"socks_top_y": 0.24,
			"accessory_type": "voley_a",
			"passive_title": "Salto +12% más alto y +50% en balones de Voley",
			"capture_radius_mult": 1.0,
			"streak_step_reduction": 0,
			"lane_speed_mult": 1.0,
			"barca_ball_mult": 1.0,
			"starts_with_shield": false,
			"jump_mult": 1.12,
			"voley_ball_mult": 1.5,
			"food_mult": 1.0,
		},
		{
			"id": "cartes",
			"name": "CARTES",
			"number": 11,
			"dorsal": "CARTES 11",
			"kit_style": 2,
			"primary_color": Color("#C62828"),
			"secondary_color": Color("#F5F5F5"),
			"skin_color": Color("#C28F66"),
			"hair_color": Color("#1A1715"),
			"shirt_primary": Color("#C62828"),
			"shirt_secondary": Color("#1F2428"),
			"shirt_accent": Color("#F5F5F5"),
			"shorts_color": Color("#1C2026"),
			"shorts_accent": Color("#C62828"),
			"sock_primary": Color("#20242A"),
			"sock_secondary": Color("#C62828"),
			"shoe_primary": Color("#181A1F"),
			"shoe_secondary": Color("#C62828"),
			"shoe_accent": Color("#F5F5F5"),
			"shoe_sole": Color("#E6E9EE"),
			"shoe_roughness": 0.81,
			"shoe_specular": 0.23,
			"cloth_roughness": 0.85,
			"cloth_specular": 0.22,
			"dorsal_ink": Color("#F5F5F5"),
			"dorsal_outline": Color("#12151A"),
			"sleeve_end_x": 0.34,
			"shorts_bottom_y": 0.70,
			"socks_top_y": 0.24,
			"accessory_type": "voley_b",
			"passive_title": "Pizzas y Burgers valen el doble (+10)",
			"capture_radius_mult": 1.0,
			"streak_step_reduction": 0,
			"lane_speed_mult": 1.0,
			"barca_ball_mult": 1.0,
			"starts_with_shield": false,
			"jump_mult": 1.0,
			"voley_ball_mult": 1.0,
			"food_mult": 2.0,
		},
	]


static func get_count() -> int:
	return get_roster().size()


static func get_character(index: int) -> Dictionary:
	var roster: Array[Dictionary] = get_roster()
	var safe_idx: int = posmod(index, roster.size())
	return roster[safe_idx]


static func find_index_by_id(char_id: String) -> int:
	var roster: Array[Dictionary] = get_roster()
	var target: String = char_id.to_lower()
	for i in range(roster.size()):
		if String(roster[i]["id"]) == target:
			return i
	return 0


# ==============================================================================
# CACHED PROCEDURAL MATTE TEXTURES (256x256, GENERATED ONCE)
# ==============================================================================

## Cached 256x256 matte textile micro-weave texture (R = weave luminance, G = roughness var, B = knit grain).
static func get_fabric_weave_texture() -> ImageTexture:
	if _cached_fabric_tex != null:
		return _cached_fabric_tex
	var s: int = 256
	var img := Image.create(s, s, false, Image.FORMAT_RGB8)
	for y in range(s):
		var wy: float = sin(float(y) * PI * 0.5)
		for x in range(s):
			var wx: float = sin(float(x) * PI * 0.5)
			var h: int = ((x * 73856093) ^ (y * 19349663)) & 0xFF
			var noise: float = float(h) / 255.0
			var checker: float = 0.5 + 0.5 * sin(float(x + y) * 1.5707963)
			var weave: float = clampf(0.91 + 0.045 * (wx * wy) + 0.03 * (noise - 0.5), 0.82, 1.0)
			var rough_v: float = clampf(0.84 + 0.08 * noise + 0.03 * checker, 0.80, 0.96)
			var heather: float = clampf(0.88 + 0.12 * noise, 0.78, 1.0)
			img.set_pixel(x, y, Color(weave, rough_v, heather, 1.0))
	img.generate_mipmaps()
	_cached_fabric_tex = ImageTexture.create_from_image(img)
	return _cached_fabric_tex


## Cached 256x256 soft plush/fleece matte texture for Carlos's slippers & sleeping cap.
static func get_plush_texture() -> ImageTexture:
	if _cached_plush_tex != null:
		return _cached_plush_tex
	var s: int = 256
	var img := Image.create(s, s, false, Image.FORMAT_RGB8)
	for y in range(s):
		for x in range(s):
			var h1: int = ((x * 374761393) ^ (y * 668265263)) & 0xFF
			var h2: int = (((x >> 1) * 1274126177) ^ ((y >> 1) * 2654435761)) & 0xFF
			var n: float = (float(h1) * 0.55 + float(h2) * 0.45) / 255.0
			var v: float = clampf(0.86 + 0.14 * n, 0.80, 1.0)
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	img.generate_mipmaps()
	_cached_plush_tex = ImageTexture.create_from_image(img)
	return _cached_plush_tex


## Cached 256x256 flush back dorsal print texture (character name + crisp athletic jersey number).
static func get_dorsal_texture(char_data: Dictionary) -> ImageTexture:
	var cid: String = String(char_data.get("id", "kito"))
	if _cached_dorsal_textures.has(cid):
		return _cached_dorsal_textures[cid] as ImageTexture

	var w: int = 256
	var h: int = 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var name_str: String = String(char_data.get("name", "KITO")).to_upper()
	var num_str: String = str(int(char_data.get("number", 10)))
	var ink: Color = char_data.get("dorsal_ink", Color("#EDBB00"))
	var outline: Color = char_data.get("dorsal_outline", Color("#071324"))

	# Top row: crisp character name
	var name_scale: int = 5 if name_str.length() <= 6 else 4
	_draw_bitmap_string(img, name_str, w / 2, 26, name_scale, 2, ink, outline)

	# Main center: large bold jersey number
	var num_scale: int = 18 if num_str.length() == 1 else 15
	_draw_bitmap_string(img, num_str, w / 2, 86, num_scale, 4, ink, outline)

	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cached_dorsal_textures[cid] = tex
	return tex


static func _draw_bitmap_string(
	img: Image,
	text: String,
	center_x: int,
	top_y: int,
	px_scale: int,
	outline_px: int,
	ink: Color,
	outline: Color
) -> void:
	var char_w: int = 5 * px_scale
	var spacing: int = px_scale
	var total_w: int = text.length() * char_w + maxi(0, text.length() - 1) * spacing
	var start_x: int = center_x - total_w / 2
	var img_w: int = img.get_width()
	var img_h: int = img.get_height()

	# Pass 1: crisp dark outline
	for ci in range(text.length()):
		var ch: String = text.substr(ci, 1)
		if not GLYPHS_5X7.has(ch):
			continue
		var rows: Array = GLYPHS_5X7[ch]
		var gx: int = start_x + ci * (char_w + spacing)
		for r in range(rows.size()):
			var row_s: String = String(rows[r])
			for c in range(row_s.length()):
				if row_s.substr(c, 1) != "1":
					continue
				var bx0: int = maxi(0, gx + c * px_scale - outline_px)
				var by0: int = maxi(0, top_y + r * px_scale - outline_px)
				var bx1: int = mini(img_w - 1, gx + (c + 1) * px_scale + outline_px - 1)
				var by1: int = mini(img_h - 1, top_y + (r + 1) * px_scale + outline_px - 1)
				for py in range(by0, by1 + 1):
					for px in range(bx0, bx1 + 1):
						img.set_pixel(px, py, Color(outline.r, outline.g, outline.b, 0.96))

	# Pass 2: solid bright jersey ink
	for ci in range(text.length()):
		var ch: String = text.substr(ci, 1)
		if not GLYPHS_5X7.has(ch):
			continue
		var rows: Array = GLYPHS_5X7[ch]
		var gx: int = start_x + ci * (char_w + spacing)
		for r in range(rows.size()):
			var row_s: String = String(rows[r])
			for c in range(row_s.length()):
				if row_s.substr(c, 1) != "1":
					continue
				var bx0: int = maxi(0, gx + c * px_scale)
				var by0: int = maxi(0, top_y + r * px_scale)
				var bx1: int = mini(img_w - 1, gx + (c + 1) * px_scale - 1)
				var by1: int = mini(img_h - 1, top_y + (r + 1) * px_scale - 1)
				for py in range(by0, by1 + 1):
					for px in range(bx0, bx1 + 1):
						img.set_pixel(px, py, Color(ink.r, ink.g, ink.b, 1.0))


# ==============================================================================
# OPAQUE MATTE PBR MATERIAL & ACCESSORY HELPERS
# ==============================================================================

static func make_opaque_pbr_mat(
	col: Color,
	roughness: float = 0.86,
	metallic: float = 0.0,
	specular: float = 0.22,
	use_fabric_tex: bool = true,
	use_plush_tex: bool = false
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mat.roughness = roughness
	mat.metallic = metallic
	mat.metallic_specular = specular
	if use_plush_tex:
		mat.albedo_texture = get_plush_texture()
	elif use_fabric_tex:
		mat.albedo_texture = get_fabric_weave_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


static func _add_part(
	parent: Node3D,
	mesh: Mesh,
	mat: Material,
	pos: Vector3,
	rot_deg: Vector3 = Vector3.ZERO,
	scl: Vector3 = Vector3.ONE
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if rot_deg != Vector3.ZERO:
		mi.rotation_degrees = rot_deg
	if scl != Vector3.ONE:
		mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


## Adds lightweight matte stylized sculpted hair cap over the bald Mixamo scalp so removing the cap looks natural.
static func _add_hair_cap(root: Node3D, hair_col: Color, style: String) -> void:
	var mat_hair := make_opaque_pbr_mat(hair_col, 0.88, 0.0, 0.16, true, false)

	var crown := SphereMesh.new()
	crown.radius = 0.098
	crown.height = 0.165
	crown.radial_segments = 16
	crown.rings = 10
	_add_part(root, crown, mat_hair, Vector3(0.0, 0.145, -0.014), Vector3(-8.0, 0.0, 0.0), Vector3(1.01, 0.90, 1.08))

	# Natural front hair tuft / fringe varying subtly by character
	var tuft := SphereMesh.new()
	tuft.radius = 0.056
	tuft.height = 0.064
	tuft.radial_segments = 12
	tuft.rings = 8
	match style:
		"kito":
			_add_part(root, tuft, mat_hair, Vector3(0.0, 0.188, 0.052), Vector3(18.0, 0.0, -8.0), Vector3(1.25, 0.72, 0.95))
			_add_part(root, tuft, mat_hair, Vector3(-0.042, 0.178, 0.042), Vector3(14.0, 0.0, 12.0), Vector3(0.85, 0.65, 0.85))
		"joaquin":
			_add_part(root, tuft, mat_hair, Vector3(0.015, 0.194, 0.046), Vector3(12.0, 0.0, -14.0), Vector3(1.30, 0.78, 0.95))
		"cartes":
			_add_part(root, tuft, mat_hair, Vector3(0.0, 0.190, 0.036), Vector3(6.0, 0.0, 0.0), Vector3(1.20, 0.75, 1.02))
		"miguel":
			_add_part(root, tuft, mat_hair, Vector3(0.0, 0.184, 0.044), Vector3(10.0, 0.0, 0.0), Vector3(1.18, 0.68, 0.92))
		_:
			_add_part(root, tuft, mat_hair, Vector3(0.0, 0.168, 0.045), Vector3(8.0, 0.0, 0.0), Vector3(1.12, 0.56, 0.84))


## Builds the Head-attached 3D accessory for the selected character (Mixamo Head bone space:
## +Y = up toward crown, +Z = forward toward face/forehead, -Z = back of head).
static func build_head_accessory(char_data: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "HeadAccessory"
	var acc_type: String = String(char_data.get("accessory_type", ""))
	var hair_col: Color = char_data.get("hair_color", Color("#1E1510"))

	match acc_type:
		"barca_hair":
			# KITO #10: uncovered natural dark hair (NO striped baseball cap!)
			_add_hair_cap(root, hair_col, "kito")

		"voley_a":
			# JOAQUÍN #8: sculpted warm brown hair + electric blue/white/yellow volleyball headband
			_add_hair_cap(root, hair_col, "joaquin")
			var mat_blue := make_opaque_pbr_mat(Color("#0077C8"), 0.86, 0.0, 0.20)
			var mat_yellow := make_opaque_pbr_mat(Color("#F5C400"), 0.84, 0.0, 0.22)
			var mat_white := make_opaque_pbr_mat(Color("#F2F4F8"), 0.86, 0.0, 0.20)

			var band := CylinderMesh.new()
			band.top_radius = 0.104
			band.bottom_radius = 0.103
			band.height = 0.036
			band.radial_segments = 20
			_add_part(root, band, mat_blue, Vector3(0.0, 0.150, 0.008), Vector3(-6.0, 0.0, 0.0), Vector3(0.98, 1.0, 1.07))

			var stripe_w := CylinderMesh.new()
			stripe_w.top_radius = 0.106
			stripe_w.bottom_radius = 0.106
			stripe_w.height = 0.009
			stripe_w.radial_segments = 20
			_add_part(root, stripe_w, mat_white, Vector3(0.0, 0.156, 0.008), Vector3(-6.0, 0.0, 0.0), Vector3(0.98, 1.0, 1.07))

			var stripe_y := CylinderMesh.new()
			stripe_y.top_radius = 0.106
			stripe_y.bottom_radius = 0.106
			stripe_y.height = 0.008
			stripe_y.radial_segments = 20
			_add_part(root, stripe_y, mat_yellow, Vector3(0.0, 0.142, 0.008), Vector3(-6.0, 0.0, 0.0), Vector3(0.98, 1.0, 1.07))

		"voley_b":
			# CARTES #11: dark hair + distinct crimson/black sport headband with rear tie tails
			_add_hair_cap(root, hair_col, "cartes")
			var mat_red := make_opaque_pbr_mat(Color("#C62828"), 0.86, 0.0, 0.20)
			var mat_blk := make_opaque_pbr_mat(Color("#1F2428"), 0.88, 0.0, 0.20)
			var mat_wht := make_opaque_pbr_mat(Color("#F5F5F5"), 0.86, 0.0, 0.20)

			var band := CylinderMesh.new()
			band.top_radius = 0.105
			band.bottom_radius = 0.104
			band.height = 0.032
			band.radial_segments = 20
			_add_part(root, band, mat_blk, Vector3(0.0, 0.152, 0.008), Vector3(-8.0, 0.0, 0.0), Vector3(0.98, 1.0, 1.07))

			var stripe_r := CylinderMesh.new()
			stripe_r.top_radius = 0.107
			stripe_r.bottom_radius = 0.107
			stripe_r.height = 0.014
			stripe_r.radial_segments = 20
			_add_part(root, stripe_r, mat_red, Vector3(0.0, 0.152, 0.008), Vector3(-8.0, 0.0, 0.0), Vector3(0.98, 1.0, 1.07))

			var knot := SphereMesh.new()
			knot.radius = 0.020
			knot.height = 0.034
			_add_part(root, knot, mat_red, Vector3(0.0, 0.148, -0.104))

			# Two distinct athletic headband tails hanging down the back of the head
			var tail := BoxMesh.new()
			tail.size = Vector3(0.018, 0.095, 0.008)
			_add_part(root, tail, mat_red, Vector3(-0.018, 0.104, -0.116), Vector3(14.0, 0.0, 14.0))
			_add_part(root, tail, mat_wht, Vector3(0.018, 0.108, -0.116), Vector3(16.0, 0.0, -16.0))

		"xbox_gamer":
			# MIGUEL #9: black hair + Xbox black gamer headset with subtle green LED ring (emission <= 1.2)
			_add_hair_cap(root, hair_col, "miguel")
			var mat_shell := make_opaque_pbr_mat(Color("#1A1E1C"), 0.56, 0.06, 0.28, false, false)
			var mat_pad := make_opaque_pbr_mat(Color("#101312"), 0.88, 0.0, 0.16, true, false)
			var mat_xbox_led := make_opaque_pbr_mat(Color("#52B043"), 0.35, 0.0, 0.26, false, false)
			mat_xbox_led.emission_enabled = true
			mat_xbox_led.emission = Color("#52B043")
			mat_xbox_led.emission_energy_multiplier = 1.05

			# Over-the-crown headset arch band (left to right over +Y crown)
			var arch := TorusMesh.new()
			arch.inner_radius = 0.098
			arch.outer_radius = 0.118
			arch.rings = 24
			arch.ring_segments = 10
			_add_part(root, arch, mat_shell, Vector3(0.0, 0.112, 0.002), Vector3(90.0, 0.0, 0.0), Vector3(1.06, 1.06, 1.05))

			var top_cushion := BoxMesh.new()
			top_cushion.size = Vector3(0.115, 0.020, 0.036)
			_add_part(root, top_cushion, mat_xbox_led, Vector3(0.0, 0.218, 0.002))

			# Over-ear cups on left (+X) & right (-X) ears with glowing Xbox green outer ring
			var cup := CylinderMesh.new()
			cup.top_radius = 0.048
			cup.bottom_radius = 0.048
			cup.height = 0.032
			cup.radial_segments = 18

			var pad := CylinderMesh.new()
			pad.top_radius = 0.052
			pad.bottom_radius = 0.052
			pad.height = 0.016
			pad.radial_segments = 18

			var led_ring := TorusMesh.new()
			led_ring.inner_radius = 0.030
			led_ring.outer_radius = 0.039
			led_ring.rings = 18
			led_ring.ring_segments = 8

			for side in [-1.0, 1.0]:
				_add_part(root, cup, mat_shell, Vector3(side * 0.106, 0.102, 0.004), Vector3(0.0, 0.0, 90.0))
				_add_part(root, pad, mat_pad, Vector3(side * 0.090, 0.102, 0.004), Vector3(0.0, 0.0, 90.0))
				_add_part(root, led_ring, mat_xbox_led, Vector3(side * 0.123, 0.102, 0.004), Vector3(0.0, 0.0, 90.0))

			# Sleek boom microphone curving toward left cheek/mouth
			var mic_arm := CylinderMesh.new()
			mic_arm.top_radius = 0.0045
			mic_arm.bottom_radius = 0.0055
			mic_arm.height = 0.115
			mic_arm.radial_segments = 8
			_add_part(root, mic_arm, mat_shell, Vector3(0.088, 0.072, 0.068), Vector3(68.0, -28.0, 0.0))

			var mic_tip := SphereMesh.new()
			mic_tip.radius = 0.011
			mic_tip.height = 0.022
			_add_part(root, mic_tip, mat_xbox_led, Vector3(0.056, 0.056, 0.118))

		"pijama_sleep":
			# CARLOS #7: soft brown hair + pointy sky-blue/white sleeping nightcap with white pom-pom
			# + pushed-up sleep mask resting across the forehead!
			_add_hair_cap(root, hair_col, "carlos")
			var mat_sky := make_opaque_pbr_mat(Color("#89B4D6"), 0.92, 0.0, 0.16, true, true)
			var mat_white := make_opaque_pbr_mat(Color("#F4F7FA"), 0.94, 0.0, 0.14, false, true)
			var mat_navy := make_opaque_pbr_mat(Color("#263C5A"), 0.88, 0.0, 0.18, true, false)

			# Soft cuffed brim around head
			var brim := CylinderMesh.new()
			brim.top_radius = 0.108
			brim.bottom_radius = 0.106
			brim.height = 0.044
			brim.radial_segments = 20
			_add_part(root, brim, mat_white, Vector3(0.0, 0.168, -0.002), Vector3(-16.0, 0.0, 0.0), Vector3(1.02, 1.0, 1.09))

			# Pointy striped sleeping cap body (segmented gentle backward droop)
			var seg1 := CylinderMesh.new()
			seg1.top_radius = 0.068
			seg1.bottom_radius = 0.104
			seg1.height = 0.115
			seg1.radial_segments = 18
			_add_part(root, seg1, mat_sky, Vector3(0.0, 0.228, -0.022), Vector3(-24.0, 0.0, 0.0))

			var seg2 := CylinderMesh.new()
			seg2.top_radius = 0.036
			seg2.bottom_radius = 0.066
			seg2.height = 0.110
			seg2.radial_segments = 16
			_add_part(root, seg2, mat_white, Vector3(0.0, 0.305, -0.075), Vector3(-48.0, 0.0, 0.0))

			var seg3 := CylinderMesh.new()
			seg3.top_radius = 0.010
			seg3.bottom_radius = 0.036
			seg3.height = 0.105
			seg3.radial_segments = 14
			_add_part(root, seg3, mat_sky, Vector3(0.0, 0.342, -0.155), Vector3(-78.0, 0.0, 0.0))

			# Fluffy white pom-pom dangling at tip of the nightcap
			var pom := SphereMesh.new()
			pom.radius = 0.034
			pom.height = 0.068
			pom.radial_segments = 14
			pom.rings = 10
			_add_part(root, pom, mat_white, Vector3(0.0, 0.345, -0.214))

			# Pushed-up plush sleep mask resting neatly on the forehead
			var mask_pad := BoxMesh.new()
			mask_pad.size = Vector3(0.132, 0.044, 0.020)
			_add_part(root, mask_pad, mat_navy, Vector3(0.0, 0.154, 0.106), Vector3(-16.0, 0.0, 0.0))

			var mask_trim := BoxMesh.new()
			mask_trim.size = Vector3(0.138, 0.010, 0.022)
			_add_part(root, mask_trim, mat_white, Vector3(0.0, 0.174, 0.102), Vector3(-16.0, 0.0, 0.0))

	return root


## Kept for compatibility with RunnerController attachment slots (no longer spawns floating neck props).
static func build_neck_accessory(_char_data: Dictionary) -> Node3D:
	return null


## Dorsal number & character name are now printed flush on the shirt fabric via shader/texture
## (zero floating chest patch and zero thick back boxes!).
static func build_dorsal_plaque(char_data: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "DorsalPlaque"
	root.set_meta("dorsal_text", String(char_data.get("dorsal", "KITO 10")))
	return root


## Builds ForeArm-attached athletic wristband for Joaquin #8 (right) and Cartes #11 (left).
static func build_wristband_accessory(char_data: Dictionary, side: String = "right") -> Node3D:
	var acc_type: String = String(char_data.get("accessory_type", ""))
	if acc_type == "voley_a" and side == "right":
		var root := Node3D.new()
		root.name = "WristbandVoleyA"
		var mat_blue := make_opaque_pbr_mat(Color("#0077C8"), 0.86, 0.0, 0.20)
		var mat_yellow := make_opaque_pbr_mat(Color("#F5C400"), 0.84, 0.0, 0.22)
		var band := CylinderMesh.new()
		band.top_radius = 0.046
		band.bottom_radius = 0.050
		band.height = 0.064
		band.radial_segments = 16
		_add_part(root, band, mat_blue, Vector3(0.0, 0.165, 0.0))
		var stripe := CylinderMesh.new()
		stripe.top_radius = 0.049
		stripe.bottom_radius = 0.051
		stripe.height = 0.014
		stripe.radial_segments = 16
		_add_part(root, stripe, mat_yellow, Vector3(0.0, 0.165, 0.0))
		return root

	if acc_type == "voley_b" and side == "left":
		var root_b := Node3D.new()
		root_b.name = "WristbandVoleyB"
		var mat_blk := make_opaque_pbr_mat(Color("#1F2428"), 0.88, 0.0, 0.18)
		var mat_red := make_opaque_pbr_mat(Color("#C62828"), 0.86, 0.0, 0.20)
		var band_b := CylinderMesh.new()
		band_b.top_radius = 0.046
		band_b.bottom_radius = 0.050
		band_b.height = 0.068
		band_b.radial_segments = 16
		_add_part(root_b, band_b, mat_blk, Vector3(0.0, 0.165, 0.0))
		var stripe_b := CylinderMesh.new()
		stripe_b.top_radius = 0.049
		stripe_b.bottom_radius = 0.051
		stripe_b.height = 0.018
		stripe_b.radial_segments = 16
		_add_part(root_b, stripe_b, mat_red, Vector3(0.0, 0.165, 0.0))
		return root_b

	return null


## Builds visible cushioned volleyball kneepads attached to LeftLeg / RightLeg bones
## (Mixamo Leg bone origin is at knee: +Y points down the shin, +Z points forward).
static func build_kneepad_accessory(char_data: Dictionary) -> Node3D:
	var acc_type: String = String(char_data.get("accessory_type", ""))
	if acc_type != "voley_a" and acc_type != "voley_b":
		return null

	var root := Node3D.new()
	root.name = "VolleyballKneepad"

	var is_voley_a: bool = (acc_type == "voley_a")
	var pad_col: Color = Color("#F2F4F8") if is_voley_a else Color("#C62828")
	var sleeve_col: Color = Color("#1B212A")
	var trim_col: Color = Color("#0077C8") if is_voley_a else Color("#F5F5F5")

	var mat_pad := make_opaque_pbr_mat(pad_col, 0.88, 0.0, 0.18, true, false)
	var mat_sleeve := make_opaque_pbr_mat(sleeve_col, 0.86, 0.0, 0.20, true, false)
	var mat_trim := make_opaque_pbr_mat(trim_col, 0.84, 0.0, 0.22, true, false)

	# Elastic knee compression sleeve
	var sleeve := CylinderMesh.new()
	sleeve.top_radius = 0.068
	sleeve.bottom_radius = 0.062
	sleeve.height = 0.135
	sleeve.radial_segments = 16
	_add_part(root, sleeve, mat_sleeve, Vector3(0.0, 0.018, 0.0))

	# Front rounded foam cushion pad
	var pad := SphereMesh.new()
	pad.radius = 0.062
	pad.height = 0.115
	pad.radial_segments = 14
	pad.rings = 8
	_add_part(root, pad, mat_pad, Vector3(0.0, 0.014, 0.044), Vector3.ZERO, Vector3(0.95, 1.0, 0.62))

	# Top trim stripe for sharp silhouette readability
	var trim := CylinderMesh.new()
	trim.top_radius = 0.070
	trim.bottom_radius = 0.069
	trim.height = 0.014
	trim.radial_segments = 16
	_add_part(root, trim, mat_trim, Vector3(0.0, -0.042, 0.0))

	return root


## Builds a minimalist compact Xbox-style gamer controller held in RightHand for Miguel #9.
static func build_hand_accessory(char_data: Dictionary) -> Node3D:
	var acc_type: String = String(char_data.get("accessory_type", ""))
	if acc_type != "xbox_gamer":
		return null

	var root := Node3D.new()
	root.name = "XboxMiniController"
	var mat_body := make_opaque_pbr_mat(Color("#1A1E1C"), 0.62, 0.05, 0.25, false, false)
	var mat_grip := make_opaque_pbr_mat(Color("#107C10"), 0.78, 0.0, 0.22, false, false)
	var mat_led := make_opaque_pbr_mat(Color("#52B043"), 0.35, 0.0, 0.26, false, false)
	mat_led.emission_enabled = true
	mat_led.emission = Color("#52B043")
	mat_led.emission_energy_multiplier = 1.0

	var center := BoxMesh.new()
	center.size = Vector3(0.078, 0.046, 0.022)
	_add_part(root, center, mat_body, Vector3(0.0, 0.082, 0.028), Vector3(12.0, 0.0, 0.0))

	var grip := CylinderMesh.new()
	grip.top_radius = 0.016
	grip.bottom_radius = 0.012
	grip.height = 0.054
	grip.radial_segments = 10
	_add_part(root, grip, mat_grip, Vector3(-0.040, 0.064, 0.028), Vector3(12.0, 0.0, 22.0))
	_add_part(root, grip, mat_grip, Vector3(0.040, 0.064, 0.028), Vector3(12.0, 0.0, -22.0))

	var guide_btn := SphereMesh.new()
	guide_btn.radius = 0.008
	guide_btn.height = 0.016
	_add_part(root, guide_btn, mat_led, Vector3(0.0, 0.088, 0.040))

	return root


## Builds rounded plush padded slippers for Carlos #7 on LeftFoot / RightFoot bones
## (Mixamo Foot bone: +Y points down-forward toward toes, +Z points up-forward).
static func build_foot_accessory(char_data: Dictionary) -> Node3D:
	var acc_type: String = String(char_data.get("accessory_type", ""))
	if acc_type != "pijama_sleep":
		return null

	var root := Node3D.new()
	root.name = "PlushSlipper"
	var mat_plush := make_opaque_pbr_mat(Color("#E3DFD6"), 0.95, 0.0, 0.12, false, true)
	var mat_trim := make_opaque_pbr_mat(Color("#263C5A"), 0.92, 0.0, 0.14, true, true)

	# Rounded plush toe puff covering the shoe front
	var toe_puff := SphereMesh.new()
	toe_puff.radius = 0.072
	toe_puff.height = 0.158
	toe_puff.radial_segments = 16
	toe_puff.rings = 10
	_add_part(root, toe_puff, mat_plush, Vector3(0.0, 0.142, 0.012), Vector3(6.0, 0.0, 0.0), Vector3(1.06, 1.05, 0.78))

	# Soft fleece collar band hugging the ankle opening
	var cuff := TorusMesh.new()
	cuff.inner_radius = 0.048
	cuff.outer_radius = 0.068
	cuff.rings = 16
	cuff.ring_segments = 8
	_add_part(root, cuff, mat_trim, Vector3(0.0, 0.048, 0.032), Vector3(-42.0, 0.0, 0.0))

	return root

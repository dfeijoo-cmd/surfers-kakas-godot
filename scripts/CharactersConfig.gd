extends RefCounted
class_name CharactersConfig

## Official 5-friend roster for Surfers Kaka's Edition V2 (Godot 4.8 Mobile Vulkan).
## Defines visual color accents, 3D BoneAttachment3D accessories (100% solid opaque PBR),
## back dorsal plaques, and gameplay passives for Kito, Carlos, Miguel, Joaquin, and Cartes.

const SAVE_PATH: String = "user://save.cfg"


static func get_roster() -> Array[Dictionary]:
	return [
		{
			"id": "kito",
			"name": "KITO",
			"number": 10,
			"dorsal": "KITO 10",
			"primary_color": Color("#5A8FE0"),
			"secondary_color": Color("#F5C542"),
			"accessory_type": "headband_barca",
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
			"primary_color": Color("#E84A4A"),
			"secondary_color": Color("#8E1B3A"),
			"accessory_type": "sport_sunglasses",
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
			"primary_color": Color("#A50044"),
			"secondary_color": Color("#004D98"),
			"accessory_type": "backwards_cap",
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
			"primary_color": Color("#38BDF8"),
			"secondary_color": Color("#FACC15"),
			"accessory_type": "headband_wristbands",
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
			"primary_color": Color("#374151"),
			"secondary_color": Color("#F59E0B"),
			"accessory_type": "beanie_headphones",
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


static func make_opaque_pbr_mat(
	col: Color,
	roughness: float = 0.48,
	metallic: float = 0.08,
	clearcoat: float = 0.0
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mat.roughness = roughness
	mat.metallic = metallic
	if clearcoat > 0.0:
		mat.clearcoat_enabled = true
		mat.clearcoat = clearcoat
		mat.clearcoat_roughness = 0.16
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


## Builds the Head-attached 3D accessory for the selected character (in Mixamo Head bone space:
## +Y = up toward crown, +Z = forward toward face/forehead, -Z = back of head).
static func build_head_accessory(char_data: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "HeadAccessory"
	var acc_type: String = String(char_data.get("accessory_type", ""))
	var primary: Color = char_data.get("primary_color", Color("#5A8FE0"))
	var secondary: Color = char_data.get("secondary_color", Color("#F5C542"))

	var mat_primary := make_opaque_pbr_mat(primary, 0.52, 0.08, 0.12)
	var mat_secondary := make_opaque_pbr_mat(secondary, 0.42, 0.18, 0.20)
	var mat_garnet := make_opaque_pbr_mat(Color("#A50044"), 0.50, 0.08)
	var mat_blue := make_opaque_pbr_mat(Color("#004D98"), 0.50, 0.08)

	match acc_type:
		"headband_barca":
			# KITO #10: golden/blaugrana athletic forehead headband with crisp front emblem
			var band := CylinderMesh.new()
			band.top_radius = 0.106
			band.bottom_radius = 0.105
			band.height = 0.042
			band.radial_segments = 20
			_add_part(root, band, mat_secondary, Vector3(0.0, 0.148, 0.018), Vector3(-6.0, 0.0, 0.0), Vector3(0.95, 1.0, 1.08))

			var stripe_blue := CylinderMesh.new()
			stripe_blue.top_radius = 0.109
			stripe_blue.bottom_radius = 0.109
			stripe_blue.height = 0.013
			stripe_blue.radial_segments = 20
			_add_part(root, stripe_blue, mat_blue, Vector3(0.0, 0.157, 0.018), Vector3(-6.0, 0.0, 0.0), Vector3(0.95, 1.0, 1.08))

			var stripe_garnet := CylinderMesh.new()
			stripe_garnet.top_radius = 0.109
			stripe_garnet.bottom_radius = 0.109
			stripe_garnet.height = 0.011
			stripe_garnet.radial_segments = 20
			_add_part(root, stripe_garnet, mat_garnet, Vector3(0.0, 0.139, 0.018), Vector3(-6.0, 0.0, 0.0), Vector3(0.95, 1.0, 1.08))

			var knot := BoxMesh.new()
			knot.size = Vector3(0.055, 0.032, 0.025)
			_add_part(root, knot, mat_secondary, Vector3(0.0, 0.146, -0.098), Vector3(8.0, 0.0, 0.0))

		"sport_sunglasses":
			# CARLOS #7: sleek dark wrap-around sports sunglasses with crimson frame accents
			var mat_lens := make_opaque_pbr_mat(Color(0.05, 0.06, 0.09), 0.06, 0.85, 1.0)
			var mat_frame := make_opaque_pbr_mat(Color(0.10, 0.11, 0.14), 0.28, 0.45, 0.45)

			var bridge := BoxMesh.new()
			bridge.size = Vector3(0.146, 0.014, 0.018)
			_add_part(root, bridge, mat_primary, Vector3(0.0, 0.122, 0.124))

			var lens_box := BoxMesh.new()
			lens_box.size = Vector3(0.064, 0.038, 0.016)
			_add_part(root, lens_box, mat_lens, Vector3(-0.038, 0.106, 0.124), Vector3(0.0, 11.0, 0.0))
			_add_part(root, lens_box, mat_lens, Vector3(0.038, 0.106, 0.124), Vector3(0.0, -11.0, 0.0))

			var rim_box := BoxMesh.new()
			rim_box.size = Vector3(0.069, 0.044, 0.012)
			_add_part(root, rim_box, mat_frame, Vector3(-0.038, 0.106, 0.118), Vector3(0.0, 11.0, 0.0))
			_add_part(root, rim_box, mat_frame, Vector3(0.038, 0.106, 0.118), Vector3(0.0, -11.0, 0.0))

			var temple := BoxMesh.new()
			temple.size = Vector3(0.011, 0.014, 0.135)
			_add_part(root, temple, mat_primary, Vector3(-0.078, 0.112, 0.056))
			_add_part(root, temple, mat_primary, Vector3(0.078, 0.112, 0.056))

		"backwards_cap":
			# MIGUEL #9: urban Blaugrana snapback cap worn backwards (visor pointing -Z)
			var dome := SphereMesh.new()
			dome.radius = 0.112
			dome.height = 0.165
			dome.radial_segments = 18
			dome.rings = 10
			_add_part(root, dome, mat_primary, Vector3(0.0, 0.168, 0.008), Vector3(-6.0, 0.0, 0.0), Vector3(1.0, 0.88, 1.08))

			var cap_band := CylinderMesh.new()
			cap_band.top_radius = 0.113
			cap_band.bottom_radius = 0.112
			cap_band.height = 0.032
			cap_band.radial_segments = 20
			_add_part(root, cap_band, mat_secondary, Vector3(0.0, 0.148, 0.008), Vector3(-6.0, 0.0, 0.0), Vector3(1.0, 1.0, 1.08))

			# Flat urban brim facing backwards (-Z)
			var brim := BoxMesh.new()
			brim.size = Vector3(0.165, 0.014, 0.125)
			_add_part(root, brim, mat_secondary, Vector3(0.0, 0.138, -0.118), Vector3(9.0, 0.0, 0.0))

			# Top button + front snapback strap detail
			var btn := SphereMesh.new()
			btn.radius = 0.015
			btn.height = 0.016
			_add_part(root, btn, make_opaque_pbr_mat(Color("#F5C542"), 0.30, 0.55), Vector3(0.0, 0.236, 0.004))

			var strap := BoxMesh.new()
			strap.size = Vector3(0.068, 0.018, 0.014)
			_add_part(root, strap, make_opaque_pbr_mat(Color("#F5C542"), 0.45, 0.20), Vector3(0.0, 0.146, 0.122))

		"headband_wristbands":
			# JOAQUIN #8: celeste volleyball athletic headband with yellow stripe
			var band_v := CylinderMesh.new()
			band_v.top_radius = 0.106
			band_v.bottom_radius = 0.105
			band_v.height = 0.044
			band_v.radial_segments = 20
			_add_part(root, band_v, mat_primary, Vector3(0.0, 0.148, 0.018), Vector3(-6.0, 0.0, 0.0), Vector3(0.95, 1.0, 1.08))

			var trim_y := CylinderMesh.new()
			trim_y.top_radius = 0.109
			trim_y.bottom_radius = 0.109
			trim_y.height = 0.012
			trim_y.radial_segments = 20
			_add_part(root, trim_y, mat_secondary, Vector3(0.0, 0.148, 0.018), Vector3(-6.0, 0.0, 0.0), Vector3(0.95, 1.0, 1.08))

		"beanie_headphones":
			# CARTES #11: dark graphite cuffed beanie (headphones attach to Neck/Spine2 below)
			var mat_beanie := make_opaque_pbr_mat(Color("#262D38"), 0.86, 0.04)
			var mat_cuff := make_opaque_pbr_mat(Color("#1B212A"), 0.90, 0.04)

			var beanie_crown := SphereMesh.new()
			beanie_crown.radius = 0.114
			beanie_crown.height = 0.205
			beanie_crown.radial_segments = 18
			beanie_crown.rings = 10
			_add_part(root, beanie_crown, mat_beanie, Vector3(0.0, 0.184, 0.004), Vector3(-10.0, 0.0, 0.0), Vector3(0.98, 0.96, 1.08))

			var cuff := CylinderMesh.new()
			cuff.top_radius = 0.116
			cuff.bottom_radius = 0.112
			cuff.height = 0.052
			cuff.radial_segments = 20
			_add_part(root, cuff, mat_cuff, Vector3(0.0, 0.150, 0.010), Vector3(-10.0, 0.0, 0.0), Vector3(1.0, 1.0, 1.10))

			# Small golden woven label patch on beanie cuff
			var patch := BoxMesh.new()
			patch.size = Vector3(0.042, 0.022, 0.012)
			_add_part(root, patch, mat_secondary, Vector3(0.046, 0.148, 0.118), Vector3(0.0, 22.0, 0.0))

	return root


## Builds Neck-attached headphones for Cartes #11 resting around the neck/collarbone.
static func build_neck_accessory(char_data: Dictionary) -> Node3D:
	var acc_type: String = String(char_data.get("accessory_type", ""))
	if acc_type != "beanie_headphones":
		return null

	var root := Node3D.new()
	root.name = "NeckHeadphones"
	var mat_dark := make_opaque_pbr_mat(Color("#1C212A"), 0.34, 0.55, 0.42)
	var mat_gold := make_opaque_pbr_mat(Color("#F59E0B"), 0.26, 0.72, 0.50)
	var mat_pad := make_opaque_pbr_mat(Color("#111318"), 0.80, 0.05)

	# Curved neckband arch around the back of the neck
	var neck_arch := TorusMesh.new()
	neck_arch.inner_radius = 0.072
	neck_arch.outer_radius = 0.094
	neck_arch.rings = 18
	neck_arch.ring_segments = 8
	_add_part(root, neck_arch, mat_dark, Vector3(0.0, -0.012, -0.008), Vector3(16.0, 0.0, 0.0), Vector3(1.05, 1.0, 1.02))

	# Twin over-ear cups resting on front-left and front-right collarbones
	var cup := CylinderMesh.new()
	cup.top_radius = 0.042
	cup.bottom_radius = 0.042
	cup.height = 0.030
	cup.radial_segments = 16

	var ring := CylinderMesh.new()
	ring.top_radius = 0.032
	ring.bottom_radius = 0.032
	ring.height = 0.034
	ring.radial_segments = 16

	var cushion := CylinderMesh.new()
	cushion.top_radius = 0.044
	cushion.bottom_radius = 0.044
	cushion.height = 0.014
	cushion.radial_segments = 16

	for side in [-1.0, 1.0]:
		var pos := Vector3(side * 0.088, -0.025, 0.068)
		var rot := Vector3(72.0, side * -28.0, side * 18.0)
		_add_part(root, cup, mat_dark, pos, rot)
		_add_part(root, ring, mat_gold, pos, rot)
		_add_part(root, cushion, mat_pad, pos + Vector3(0.0, 0.0, -0.012), rot)

	return root


## Builds a ForeArm-attached wristband for Joaquin #8 (Mixamo ForeArm +Y points along arm to wrist).
static func build_wristband_accessory(char_data: Dictionary) -> Node3D:
	var acc_type: String = String(char_data.get("accessory_type", ""))
	if acc_type != "headband_wristbands":
		return null

	var root := Node3D.new()
	root.name = "Wristband"
	var primary: Color = char_data.get("primary_color", Color("#38BDF8"))
	var secondary: Color = char_data.get("secondary_color", Color("#FACC15"))

	var mat_primary := make_opaque_pbr_mat(primary, 0.65, 0.04)
	var mat_secondary := make_opaque_pbr_mat(secondary, 0.55, 0.08)

	var band := CylinderMesh.new()
	band.top_radius = 0.046
	band.bottom_radius = 0.050
	band.height = 0.068
	band.radial_segments = 16
	_add_part(root, band, mat_primary, Vector3(0.0, 0.165, 0.0))

	var stripe := CylinderMesh.new()
	stripe.top_radius = 0.049
	stripe.bottom_radius = 0.051
	stripe.height = 0.014
	stripe.radial_segments = 16
	_add_part(root, stripe, mat_secondary, Vector3(0.0, 0.165, 0.0))

	return root


## Builds the Spine2 back dorsal plate + crisp Label3D ("KITO 10", etc.) facing behind the runner,
## plus subtle front chest accent badge so character identity reads from both Menu & Gameplay angles.
static func build_dorsal_plaque(char_data: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "DorsalPlaque"

	var primary: Color = char_data.get("primary_color", Color("#5A8FE0"))
	var secondary: Color = char_data.get("secondary_color", Color("#F5C542"))
	var dorsal_text: String = String(char_data.get("dorsal", "KITO 10"))
	var name_text: String = String(char_data.get("name", "KITO"))
	var num_text: String = "#%d" % int(char_data.get("number", 10))

	var mat_plate := make_opaque_pbr_mat(primary.darkened(0.28), 0.42, 0.18, 0.18)
	var mat_border := make_opaque_pbr_mat(secondary, 0.30, 0.45, 0.35)
	var mat_chest := make_opaque_pbr_mat(primary, 0.44, 0.12, 0.15)

	# Back jersey dorsal plate (attached to Spine2; faces -Z in model space = +Z toward chase camera)
	var back_anchor := Node3D.new()
	back_anchor.name = "BackDorsalAnchor"
	back_anchor.position = Vector3(0.0, 0.055, -0.145)
	back_anchor.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	root.add_child(back_anchor)

	var frame_box := BoxMesh.new()
	frame_box.size = Vector3(0.275, 0.235, 0.014)
	_add_part(back_anchor, frame_box, mat_border, Vector3(0.0, 0.0, 0.0))

	var inner_box := BoxMesh.new()
	inner_box.size = Vector3(0.252, 0.212, 0.018)
	_add_part(back_anchor, inner_box, mat_plate, Vector3(0.0, 0.0, 0.003))

	var lbl_name := Label3D.new()
	lbl_name.name = "DorsalName"
	lbl_name.text = name_text
	lbl_name.font_size = 44
	lbl_name.outline_size = 10
	lbl_name.outline_modulate = Color(0.04, 0.06, 0.10, 1.0)
	lbl_name.modulate = Color(1.0, 0.98, 0.92, 1.0)
	lbl_name.shaded = false
	lbl_name.double_sided = false
	lbl_name.pixel_size = 0.00115
	lbl_name.position = Vector3(0.0, 0.056, 0.015)
	back_anchor.add_child(lbl_name)

	var lbl_num := Label3D.new()
	lbl_num.name = "DorsalNumber"
	lbl_num.text = str(int(char_data.get("number", 10)))
	lbl_num.font_size = 96
	lbl_num.outline_size = 14
	lbl_num.outline_modulate = Color(0.04, 0.06, 0.10, 1.0)
	lbl_num.modulate = secondary.lightened(0.22)
	lbl_num.shaded = false
	lbl_num.double_sided = false
	lbl_num.pixel_size = 0.00125
	lbl_num.position = Vector3(0.0, -0.032, 0.015)
	back_anchor.add_child(lbl_num)

	# Keep single-line dorsal metadata tag for debug inspection
	back_anchor.set_meta("dorsal_text", dorsal_text)

	# Front chest team crest & athletic stripe accent (reads crisply in Menu hero front view)
	var front_anchor := Node3D.new()
	front_anchor.name = "FrontCrestAnchor"
	front_anchor.position = Vector3(0.0, 0.068, 0.132)
	root.add_child(front_anchor)

	var stripe_box := BoxMesh.new()
	stripe_box.size = Vector3(0.24, 0.036, 0.014)
	_add_part(front_anchor, stripe_box, mat_chest, Vector3(0.0, 0.020, 0.0))

	var accent_line := BoxMesh.new()
	accent_line.size = Vector3(0.245, 0.012, 0.016)
	_add_part(front_anchor, accent_line, mat_border, Vector3(0.0, -0.002, 0.002))

	var chest_lbl := Label3D.new()
	chest_lbl.name = "ChestTag"
	chest_lbl.text = "%s %s" % [name_text, num_text]
	chest_lbl.font_size = 32
	chest_lbl.outline_size = 8
	chest_lbl.outline_modulate = Color(0.04, 0.06, 0.10, 1.0)
	chest_lbl.modulate = Color(1.0, 0.96, 0.86, 1.0)
	chest_lbl.shaded = false
	chest_lbl.double_sided = false
	chest_lbl.pixel_size = 0.00095
	chest_lbl.position = Vector3(0.0, 0.020, 0.012)
	front_anchor.add_child(chest_lbl)

	return root

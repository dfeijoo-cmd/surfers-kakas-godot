extends RefCounted
class_name CharactersConfig

## Official 5-friend roster & centralized Los Kaka's quotes pool for
## Surfers Kaka's Edition V2 (Godot 4.8 Mobile Vulkan).
## All characters currently use the clean original Mixamo runner_run.fbx with
## optional `model_path` ready to plug in dedicated Mixamo FBX models later.

const SAVE_PATH: String = "user://save.cfg"
const DEFAULT_MODEL_PATH: String = "res://assets/models/runner_run.fbx"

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
	"¡NO ESTÁS WASHED!",
	"¡DALE KAKA'S!",
]

const SKY_ACTION_QUOTES: PackedStringArray = [
	"¡LA GORDA!",
	"¡ME DA UNA PORFA!",
	"Frau Claudia me llamo yo!",
	"¡VISCA EL BARÇA!",
	"¡NO ESTÁS WASHED!",
	"¡DALE KAKA'S!",
]

const GAME_OVER_QUOTES: PackedStringArray = [
	"¡LA GORDA!",
	"¡ME DA UNA PORFA!",
	"Frau Claudia me llamo yo!",
	"¡VISCA EL BARÇA!",
]

const GRADE_SEVEN_QUOTES: PackedStringArray = [
	"Frau Claudia me llamo yo!",
	"¡LA GORDA!",
	"¡ME DA UNA PORFA!",
	"¡VISCA EL BARÇA!",
]


static func get_classic_quotes() -> PackedStringArray:
	return CLASSIC_QUOTES


static func get_streak_quote(index: int) -> String:
	return STREAK_EVENT_QUOTES[posmod(index, STREAK_EVENT_QUOTES.size())]


static func get_sky_action_quote(index: int) -> String:
	return SKY_ACTION_QUOTES[posmod(index, SKY_ACTION_QUOTES.size())]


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
			"model_path": DEFAULT_MODEL_PATH,
			"primary_color": Color("#004D98"),
			"secondary_color": Color("#EDBB00"),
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
			"model_path": DEFAULT_MODEL_PATH,
			"primary_color": Color("#38BDF8"),
			"secondary_color": Color("#F4F7FA"),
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
			"model_path": DEFAULT_MODEL_PATH,
			"primary_color": Color("#107C10"),
			"secondary_color": Color("#52B043"),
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
			"model_path": DEFAULT_MODEL_PATH,
			"primary_color": Color("#0077C8"),
			"secondary_color": Color("#F5C400"),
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
			"model_path": DEFAULT_MODEL_PATH,
			"primary_color": Color("#C62828"),
			"secondary_color": Color("#F5F5F5"),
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

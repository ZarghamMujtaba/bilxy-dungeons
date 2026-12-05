extends RefCounted
## Shared settings, random world/house placement, Bounce Back state, and JSON Save/Continue.
## Other scripts use it with:  const GameState = preload("game_state.gd")

const CHARACTERS_DIR := "res://assets/Characters/Characters/glTF/"
const HEROES_DIR := "res://assets/new assets/bilxydungeons_3d_heroes/models/"
const NATURE_DIR := "res://assets/Stylized Nature MegaKit[Standard]/glTF/"
const VILLAGE_DIR := "res://assets/Village_Builder_Free/Village_Builder/glTF/"
const MEDIEVAL_DIR := "res://assets/Medieval Village MegaKit[Standard]/Medieval Village MegaKit[Standard]/glTF/"
const DUNGEON_DIR := "res://assets/Low_Poly_Dungeon_1.1/glb/"
const GOBLIN_DIR := "res://assets/byndwalker_goblin_camp_free/Free/GLB/"

const SAVE_PATH := "user://save_game.json"
const PROGRESS_PATH := "user://progression.json"
const PLAYER_CHARACTERS := [
	"Male Survivor",
	"Male Knight",
	"Male Wanderer",
	"Female Survivor",
	"Female Knight",
	"Female Wanderer",
]
const HERO_FILES := {
	"Male Survivor": "hero_male_survivor.glb",
	"Male Knight": "hero_male_knight.glb",
	"Male Wanderer": "hero_male_wanderer.glb",
	"Female Survivor": "hero_female_survivor.glb",
	"Female Knight": "hero_female_knight.glb",
	"Female Wanderer": "hero_female_wanderer.glb",
}

const ZOMBIES := {
	"Zombie_Basic": [1.0, 1.0],
	"Zombie_Arm": [1.0, 1.0],
	"Zombie_Chubby": [1.7, 0.8],
	"Zombie_Ribcage": [0.7, 1.15],
}

const HOUSE_CLEAR_RADIUS := 6.0

static var current_level := 1 ## 1 = Jungle House, 2 = The Teacher's Hollow
static var dungeon1_completed := false
static var skip_splash_once := false
static var character := "Male Survivor"
static var with_weapon := false
static var cache: Array = []

# ---------------------------------------------------------------- Level 2 State ("The Teacher's Hollow")
static var l2_cat_briefed := false
static var l2_teacher_met := false
static var l2_has_magic_stick := false
static var l2_has_fire_sword := false
static var l2_has_lantern := false
static var l2_has_potion_bench := false
static var l2_potion_bench_pos := Vector3.ZERO
static var l2_spells_learned := false
static var l2_crystals_found := 0
static var l2_collected_crystals: Dictionary = {} ## crystal_id -> true
static var l2_skeleton_kills := 0
static var l2_portal_built := false
static var l2_start_pos := Vector3(-760.0, 0.0, 760.0)
static var l2_teacher_pos := Vector3(-420.0, 0.0, 420.0)
static var l2_castle_pos := Vector3(680.0, 0.0, -680.0)
static var l2_castle_door_pos := Vector3(680.0, 0.0, -650.0)
static var l2_portal_pos := Vector3(680.0, 0.05, -692.0)
static var l2_outpost_positions: Array[Vector3] = [
	Vector3(-560.0, 0.0, 560.0),
	Vector3(-300.0, 0.0, 300.0),
	Vector3(-80.0, 0.0, 80.0),
	Vector3(160.0, 0.0, -160.0),
	Vector3(380.0, 0.0, -380.0),
	Vector3(540.0, 0.0, -540.0),
]
static var l2_crystal_positions: Array[Vector3] = []

# ---------------------------------------------------------------- Random World & House Placement
static var world_seed := 0
static var house_pos := Vector3(0.0, 0.0, -24.0)

# ---------------------------------------------------------------- Level 1 state (persists on Bounce Back & Save)
static var wood := 0
static var stone := 0

static var bench_crafted := true
static var bench_pos := Vector3(-1.15, 0.0, -25.25)

static var has_axe := false
static var has_hammer := false
static var has_pickaxe := false
static var has_torch := false
static var torch_lit := false
static var equipped_slot := 0 ## 0 = Hands, 1 = Axe, 2 = Hammer, 3 = Pickaxe

static var house_tier := 0 ## 0 = Not built, 1..7 = Night-by-night upgrade tiers
static var kills := 0

static var bounce_back_active := false
static var resume_from_save := false
static var saved_day_number := 1
static var saved_night_number := 0
static var saved_time_of_day := 0.28
static var saved_is_night := false
static var saved_hero_pos := Vector3(0.0, 1.5, 0.0)
static var saved_hero_yaw := 0.0
static var saved_cam_yaw := 0.0
static var saved_hero_hp := 100.0
static var saved_house_hp := 120.0
static var saved_door_open := true
static var depleted_ids: Dictionary = {} ## node_id -> true

static var times_bounced_back := 0
static var continues_used := 0
static var total_wood_gathered := 0
static var total_stone_gathered := 0


static func ensure_world_randomized() -> void:
	if world_seed == 0:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		world_seed = rng.randi_range(1000, 2000000000)
		var angle := rng.randf() * TAU
		var dist := rng.randf_range(22.0, 75.0)
		house_pos = Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
	bench_crafted = true
	bench_pos = house_pos + Vector3(-1.15, 0.0, -1.25)


static func reset_level_state() -> void:
	current_level = 1
	world_seed = 0
	ensure_world_randomized()
	wood = 0
	stone = 0
	bench_crafted = true
	bench_pos = house_pos + Vector3(-1.15, 0.0, -1.25)
	has_axe = false
	has_hammer = false
	has_pickaxe = false
	has_torch = false
	torch_lit = false
	equipped_slot = 0
	house_tier = 0
	kills = 0
	bounce_back_active = false
	resume_from_save = false
	saved_day_number = 1
	saved_night_number = 0
	saved_time_of_day = 0.28
	saved_is_night = false
	saved_hero_pos = Vector3(0.0, 1.5, 0.0)
	saved_hero_yaw = 0.0
	saved_cam_yaw = 0.0
	saved_hero_hp = 100.0
	saved_house_hp = 120.0
	saved_door_open = true
	depleted_ids.clear()
	times_bounced_back = 0
	continues_used = 0
	total_wood_gathered = 0
	total_stone_gathered = 0
	_clear_level2_fields()


static func _clear_level2_fields() -> void:
	l2_cat_briefed = false
	l2_teacher_met = false
	l2_has_magic_stick = false
	l2_has_fire_sword = false
	l2_has_lantern = false
	l2_has_potion_bench = false
	l2_potion_bench_pos = Vector3.ZERO
	l2_spells_learned = false
	l2_crystals_found = 0
	l2_collected_crystals.clear()
	l2_skeleton_kills = 0
	l2_portal_built = false
	l2_start_pos = Vector3(-760.0, 0.0, 760.0)
	l2_teacher_pos = Vector3(-420.0, 0.0, 420.0)
	l2_castle_pos = Vector3(680.0, 0.0, -680.0)
	l2_castle_door_pos = Vector3(680.0, 0.0, -656.0)
	l2_portal_pos = Vector3(680.0, 0.05, -688.0)
	l2_crystal_positions.clear()


static func reset_level2_state(carry_from_l1: bool = false) -> void:
	var prev_wood := wood
	var prev_stone := stone
	var prev_axe := has_axe
	var prev_hammer := has_hammer
	var prev_pick := has_pickaxe
	var prev_torch := has_torch
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	world_seed = rng.randi_range(1000, 2000000000)
	current_level = 2
	_clear_level2_fields()
	l2_crystal_positions = [
		Vector3(-420.0, 0.0, 740.0),
		Vector3(-560.0, 0.0, 140.0),
		Vector3(110.0, 0.0, 290.0),
		Vector3(-40.0, 0.0, -410.0),
		Vector3(672.5, 0.25, -684.0),
	]
	if carry_from_l1:
		wood = maxi(prev_wood, 12)
		stone = maxi(prev_stone, 8)
		has_axe = prev_axe
		has_hammer = prev_hammer
		has_pickaxe = prev_pick
		has_torch = prev_torch
	else:
		wood = 10
		stone = 6
		has_axe = true
		has_hammer = true
		has_pickaxe = true
		has_torch = true
	torch_lit = false
	equipped_slot = 1 if has_axe else 0
	kills = 0
	bounce_back_active = false
	resume_from_save = false
	saved_day_number = 8
	saved_night_number = 7
	saved_time_of_day = 0.28
	saved_is_night = false
	saved_hero_pos = l2_start_pos + Vector3(0.0, 1.5, 0.0)
	saved_hero_yaw = 0.0
	saved_cam_yaw = 0.0
	saved_hero_hp = 100.0
	depleted_ids.clear()


static func prepare_bounce_back(day_num: int, night_num: int, is_night: bool, kill_count: int) -> void:
	bounce_back_active = true
	resume_from_save = false
	times_bounced_back += 1
	kills = kill_count
	if is_night and night_num > 0:
		saved_day_number = night_num
		saved_night_number = night_num - 1
	else:
		saved_day_number = maxi(day_num, 1)
		saved_night_number = maxi(night_num, 0)


# ---------------------------------------------------------------- Save / Continue (JSON)

static func has_save_file() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


static func save_progression() -> void:
	var f := FileAccess.open(PROGRESS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"dungeon1_completed": dungeon1_completed}))
		f.close()


static func load_progression() -> void:
	if not FileAccess.file_exists(PROGRESS_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PROGRESS_PATH))
	if parsed is Dictionary:
		dungeon1_completed = dungeon1_completed or bool((parsed as Dictionary).get("dungeon1_completed", false))


static func delete_save_file() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


static func get_save_summary() -> Dictionary:
	if not has_save_file():
		return {}
	var txt := FileAccess.get_file_as_string(SAVE_PATH)
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


static func save_to_disk(extra: Dictionary) -> bool:
	var data := {
		"current_level": current_level,
		"character": character,
		"world_seed": world_seed,
		"house_pos": [house_pos.x, house_pos.y, house_pos.z],
		"bench_pos": [bench_pos.x, bench_pos.y, bench_pos.z],
		"wood": wood,
		"stone": stone,
		"bench_crafted": bench_crafted,
		"has_axe": has_axe,
		"has_hammer": has_hammer,
		"has_pickaxe": has_pickaxe,
		"has_torch": has_torch,
		"torch_lit": torch_lit,
		"equipped_slot": equipped_slot,
		"house_tier": house_tier,
		"kills": kills,
		"times_bounced_back": times_bounced_back,
		"continues_used": continues_used,
		"total_wood_gathered": total_wood_gathered,
		"total_stone_gathered": total_stone_gathered,
		"depleted_ids": depleted_ids.keys(),
		"day_number": int(extra.get("day_number", 1)),
		"current_night": int(extra.get("current_night", 0)),
		"time_of_day": float(extra.get("time_of_day", 0.28)),
		"is_night": bool(extra.get("is_night", false)),
		"hero_pos": extra.get("hero_pos", [0.0, 1.5, 0.0]),
		"hero_yaw": float(extra.get("hero_yaw", 0.0)),
		"cam_yaw": float(extra.get("cam_yaw", 0.0)),
		"hero_hp": float(extra.get("hero_hp", 100.0)),
		"house_hp": float(extra.get("house_hp", 120.0)),
		"door_open": bool(extra.get("door_open", true)),
		"l2_teacher_met": l2_teacher_met,
		"l2_has_magic_stick": l2_has_magic_stick,
		"l2_has_fire_sword": l2_has_fire_sword,
		"l2_has_lantern": l2_has_lantern,
		"l2_has_potion_bench": l2_has_potion_bench,
		"l2_potion_bench_pos": [l2_potion_bench_pos.x, l2_potion_bench_pos.y, l2_potion_bench_pos.z],
		"l2_spells_learned": l2_spells_learned,
		"l2_crystals_found": l2_crystals_found,
		"l2_collected_crystals": l2_collected_crystals.keys(),
		"l2_skeleton_kills": l2_skeleton_kills,
		"l2_portal_built": l2_portal_built,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	return true


static func load_from_disk() -> bool:
	var d := get_save_summary()
	if d.is_empty():
		return false
	current_level = int(d.get("current_level", 1))
	character = String(d.get("character", "Male Survivor"))
	if not HERO_FILES.has(character):
		character = "Male Survivor"
	world_seed = int(d.get("world_seed", 12345))
	var hp_arr: Array = d.get("house_pos", [0.0, 0.0, -24.0])
	house_pos = Vector3(float(hp_arr[0]), float(hp_arr[1]), float(hp_arr[2]))
	bench_crafted = true
	bench_pos = house_pos + Vector3(-1.15, 0.0, -1.25)

	wood = int(d.get("wood", 0))
	stone = int(d.get("stone", 0))
	has_axe = bool(d.get("has_axe", false))
	has_hammer = bool(d.get("has_hammer", false))
	has_pickaxe = bool(d.get("has_pickaxe", false))
	has_torch = bool(d.get("has_torch", false))
	torch_lit = bool(d.get("torch_lit", false))
	equipped_slot = int(d.get("equipped_slot", 0))
	house_tier = int(d.get("house_tier", 0))
	kills = int(d.get("kills", 0))
	times_bounced_back = int(d.get("times_bounced_back", 0))
	continues_used = int(d.get("continues_used", 0))
	total_wood_gathered = int(d.get("total_wood_gathered", 0))
	total_stone_gathered = int(d.get("total_stone_gathered", 0))

	depleted_ids.clear()
	for id_str in d.get("depleted_ids", []):
		depleted_ids[String(id_str)] = true

	saved_day_number = int(d.get("day_number", 1))
	saved_night_number = int(d.get("current_night", 0))
	saved_time_of_day = float(d.get("time_of_day", 0.28))
	saved_is_night = bool(d.get("is_night", false))
	var p_arr: Array = d.get("hero_pos", [0.0, 1.5, 0.0])
	saved_hero_pos = Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
	saved_hero_yaw = float(d.get("hero_yaw", 0.0))
	saved_cam_yaw = float(d.get("cam_yaw", 0.0))
	saved_hero_hp = float(d.get("hero_hp", 100.0))
	saved_house_hp = float(d.get("house_hp", 120.0))
	saved_door_open = bool(d.get("door_open", true))

	l2_teacher_met = bool(d.get("l2_teacher_met", false))
	l2_has_magic_stick = bool(d.get("l2_has_magic_stick", false))
	l2_has_fire_sword = bool(d.get("l2_has_fire_sword", false))
	l2_has_lantern = bool(d.get("l2_has_lantern", false))
	l2_has_potion_bench = bool(d.get("l2_has_potion_bench", false))
	var pb_arr: Array = d.get("l2_potion_bench_pos", [0.0, 0.0, 0.0])
	l2_potion_bench_pos = Vector3(float(pb_arr[0]), float(pb_arr[1]), float(pb_arr[2]))
	l2_spells_learned = bool(d.get("l2_spells_learned", false))
	l2_crystals_found = int(d.get("l2_crystals_found", 0))
	l2_collected_crystals.clear()
	for cid in d.get("l2_collected_crystals", []):
		l2_collected_crystals[String(cid)] = true
	l2_skeleton_kills = int(d.get("l2_skeleton_kills", 0))
	l2_portal_built = bool(d.get("l2_portal_built", false))

	bounce_back_active = false
	resume_from_save = true
	return true


static func model_path_for(char_name: String, _weapon: bool = false) -> String:
	var file: String = String(HERO_FILES.get(char_name, "hero_male_survivor.glb"))
	return HEROES_DIR + file


static func player_model_path() -> String:
	return model_path_for(character, with_weapon)


static func random_zombie_name() -> String:
	return String(ZOMBIES.keys().pick_random())

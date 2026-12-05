extends Node
## Central coordinator for Level 2: Dungeon (2) - "The Teacher's Hollow".
## Theme: Bounce Back - Learn to Fall, Learn to Rise (Nights 8..14).
## Handles Guide Cat, Teacher Dialogue, Magic Crafting (Magic Stick, Fire Sword,
## Magic Lantern, Potion Bench), 3 Spells (Fire Ball [R], Heal [G], Bounce Shield [X]),
## 5 Magic Crystals, 80 Skeletons, Deep Hollow Fog protection, and Magic Portal Victory.

const GameState = preload("game_state.gd")
const ToolVisuals = preload("tool_visuals.gd")
const VfxHelper = preload("vfx_helper.gd")
const WorldMapScript = preload("world_map_widget.gd")
const CatGuideScript = preload("cat_guide.gd")
const TeacherNpcScript = preload("teacher_npc.gd")

const RECIPES := [
	{"id": "lantern", "name": "Magic Lantern", "wood": 6, "stone": 6, "desc": "Lantern aura — Clears Hollow Fog 20m around you & immune to Fog!"},
]

const CAT_DIALOGUE := [
	"GUIDE CAT: \"Meow! Welcome down to The Teacher's Hollow — Dungeon 2!\"",
	"GUIDE CAT: \"The dark forest ahead is dangerous! Build Night Safe Castles before Nightfall (or craft Magic Lantern to clear Fog 20m).\"",
	"GUIDE CAT: \"Follow ME closely! I will weave around the trees and guide you to each Safe Castle, The Teacher, 5 Crystals & the Royal Castle!\"",
	"GUIDE CAT: \"Press [Shift] to Sprint, [E] to Talk/Build/Open Doors, and [Tab] to Craft. Follow my golden glow — let's go!\"",
]

const TEACHER_DIALOGUE := [
	"TEACHER: \"Welcome down, Survivor. After Night 7, the jungle fog cleared just enough for me to find you.\"",
	"TEACHER: \"Surviving on the surface was easy. Now you must go DOWN into The Hollow.\"",
	"HERO: \"A Magic School Castle across this huge dark forest? Why did you bring me here?\"",
	"TEACHER: \"To Bounce Back! Craft the Magic Lantern ([Tab]) to push back the Hollow Fog 20m around you and survive!\"",
	"TEACHER: \"Build each Night's Safe Castle (Nights 8–13), survive to Night 14, enter the Magic School Castle & open the Portal!\"",
]

const BENCH_INTERACT_RADIUS := 4.5

var hero: CharacterBody3D
var combat: Node
var day_night: Node
var spawner: Node
var cat_node: Node3D
var teacher_node: Node3D
var start_bench: Node3D
var teacher_bench: Node3D
var potion_bench_node: Node3D
var portal_vortex_node: Node3D

var wood := 0
var stone := 0
var has_axe := true
var has_hammer := true
var has_pickaxe := true
var has_torch := true
var torch_lit := false
var has_magic_stick := false
var has_fire_sword := false
var has_lantern := false
var has_potion_bench := false
var spells_learned := false
var portal_built := false
var cat_briefed := false
var teacher_met := false
var crystals_found := 0
var skeleton_kills := 0
var equipped_slot := 0 ## 0=Hands, 1=Axe, 2=Hammer, 3=Pickaxe, 4=Magic Stick, 5=Fire Sword

# Spell cooldowns
var cd_fireball := 0.0
var cd_heal := 0.0
var cd_shield := 0.0

var crafting_open := false
var dialogue_open := false
var dialogue_idx := 0
var _active_dialogue: Array[String] = []
var _active_dialogue_kind := "teacher"
var map_open := false
var objectives_open := false
var paused := false
var game_over := false
var _toast_timer := 0.0
var _hud_timer := 0.0
var _fog_dmg_timer := 0.0
var _safe_heal_timer := 0.0
var _trespass_timer := 0.0
var _trespass_dmg_timer := 0.0
var _auto_talk_triggered := false
var _castle_unlocked := false
var castle_wave_started := false
var castle_wave_defeated := false
var _castle_siege_enemies: Array[Node] = []
var _outposts_cache: Array[Node] = []
var _castle_doors_cache: Array[Node] = []
var _map_half_extent := 960.0
var _world_builder: Node = null

var map_widget: Control = null

# UI Nodes
var ui_layer: CanvasLayer
var day_label: Label
var hp_bar: ProgressBar
var hp_label: Label
var kills_label: Label
var crystal_label: Label
var wood_label: Label
var stone_label: Label
var safe_badge: Label
var objectives_toggle_btn: Button
var objectives_label: RichTextLabel
var prompt_panel: PanelContainer
var prompt_label: Label
var boundary_panel: PanelContainer
var boundary_label: Label
var toast_panel: PanelContainer
var toast_label: Label
var hotbar_slots: Array[PanelContainer] = []
var hotbar_labels: Array[Label] = []
var spell_bar_lbl: Label

var dialogue_overlay: Control
var dialogue_text_lbl: Label
var dialogue_step_lbl: Label

var crafting_overlay: Control
var craft_status_lbl: Label
var craft_buttons := {}
var spells_learn_btn: Button
var outpost_btn: Button
var outpost_status_lbl: Label
var portal_btn: Button
var portal_status_lbl: Label

var pause_overlay: Control
var mute_btn: Button
var end_overlay: Control
var end_title: Label
var end_subtitle: Label
var end_stats: Label
var continue_btn: Button
var bounce_btn: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("level_manager")
	add_to_group("level2_manager")
	if GameState.current_level != 2:
		GameState.reset_level2_state(false)
	_load_from_game_state()
	_build_ui()

	await get_tree().process_frame
	_bind_world_nodes()
	_sync_equipment()
	_refresh_all_ui()

	if GameState.resume_from_save:
		GameState.resume_from_save = false
		_show_toast("Welcome back to The Teacher's Hollow (Day %d)!" % _get_day_number(), Color("8CE99A"))
	elif GameState.bounce_back_active:
		GameState.bounce_back_active = false
		_show_toast("Bounce Back! Day %d morning — spells & gear intact!" % _get_day_number(), Color("8CE99A"))
	elif not cat_briefed:
		_start_dialogue("cat")
	else:
		_show_toast("Day 8: Follow the Guide Cat through the jungle to meet your Teacher!", Color("FFE066"))


func _load_from_game_state() -> void:
	wood = GameState.wood
	stone = GameState.stone
	has_axe = GameState.has_axe
	has_hammer = GameState.has_hammer
	has_pickaxe = GameState.has_pickaxe
	has_torch = GameState.has_torch
	torch_lit = GameState.torch_lit
	has_magic_stick = false
	has_fire_sword = false
	has_lantern = GameState.l2_has_lantern
	has_potion_bench = false
	spells_learned = false
	portal_built = GameState.l2_portal_built
	cat_briefed = GameState.l2_cat_briefed
	teacher_met = GameState.l2_teacher_met
	_auto_talk_triggered = teacher_met
	crystals_found = GameState.l2_crystals_found
	skeleton_kills = GameState.l2_skeleton_kills
	equipped_slot = clampi(GameState.equipped_slot, 0, 3)


func _bind_world_nodes() -> void:
	hero = get_tree().get_first_node_in_group("player") as CharacterBody3D
	combat = get_tree().get_first_node_in_group("player_combat")
	day_night = get_node_or_null("../DayNight")
	spawner = get_node_or_null("../ZombieSpawner")
	_world_builder = get_parent()

	if hero != null:
		if GameState.resume_from_save:
			hero.global_position = GameState.saved_hero_pos
			hero.set("velocity", Vector3.ZERO)
		else:
			hero.global_position = GameState.l2_start_pos + Vector3(0.0, 1.2, 0.0)
			hero.set("velocity", Vector3.ZERO)
		# Face NE toward Teacher & Castle trail
		var mdl := hero.get_node_or_null("Model") as Node3D
		if mdl != null:
			mdl.rotation.y = deg_to_rad(135.0)
		var cam_p := hero.get_node_or_null("CameraPivot") as Node3D
		if cam_p != null:
			cam_p.rotation.y = deg_to_rad(-45.0)

	# Spawn Guide Cat right beside Hero start (or near Hero if resumed)
	cat_node = Node3D.new()
	cat_node.name = "GuideCat"
	cat_node.set_script(CatGuideScript)
	var cat_start := (hero.global_position if hero != null else GameState.l2_start_pos) + Vector3(2.2, 0.0, -2.2)
	cat_start.y = 0.0
	cat_node.position = cat_start
	get_parent().add_child(cat_node)

	# Spawn Teacher NPC + Crafting Benches (Start Corner & Teacher's Hollow)
	teacher_node = StaticBody3D.new()
	teacher_node.name = "TeacherNPC"
	teacher_node.set_script(TeacherNpcScript)
	teacher_node.position = GameState.l2_teacher_pos
	get_parent().add_child(teacher_node)

	start_bench = ToolVisuals.create_crafting_bench_node()
	start_bench.position = GameState.l2_start_pos + Vector3(-2.8, 0.0, -2.5)
	get_parent().add_child(start_bench)
	teacher_bench = ToolVisuals.create_crafting_bench_node()
	teacher_bench.position = GameState.l2_teacher_pos + Vector3(3.2, 0.0, 2.0)
	get_parent().add_child(teacher_bench)

	if has_potion_bench:
		var pb_pos := GameState.l2_potion_bench_pos if GameState.l2_potion_bench_pos != Vector3.ZERO else (GameState.l2_castle_pos + Vector3(8.5, 0.0, 4.0))
		potion_bench_node = ToolVisuals.create_potion_bench_mesh(pb_pos)
		get_parent().add_child(potion_bench_node)

	if portal_built:
		portal_vortex_node = ToolVisuals.create_magic_portal_visual(GameState.l2_portal_pos)
		get_parent().add_child(portal_vortex_node)

	# Connect Crystal collection signals
	for c in get_tree().get_nodes_in_group("magic_crystals"):
		if c.has_signal("crystal_collected"):
			c.crystal_collected.connect(_on_crystal_collected)

	if combat != null:
		if GameState.resume_from_save:
			combat.set("health", clampf(GameState.saved_hero_hp, 1.0, float(combat.get("max_health"))))
		combat.health_changed.connect(_on_health_changed)
		combat.player_died.connect(_on_player_died)
		combat.resource_hit_result.connect(_on_resource_hit_result)

	if day_night != null:
		day_night.night_started.connect(_on_night_started)
		day_night.day_started.connect(_on_day_started)

	if spawner != null:
		if spawner.has_signal("skeleton_kills_changed"):
			spawner.skeleton_kills_changed.connect(_on_skeleton_kills_changed)
		spawner.kill_goal_reached.connect(_on_kill_goal_reached)

	for p in get_tree().get_nodes_in_group("pickups"):
		p.picked_up.connect(_on_pickup)

	for op in get_tree().get_nodes_in_group("dungeon_outposts"):
		if op.has_signal("outpost_destroyed"):
			op.outpost_destroyed.connect(func(idx: int):
				_show_toast("NIGHT %d OUTPOST SHATTERED! Skeletons broke in!" % (7 + idx), Color("FF6B6B"))
				_refresh_all_ui()
			)
		if op.has_signal("built_changed"):
			op.built_changed.connect(func(_idx: int, _b: bool):
				_refresh_outpost_labels()
				_check_zone_barriers()
				_refresh_all_ui()
				if crafting_open:
					_refresh_crafting_panel()
			)
	_refresh_outpost_labels()
	_check_zone_barriers()

	if map_widget != null and hero != null:
		map_widget.call("bind", hero, null, self, _map_half_extent)


func _process(delta: float) -> void:
	if game_over:
		return

	cd_fireball = maxf(cd_fireball - delta, 0.0)
	cd_heal = maxf(cd_heal - delta, 0.0)
	cd_shield = maxf(cd_shield - delta, 0.0)

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and toast_panel != null:
			toast_panel.visible = false

	_hud_timer += delta
	if _hud_timer >= 0.25:
		_hud_timer = 0.0
		_update_header()
	_update_prompts_and_fog(delta)
	_update_boundary_warning(delta)


func _unhandled_input(event: InputEvent) -> void:
	if game_over:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if dialogue_open:
			if k == KEY_SPACE or k == KEY_ENTER or k == KEY_E or k == KEY_ESCAPE:
				_advance_dialogue()
			return
		if map_open:
			if k == KEY_V or k == KEY_ESCAPE:
				map_widget.call("toggle_expanded", false)
			return
		if k == KEY_ESCAPE:
			if crafting_open:
				_toggle_crafting(false)
			else:
				_toggle_pause(not paused)
			return
		if k == KEY_TAB or k == KEY_B:
			if not paused:
				_toggle_crafting(not crafting_open)
			return
		if k == KEY_V and not paused and not crafting_open:
			if map_widget != null:
				map_widget.call("toggle_expanded", not map_open)
			return
		if paused or crafting_open:
			return

		match k:
			KEY_0, KEY_QUOTELEFT: _equip_slot(0)
			KEY_1: _equip_slot(1)
			KEY_2: _equip_slot(2)
			KEY_3: _equip_slot(3)
			KEY_T: _toggle_torch()
			KEY_E: _interact()
			KEY_O: _toggle_objectives()
			KEY_M: AudioManager.toggle_mute()


# ---------------------------------------------------------------- Interaction & Teacher Story

func _interact() -> void:
	if hero == null:
		return
	if teacher_node != null and hero.global_position.distance_to(teacher_node.global_position) <= 5.5:
		_start_dialogue()
		return
	for c in get_tree().get_nodes_in_group("magic_crystals"):
		var c3 := c as Node3D
		if c3 != null and hero.global_position.distance_to(c3.global_position) <= 4.0:
			c3.call("collect")
			return
	var active_op := _find_nearby_outpost()
	if active_op != null:
		if bool(active_op.call("is_built")):
			if bool(active_op.call("is_near_door", hero.global_position, 4.0)) or bool(active_op.call("is_player_inside", hero.global_position)):
				var msg := String(active_op.call("interact"))
				if msg != "":
					_show_toast(msg, Color("8CE99A"))
				return
		elif bool(active_op.call("is_near_build_site", hero.global_position, 6.2)):
			_try_build_outpost(active_op)
			return
	var castle_door := _find_nearby_castle_door()
	if castle_door != null:
		var dmsg := String(castle_door.call("interact"))
		if dmsg != "":
			_show_toast(dmsg, Color("8CE99A"))
		return
	if _is_near_bench() or _is_near_potion_bench() or _is_near_portal_pad():
		_toggle_crafting(true)
		return
	if cat_node != null and hero.global_position.distance_to(cat_node.global_position) <= 4.2:
		_start_dialogue("cat")
		return
	_show_toast("Approach Guide Cat, Teacher, Safe Castle Plot, Crystal or Bench, or press [Tab]!", Color("FFD166"))


func _start_dialogue(kind: String = "teacher") -> void:
	_active_dialogue_kind = kind
	_active_dialogue.clear()
	var src: Array = CAT_DIALOGUE if kind == "cat" else TEACHER_DIALOGUE
	for line in src:
		_active_dialogue.append(String(line))
	dialogue_open = true
	dialogue_idx = 0
	get_tree().paused = true
	if hero != null:
		hero.call("set_input_locked", true)
	AudioManager.play_sfx("cat_meow" if kind == "cat" else "ui_open", 0.04, -4.0)
	_show_dialogue_line()


func _show_dialogue_line() -> void:
	dialogue_overlay.visible = true
	dialogue_text_lbl.text = _active_dialogue[dialogue_idx]
	var who := "GUIDE CAT" if _active_dialogue_kind == "cat" else "THE TEACHER"
	dialogue_step_lbl.text = "%s (%d / %d) — Press [Space] / [E] / Click to Continue" % [who, dialogue_idx + 1, _active_dialogue.size()]


func _advance_dialogue() -> void:
	AudioManager.play_sfx("ui_click")
	dialogue_idx += 1
	if dialogue_idx >= _active_dialogue.size():
		dialogue_open = false
		dialogue_overlay.visible = false
		get_tree().paused = false
		if hero != null:
			hero.call("set_input_locked", false)
		if _active_dialogue_kind == "cat":
			if not cat_briefed:
				cat_briefed = true
				GameState.l2_cat_briefed = true
				AudioManager.play_sfx("objective_done", 0.02, -3.0)
			_show_toast("Day 8: Follow the Guide Cat through the jungle! ([Shift] Sprint • [E] Interact)", Color("FFE066"))
		else:
			if not teacher_met:
				teacher_met = true
				GameState.l2_teacher_met = true
				wood += 8
				stone += 6
				GameState.wood = wood
				GameState.stone = stone
				AudioManager.play_sfx("objective_done", 0.02, -2.0)
				_show_toast("Mission Complete: Met Teacher! (+8 Wood, +6 Stone) Follow Cat to Magic Castle!", Color("8CE99A"))
		_refresh_all_ui()
		return
	_show_dialogue_line()


# ---------------------------------------------------------------- Crafting, Spells & Portal

func _try_craft(id: String) -> void:
	if id != "lantern":
		AudioManager.play_sfx("ui_error", 0.04, -5.0)
		_show_toast("Only Magic Lantern can be crafted in Dungeon 2!", Color("FFA94D"))
		return
	if not teacher_met:
		AudioManager.play_sfx("ui_error", 0.04, -4.0)
		_show_toast("Speak with The Teacher along the trail first!", Color("FFA94D"))
		return
	var recipe := {}
	for r in RECIPES:
		if r["id"] == id:
			recipe = r
			break
	if recipe.is_empty():
		return
	if has_lantern:
		AudioManager.play_sfx("ui_error", 0.04, -5.0)
		_show_toast("%s already crafted!" % recipe["name"], Color("CED4DA"))
		return
	if wood < int(recipe["wood"]) or stone < int(recipe["stone"]):
		AudioManager.play_sfx("ui_error", 0.04, -4.0)
		_show_toast("Need %d Wood & %d Stone!" % [recipe["wood"], recipe["stone"]], Color("FF7675"))
		return

	wood -= int(recipe["wood"])
	stone -= int(recipe["stone"])
	GameState.wood = wood
	GameState.stone = stone

	has_lantern = true
	GameState.l2_has_lantern = true
	torch_lit = true
	GameState.torch_lit = true
	if hero != null and get_parent() != null:
		VfxHelper.spawn_sheet_fx(get_parent(), hero.global_position + Vector3(0.0, 1.3, 0.0), "fire_01_8x8.tga", 8, 8, Color("FFD166"), 2.8, 0.65)
		VfxHelper.spawn_ground_ring(get_parent(), hero.global_position, "circle_02_a.png", Color("FFE066"), 3.6, 0.65)
		VfxHelper.spawn_burst(get_parent(), hero.global_position + Vector3(0.0, 1.4, 0.0), Color("FFD166"), 14, 5.2, "light_03_a.png")
	_show_toast("Magic Lantern Held in Hand! Fog cleared 20m away & Fog Damage immune!", Color("8CE99A"))

	AudioManager.play_sfx("craft", 0.06, -2.0)
	_sync_equipment()
	_refresh_all_ui()
	_refresh_crafting_panel()


func _try_learn_spells() -> void:
	if spells_learned:
		return
	if not teacher_met or not has_potion_bench or not has_magic_stick:
		AudioManager.play_sfx("ui_error", 0.04, -4.0)
		_show_toast("Need Teacher met + Magic Stick + Potion Bench first!", Color("FFA94D"))
		return
	if wood < 5 or stone < 5:
		AudioManager.play_sfx("ui_error", 0.04, -4.0)
		_show_toast("Need 5 Wood & 5 Stone to brew Spell Tome!", Color("FF7675"))
		return
	wood -= 5
	stone -= 5
	GameState.wood = wood
	GameState.stone = stone
	spells_learned = true
	GameState.l2_spells_learned = true
	AudioManager.play_sfx("objective_done", 0.02, -2.0)
	_show_toast("3 Spells Learned! Fire Ball [R] • Heal [G] • Bounce Shield [X]", Color("74EBD5"))
	_refresh_all_ui()
	_refresh_crafting_panel()


func _cast_spell(spell: String) -> void:
	if combat == null:
		return
	if not spells_learned:
		AudioManager.play_sfx("ui_error", 0.04, -5.0)
		_show_toast("Learn the 3 Spells in [Tab] after building Potion Bench & Magic Stick!", Color("FFA94D"))
		return
	match spell:
		"fireball":
			if cd_fireball > 0.0:
				_show_toast("Fire Ball recharging (%.1fs)" % cd_fireball, Color("FFA94D"))
				return
			cd_fireball = 2.6
			combat.call("cast_fireball")
		"heal":
			if cd_heal > 0.0:
				_show_toast("Heal recharging (%.1fs)" % cd_heal, Color("FFA94D"))
				return
			cd_heal = 7.0
			combat.call("cast_heal")
		"shield":
			if cd_shield > 0.0:
				_show_toast("Bounce Shield recharging (%.1fs)" % cd_shield, Color("FFA94D"))
				return
			cd_shield = 9.0
			combat.call("cast_bounce_shield")


func _try_build_portal() -> void:
	if portal_built:
		return
	var is_night_now := bool(day_night.get("is_night")) if day_night != null else false
	var reasons: Array[String] = []
	if not is_night_now:
		reasons.append("Wait for Nighttime (Portal only opens at Night)")
	if not castle_wave_started:
		reasons.append("Enter Castle at Night to trigger Zombie Siege")
	elif not castle_wave_defeated:
		var alive := _get_alive_castle_siege_count()
		if alive <= 0:
			castle_wave_defeated = true
		else:
			reasons.append("Kill Castle Siege Zombies (%d left)" % alive)
	if not teacher_met: reasons.append("Meet Teacher")
	if not has_lantern: reasons.append("Craft Magic Lantern")
	if crystals_found < 5: reasons.append("Collect 5 Crystals (%d/5)" % crystals_found)
	if skeleton_kills < 80: reasons.append("Slay 80 Skeletons (%d/80)" % skeleton_kills)
	if not reasons.is_empty():
		AudioManager.play_sfx("ui_error", 0.04, -4.0)
		_show_toast("Portal Locked: " + ", ".join(reasons.slice(0, 3)), Color("FFA94D"))
		return
	if not _is_near_portal_pad():
		AudioManager.play_sfx("ui_error", 0.04, -4.0)
		_show_toast("Walk inside the Castle Great Hall Sanctum (North circle) to ignite Portal!", Color("FFD166"))
		return

	portal_built = true
	GameState.l2_portal_built = true
	portal_vortex_node = ToolVisuals.create_magic_portal_visual(GameState.l2_portal_pos)
	get_parent().add_child(portal_vortex_node)
	VfxHelper.spawn_sheet_fx(get_parent(), GameState.l2_portal_pos + Vector3(0.0, 1.8, 0.0), "wavy_purple_6x5.png", 6, 5, Color("8CE99A"), 4.2, 0.65)
	AudioManager.play_sfx("portal_build", 0.04, -1.0)
	_toggle_crafting(false)
	_show_toast("MAGIC PORTAL OPENED! Step into the Portal Vortex to Bounce Back Up!", Color("8CE99A"))
	_refresh_all_ui()


# ---------------------------------------------------------------- Equipment & Updates

func _equip_slot(slot: int) -> void:
	if slot == 1 and not has_axe:
		AudioManager.play_sfx("ui_error", 0.04, -5.0); return
	if slot == 2 and not has_hammer:
		AudioManager.play_sfx("ui_error", 0.04, -5.0); return
	if slot == 3 and not has_pickaxe:
		AudioManager.play_sfx("ui_error", 0.04, -5.0); return
	if slot > 3 or slot < 0:
		return
	equipped_slot = slot
	GameState.equipped_slot = slot
	AudioManager.play_sfx("equip_cloth" if slot == 0 else "equip", 0.06, -5.0)
	_sync_equipment()
	_refresh_hotbar()


func _toggle_torch() -> void:
	if not has_torch and not has_lantern:
		return
	torch_lit = not torch_lit
	GameState.torch_lit = torch_lit
	AudioManager.play_sfx("torch_light" if torch_lit else "torch_off", 0.06, -3.0)
	if has_lantern:
		_show_toast("Magic Lantern Held — Fog 20m Clear!" if torch_lit else "Magic Lantern Put Away ([T] to Hold)", Color("8CE99A") if torch_lit else Color("FFD166"))
	_sync_equipment()


func _sync_equipment() -> void:
	if combat != null:
		var bonus := 0.0
		match equipped_slot:
			1: bonus = 10.0
			2: bonus = 15.0
			3: bonus = 25.0
			4: bonus = 18.0
			5: bonus = 48.0
		combat.call("set_weapon_bonus", bonus)
	var lantern_held := has_lantern and torch_lit
	if hero != null and hero.has_method("update_tool_visuals"):
		hero.call("update_tool_visuals", equipped_slot, has_axe, has_hammer, has_pickaxe, has_torch, torch_lit, has_magic_stick, has_fire_sword, lantern_held)
	if day_night != null:
		day_night.set("lantern_fog_clear", lantern_held)
		day_night.call("_update_visuals")
	AudioManager.set_torch_ambience((has_torch and torch_lit or lantern_held) and not game_over)


func _update_prompts_and_fog(delta: float) -> void:
	if hero == null or prompt_panel == null:
		return

	# Auto-trigger Teacher intro once when player first reaches Teacher's Outpost
	if teacher_node != null and not _auto_talk_triggered and not dialogue_open:
		if hero.global_position.distance_to(teacher_node.global_position) <= 5.5:
			_auto_talk_triggered = true
			_start_dialogue()
			return

	# Step into Portal -> Victory!
	if portal_built and hero.global_position.distance_to(GameState.l2_portal_pos) <= 2.4:
		_trigger_level2_victory()
		return

	# Night Fog Hurt Check & Safe Castle HP Regen / Outdated Warning
	var cur_night := _get_night_number()
	var is_night := bool(day_night.get("is_night")) if day_night != null else false
	if is_night and not castle_wave_started and _is_hero_inside_castle():
		_trigger_castle_night_siege()
	if castle_wave_started and not castle_wave_defeated and _get_alive_castle_siege_count() <= 0:
		_check_castle_siege_cleared()
	var inside_op := _find_inside_outpost()
	var inside_closed := inside_op != null and not bool(inside_op.get("door_open"))
	var op_strong := inside_op != null and bool(inside_op.call("is_strong_for_night", cur_night, is_night))
	var in_safe_light := has_lantern or (inside_closed and op_strong) or (teacher_node != null and hero.global_position.distance_to(teacher_node.global_position) < 9.0) or hero.global_position.distance_to(GameState.l2_portal_pos) < 8.0
	if is_night and not in_safe_light:
		_fog_dmg_timer += delta
		if _fog_dmg_timer >= 2.6:
			_fog_dmg_timer = 0.0
			if combat != null:
				combat.call("take_damage", 3.0)
	else:
		_fog_dmg_timer = 0.0

	if inside_closed and op_strong and combat != null:
		_safe_heal_timer += delta
		if _safe_heal_timer >= 1.0:
			_safe_heal_timer = 0.0
			combat.call("heal", 2.0)
	else:
		_safe_heal_timer = 0.0

	if safe_badge != null:
		if inside_closed and is_night and not op_strong:
			safe_badge.visible = true
			safe_badge.text = "SAFE CASTLE WEAK IN NIGHT %d! Build Night %d Outpost!" % [cur_night, clampi(cur_night, 8, 13)]
			safe_badge.add_theme_color_override("font_color", Color("FF6B6B"))
		elif inside_closed and op_strong:
			safe_badge.visible = true
			var spec: Dictionary = inside_op.call("get_spec")
			safe_badge.text = "SAFE ZONE • %s (%d/%d HP) • +HP Regen" % [String(spec["name"]), int(inside_op.get("hp")), int(inside_op.get("max_hp"))]
			safe_badge.add_theme_color_override("font_color", Color("8CE99A"))
		elif has_lantern:
			safe_badge.visible = true
			safe_badge.text = "MAGIC LANTERN ACTIVE • Fog Immunity"
			safe_badge.add_theme_color_override("font_color", Color("8CE99A"))
		elif is_night and not in_safe_light:
			safe_badge.visible = true
			safe_badge.text = "HOLLOW FOG HURTING YOU! Craft Magic Lantern ([Tab]) or enter Night Outpost!"
			safe_badge.add_theme_color_override("font_color", Color("FF8787"))
		else:
			safe_badge.visible = false

	# Context prompts
	var msg := ""
	var near_op := _find_nearby_outpost()
	var near_cd := _find_nearby_castle_door()
	if teacher_node != null and hero.global_position.distance_to(teacher_node.global_position) <= 5.5:
		msg = "[E] Speak with The Teacher"
	elif near_op != null:
		msg = String(near_op.call("get_prompt", hero.global_position, cur_night, is_night))
	elif near_cd != null:
		msg = String(near_cd.call("get_prompt"))
	if msg == "":
		if portal_built and _is_near_portal_pad():
			msg = "MAGIC PORTAL READY — Step into Vortex to Bounce Back Up!"
		elif _is_near_portal_pad():
			if not is_night:
				msg = "[Tab] Portal Sanctum — Sealed in Daytime! Returns at Night after Zombie Siege."
			elif not castle_wave_defeated:
				msg = "[Tab] Portal Sanctum — Kill Castle Siege Zombies first (%d left)!" % _get_alive_castle_siege_count()
			else:
				msg = "[E] / [Tab] Portal Sanctum — Build Magic Portal when ready"
		elif _is_near_potion_bench():
			msg = "[E] / [Tab] Potion Bench — Learn Spells"
		elif _is_near_bench():
			msg = "[E] / [Tab] Crafting Bench"
		elif cat_node != null and hero.global_position.distance_to(cat_node.global_position) <= 4.2:
			msg = "[E] Talk to Guide Cat"
	prompt_panel.visible = msg != ""
	if msg != "":
		prompt_label.text = msg


func _update_boundary_warning(delta: float) -> void:
	if hero == null or boundary_panel == null:
		return
	var dist_edge := maxf(_map_half_extent - maxf(absf(hero.global_position.x), absf(hero.global_position.z)), 0.0)
	if dist_edge <= 8.0:
		boundary_panel.visible = true
		if dist_edge <= 5.0:
			_trespass_timer += delta
			if _trespass_timer < 2.5:
				boundary_label.text = "TRESPASSING WARNING! TURN BACK (%.1fs)" % maxf(2.5 - _trespass_timer, 0.0)
			else:
				boundary_label.text = "TRESPASSING! TAKING DAMAGE — TURN BACK!"
				_trespass_dmg_timer += delta
				if _trespass_dmg_timer >= 1.2:
					_trespass_dmg_timer = 0.0
					if combat != null:
						combat.call("take_damage", 5.0)
		else:
			_trespass_timer = 0.0
			boundary_label.text = "APPROACHING HOLLOW EDGE — TURN BACK"
	else:
		_trespass_timer = 0.0
		_trespass_dmg_timer = 0.0
		boundary_panel.visible = false


# ---------------------------------------------------------------- Signal Callbacks & State Helpers

func _is_near_bench() -> bool:
	if hero == null:
		return false
	for b in [start_bench, teacher_bench]:
		if b != null and hero.global_position.distance_to(b.global_position) <= BENCH_INTERACT_RADIUS:
			return true
	return false

func _is_near_potion_bench() -> bool:
	return hero != null and potion_bench_node != null and hero.global_position.distance_to(potion_bench_node.global_position) <= BENCH_INTERACT_RADIUS

func _is_near_portal_pad() -> bool:
	return hero != null and hero.global_position.distance_to(GameState.l2_portal_pos) <= 5.5

func _is_hero_inside_castle() -> bool:
	if hero == null:
		return false
	var cp := GameState.l2_castle_pos
	return absf(hero.global_position.x - cp.x) <= 9.6 and hero.global_position.z >= cp.z - 13.8 and hero.global_position.z <= cp.z + 23.4

func _find_nearby_castle_door() -> Node:
	if hero == null:
		return null
	if _castle_doors_cache.is_empty():
		for cd in get_tree().get_nodes_in_group("castle_doors"):
			_castle_doors_cache.append(cd)
	var best: Node = null
	var best_d := 9999.0
	for d in _castle_doors_cache:
		if is_instance_valid(d) and bool(d.call("is_near_door", hero.global_position, 4.6)):
			var d3 := d as Node3D
			var dist := hero.global_position.distance_to(d3.global_position) if d3 != null else 0.0
			if dist < best_d:
				best_d = dist
				best = d
	return best

func _get_alive_castle_siege_count() -> int:
	var alive := 0
	for en in _castle_siege_enemies:
		if is_instance_valid(en) and not bool(en.get("dead")):
			alive += 1
	return alive

func _trigger_castle_night_siege() -> void:
	if castle_wave_started or spawner == null:
		return
	castle_wave_started = true
	castle_wave_defeated = false
	_castle_siege_enemies.clear()
	var spawned: Array = spawner.call("spawn_castle_night_siege", 10)
	for en in spawned:
		if is_instance_valid(en):
			_castle_siege_enemies.append(en)
			if en.has_signal("died"):
				var cb := Callable(self, "_on_castle_siege_enemy_died")
				if not en.is_connected("died", cb):
					en.connect("died", cb)
			if get_parent() != null and en is Node3D:
				var ep := (en as Node3D).global_position
				VfxHelper.spawn_sheet_fx(get_parent(), ep + Vector3(0.0, 1.4, 0.0), "wispy_smoke_03_8x8.tga", 8, 8, Color("9D4EDD"), 2.6, 0.72)
				VfxHelper.spawn_ground_ring(get_parent(), ep, "symbol_02_a.png", Color("B197FC"), 2.4, 0.85)
	AudioManager.play_sfx("zombie_attack", 0.04, 0.0)
	_show_toast("CASTLE NIGHT SIEGE! Zombies & Skeletons invaded the Castle — Kill them all to unlock Magic Portal!", Color("FF6B6B"))
	_refresh_all_ui()
	if crafting_open:
		_refresh_crafting_panel()

func _on_castle_siege_enemy_died() -> void:
	call_deferred("_check_castle_siege_cleared")

func _check_castle_siege_cleared() -> void:
	if not castle_wave_started or castle_wave_defeated:
		return
	if _get_alive_castle_siege_count() <= 0:
		castle_wave_defeated = true
		AudioManager.play_sfx("objective_done", 0.02, -1.0)
		_show_toast("CASTLE NIGHT SIEGE DEFEATED! Magic Portal at Castle Sanctum is now UNLOCKED!", Color("8CE99A"))
	_refresh_all_ui()
	if crafting_open:
		_refresh_crafting_panel()

func _get_day_number() -> int:
	return int(day_night.get("day_number")) if day_night != null else 8

func _get_night_number() -> int:
	return int(day_night.get("current_night")) if day_night != null else 7

func _on_crystal_collected(_cid: String) -> void:
	crystals_found = GameState.l2_crystals_found
	_show_toast("Magic Crystal Collected! (%d / 5)" % crystals_found, Color("5CE1E6"))
	_refresh_all_ui()

func _on_skeleton_kills_changed(sk: int) -> void:
	skeleton_kills = sk
	_refresh_all_ui()

func _on_kill_goal_reached() -> void:
	AudioManager.play_sfx("objective_done", 0.02, -2.0)
	_show_toast("80 Skeletons Slain! Head to Castle Sanctum to build the Magic Portal!", Color("8CE99A"))
	_refresh_all_ui()

func _on_pickup(type: String, amount: int) -> void:
	if type == "stone":
		stone += amount; GameState.stone = stone; GameState.total_stone_gathered += amount
		_show_toast("+%d Stone" % amount, Color("CED4DA"))
	else:
		wood += amount; GameState.wood = wood; GameState.total_wood_gathered += amount
		_show_toast("+%d Wood" % amount, Color("D9A76A"))
	_refresh_all_ui()

func _on_resource_hit_result(res: Dictionary) -> void:
	var reason := String(res.get("reason", ""))
	if not bool(res.get("ok", false)):
		if reason == "need_axe": _show_toast("Equip Axe [1] to chop Dead Trees!", Color("FFA94D"))
		elif reason == "need_hammer": _show_toast("Equip Hammer [2] or Pickaxe [3] for Stones!", Color("FFA94D"))
		elif reason == "green_tree": _show_toast("Lush Jungle Trees cannot be cut! Chop Dead Trees.", Color("CED4DA"))
		return
	var gain := int(res.get("gain", 0))
	if String(res.get("type", "")) == "wood":
		wood += gain; GameState.wood = wood; GameState.total_wood_gathered += gain
		_show_toast("+%d Wood" % gain, Color("D9A76A"))
	else:
		stone += gain; GameState.stone = stone; GameState.total_stone_gathered += gain
		_show_toast("+%d Stone" % gain, Color("CED4DA"))
	_refresh_all_ui()

func _on_health_changed(cur: float, maximum: float) -> void:
	if hp_bar != null:
		hp_bar.max_value = maximum; hp_bar.value = cur
	if hp_label != null:
		hp_label.text = "%d / %d" % [int(ceilf(cur)), int(maximum)]

func _on_night_started(night_num: int) -> void:
	_refresh_outpost_labels()
	_check_zone_barriers()
	if not castle_wave_started and _is_hero_inside_castle():
		_trigger_castle_night_siege()
	if night_num >= 14:
		_show_toast("NIGHT 14! Enter the Castle, defeat the Night Zombie Siege, & open the Portal!", Color("D0BFFF"))
	else:
		_show_toast("NIGHT %d BEGINS! Night %d Safe Castle Unlocked — Follow Guide Cat!" % [night_num, night_num], Color("FF9F4A"))
	_refresh_all_ui()
	if crafting_open:
		_refresh_crafting_panel()

func _on_day_started(day_num: int) -> void:
	_refresh_outpost_labels()
	_check_zone_barriers()
	_show_toast("DAY %d DAWN! Advance to next Zone & prepare for Night %d!" % [day_num, day_num], Color("FFE066"))
	_refresh_all_ui()
	if crafting_open:
		_refresh_crafting_panel()


# ---------------------------------------------------------------- Night Outposts & Castle Seal Helpers

func _find_inside_outpost() -> Node:
	if hero == null:
		return null
	if _outposts_cache.is_empty():
		for op in get_tree().get_nodes_in_group("dungeon_outposts"):
			_outposts_cache.append(op)
	for op in _outposts_cache:
		if is_instance_valid(op) and bool(op.call("is_built")) and bool(op.call("is_player_inside", hero.global_position)):
			return op
	return null

func _find_nearby_outpost() -> Node:
	if hero == null:
		return null
	if _outposts_cache.is_empty():
		for op in get_tree().get_nodes_in_group("dungeon_outposts"):
			_outposts_cache.append(op)
	var best: Node = null
	var best_d := INF
	for op in _outposts_cache:
		var op3 := op as Node3D
		if op3 == null or not is_instance_valid(op3):
			continue
		var d := hero.global_position.distance_to(op3.global_position)
		if d <= 10.0 and (bool(op.call("is_near_build_site", hero.global_position, 6.2)) or bool(op.call("is_near_door", hero.global_position, 4.0)) or bool(op.call("is_player_inside", hero.global_position))) and d < best_d:
			best_d = d
			best = op
	return best

func _find_target_outpost_for_ui() -> Node:
	var near := _find_nearby_outpost()
	if near != null and not bool(near.call("is_built")):
		return near
	var ops := get_tree().get_nodes_in_group("dungeon_outposts")
	ops.sort_custom(func(a: Node, b: Node) -> bool: return int(a.get("outpost_index")) < int(b.get("outpost_index")))
	for op in ops:
		if not bool(op.get("was_built_once")):
			return op
	var cur_n := _get_night_number()
	var target_idx := clampi(cur_n - 7, 1, 6)
	for op in ops:
		if int(op.get("outpost_index")) == target_idx:
			return op
	return null

func _try_build_outpost(op: Node) -> void:
	if op == null or bool(op.call("is_built")) or bool(op.get("is_building")):
		return
	var cur_n := _get_night_number()
	var is_n := bool(day_night.get("is_night")) if day_night != null else false
	var spec: Dictionary = op.call("get_spec")
	var req_n := int(op.call("required_night"))
	if not bool(op.call("is_unlocked", cur_n, is_n)):
		AudioManager.play_sfx("ui_error", 0.04, -4.0)
		_show_toast("Night %d %s locked until Day %d!" % [req_n, String(spec["name"]), req_n], Color("FFA94D"))
		return
	if hero != null and not bool(op.call("is_near_build_site", hero.global_position, 8.0)):
		AudioManager.play_sfx("ui_error", 0.04, -4.0)
		_show_toast("Walk to Night %d Castle Plot (%s) first!" % [req_n, String(spec["name"])], Color("FFD166"))
		return
	var w_cost := int(spec["wood"])
	var s_cost := int(spec["stone"])
	if wood < w_cost or stone < s_cost:
		AudioManager.play_sfx("ui_error", 0.04, -4.0)
		_show_toast("Need %d Wood & %d Stone for %s!" % [w_cost, s_cost, String(spec["name"])], Color("FF7675"))
		return
	wood -= w_cost; stone -= s_cost
	GameState.wood = wood; GameState.stone = stone
	op.call("build_animated", false)
	_show_toast("Building Night %d Safe Castle: %s!" % [req_n, String(spec["name"])], Color("8CE99A"))
	_refresh_all_ui()
	if crafting_open:
		_refresh_crafting_panel()

func _refresh_outpost_labels() -> void:
	var cur_n := _get_night_number()
	var is_n := bool(day_night.get("is_night")) if day_night != null else false
	for op in get_tree().get_nodes_in_group("dungeon_outposts"):
		if op.has_method("refresh_label"):
			op.call("refresh_label", cur_n, is_n)

func _check_zone_barriers() -> void:
	var cur_n := _get_night_number()
	var day_n := _get_day_number()
	var ops_by_idx := {}
	for op in get_tree().get_nodes_in_group("dungeon_outposts"):
		ops_by_idx[int(op.get("outpost_index"))] = op

	for b in get_tree().get_nodes_in_group("zone_barriers"):
		var b3 := b as Node3D
		if b3 == null or not is_instance_valid(b3):
			continue
		var idx := int(b3.get_meta("barrier_index", 1))
		var op: Node = ops_by_idx.get(idx)
		var built_ok := op != null and bool(op.get("was_built_once"))
		var time_ok := (cur_n >= 14) if idx >= 6 else (day_n >= 8 + idx)
		if built_ok and time_ok:
			if idx >= 6:
				_castle_unlocked = true
			if get_parent() != null:
				VfxHelper.spawn_sheet_fx(get_parent(), b3.global_position + Vector3(0.0, 2.4, 0.0), "wavy_purple_6x5.png", 6, 5, Color("8CE99A"), 4.5, 0.50)
				VfxHelper.spawn_burst(get_parent(), b3.global_position + Vector3(0.0, 2.0, 0.0), Color("8CE99A"), 14, 6.8, "magic_05_a.png")
			AudioManager.play_sfx("objective_done", 0.02, -2.0)
			b3.queue_free()
			if idx >= 6:
				_show_toast("NIGHT 14 + ALL OUTPOSTS CLEARED! Magic School Castle Gate OPEN!", Color("D0BFFF"))
			else:
				_show_toast("ZONE %d UNLOCKED! Follow Guide Cat toward Night %d Outpost!" % [idx, 8 + idx], Color("8CE99A"))


func _warp_to_castle_max() -> void:
	if _world_builder != null and _world_builder.has_method("ensure_all_trunks_built"):
		_world_builder.call("ensure_all_trunks_built")
	# TEMP_TEST_TOOLS: Unlocks all missions, crafts all gear, sets 5 Crystals & 80 Kills,
	# clears all 6 Zone Barriers (Night 14) and teleports Hero & Cat right into Magic School Castle!
	cat_briefed = true; GameState.l2_cat_briefed = true
	teacher_met = true; GameState.l2_teacher_met = true; _auto_talk_triggered = true
	has_axe = true; GameState.has_axe = true
	has_hammer = true; GameState.has_hammer = true
	has_pickaxe = true; GameState.has_pickaxe = true
	has_torch = true; GameState.has_torch = true
	torch_lit = true; GameState.torch_lit = true
	has_magic_stick = false; GameState.l2_has_magic_stick = false
	has_fire_sword = false; GameState.l2_has_fire_sword = false
	has_lantern = true; GameState.l2_has_lantern = true
	has_potion_bench = false; GameState.l2_has_potion_bench = false
	spells_learned = false; GameState.l2_spells_learned = false
	wood = maxi(wood, 50); stone = maxi(stone, 50)
	GameState.wood = wood; GameState.stone = stone
	equipped_slot = 3; GameState.equipped_slot = 3

	for op in get_tree().get_nodes_in_group("dungeon_outposts"):
		if not bool(op.call("is_built")):
			op.call("build_animated", true)

	if day_night != null:
		day_night.set("day_number", 14)
		day_night.set("current_night", 14)
		day_night.set("is_night", true)
		day_night.set("time_of_day", 0.02)
		day_night.call("_update_visuals")
	castle_wave_started = false
	castle_wave_defeated = false
	_castle_siege_enemies.clear()

	for c in get_tree().get_nodes_in_group("magic_crystals"):
		if is_instance_valid(c):
			c.call("collect")
	crystals_found = 5; GameState.l2_crystals_found = 5
	skeleton_kills = 80; GameState.l2_skeleton_kills = 80
	if spawner != null:
		spawner.set("skeleton_kills", 80)
		spawner.set("goal_reached", true)

	_check_zone_barriers()

	var dest := GameState.l2_castle_door_pos + Vector3(0.0, 1.0, 10.0)
	if hero != null:
		hero.global_position = dest
		hero.set("velocity", Vector3.ZERO)
		var mdl := hero.get_node_or_null("Model") as Node3D
		if mdl != null:
			mdl.rotation.y = PI
		var cam_p := hero.get_node_or_null("CameraPivot") as Node3D
		if cam_p != null:
			cam_p.rotation.y = 0.0
	if cat_node != null:
		cat_node.global_position = Vector3(dest.x + 2.2, 0.0, dest.z - 2.0)

	_sync_equipment()
	_refresh_outpost_labels()
	_refresh_all_ui()
	_refresh_crafting_panel()
	if crafting_open:
		_toggle_crafting(false)
	AudioManager.play_sfx("objective_done", 0.02, -1.0)
	_show_toast("Arrived outside Magic School Castle! All Gear & Missions Complete!", Color("8CE99A"))

func _on_player_died() -> void:
	game_over = true
	AudioManager.set_torch_ambience(false)
	end_overlay.visible = true
	get_tree().paused = true
	if hero != null: hero.call("set_input_locked", true)
	end_title.text = "YOU FELL IN THE HOLLOW"
	end_title.add_theme_color_override("font_color", Color("FF7675"))
	var retry_day := maxi(_get_day_number(), 8)
	end_subtitle.text = "Bounce Back — Learn to Fall, Learn to Rise! Continue here or retry Day %d morning." % retry_day
	continue_btn.visible = true
	bounce_btn.visible = true
	bounce_btn.text = "Bounce Back (Day %d Morning)" % retry_day
	end_stats.text = _format_stats()


func _trigger_level2_victory() -> void:
	game_over = true
	GameState.delete_save_file()
	AudioManager.play_sfx("victory", 0.0, -1.0)
	if hero != null:
		hero.call("set_input_locked", true)
	get_tree().paused = true
	end_overlay.visible = true
	end_title.text = "YOU BOUNCED BACK TO THE SURFACE!"
	end_title.add_theme_color_override("font_color", Color("8CE99A"))
	end_subtitle.text = "Dungeon 2 Complete — You mastered Magic, conquered The Teacher's Hollow, and rose back up!"
	continue_btn.visible = false
	bounce_btn.visible = false
	end_stats.text = _format_stats()


func _format_stats() -> String:
	return "Skeletons Slain: %d / 80   •   Crystals: %d / 5\nTeacher Met: %s   •   Magic Lantern: %s" % [
		skeleton_kills, crystals_found,
		("Yes" if teacher_met else "No"),
		("Yes" if has_lantern else "No"),
	]


# ---------------------------------------------------------------- Modals & UI Refresh

func _toggle_crafting(open: bool) -> void:
	crafting_open = open
	crafting_overlay.visible = open
	get_tree().paused = open or paused
	if hero != null:
		hero.call("set_input_locked", open or paused)
	AudioManager.play_sfx("chest_open" if open else "ui_close", 0.04, -5.0)
	if open:
		_refresh_crafting_panel()

func _toggle_pause(pause: bool) -> void:
	paused = pause
	get_tree().paused = pause
	pause_overlay.visible = pause
	if hero != null:
		hero.call("set_input_locked", pause)
	AudioManager.play_sfx("ui_open" if pause else "ui_close", 0.04, -5.0)
	if pause and mute_btn != null:
		mute_btn.text = "Unmute Audio (M)" if AudioManager.is_muted() else "Mute Audio (M)"

func _toggle_objectives() -> void:
	objectives_open = not objectives_open
	objectives_label.visible = objectives_open
	objectives_toggle_btn.text = ("Missions & Magic (O)  [-]" if objectives_open else "Missions & Magic (O)  [+]")
	AudioManager.play_sfx("ui_open" if objectives_open else "ui_close", 0.04, -6.0)

func _on_continue_pressed() -> void:
	GameState.continues_used += 1
	game_over = false
	end_overlay.visible = false
	get_tree().paused = false
	if combat != null:
		combat.call("revive_in_place")
	_show_toast("Bounce Back Extra Life! Shielded for 3.5s!", Color("8CE99A"))

func _on_bounce_back_pressed() -> void:
	GameState.prepare_bounce_back(_get_day_number(), _get_night_number(), bool(day_night.get("is_night")) if day_night else false, GameState.kills)
	get_tree().paused = false
	get_tree().reload_current_scene()

func _on_save_and_menu() -> void:
	if hero != null and combat != null and day_night != null:
		var cp := hero.get_node_or_null("CameraPivot") as Node3D
		var mdl := hero.get_node_or_null("Model") as Node3D
		GameState.save_to_disk({
			"day_number": _get_day_number(),
			"current_night": _get_night_number(),
			"time_of_day": float(day_night.get("time_of_day")),
			"is_night": bool(day_night.get("is_night")),
			"hero_pos": [hero.global_position.x, hero.global_position.y, hero.global_position.z],
			"hero_yaw": mdl.rotation.y if mdl else 0.0,
			"cam_yaw": cp.rotation.y if cp else 0.0,
			"hero_hp": float(combat.get("health")),
		})
	GameState.skip_splash_once = true
	AudioManager.stop_music()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://main_menu.tscn")

func _refresh_all_ui() -> void:
	_update_header()
	_refresh_hotbar()
	_refresh_objectives()
	if combat != null:
		_on_health_changed(float(combat.get("health")), float(combat.get("max_health")))

func _update_header() -> void:
	if day_label != null:
		var dn := _get_day_number()
		var nn := clampi(_get_night_number(), 8, 14)
		var is_n := bool(day_night.get("is_night")) if day_night != null else false
		var clock: String = String(day_night.call("get_clock_string")) if day_night != null else "06:43"
		day_label.text = ("DUNGEON 2 • NIGHT %d / 14   %s" % [nn, clock]) if is_n else ("DUNGEON 2 • DAY %d   %s" % [dn, clock])
	if kills_label != null:
		kills_label.text = "Skeletons: %d / 80" % skeleton_kills
	if crystal_label != null:
		crystal_label.text = "Crystals: %d / 5" % crystals_found
	if wood_label != null:
		wood_label.text = "Wood: %d" % wood
	if stone_label != null:
		stone_label.text = "Stone: %d" % stone
	if spell_bar_lbl != null:
		spell_bar_lbl.visible = false

func _refresh_hotbar() -> void:
	var slots := [
		["0", "Fists", true],
		["1", "Axe", has_axe],
		["2", "Hammer", has_hammer],
		["3", "Pickaxe", has_pickaxe],
	]
	for i in hotbar_slots.size():
		if i >= slots.size():
			hotbar_slots[i].visible = false
			continue
		var owned := bool(slots[i][2])
		var active := equipped_slot == i
		hotbar_labels[i].text = "[%s] %s" % [slots[i][0], slots[i][1] if owned else "---"]
		hotbar_labels[i].add_theme_color_override("font_color", Color.WHITE if active else (Color("DCE3DE") if owned else Color("5D6862")))
		var sb := hotbar_slots[i].get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null:
			sb.bg_color = Color(0.20, 0.42, 0.36, 0.94) if active else Color(0.08, 0.11, 0.10, 0.85)
			sb.border_color = Color("5CE1E6") if active else (Color("4A5550") if owned else Color("2C3330"))

func _refresh_objectives() -> void:
	if objectives_label == null:
		return
	var built_ops := 0
	for op in get_tree().get_nodes_in_group("dungeon_outposts"):
		if bool(op.call("is_built")):
			built_ops += 1
	var cur_n := _get_night_number()
	var rows := [
		["Meet The Teacher (along trail)", teacher_met],
		["Build Nightly Safe Castles (%d/6, Nights 8–13)" % built_ops, built_ops >= 6],
		["Unlock Magic School Castle (Night 14)", cur_n >= 14],
		["Craft Magic Lantern (Fog Proof 20m)", has_lantern],
		["Find 5 Magic Crystals (%d/5)" % crystals_found, crystals_found >= 5],
		["Kill 80 Skeletons (%d/80)" % skeleton_kills, skeleton_kills >= 80],
		["Defeat Castle Night Zombie Siege", castle_wave_defeated],
		["Build & Enter Magic Portal in Castle (Night)", portal_built],
	]
	var lines: Array[String] = []
	for r in rows:
		var ok := bool(r[1])
		lines.append("[color=%s]%s %s[/color]" % ["#8CE99A" if ok else "#EAECEF", "[✓]" if ok else "[ ]", r[0]])
	objectives_label.text = "\n".join(lines)

func _refresh_crafting_panel() -> void:
	craft_status_lbl.text = "Wood: %d   •   Stone: %d   •   Crystals: %d / 5" % [wood, stone, crystals_found]
	for r in RECIPES:
		var id := String(r["id"])
		var b: Button = craft_buttons[id]
		var owned := (id == "lantern" and has_lantern)
		b.text = "Crafted" if owned else ("Craft (%dW %dS)" % [r["wood"], r["stone"]])
		b.disabled = owned or not teacher_met
	if outpost_btn != null and outpost_status_lbl != null:
		var op := _find_target_outpost_for_ui()
		var cur_n := _get_night_number()
		var is_n := bool(day_night.get("is_night")) if day_night != null else false
		if op == null:
			outpost_status_lbl.text = "All 6 Night Safe Castles unlocked -> Night 14 Magic School Castle!"
			outpost_btn.text = "Castle Night 14"
			outpost_btn.disabled = true
		else:
			var spec: Dictionary = op.call("get_spec")
			var req_n := int(op.call("required_night"))
			var op_built := bool(op.call("is_built"))
			var op_unlocked := bool(op.call("is_unlocked", cur_n, is_n))
			outpost_status_lbl.text = "Night %d Safe Castle: %s (%dW %dS)" % [req_n, String(spec["name"]), int(spec["wood"]), int(spec["stone"])]
			if op_built:
				outpost_btn.text = "Built (Night %d)" % req_n
				outpost_btn.disabled = true
			elif not op_unlocked:
				outpost_btn.text = "Locked (Day %d)" % req_n
				outpost_btn.disabled = true
			elif hero == null or not bool(op.call("is_near_build_site", hero.global_position, 8.0)):
				outpost_btn.text = "Stand on Plot"
				outpost_btn.disabled = false
			else:
				outpost_btn.text = "Build (%dW %dS)" % [int(spec["wood"]), int(spec["stone"])]
				outpost_btn.disabled = false
	if spells_learn_btn != null:
		spells_learn_btn.text = "Learned [R/G/X]" if spells_learned else "Learn 3 Spells (5W 5S)"
		spells_learn_btn.disabled = spells_learned
	if portal_btn != null:
		var is_n_ui := bool(day_night.get("is_night")) if day_night != null else false
		var ready := is_n_ui and castle_wave_defeated and teacher_met and has_lantern and crystals_found >= 5 and skeleton_kills >= 80
		if portal_built:
			portal_btn.text = "PORTAL ACTIVE!"
		elif not is_n_ui:
			portal_btn.text = "Night Only (Locked in Day)"
		elif not castle_wave_defeated:
			portal_btn.text = "Defeat Castle Zombies!"
		elif ready:
			portal_btn.text = "Build Magic Portal!"
		else:
			portal_btn.text = "Portal Locked"
		portal_btn.disabled = portal_built
	if portal_status_lbl != null:
		var siege_str := "Cleared" if castle_wave_defeated else (("Active (%d left)" % _get_alive_castle_siege_count()) if castle_wave_started else "Night Trigger")
		portal_status_lbl.text = "Night-Only Portal: Crystals %d/5 • Skeletons %d/80 • Siege: %s" % [crystals_found, skeleton_kills, siege_str]

func _show_toast(msg: String, col: Color = Color.WHITE) -> void:
	if toast_panel == null or toast_label == null:
		return
	toast_label.text = msg
	toast_label.add_theme_color_override("font_color", col)
	toast_panel.visible = true
	_toast_timer = 4.0


# ---------------------------------------------------------------- UI Builders

func _panel_style(bg: Color, border: Color, bw: int = 2, r: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg; sb.border_color = border
	sb.set_border_width_all(bw); sb.set_corner_radius_all(r)
	sb.content_margin_left = 14; sb.content_margin_right = 14
	sb.content_margin_top = 10; sb.content_margin_bottom = 10
	return sb

func _lbl(text: String, size: int, col: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	return l

func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)

	# Top-left HUD
	var tl := PanelContainer.new()
	tl.position = Vector2(18, 16)
	tl.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.09, 0.11, 0.85), Color("5CE1E6"), 2, 10))
	ui_layer.add_child(tl)
	var tl_v := VBoxContainer.new()
	tl_v.add_theme_constant_override("separation", 5)
	tl.add_child(tl_v)
	day_label = _lbl("DUNGEON 2 • DAY 8", 18, Color("FFE066"))
	tl_v.add_child(day_label)
	var hp_row := HBoxContainer.new()
	hp_bar = ProgressBar.new()
	hp_bar.custom_minimum_size = Vector2(210, 20)
	hp_bar.max_value = 100.0; hp_bar.value = 100.0; hp_bar.show_percentage = false
	hp_row.add_child(hp_bar)
	hp_label = _lbl("100 / 100", 14)
	hp_row.add_child(hp_label)
	tl_v.add_child(hp_row)
	var stat_row := HBoxContainer.new()
	stat_row.add_theme_constant_override("separation", 14)
	kills_label = _lbl("Skeletons: 0 / 80", 15, Color("FFA94D"))
	crystal_label = _lbl("Crystals: 0 / 5", 15, Color("5CE1E6"))
	stat_row.add_child(kills_label)
	stat_row.add_child(crystal_label)
	tl_v.add_child(stat_row)
	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 14)
	wood_label = _lbl("Wood: 0", 15, Color("D9A76A"))
	stone_label = _lbl("Stone: 0", 15, Color("CED4DA"))
	res_row.add_child(wood_label)
	res_row.add_child(stone_label)
	tl_v.add_child(res_row)
	safe_badge = _lbl("", 13)
	safe_badge.visible = false
	tl_v.add_child(safe_badge)

	# Top-right Missions Card
	var tr := PanelContainer.new()
	tr.anchor_left = 1.0; tr.anchor_right = 1.0
	tr.offset_left = -355; tr.offset_right = -18; tr.offset_top = 16
	tr.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.09, 0.11, 0.85), Color("B197FC"), 2, 10))
	ui_layer.add_child(tr)
	var tr_v := VBoxContainer.new()
	tr.add_child(tr_v)
	objectives_toggle_btn = Button.new()
	objectives_toggle_btn.text = "Missions & Magic (O)  [+]"
	objectives_toggle_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	objectives_toggle_btn.pressed.connect(_toggle_objectives)
	tr_v.add_child(objectives_toggle_btn)
	objectives_label = RichTextLabel.new()
	objectives_label.bbcode_enabled = true; objectives_label.fit_content = true
	objectives_label.custom_minimum_size = Vector2(310, 0)
	objectives_label.visible = false
	tr_v.add_child(objectives_label)

	# Map Widget
	map_widget = Control.new()
	map_widget.set_script(WorldMapScript)
	ui_layer.add_child(map_widget)
	map_widget.map_toggled.connect(func(open: bool):
		map_open = open
		if hero != null and not game_over and not paused:
			hero.call("set_input_locked", open)
	)

	# Context Prompt & Trespassing
	prompt_panel = PanelContainer.new()
	prompt_panel.anchor_left = 0.5; prompt_panel.anchor_right = 0.5
	prompt_panel.anchor_top = 1.0; prompt_panel.anchor_bottom = 1.0
	prompt_panel.offset_left = -280; prompt_panel.offset_right = 280
	prompt_panel.offset_top = -175; prompt_panel.offset_bottom = -135
	prompt_panel.visible = false
	prompt_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.09, 0.10, 0.90), Color("5CE1E6"), 2, 8))
	prompt_label = _lbl("", 15, Color("FFE066"))
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_panel.add_child(prompt_label)
	ui_layer.add_child(prompt_panel)

	boundary_panel = PanelContainer.new()
	boundary_panel.anchor_left = 0.5; boundary_panel.anchor_right = 0.5
	boundary_panel.offset_left = -310; boundary_panel.offset_right = 310; boundary_panel.offset_top = 74; boundary_panel.offset_bottom = 114
	boundary_panel.visible = false
	boundary_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.32, 0.04, 0.05, 0.94), Color("FF4D4F"), 2, 8))
	boundary_label = _lbl("", 15, Color("FFE3E3"))
	boundary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boundary_panel.add_child(boundary_label)
	ui_layer.add_child(boundary_panel)

	toast_panel = PanelContainer.new()
	toast_panel.anchor_left = 0.5; toast_panel.anchor_right = 0.5
	toast_panel.offset_left = -330; toast_panel.offset_right = 330; toast_panel.offset_top = 122; toast_panel.offset_bottom = 160
	toast_panel.visible = false
	toast_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.09, 0.10, 0.92), Color("FFD166"), 2, 8))
	toast_label = _lbl("", 15)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_panel.add_child(toast_label)
	ui_layer.add_child(toast_panel)

	# Bottom Spell Bar + 6-Slot Hotbar
	var bot_v := VBoxContainer.new()
	bot_v.anchor_left = 0.5; bot_v.anchor_right = 0.5; bot_v.anchor_top = 1.0; bot_v.anchor_bottom = 1.0
	bot_v.offset_left = -340; bot_v.offset_right = 340; bot_v.offset_top = -124; bot_v.offset_bottom = -16
	bot_v.add_theme_constant_override("separation", 6)
	ui_layer.add_child(bot_v)

	spell_bar_lbl = _lbl("Spells Locked", 14, Color("74EBD5"))
	spell_bar_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bot_v.add_child(spell_bar_lbl)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 8)
	bot_v.add_child(hbox)
	for i in 4:
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(104, 48)
		slot.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.11, 0.10, 0.85), Color("4A5550"), 2, 8))
		var sl := _lbl("", 13)
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot.add_child(sl)
		hbox.add_child(slot)
		hotbar_slots.append(slot)
		hotbar_labels.append(sl)

	var hint_lbl := _lbl("[Tab] Craft Magic Lantern   •   [E] Talk/Interact   •   [V] Map   •   [T] Lantern / Torch", 12, Color("ADB5BD"))
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bot_v.add_child(hint_lbl)

	_build_dialogue_overlay()
	_build_crafting_overlay()
	_build_pause_overlay()
	_build_end_overlay()


func _build_dialogue_overlay() -> void:
	var ov := ColorRect.new()
	ov.color = Color(0.0, 0.0, 0.0, 0.55)
	ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ov.visible = false
	ui_layer.add_child(ov)
	dialogue_overlay = ov

	var card := PanelContainer.new()
	card.anchor_left = 0.5; card.anchor_right = 0.5; card.anchor_top = 1.0; card.anchor_bottom = 1.0
	card.offset_left = -410; card.offset_right = 410; card.offset_top = -230; card.offset_bottom = -30
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.10, 0.14, 0.96), Color("5CE1E6"), 3, 14))
	ov.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)
	dialogue_step_lbl = _lbl("THE TEACHER'S HOLLOW", 14, Color("74EBD5"))
	v.add_child(dialogue_step_lbl)
	dialogue_text_lbl = _lbl("", 20)
	dialogue_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_text_lbl.custom_minimum_size = Vector2(760, 88)
	v.add_child(dialogue_text_lbl)
	var btn := Button.new()
	btn.text = "Continue  [Space]"
	btn.custom_minimum_size = Vector2(210, 42)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	btn.pressed.connect(_advance_dialogue)
	v.add_child(btn)


func _build_crafting_overlay() -> void:
	var ov := ColorRect.new()
	ov.color = Color(0.0, 0.0, 0.0, 0.65)
	ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ov.visible = false
	ui_layer.add_child(ov)
	crafting_overlay = ov

	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ov.add_child(cc)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(710, 0)
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.10, 0.13, 0.96), Color("5CE1E6"), 2, 14))
	cc.add_child(card)

	var outer_v := VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 8)
	card.add_child(outer_v)
	var title := _lbl("MAGIC WORKBENCH & PORTAL", 22, Color("74EBD5"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer_v.add_child(title)
	craft_status_lbl = _lbl("", 15, Color("FFE066"))
	craft_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer_v.add_child(craft_status_lbl)

	var scroll := ScrollContainer.new()
	scroll.name = "CraftScroll"
	scroll.custom_minimum_size = Vector2(680, 290)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	outer_v.add_child(scroll)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 9)
	scroll.add_child(v)

	for r in RECIPES:
		var row := HBoxContainer.new()
		var left := VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.add_child(_lbl(String(r["name"]), 16))
		left.add_child(_lbl(String(r["desc"]), 12, Color("ADB5BD")))
		row.add_child(left)
		var b := Button.new()
		b.custom_minimum_size = Vector2(150, 36)
		b.pressed.connect(_try_craft.bind(String(r["id"])))
		row.add_child(b)
		craft_buttons[String(r["id"])] = b
		v.add_child(row)

	var sep := HSeparator.new()
	v.add_child(sep)

	var op_row := HBoxContainer.new()
	var op_left := VBoxContainer.new()
	op_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outpost_status_lbl = _lbl("Night Safe Castle", 15, Color("FFD166"))
	op_left.add_child(outpost_status_lbl)
	op_left.add_child(_lbl("Can be built on that Night's Day or Night • Older houses break on later Nights!", 12, Color("ADB5BD")))
	op_row.add_child(op_left)
	outpost_btn = Button.new()
	outpost_btn.custom_minimum_size = Vector2(190, 38)
	outpost_btn.pressed.connect(func():
		var target := _find_target_outpost_for_ui()
		if target != null:
			_try_build_outpost(target)
	)
	op_row.add_child(outpost_btn)
	v.add_child(op_row)

	var p_row := HBoxContainer.new()
	var p_left := VBoxContainer.new()
	p_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_left.add_child(_lbl("Magic Portal to Surface (Build inside Castle Sanctum)", 16, Color("8CE99A")))
	portal_status_lbl = _lbl("", 12, Color("ADB5BD"))
	p_left.add_child(portal_status_lbl)
	p_row.add_child(p_left)
	portal_btn = Button.new()
	portal_btn.custom_minimum_size = Vector2(190, 40)
	portal_btn.pressed.connect(_try_build_portal)
	p_row.add_child(portal_btn)
	v.add_child(p_row)

	var close_btn := Button.new()
	close_btn.text = "Close [Tab]"
	close_btn.custom_minimum_size = Vector2(180, 38)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(func(): _toggle_crafting(false))
	outer_v.add_child(close_btn)


func _build_pause_overlay() -> void:
	var ov := ColorRect.new()
	ov.color = Color(0.0, 0.0, 0.0, 0.65)
	ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ov.visible = false
	ui_layer.add_child(ov)
	pause_overlay = ov
	var cc := CenterContainer.new(); cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ov.add_child(cc)
	var card := PanelContainer.new(); card.custom_minimum_size = Vector2(360, 0)
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.10, 0.13, 0.96), Color("5CE1E6"), 2, 14))
	cc.add_child(card)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 12); card.add_child(v)
	var t := _lbl("PAUSED — DUNGEON 2", 26, Color("74EBD5")); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var res_b := Button.new(); res_b.text = "Resume [Esc]"; res_b.pressed.connect(func(): _toggle_pause(false)); v.add_child(res_b)
	mute_btn = Button.new(); mute_btn.text = "Mute Audio (M)"; mute_btn.pressed.connect(func(): AudioManager.toggle_mute(); mute_btn.text = "Unmute Audio (M)" if AudioManager.is_muted() else "Mute Audio (M)"); v.add_child(mute_btn)
	var sv_b := Button.new(); sv_b.text = "Save & Exit to Menu"; sv_b.pressed.connect(_on_save_and_menu); v.add_child(sv_b)


func _build_end_overlay() -> void:
	var ov := ColorRect.new()
	ov.color = Color(0.0, 0.0, 0.0, 0.78)
	ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ov.visible = false
	ui_layer.add_child(ov)
	end_overlay = ov
	var cc := CenterContainer.new(); cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ov.add_child(cc)
	var card := PanelContainer.new(); card.custom_minimum_size = Vector2(540, 0)
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.10, 0.13, 0.96), Color("8CE99A"), 2, 16))
	cc.add_child(card)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 14); card.add_child(v)
	end_title = _lbl("", 30, Color("8CE99A")); end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(end_title)
	end_subtitle = _lbl("", 17); end_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; end_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(end_subtitle)
	end_stats = _lbl("", 15, Color("DEE2E6")); end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(end_stats)
	continue_btn = Button.new(); continue_btn.text = "Continue (+1 Extra Life)"; continue_btn.pressed.connect(_on_continue_pressed); v.add_child(continue_btn)
	bounce_btn = Button.new(); bounce_btn.text = "Bounce Back"; bounce_btn.pressed.connect(_on_bounce_back_pressed); v.add_child(bounce_btn)
	var mm := Button.new(); mm.text = "Main Menu"; mm.pressed.connect(func(): GameState.skip_splash_once = true; AudioManager.stop_music(); get_tree().paused = false; get_tree().change_scene_to_file("res://main_menu.tscn")); v.add_child(mm)

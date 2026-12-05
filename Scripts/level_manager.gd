extends Node
## Central coordinator for Level 1:
## - Inventory (Wood, Stone, Tools, Torch)
## - Crafting Bench placement & Crafting Menu ([Tab] / [B])
## - House Building interaction ([E]) & Safe Zone HP Regen
## - Unified HUD (Day/Night, HP Bar, Resources, Hotbar, Objectives Checklist, Context Prompts, Toasts)
## - Win / Defeat ("Bounce Back") / Pause ([Esc]) screens.

const GameState = preload("game_state.gd")
const ToolVisuals = preload("tool_visuals.gd")
const WorldMapScript = preload("world_map_widget.gd")

const RECIPES := [
	{"id": "axe", "name": "Axe", "wood": 4, "stone": 2, "needs_bench": true, "desc": "Chops Dead Trees cleanly for Wood"},
	{"id": "hammer", "name": "Hammer", "wood": 8, "stone": 4, "needs_bench": true, "desc": "Breaks boulders for Stone & builds/upgrades House"},
	{"id": "pickaxe", "name": "Pickaxe", "wood": 8, "stone": 8, "needs_bench": true, "desc": "Bonus Stone from boulders & heavy zombie damage"},
	{"id": "torch", "name": "Torch", "wood": 5, "stone": 2, "needs_bench": true, "desc": "Warm flickering light at night [T]"},
]

const BENCH_INTERACT_RADIUS := 4.0

var hero: CharacterBody3D = null
var combat: Node = null
var day_night: Node = null
var spawner: Node = null
var house: Node3D = null
var bench_node: StaticBody3D = null

# Inventory state (mirrored to GameState)
var wood := 0
var stone := 0
var bench_crafted := true
var has_axe := false
var has_hammer := false
var has_pickaxe := false
var has_torch := false
var torch_lit := false
var equipped_slot := 0 ## 0=Hands, 1=Axe, 2=Hammer, 3=Pickaxe

var crafting_open := false
var map_open := false
var objectives_open := false
var paused := false
var game_over := false
var _toast_timer := 0.0
var _near_bench := false
var _map_half_extent := 240.0
var _trespass_timer := 0.0
var _trespass_dmg_timer := 0.0
var _prompt_timer := 0.0
var _world_builder: Node = null

var map_widget: Control = null

# UI Nodes
var ui_layer: CanvasLayer
var day_label: Label
var hp_bar: ProgressBar
var hp_label: Label
var kills_label: Label
var wood_label: Label
var stone_label: Label
var safe_badge: Label
var objectives_toggle_btn: Button
var objectives_label: RichTextLabel
var tutorial_panel: PanelContainer
var tutorial_label: Label
var tutorial_enabled := true
var tutorial_step := 0
var _tutorial_timer := 0.0
var _spawn_origin := Vector3.ZERO
var prompt_panel: PanelContainer
var prompt_label: Label
var boundary_panel: PanelContainer
var boundary_label: Label
var toast_panel: PanelContainer
var toast_label: Label
var vignette_rect: ColorRect
var hotbar_slots: Array[PanelContainer] = []
var hotbar_labels: Array[Label] = []

var crafting_overlay: Control
var craft_bench_status: Label
var craft_buttons := {}
var craft_cost_labels := {}
var house_title_lbl: Label
var house_cost_lbl: Label
var house_btn: Button

var pause_overlay: Control
var mute_btn: Button
var end_overlay: Control
var end_card: PanelContainer
var end_title: Label
var end_subtitle: Label
var end_stats: Label
var continue_btn: Button # TEMP_CONTINUE_FEATURE
var bounce_btn: Button
var next_level_btn: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("level_manager")
	GameState.ensure_world_randomized()
	_load_from_game_state()
	_build_ui()

	await get_tree().process_frame
	_bind_world_nodes()
	_restore_hero_from_save_if_needed()
	_sync_equipment()
	_refresh_all_ui()

	if GameState.resume_from_save:
		GameState.resume_from_save = false
		_show_toast("Welcome back! Resumed Day %d." % _get_day_number(), Color("8CE99A"))
	elif GameState.bounce_back_active:
		GameState.bounce_back_active = false
		_show_toast("Bounce Back! Day %d morning — your gear & house are intact!" % _get_day_number(), Color("8CE99A"))
	else:
		_show_toast("Day 1: Follow the Blue Arrow to your House Plot — your Crafting Table is inside!", Color("FFE082"))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not game_over:
		save_current_progress()


func _restore_hero_from_save_if_needed() -> void:
	if not GameState.resume_from_save:
		return
	if hero != null:
		hero.global_position = GameState.saved_hero_pos
		var model := hero.get_node_or_null("Model") as Node3D
		if model != null:
			model.rotation.y = GameState.saved_hero_yaw
		var cam_pivot := hero.get_node_or_null("CameraPivot") as Node3D
		if cam_pivot != null:
			cam_pivot.rotation.y = GameState.saved_cam_yaw
	if combat != null:
		combat.set("health", clampf(GameState.saved_hero_hp, 1.0, float(combat.get("max_health"))))


func save_current_progress() -> bool:
	if game_over:
		return false
	_save_to_game_state()
	var hp_pos := [0.0, 1.5, 0.0]
	var h_yaw := 0.0
	var c_yaw := 0.0
	if hero != null:
		hp_pos = [hero.global_position.x, hero.global_position.y, hero.global_position.z]
		var model := hero.get_node_or_null("Model") as Node3D
		if model != null:
			h_yaw = model.rotation.y
		var cam_pivot := hero.get_node_or_null("CameraPivot") as Node3D
		if cam_pivot != null:
			c_yaw = cam_pivot.rotation.y
	var extra := {
		"day_number": _get_day_number(),
		"current_night": _get_night_number(),
		"time_of_day": float(day_night.get("time_of_day")) if day_night != null else 0.28,
		"is_night": bool(day_night.get("is_night")) if day_night != null else false,
		"hero_pos": hp_pos,
		"hero_yaw": h_yaw,
		"cam_yaw": c_yaw,
		"hero_hp": float(combat.get("health")) if combat != null else 100.0,
		"house_hp": float(house.get("house_hp")) if house != null else 120.0,
		"door_open": bool(house.get("door_open")) if house != null else true,
	}
	return GameState.save_to_disk(extra)


func _load_from_game_state() -> void:
	wood = GameState.wood
	stone = GameState.stone
	bench_crafted = true
	GameState.bench_crafted = true
	has_axe = GameState.has_axe
	has_hammer = GameState.has_hammer
	has_pickaxe = GameState.has_pickaxe
	has_torch = GameState.has_torch
	torch_lit = GameState.torch_lit
	equipped_slot = GameState.equipped_slot


func _save_to_game_state() -> void:
	GameState.wood = wood
	GameState.stone = stone
	GameState.bench_crafted = true
	GameState.has_axe = has_axe
	GameState.has_hammer = has_hammer
	GameState.has_pickaxe = has_pickaxe
	GameState.has_torch = has_torch
	GameState.torch_lit = torch_lit
	GameState.equipped_slot = equipped_slot


func _bind_world_nodes() -> void:
	hero = get_tree().get_first_node_in_group("player") as CharacterBody3D
	combat = get_tree().get_first_node_in_group("player_combat")
	day_night = get_node_or_null("../DayNight")
	spawner = get_node_or_null("../ZombieSpawner")
	house = get_node_or_null("../House") as Node3D

	if combat != null:
		combat.health_changed.connect(_on_health_changed)
		combat.player_died.connect(_on_player_died)
		combat.resource_hit_result.connect(_on_resource_hit)

	if day_night != null:
		day_night.night_started.connect(_on_night_started)
		day_night.day_started.connect(_on_day_started)
		day_night.all_nights_survived.connect(_on_all_nights_survived)

	if spawner != null:
		spawner.kills_changed.connect(_on_kills_changed)
		spawner.kill_goal_reached.connect(_on_kill_goal_reached)

	if house != null:
		house.tier_changed.connect(_on_house_tier_changed)
		house.build_finished.connect(_on_house_build_finished)
		house.house_damaged.connect(_on_house_damaged)
		house.house_destroyed.connect(_on_house_destroyed)

	for p in get_tree().get_nodes_in_group("pickups"):
		if p.has_signal("picked_up"):
			p.picked_up.connect(_on_ground_picked_up)

	bench_crafted = true
	_spawn_bench_at(GameState.bench_pos)

	if hero != null:
		_spawn_origin = hero.global_position

	_world_builder = get_parent()
	var world_size := float(_world_builder.get("area_size")) if _world_builder != null and _world_builder.get("area_size") != null else 480.0
	_map_half_extent = world_size * 0.5
	if map_widget != null:
		map_widget.call("bind", hero, house, self, _map_half_extent)


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and toast_panel != null:
			toast_panel.visible = false

	if game_over or paused:
		return

	_update_day_hud()
	_update_bench_proximity()
	_update_safe_zone(delta)
	_update_boundary_warning(delta)
	_prompt_timer -= delta
	if _prompt_timer <= 0.0:
		_prompt_timer = 0.08
		_update_context_prompt()
	_update_tutorial_banner(delta)


func _input(event: InputEvent) -> void:
	if game_over:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		if k == KEY_ESCAPE:
			if map_open and map_widget != null:
				map_widget.call("toggle_expanded", false)
			elif crafting_open:
				_toggle_crafting(false)
			else:
				_toggle_pause(not paused)
			get_viewport().set_input_as_handled()
			return

		if paused:
			return

		if k == KEY_TAB or k == KEY_B:
			if map_open and map_widget != null:
				map_widget.call("toggle_expanded", false)
			_toggle_crafting(not crafting_open)
			get_viewport().set_input_as_handled()
			return

		if k == KEY_V:
			if crafting_open:
				_toggle_crafting(false)
			if map_widget != null:
				map_widget.call("toggle_expanded", not map_open)
			get_viewport().set_input_as_handled()
			return

		if k == KEY_O and not map_open and not crafting_open:
			_toggle_objectives()
			get_viewport().set_input_as_handled()
			return

		if map_open:
			return

		if crafting_open:
			if k == KEY_1:
				_try_craft("axe")
				get_viewport().set_input_as_handled()
			elif k == KEY_2:
				_try_craft("hammer")
				get_viewport().set_input_as_handled()
			elif k == KEY_3:
				_try_craft("pickaxe")
				get_viewport().set_input_as_handled()
			elif k == KEY_4:
				_try_craft("torch")
				get_viewport().set_input_as_handled()
			elif k == KEY_5:
				_try_build_house_stage()
				get_viewport().set_input_as_handled()
		else:
			if k == KEY_E:
				_handle_interact()
			elif k == KEY_T:
				_toggle_torch()
			elif k == KEY_H:
				tutorial_enabled = not tutorial_enabled
				if tutorial_panel != null:
					tutorial_panel.visible = tutorial_enabled and tutorial_step < 5
				_show_toast("Tutorial Tips On" if tutorial_enabled else "Tutorial Tips Hidden ([H] to show)", Color("A5D8FF"))
			elif k == KEY_1:
				_equip_slot(0)
			elif k == KEY_2:
				_equip_slot(1)
			elif k == KEY_3:
				_equip_slot(2)
			elif k == KEY_4:
				_equip_slot(3)
			elif k == KEY_5:
				_toggle_torch()
			elif k == KEY_ALT:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				else:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			elif k == KEY_M:
				var muted := AudioManager.toggle_mute()
				_show_toast("Audio Muted" if muted else "Audio Unmuted", Color("B2BEC3"))


# ---------------------------------------------------------------- Actions & Interactions

func _handle_interact() -> void:
	if hero == null:
		return
	# 1. Pick up nearby pebble
	var nearest_pebble := _find_nearest_pebble(2.6)
	if nearest_pebble != null:
		nearest_pebble.call("collect")
		return

	# 2. House Door ALWAYS has priority over Bench so you can open/close & walk inside anytime!
	if house != null and house.call("is_built") and house.call("is_near_door", hero.global_position, 3.5):
		var opened: bool = house.call("toggle_door")
		_show_toast("Door Opened — Walk inside!" if opened else "Door Closed — Safe Zone Active!", Color("A3E635"))
		return

	# 3. Open Crafting Menu when near bench
	if _near_bench:
		_toggle_crafting(true)
		return

	# 4. House Plot reminder: all building/upgrading happens at Crafting Table
	if house != null and not house.call("is_max_tier") and house.call("is_near_build_site", hero.global_position, 5.8):
		AudioManager.play_sfx("ui_error", 0.04, -5.0)
		_show_toast("Craft & upgrade your House at the Crafting Table!", Color("FFE082"))
		return


func _try_build_house_stage() -> void:
	if house == null or house.call("is_max_tier") or bool(house.get("is_building")):
		if house != null and bool(house.get("is_building")):
			_show_toast("Construction already in progress!", Color("FFE082"))
		return
	if not _near_bench:
		AudioManager.play_sfx("ui_error", 0.04, -4.0)
		_show_toast("Stand near the Crafting Table inside your House Plot!", Color("FF8787"))
		return
	var next_tier := int(house.get("house_tier")) + 1
	var cur_day := _get_day_number()
	if next_tier > cur_day:
		AudioManager.play_sfx("ui_error", 0.04, -4.0)
		_show_toast("Tier %d unlocks on Day %d! Survive today first." % [next_tier, next_tier], Color("FFE082"))
		return
	if not has_hammer:
		AudioManager.play_sfx("ui_error", 0.04, -4.0)
		_show_toast("Craft a Hammer at the Crafting Table first!", Color("FF8787"))
		return
	var info: Dictionary = house.call("get_next_tier_info")
	var req_wood := int(info["wood"])
	var req_stone := int(info["stone"])
	if wood < req_wood or stone < req_stone:
		AudioManager.play_sfx("ui_error", 0.04, -4.0)
		_show_toast("Need %d Wood & %d Stone for Tier %d (%s)!" % [req_wood, req_stone, int(info["tier"]), info["name"]], Color("FF8787"))
		return
	wood -= req_wood
	stone -= req_stone
	_save_to_game_state()
	if crafting_open:
		_toggle_crafting(false)
	var res: Dictionary = house.call("upgrade_house_animated")
	if res.get("ok", false):
		_show_toast("Constructing Castle Tier %d: %s..." % [int(res["tier"]), res["name"]], Color("FFE082"))
	_refresh_all_ui()


func _on_house_build_finished(new_tier: int, tier_name: String) -> void:
	_save_to_game_state()
	_show_toast("Castle Tier %d Built: %s! (Safe through Night %d)" % [new_tier, tier_name, new_tier], Color("8CE99A"))
	_refresh_all_ui()
	_check_victory()


func _try_craft(recipe_id: String) -> void:
	var rec := {}
	for r in RECIPES:
		if r["id"] == recipe_id:
			rec = r
			break
	if rec.is_empty():
		return

	if _is_recipe_crafted(recipe_id):
		_show_toast("%s is already crafted!" % rec["name"], Color("B2BEC3"))
		return
	if rec["needs_bench"] and not _near_bench:
		AudioManager.play_sfx("ui_error", 0.04, -4.0)
		_show_toast("Walk inside your House Plot to the Crafting Table to craft %s!" % rec["name"], Color("FF8787"))
		return
	var req_w := int(rec["wood"])
	var req_s := int(rec["stone"])
	if wood < req_w or stone < req_s:
		AudioManager.play_sfx("ui_error", 0.04, -4.0)
		_show_toast("Not enough resources for %s!" % rec["name"], Color("FF8787"))
		return

	wood -= req_w
	stone -= req_s
	match recipe_id:
		"axe":
			has_axe = true
			equipped_slot = 1
		"hammer":
			has_hammer = true
			equipped_slot = 2
		"pickaxe":
			has_pickaxe = true
			equipped_slot = 3
		"torch":
			has_torch = true
			torch_lit = true

	_save_to_game_state()
	_sync_equipment()
	AudioManager.play_sfx("craft", 0.06, -2.0)
	_show_toast("Crafted %s!" % rec["name"], Color("8CE99A"))
	_refresh_all_ui()
	_check_victory()


func _place_bench_in_front() -> void:
	var pos := GameState.bench_pos
	if hero != null:
		var cam_pivot := hero.get_node_or_null("CameraPivot") as Node3D
		var fwd := -cam_pivot.global_basis.z if cam_pivot != null else Vector3(0.0, 0.0, -1.0)
		fwd.y = 0.0
		fwd = fwd.normalized()
		pos = hero.global_position + fwd * 2.4
		pos.y = 0.0
	GameState.bench_pos = pos
	_spawn_bench_at(pos)


func _spawn_bench_at(pos: Vector3) -> void:
	if bench_node != null and is_instance_valid(bench_node):
		return
	bench_node = ToolVisuals.create_crafting_bench_node()
	get_parent().add_child(bench_node)
	bench_node.global_position = Vector3(pos.x, 0.0, pos.z)
	_update_bench_proximity()


func _equip_slot(slot: int) -> void:
	if slot == 1 and not has_axe:
		AudioManager.play_sfx("ui_error", 0.04, -5.0)
		_show_toast("Axe not crafted yet!", Color("FF8787"))
		return
	if slot == 2 and not has_hammer:
		AudioManager.play_sfx("ui_error", 0.04, -5.0)
		_show_toast("Hammer not crafted yet!", Color("FF8787"))
		return
	if slot == 3 and not has_pickaxe:
		AudioManager.play_sfx("ui_error", 0.04, -5.0)
		_show_toast("Pickaxe not crafted yet!", Color("FF8787"))
		return
	equipped_slot = slot
	_save_to_game_state()
	_sync_equipment()
	AudioManager.play_sfx("equip_cloth" if slot == 0 else "equip", 0.06, -5.0)
	_refresh_hotbar()


func _toggle_torch() -> void:
	if not has_torch:
		AudioManager.play_sfx("ui_error", 0.04, -5.0)
		_show_toast("Torch not crafted yet! Craft at Bench (5 Wood, 2 Stone)", Color("FF8787"))
		return
	torch_lit = not torch_lit
	_save_to_game_state()
	_sync_equipment()
	AudioManager.play_sfx("torch_light" if torch_lit else "torch_off", 0.06, -3.0)
	_show_toast("Torch Lit" if torch_lit else "Torch Extinguished", Color("FFD166"))
	_refresh_hotbar()


func _sync_equipment() -> void:
	if hero != null and hero.has_method("update_tool_visuals"):
		hero.call("update_tool_visuals", equipped_slot, has_axe, has_hammer, has_pickaxe, has_torch, torch_lit)
	AudioManager.set_torch_ambience(has_torch and torch_lit and not game_over)
	if combat != null and combat.has_method("set_weapon_bonus"):
		var bonus := 0.0
		if equipped_slot == 1 and has_axe:
			bonus = 4.0
		elif equipped_slot == 2 and has_hammer:
			bonus = 7.0
		elif equipped_slot == 3 and has_pickaxe:
			bonus = 13.0
		combat.call("set_weapon_bonus", bonus)


# ---------------------------------------------------------------- Signal Callbacks

func _on_resource_hit(res: Dictionary) -> void:
	if not res.get("ok", false):
		var reason := String(res.get("reason", ""))
		if reason == "need_axe":
			_show_toast("Need an Axe to cut Dead Trees! Pick up Fallen Wood & Stones, then craft Axe at House.", Color("FF8787"))
		elif reason == "equip_axe":
			_show_toast("Equip your Axe [2] in hand to chop Dead Trees! (Fists only hit Zombies)", Color("FFE082"))
		elif reason == "need_hammer":
			_show_toast("Need a Hammer or Pickaxe to break stones! Craft at House Crafting Table.", Color("FF8787"))
		elif reason == "equip_stone_tool":
			_show_toast("Equip Hammer [3] or Pickaxe [4] in hand to break stones! (Fists only hit Zombies)", Color("FFE082"))
		elif reason == "green_tree":
			_show_toast("Green trees cannot be cut — chop leafless Dead Trees with Axe!", Color("FFE082"))
		return
	var rtype := String(res.get("type", ""))
	var amt := int(res.get("amount", 0))
	if rtype == "wood":
		wood += amt
		GameState.total_wood_gathered += amt
		_show_toast("+%d Wood" % amt, Color("D4A373"))
	elif rtype == "stone":
		stone += amt
		GameState.total_stone_gathered += amt
		_show_toast("+%d Stone" % amt, Color("CED4DA"))
	_save_to_game_state()
	_refresh_all_ui()


func _on_ground_picked_up(resource_type: String, amount: int) -> void:
	if resource_type == "wood":
		wood += amount
		GameState.total_wood_gathered += amount
		_show_toast("+%d Wood (Log)" % amount, Color("D4A373"))
	else:
		stone += amount
		GameState.total_stone_gathered += amount
		_show_toast("+%d Stone (Pebble)" % amount, Color("CED4DA"))
	_save_to_game_state()
	_refresh_all_ui()


func _on_health_changed(cur: float, maximum: float) -> void:
	if hp_bar != null:
		hp_bar.max_value = maximum
		var prev := hp_bar.value
		hp_bar.value = cur
		if cur < prev:
			_flash_vignette(Color(0.85, 0.08, 0.08, 0.42))
	if hp_label != null:
		hp_label.text = "HP: %d / %d" % [int(ceilf(cur)), int(maximum)]


func _on_kills_changed(_k: int) -> void:
	_refresh_all_ui()
	_check_victory()


func _on_kill_goal_reached() -> void:
	AudioManager.play_sfx("objective_done", 0.02, -2.0)
	_show_toast("Objective Complete: 50 Zombies Slain!", Color("8CE99A"))
	_refresh_all_ui()
	_check_victory()


func _on_house_tier_changed(_tier: int, _max_tier: int) -> void:
	_refresh_all_ui()
	_check_victory()


func _on_house_damaged(hp: float, max_hp: float) -> void:
	_show_toast("Zombies are breaking your outdated House! (%d/%d HP) Upgrade!" % [int(ceilf(hp)), int(max_hp)], Color("FF8787"))


func _on_house_destroyed() -> void:
	_show_toast("Your House collapsed! Zombies broke through — rebuild & upgrade!", Color("FF6B6B"))
	_refresh_all_ui()


func _on_night_started(night_num: int) -> void:
	_show_toast("Night %d / 7 has fallen! Zombies are hunting!" % night_num, Color("FF8787"))
	_refresh_all_ui()


func _on_day_started(day_num: int) -> void:
	_show_toast("Dawn of Day %d! Progress auto-saved." % day_num, Color("FFE082"))
	save_current_progress()
	_refresh_all_ui()


func _on_all_nights_survived() -> void:
	if _are_all_objectives_done():
		_trigger_victory()
	else:
		_show_toast("7 Nights Survived! Finish remaining objectives to complete Dungeon 1!", Color("FFD166"))
		_refresh_all_ui()


func _on_player_died() -> void:
	if game_over:
		return
	game_over = true
	await get_tree().create_timer(1.4).timeout
	_show_defeat_screen()


# ---------------------------------------------------------------- Proximity & Checks

func _update_bench_proximity() -> void:
	if not bench_crafted or bench_node == null or hero == null:
		_near_bench = false
		return
	var d := Vector2(hero.global_position.x - bench_node.global_position.x, hero.global_position.z - bench_node.global_position.z).length()
	_near_bench = d <= BENCH_INTERACT_RADIUS
	if crafting_open:
		_refresh_crafting_panel()


func _update_safe_zone(delta: float) -> void:
	if hero == null or house == null or safe_badge == null:
		return
	var stance_str := String(hero.call("get_stance_name")) if hero.has_method("get_stance_name") else ""
	if not house.call("is_built"):
		if stance_str != "":
			safe_badge.visible = true
			safe_badge.text = "STANCE: " + stance_str
			safe_badge.add_theme_color_override("font_color", Color("A5D8FF"))
		else:
			safe_badge.visible = false
		return
	var cur_night := _get_night_number()
	var is_night := bool(day_night.get("is_night")) if day_night != null else false
	var tier := int(house.get("house_tier"))
	var inside: bool = house.call("is_player_inside", hero.global_position)
	var strong: bool = house.call("is_strong_for_night", cur_night, is_night)
	var safe: bool = house.call("is_player_safe", hero.global_position, cur_night, is_night)

	if is_night and not strong:
		safe_badge.visible = true
		safe_badge.text = "HOUSE WEAK (Tier %d < Night %d)! HP: %d/%d" % [tier, cur_night, int(house.get("house_hp")), int(house.get("house_max_hp"))]
		safe_badge.add_theme_color_override("font_color", Color("FF8787"))
	elif safe:
		safe_badge.visible = true
		safe_badge.text = "SAFE ZONE (Tier %d) • HP Regenerating" % tier
		safe_badge.add_theme_color_override("font_color", Color("8CE99A"))
		if combat != null:
			combat.call("heal", 5.5 * delta)
	elif inside:
		safe_badge.visible = true
		safe_badge.text = "INSIDE HOUSE (Tier %d) • Close Door [E] for Safe Zone" % tier
		safe_badge.add_theme_color_override("font_color", Color("FFD166"))
	elif stance_str != "":
		safe_badge.visible = true
		safe_badge.text = "STANCE: " + stance_str
		safe_badge.add_theme_color_override("font_color", Color("A5D8FF"))
	else:
		safe_badge.visible = false


func _update_boundary_warning(delta: float) -> void:
	if hero == null or boundary_panel == null or boundary_label == null:
		return
	var dist_from_center := maxf(absf(hero.global_position.x), absf(hero.global_position.z))
	var dist_to_edge := maxf(_map_half_extent - dist_from_center, 0.0)
	var sb := boundary_panel.get_theme_stylebox("panel") as StyleBoxFlat

	if dist_to_edge <= 8.0:
		boundary_panel.visible = true
		if sb != null:
			sb.bg_color = Color(0.32, 0.04, 0.05, 0.94)
			sb.border_color = Color("FF4D4F")
		boundary_label.add_theme_color_override("font_color", Color("FFE3E3"))
		if dist_to_edge <= 5.0:
			_trespass_timer += delta
			if _trespass_timer < 2.5:
				boundary_label.text = "TRESPASSING WARNING! RESTRICTED AREA — TURN BACK! (%.1fs)" % maxf(2.5 - _trespass_timer, 0.0)
			else:
				boundary_label.text = "TRESPASSING! RESTRICTED AREA — TAKING DAMAGE! TURN BACK!"
				_trespass_dmg_timer += delta
				if _trespass_dmg_timer >= 1.2:
					_trespass_dmg_timer = 0.0
					if combat != null:
						combat.call("take_damage", 5.0)
		else:
			_trespass_timer = 0.0
			_trespass_dmg_timer = 0.0
			boundary_label.text = "TRESPASSING WARNING! RESTRICTED BOUNDARY AHEAD — TURN BACK!"
	elif dist_to_edge <= 18.0:
		boundary_panel.visible = true
		_trespass_timer = 0.0
		_trespass_dmg_timer = 0.0
		if sb != null:
			sb.bg_color = Color(0.22, 0.14, 0.03, 0.90)
			sb.border_color = Color("FFA94D")
		boundary_label.add_theme_color_override("font_color", Color("FFE082"))
		boundary_label.text = "CAUTION: APPROACHING RESTRICTED MAP BOUNDARY (%dm)" % int(ceilf(dist_to_edge))
	else:
		boundary_panel.visible = false
		_trespass_timer = 0.0
		_trespass_dmg_timer = 0.0


func _update_context_prompt() -> void:
	if hero == null or prompt_panel == null or crafting_open:
		if prompt_panel != null:
			prompt_panel.visible = false
		return

	var text := ""
	var peb := _find_nearest_pebble(2.6)
	if peb != null:
		var rtype := String(peb.get("resource_type"))
		text = "[E] Pick up Wood (+1)" if rtype == "wood" else "[E] Pick up Stone (+1)"
	elif house != null and house.call("is_built") and house.call("is_near_door", hero.global_position, 3.5):
		var is_open := bool(house.get("door_open"))
		text = "[E] Close Door (Lock Safe Zone)" if is_open else "[E] Open Door (Walk Inside)"
	elif _near_bench:
		text = "[E] Open Crafting Table  (or press [Tab])"
	else:
		var near_res := _find_nearest_in_group("resource_nodes", 3.5)
		if near_res != null:
			var kind := String(near_res.get("kind"))
			if kind == "tree":
				if not has_axe:
					text = "Dead Tree — Craft an Axe at House Crafting Table first!"
				elif equipped_slot != 1:
					text = "Dead Tree — Press [2] to Equip Axe, then [F / LMB] to Chop!"
				else:
					text = "Dead Tree — Press [F] or [LMB] to Chop with Axe!"
			elif not has_hammer and not has_pickaxe:
				text = "Boulder — Craft a Hammer at the Crafting Table first!"
			elif equipped_slot != 2 and equipped_slot != 3:
				text = "Boulder — Press [3] Hammer or [4] Pickaxe to Mine Stone!"
			else:
				text = "Boulder — Press [F] or [LMB] to Mine Stone!"
		elif house != null and not house.call("is_max_tier") and house.call("is_near_build_site", hero.global_position, 5.8):
			var info: Dictionary = house.call("get_next_tier_info")
			text = "House Plot (Next: Tier %d %s) — Craft at Crafting Table!" % [int(info["tier"]), info["name"]]
		else:
			var near_z := _find_nearest_in_group("zombies", 6.5)
			if near_z != null:
				text = "Zombie Nearby!  [F / LMB] Attack  •  [Q] Dodge  •  [T] Torch"
			else:
				var near_green := _world_builder != null and _world_builder.has_method("is_near_green_tree") and bool(_world_builder.call("is_near_green_tree", hero.global_position, 2.8))
				if near_green:
					text = "Green Tree (Cannot Cut) — Find leafless Dead Trees for Wood"

	prompt_panel.visible = text != ""
	prompt_label.text = text


func _find_nearest_in_group(group_name: String, radius: float) -> Node3D:
	if hero == null:
		return null
	var best: Node3D = null
	var best_d := radius
	for n in get_tree().get_nodes_in_group(group_name):
		var n3 := n as Node3D
		if n3 == null or n3.get("depleted") == true or n3.get("dead") == true:
			continue
		var d := Vector2(hero.global_position.x - n3.global_position.x, hero.global_position.z - n3.global_position.z).length()
		if d < best_d:
			best_d = d
			best = n3
	return best


func _update_tutorial_banner(delta: float) -> void:
	if tutorial_panel == null or tutorial_label == null:
		return
	if not tutorial_enabled or hero == null:
		tutorial_panel.visible = false
		return

	_tutorial_timer += delta
	if tutorial_step == 0:
		if hero.global_position.distance_to(_spawn_origin) > 4.0 or _tutorial_timer > 9.0:
			tutorial_step = 1
	if tutorial_step == 1 and ((wood >= 4 and stone >= 2) or has_axe):
		tutorial_step = 2
	if tutorial_step == 2 and has_axe:
		tutorial_step = 3
	if tutorial_step == 3 and house != null and bool(house.call("is_built")):
		tutorial_step = 4
		_tutorial_timer = 0.0
	if tutorial_step == 4 and _get_night_number() >= 1 and _get_day_number() >= 2:
		tutorial_step = 5

	if tutorial_step >= 5:
		tutorial_panel.visible = false
		return

	var tips := [
		"TUTORIAL (1/5): Walk [WASD], Turn [Mouse / Arrows], Crouch [C], Prone [Z], Jump [Space]",
		"TUTORIAL (2/5): Pick up 4 Fallen Wood Logs & 2 ground Stones [E] around the forest",
		"TUTORIAL (3/5): Follow Blue Arrow to House Plot & craft Axe [1] at the Crafting Table [E / Tab]",
		"TUTORIAL (4/5): Chop Dead Trees with Axe [F/LMB], craft Hammer [2] & Torch [4], Build House [5]!",
		"TUTORIAL (5/5): At Night press [T] for Torch & fight [F/LMB], or hide inside House & close Door [E]!",
	]
	tutorial_panel.visible = true
	tutorial_label.text = "%s   ([H] Hide)" % tips[tutorial_step]


func _find_nearest_pebble(radius: float) -> Node3D:
	if hero == null:
		return null
	var best: Node3D = null
	var best_d := radius
	for p in get_tree().get_nodes_in_group("pickups"):
		var p3 := p as Node3D
		if p3 == null or p3.get("collected") == true:
			continue
		var d := Vector2(hero.global_position.x - p3.global_position.x, hero.global_position.z - p3.global_position.z).length()
		if d < best_d:
			best_d = d
			best = p3
	return best


func _get_day_number() -> int:
	return int(day_night.get("day_number")) if day_night != null else 1


func _get_night_number() -> int:
	return int(day_night.get("current_night")) if day_night != null else 0


func _get_total_nights() -> int:
	return int(day_night.get("total_nights")) if day_night != null else 7


func _get_kills() -> int:
	return int(spawner.get("kills")) if spawner != null else GameState.kills


func _get_kill_goal() -> int:
	return int(spawner.get("kill_goal")) if spawner != null else 50


func _are_all_objectives_done() -> bool:
	var house_done := house != null and bool(house.call("is_complete"))
	var nights_done := day_night != null and bool(day_night.get("finished"))
	return has_axe and has_hammer and has_pickaxe and has_torch and house_done and _get_kills() >= _get_kill_goal() and nights_done


func _check_victory() -> void:
	if not game_over and _are_all_objectives_done():
		_trigger_victory()


# ---------------------------------------------------------------- Modals (Crafting, Pause, Victory, Defeat)

func _on_map_toggled(open: bool) -> void:
	map_open = open
	if hero != null and not game_over and not paused:
		hero.call("set_input_locked", open)
	AudioManager.play_sfx("ui_open" if open else "ui_close", 0.04, -5.0)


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


var _victory_seq_id := 0


func _trigger_victory() -> void:
	game_over = true
	_victory_seq_id += 1
	GameState.dungeon1_completed = true
	GameState.save_progression()
	GameState.delete_save_file()
	AudioManager.play_sfx("victory", 0.0, -1.0)
	if hero != null:
		hero.call("set_input_locked", true)
	get_tree().paused = true
	end_overlay.visible = true
	if end_card != null:
		end_card.custom_minimum_size = Vector2(760, 420)
	end_title.add_theme_font_size_override("font_size", 54)
	end_title.text = "DUNGEON 1 COMPLETED!"
	end_title.add_theme_color_override("font_color", Color("8CE99A"))
	end_subtitle.text = "You survived all 7 Nights and conquered the Foggy Jungle!\nContinue to Dungeon 2: The Teacher's Hollow or return to Main Menu."
	if continue_btn != null:
		continue_btn.visible = false
	bounce_btn.visible = false
	if next_level_btn != null:
		next_level_btn.visible = true
		next_level_btn.text = "Continue to Dungeon 2 ->"
	end_stats.text = _format_stats()


func _return_to_menu_after_victory() -> void:
	_victory_seq_id += 1
	GameState.skip_splash_once = true
	AudioManager.stop_music()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://main_menu.tscn")


func _show_defeat_screen() -> void:
	if hero != null:
		hero.call("set_input_locked", true)
	get_tree().paused = true
	end_overlay.visible = true
	end_title.text = "YOU FELL IN THE JUNGLE"
	end_title.add_theme_color_override("font_color", Color("FF7675"))
	var day_num := _get_day_number()
	var is_night := bool(day_night.get("is_night")) if day_night != null else false
	var night_num := _get_night_number()
	var retry_day := night_num if (is_night and night_num > 0) else day_num
	end_subtitle.text = "Use Continue (+1 Extra Life) right here, or Bounce Back to Day %d morning!" % retry_day
	if continue_btn != null:
		continue_btn.visible = true
	if next_level_btn != null:
		next_level_btn.visible = false
	bounce_btn.visible = true
	bounce_btn.text = "Bounce Back (Retry Day %d Morning)" % retry_day
	end_stats.text = _format_stats()


func _format_stats() -> String:
	var h_tier := int(house.get("house_tier")) if house != null else 0
	return "Zombies Killed: %d / %d\nHouse Tier: %d / 7\nWood Gathered: %d   •   Stone Gathered: %d\nBounce Backs: %d   •   Extra Lives Used: %d" % [
		_get_kills(), _get_kill_goal(), h_tier,
		GameState.total_wood_gathered, GameState.total_stone_gathered,
		GameState.times_bounced_back, GameState.continues_used
	]


# TEMP_CONTINUE_FEATURE: Revive player in-place with full HP (can be removed later).
func _on_continue_pressed() -> void:
	AudioManager.play_sfx("craft", 0.04, -1.0)
	GameState.continues_used += 1
	game_over = false
	end_overlay.visible = false
	get_tree().paused = false
	if combat != null and combat.has_method("revive_in_place"):
		combat.call("revive_in_place")
	_show_toast("Extra Life Used! You are shielded for 3.5s!", Color("8CE99A"))
	_refresh_all_ui()


func _on_bounce_back_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	var day_num := _get_day_number()
	var night_num := _get_night_number()
	var is_night := bool(day_night.get("is_night")) if day_night != null else false
	GameState.prepare_bounce_back(day_num, night_num, is_night, _get_kills())
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_restart_level_pressed() -> void:
	AudioManager.play_sfx("ui_click")
	GameState.delete_save_file()
	GameState.reset_level_state()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_save_progress_pressed() -> void:
	if save_current_progress():
		AudioManager.play_sfx("craft", 0.04, -3.0)
		_show_toast("Progress Saved! Resume anytime from Main Menu.", Color("8CE99A"))
	else:
		AudioManager.play_sfx("ui_error")
		_show_toast("Could not save progress.", Color("FF8787"))


func _on_save_and_menu_pressed() -> void:
	save_current_progress()
	_on_main_menu_pressed()


func _on_main_menu_pressed() -> void:
	_victory_seq_id += 1
	AudioManager.play_sfx("ui_click")
	GameState.skip_splash_once = true
	AudioManager.stop_music()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://main_menu.tscn")


# ---------------------------------------------------------------- UI Refresh

func _refresh_all_ui() -> void:
	_update_day_hud()
	if wood_label != null:
		wood_label.text = "Wood: %d" % wood
	if stone_label != null:
		stone_label.text = "Stone: %d" % stone
	if kills_label != null:
		kills_label.text = "Zombies: %d / %d" % [_get_kills(), _get_kill_goal()]
	if combat != null:
		_on_health_changed(float(combat.get("health")), float(combat.get("max_health")))
	_refresh_objectives()
	_refresh_hotbar()
	if crafting_open:
		_refresh_crafting_panel()


func _update_day_hud() -> void:
	if day_label == null or day_night == null:
		return
	var clock: String = day_night.call("get_clock_string")
	var is_night := bool(day_night.get("is_night"))
	var night_n := _get_night_number()
	var tot_n := _get_total_nights()
	var day_n := _get_day_number()
	if day_night.get("finished") == true:
		day_label.text = "DUNGEON 1 • Day %d  •  7/7 Nights Survived!  (%s)" % [day_n, clock]
		day_label.add_theme_color_override("font_color", Color("8CE99A"))
	elif is_night:
		day_label.text = "DUNGEON 1 • NIGHT %d / %d   •   %s" % [night_n, tot_n, clock]
		day_label.add_theme_color_override("font_color", Color("FF8787"))
	else:
		day_label.text = "DUNGEON 1 • DAY %d   (Night %d / %d next)   •   %s" % [day_n, night_n + 1, tot_n, clock]
		day_label.add_theme_color_override("font_color", Color("FFE082"))


func _toggle_objectives(open: bool = not objectives_open) -> void:
	objectives_open = open
	if objectives_label != null:
		objectives_label.visible = objectives_open
	AudioManager.play_sfx("ui_open" if objectives_open else "ui_close", 0.04, -6.0)
	_refresh_objectives()


func _refresh_objectives() -> void:
	if objectives_label == null:
		return
	var h_tier := int(house.get("house_tier")) if house != null else 0
	var k := _get_kills()
	var kg := _get_kill_goal()
	var n_cur := _get_night_number()
	var n_tot := _get_total_nights()
	var n_done := day_night != null and bool(day_night.get("finished"))

	var done_count := int(has_axe) + int(has_hammer) + int(has_pickaxe) + int(has_torch) + int(h_tier >= 1) + int(k >= kg) + int(n_done)
	if objectives_toggle_btn != null:
		var arrow := "▾" if objectives_open else "▸"
		objectives_toggle_btn.text = "OBJECTIVES (%d/7) [O] %s" % [done_count, arrow]

	var lines: Array[String] = [
		_obj_line("Axe", has_axe, "1/1" if has_axe else "0/1"),
		_obj_line("Hammer", has_hammer, "1/1" if has_hammer else "0/1"),
		_obj_line("Pickaxe", has_pickaxe, "1/1" if has_pickaxe else "0/1"),
		_obj_line("Torch", has_torch, "1/1" if has_torch else "0/1"),
		_obj_line("Build House", h_tier >= 1, "Tier %d/7" % h_tier),
		_obj_line("Kill Zombies", k >= kg, "%d/%d" % [mini(k, kg), kg]),
		_obj_line("Survive Nights", n_done, "%d/%d" % [mini(n_cur, n_tot), n_tot]),
	]
	objectives_label.text = "\n".join(lines)


func _obj_line(title: String, done: bool, progress: String) -> String:
	if done:
		return "[color=#8CE99A][✓] %s (%s)[/color]" % [title, progress]
	return "[color=#E9ECEF][  ] %s (%s)[/color]" % [title, progress]


func _refresh_hotbar() -> void:
	var slot_info := [
		{"name": "1: Fists", "unlocked": true, "active": equipped_slot == 0},
		{"name": "2: Axe", "unlocked": has_axe, "active": equipped_slot == 1},
		{"name": "3: Hammer", "unlocked": has_hammer, "active": equipped_slot == 2},
		{"name": "4: Pickaxe", "unlocked": has_pickaxe, "active": equipped_slot == 3},
		{"name": "5: Torch [T]", "unlocked": has_torch, "active": has_torch and torch_lit},
	]
	for i in hotbar_slots.size():
		var s: Dictionary = slot_info[i]
		var panel := hotbar_slots[i]
		var lbl := hotbar_labels[i]
		lbl.text = s["name"]
		var sb := panel.get_theme_stylebox("panel") as StyleBoxFlat
		if not s["unlocked"]:
			lbl.add_theme_color_override("font_color", Color("6C757D"))
			sb.border_color = Color("343A40")
			sb.bg_color = Color(0.07, 0.10, 0.09, 0.72)
		elif s["active"]:
			lbl.add_theme_color_override("font_color", Color("FFD166"))
			sb.border_color = Color("FFD166")
			sb.bg_color = Color(0.18, 0.24, 0.17, 0.92)
		else:
			lbl.add_theme_color_override("font_color", Color("F1F3F5"))
			sb.border_color = Color("5C6B61")
			sb.bg_color = Color(0.08, 0.13, 0.11, 0.84)


func _is_recipe_crafted(id: String) -> bool:
	match id:
		"axe": return has_axe
		"hammer": return has_hammer
		"pickaxe": return has_pickaxe
		"torch": return has_torch
	return false


func _refresh_crafting_panel() -> void:
	if craft_bench_status != null:
		if _near_bench:
			craft_bench_status.text = "GAME PAUSED  •  At House Crafting Table — Craft or Build!"
			craft_bench_status.add_theme_color_override("font_color", Color("8CE99A"))
		else:
			var dist_str := ""
			if bench_node != null and hero != null:
				var d := Vector2(hero.global_position.x - bench_node.global_position.x, hero.global_position.z - bench_node.global_position.z).length()
				dist_str = " (%.0fm away)" % d
			craft_bench_status.text = "GAME PAUSED  •  Go inside House Plot to Crafting Table%s!" % dist_str
			craft_bench_status.add_theme_color_override("font_color", Color("FF8787"))

	for rec in RECIPES:
		var id: String = rec["id"]
		var btn: Button = craft_buttons[id]
		var clbl: Label = craft_cost_labels[id]
		var req_w := int(rec["wood"])
		var req_s := int(rec["stone"])
		var crafted := _is_recipe_crafted(id)
		var affordable := wood >= req_w and stone >= req_s
		var needs_bench: bool = bool(rec["needs_bench"])
		var bench_ok: bool = (not needs_bench) or _near_bench

		clbl.text = "Cost: %d Wood, %d Stone" % [req_w, req_s]
		clbl.add_theme_color_override("font_color", Color("8CE99A") if affordable else Color("FF8787"))

		if crafted:
			btn.text = "Crafted ✓"
			btn.disabled = true
		elif not bench_ok:
			btn.text = "At House"
			btn.disabled = true
		elif not affordable:
			btn.text = "Need Resources"
			btn.disabled = true
		else:
			btn.text = "Craft"
			btn.disabled = false

	# Refresh House Build / Upgrade row inside Crafting Menu
	if house_btn != null and house != null:
		if house.call("is_max_tier"):
			house_title_lbl.text = "[5] Grand Royal Citadel (Tier 7/7 Max)"
			house_cost_lbl.text = "Strongest shelter — protects through all 7 Nights!"
			house_cost_lbl.add_theme_color_override("font_color", Color("8CE99A"))
			house_btn.text = "Max ✓"
			house_btn.disabled = true
		else:
			var h_tier := int(house.get("house_tier"))
			var h_info: Dictionary = house.call("get_next_tier_info")
			var next_tier := int(h_info["tier"])
			var cur_day := _get_day_number()
			var day_locked := next_tier > cur_day
			var req_w := int(h_info["wood"])
			var req_s := int(h_info["stone"])
			var affordable := wood >= req_w and stone >= req_s
			var action_word := "Build" if h_tier == 0 else "Upgrade"
			house_title_lbl.text = "[5] %s House -> Tier %d: %s" % [action_word, next_tier, h_info["name"]]
			if day_locked:
				house_cost_lbl.text = "Unlocks on Day %d (Current: Day %d)  •  Cost: %dW, %dS" % [next_tier, cur_day, req_w, req_s]
				house_cost_lbl.add_theme_color_override("font_color", Color("FFE082"))
			else:
				house_cost_lbl.text = "Cost: %d Wood, %d Stone  (Safe for Night %d)" % [req_w, req_s, next_tier]
				house_cost_lbl.add_theme_color_override("font_color", Color("8CE99A") if affordable else Color("FF8787"))
			if bool(house.get("is_building")):
				house_btn.text = "Building..."
				house_btn.disabled = true
			elif not _near_bench:
				house_btn.text = "At House"
				house_btn.disabled = true
			elif day_locked:
				house_btn.text = "Day %d" % next_tier
				house_btn.disabled = true
			elif not has_hammer:
				house_btn.text = "Need Hammer"
				house_btn.disabled = true
			elif not affordable:
				house_btn.text = "Need Resources"
				house_btn.disabled = true
			else:
				house_btn.text = action_word
				house_btn.disabled = false


func _show_toast(msg: String, col: Color = Color.WHITE) -> void:
	if toast_panel == null or toast_label == null:
		return
	toast_label.text = msg
	toast_label.add_theme_color_override("font_color", col)
	toast_panel.visible = true
	_toast_timer = 3.2


func _flash_vignette(col: Color) -> void:
	if vignette_rect == null:
		return
	vignette_rect.color = col
	var tw := create_tween()
	tw.tween_property(vignette_rect, "color:a", 0.0, 0.35)


# ---------------------------------------------------------------- Build UI

func _make_panel_style(bg: Color = Color(0.07, 0.11, 0.09, 0.84), border: Color = Color("5C6B61"), radius: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


func _styled_label(txt: String, size: int = 18, col: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	return l


func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 10
	add_child(ui_layer)

	# Fullscreen subtle damage vignette
	vignette_rect = ColorRect.new()
	vignette_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette_rect.color = Color(1, 0, 0, 0)
	vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(vignette_rect)

	# Top-Left Status Panel (compact)
	var tl := PanelContainer.new()
	tl.position = Vector2(14, 12)
	var tl_style := _make_panel_style()
	tl_style.content_margin_left = 10
	tl_style.content_margin_right = 10
	tl_style.content_margin_top = 6
	tl_style.content_margin_bottom = 6
	tl.add_theme_stylebox_override("panel", tl_style)
	var tl_box := VBoxContainer.new()
	tl_box.add_theme_constant_override("separation", 3)
	tl.add_child(tl_box)

	day_label = _styled_label("DAY 1", 15, Color("FFE082"))
	tl_box.add_child(day_label)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 8)
	hp_bar = ProgressBar.new()
	hp_bar.custom_minimum_size = Vector2(130, 14)
	hp_bar.max_value = 100.0
	hp_bar.value = 100.0
	hp_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("E03131")
	fill.set_corner_radius_all(3)
	hp_bar.add_theme_stylebox_override("fill", fill)
	hp_row.add_child(hp_bar)
	hp_label = _styled_label("HP: 100/100", 13)
	hp_row.add_child(hp_label)
	tl_box.add_child(hp_row)

	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 12)
	kills_label = _styled_label("Kills: 0/50", 13, Color("FFA8A8"))
	wood_label = _styled_label("Wood: 0", 13, Color("DDB892"))
	stone_label = _styled_label("Stone: 0", 13, Color("DEE2E6"))
	stats_row.add_child(kills_label)
	stats_row.add_child(wood_label)
	stats_row.add_child(stone_label)
	tl_box.add_child(stats_row)

	safe_badge = _styled_label("", 12, Color("8CE99A"))
	safe_badge.visible = false
	tl_box.add_child(safe_badge)
	ui_layer.add_child(tl)

	# Top-Right Objectives Dropdown Panel ([O] or Click to open/close)
	var tr := PanelContainer.new()
	tr.anchor_left = 1.0
	tr.anchor_right = 1.0
	tr.offset_left = -246
	tr.offset_right = -14
	tr.offset_top = 12
	var tr_style := _make_panel_style()
	tr_style.content_margin_left = 8
	tr_style.content_margin_right = 8
	tr_style.content_margin_top = 6
	tr_style.content_margin_bottom = 6
	tr.add_theme_stylebox_override("panel", tr_style)
	var tr_box := VBoxContainer.new()
	tr_box.add_theme_constant_override("separation", 4)
	tr.add_child(tr_box)

	objectives_toggle_btn = Button.new()
	objectives_toggle_btn.text = "OBJECTIVES (0/7) [O] ▸"
	objectives_toggle_btn.focus_mode = Control.FOCUS_NONE
	objectives_toggle_btn.custom_minimum_size = Vector2(214, 28)
	objectives_toggle_btn.add_theme_font_size_override("font_size", 13)
	objectives_toggle_btn.add_theme_color_override("font_color", Color("FFD166"))
	objectives_toggle_btn.pressed.connect(func(): _toggle_objectives())
	tr_box.add_child(objectives_toggle_btn)

	objectives_label = RichTextLabel.new()
	objectives_label.bbcode_enabled = true
	objectives_label.fit_content = true
	objectives_label.scroll_active = false
	objectives_label.custom_minimum_size = Vector2(214, 132)
	objectives_label.add_theme_font_size_override("normal_font_size", 13)
	objectives_label.visible = objectives_open
	tr_box.add_child(objectives_label)
	ui_layer.add_child(tr)

	# Top-Center Compact Map + Blue House Arrow (placed below/beside top bars, above toasts)
	map_widget = Control.new()
	map_widget.set_script(WorldMapScript)
	map_widget.map_toggled.connect(_on_map_toggled)
	ui_layer.add_child(map_widget)

	# Center-Top Toast Banner (below the compact mini-map)
	var toast_anchor := CenterContainer.new()
	toast_anchor.anchor_left = 0.0
	toast_anchor.anchor_right = 1.0
	toast_anchor.offset_top = 74
	toast_anchor.offset_bottom = 122
	toast_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel = PanelContainer.new()
	toast_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.08, 0.07, 0.90), Color("E6B85C")))
	toast_label = _styled_label("", 18, Color("FFE082"))
	toast_panel.add_child(toast_label)
	toast_panel.visible = false
	toast_anchor.add_child(toast_panel)
	ui_layer.add_child(toast_anchor)

	# Trespassing / Map Boundary Alert Banner
	var bound_anchor := CenterContainer.new()
	bound_anchor.anchor_left = 0.0
	bound_anchor.anchor_right = 1.0
	bound_anchor.offset_top = 128
	bound_anchor.offset_bottom = 176
	bound_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boundary_panel = PanelContainer.new()
	boundary_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.32, 0.04, 0.05, 0.94), Color("FF4D4F"), 8))
	boundary_label = _styled_label("", 17, Color("FFE3E3"))
	boundary_panel.add_child(boundary_label)
	boundary_panel.visible = false
	bound_anchor.add_child(boundary_panel)
	ui_layer.add_child(bound_anchor)

	# Bottom-Left Guided Tutorial Tip Panel ([H] to toggle)
	tutorial_panel = PanelContainer.new()
	tutorial_panel.anchor_left = 0.0
	tutorial_panel.anchor_top = 1.0
	tutorial_panel.anchor_bottom = 1.0
	tutorial_panel.offset_left = 14
	tutorial_panel.offset_right = 430
	tutorial_panel.offset_top = -148
	tutorial_panel.offset_bottom = -96
	tutorial_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tut_style := _make_panel_style(Color(0.06, 0.11, 0.14, 0.88), Color("339AF0"), 8)
	tut_style.content_margin_left = 10
	tut_style.content_margin_right = 10
	tut_style.content_margin_top = 6
	tut_style.content_margin_bottom = 6
	tutorial_panel.add_theme_stylebox_override("panel", tut_style)
	tutorial_label = _styled_label("", 12, Color("A5D8FF"))
	tutorial_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tutorial_panel.add_child(tutorial_label)
	ui_layer.add_child(tutorial_panel)

	# Bottom-Center Prompt + Compact Hotbar
	var bottom_wrap := VBoxContainer.new()
	bottom_wrap.anchor_left = 0.5
	bottom_wrap.anchor_right = 0.5
	bottom_wrap.anchor_top = 1.0
	bottom_wrap.anchor_bottom = 1.0
	bottom_wrap.offset_left = -240
	bottom_wrap.offset_right = 240
	bottom_wrap.offset_top = -94
	bottom_wrap.offset_bottom = -8
	bottom_wrap.add_theme_constant_override("separation", 5)
	bottom_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var prompt_center := CenterContainer.new()
	prompt_panel = PanelContainer.new()
	var p_style := _make_panel_style(Color(0.06, 0.09, 0.08, 0.92), Color("FFD166"), 6)
	p_style.content_margin_top = 4
	p_style.content_margin_bottom = 4
	prompt_panel.add_theme_stylebox_override("panel", p_style)
	prompt_label = _styled_label("", 14, Color("FFE082"))
	prompt_panel.add_child(prompt_label)
	prompt_panel.visible = false
	prompt_center.add_child(prompt_panel)
	bottom_wrap.add_child(prompt_center)

	var hb_row := HBoxContainer.new()
	hb_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hb_row.add_theme_constant_override("separation", 6)
	for i in 5:
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(90, 32)
		var slot_style := _make_panel_style()
		slot_style.content_margin_left = 6
		slot_style.content_margin_right = 6
		slot_style.content_margin_top = 3
		slot_style.content_margin_bottom = 3
		slot.add_theme_stylebox_override("panel", slot_style)
		var lbl := _styled_label("", 12)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot.add_child(lbl)
		hb_row.add_child(slot)
		hotbar_slots.append(slot)
		hotbar_labels.append(lbl)
	bottom_wrap.add_child(hb_row)

	var hint := _styled_label("[LMB/F] Attack • [C] Crouch • [Z] Prone • [O] Objectives • [V] Map • [Tab] Craft • [E] Use", 11, Color("CED4DA"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom_wrap.add_child(hint)
	ui_layer.add_child(bottom_wrap)

	_build_crafting_overlay()
	_build_pause_overlay()
	_build_end_overlay()


func _build_crafting_overlay() -> void:
	crafting_overlay = ColorRect.new()
	crafting_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	crafting_overlay.color = Color(0.0, 0.0, 0.0, 0.65)
	crafting_overlay.visible = false
	ui_layer.add_child(crafting_overlay)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 24)
	crafting_overlay.add_child(margin)

	var center := CenterContainer.new()
	margin.add_child(center)

	var card := PanelContainer.new()
	end_card = card
	card.custom_minimum_size = Vector2(540, 0)
	var card_style := _make_panel_style(Color(0.08, 0.12, 0.10, 0.97), Color("E6B85C"), 10)
	card_style.content_margin_top = 8
	card_style.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", card_style)
	center.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)

	var title := _styled_label("CRAFTING TABLE", 20, Color("FFD166"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	craft_bench_status = _styled_label("", 13, Color("FFE082"))
	craft_bench_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(craft_bench_status)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(510, 330)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	var list_box := VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 5)
	scroll.add_child(list_box)

	var row_style := _make_panel_style(Color(0.11, 0.16, 0.14, 0.92), Color("495850"), 6)
	row_style.content_margin_left = 10
	row_style.content_margin_right = 10
	row_style.content_margin_top = 4
	row_style.content_margin_bottom = 4

	for i in RECIPES.size():
		var rec: Dictionary = RECIPES[i]
		var id: String = rec["id"]
		var row_panel := PanelContainer.new()
		row_panel.add_theme_stylebox_override("panel", row_style)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row_panel.add_child(row)

		var info_col := VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_col.add_theme_constant_override("separation", 1)
		info_col.add_child(_styled_label("[%d] %s" % [i + 1, rec["name"]], 14, Color.WHITE))
		info_col.add_child(_styled_label(rec["desc"], 12, Color("ADB5BD")))
		var clbl := _styled_label("", 12)
		info_col.add_child(clbl)
		craft_cost_labels[id] = clbl
		row.add_child(info_col)

		var btn := Button.new()
		btn.text = "Craft"
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(106, 32)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(_try_craft.bind(id))
		row.add_child(btn)
		craft_buttons[id] = btn

		list_box.add_child(row_panel)

	var h_panel := PanelContainer.new()
	var h_style := _make_panel_style(Color(0.12, 0.17, 0.13, 0.94), Color("748E63"), 6)
	h_style.content_margin_left = 10
	h_style.content_margin_right = 10
	h_style.content_margin_top = 4
	h_style.content_margin_bottom = 4
	h_panel.add_theme_stylebox_override("panel", h_style)
	var h_row := HBoxContainer.new()
	h_row.add_theme_constant_override("separation", 8)
	h_panel.add_child(h_row)

	var h_col := VBoxContainer.new()
	h_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_col.add_theme_constant_override("separation", 1)
	house_title_lbl = _styled_label("[5] Build Castle -> Tier 1: Village Thatch Hut", 14, Color("FFD166"))
	h_col.add_child(house_title_lbl)
	h_col.add_child(_styled_label("Requires Hammer — upgrade Tier 1..7 each night so zombies can't break it!", 12, Color("ADB5BD")))
	house_cost_lbl = _styled_label("", 12)
	h_col.add_child(house_cost_lbl)
	h_row.add_child(h_col)

	house_btn = Button.new()
	house_btn.text = "Build"
	house_btn.focus_mode = Control.FOCUS_NONE
	house_btn.custom_minimum_size = Vector2(106, 32)
	house_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	house_btn.add_theme_font_size_override("font_size", 13)
	house_btn.pressed.connect(_try_build_house_stage)
	h_row.add_child(house_btn)
	list_box.add_child(h_panel)

	var close_btn := Button.new()
	close_btn.text = "Close  [Tab / Esc]"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(180, 32)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.add_theme_font_size_override("font_size", 13)
	close_btn.pressed.connect(func(): _toggle_crafting(false))
	box.add_child(close_btn)


func _build_pause_overlay() -> void:
	pause_overlay = ColorRect.new()
	pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_overlay.color = Color(0.0, 0.0, 0.0, 0.70)
	pause_overlay.visible = false
	ui_layer.add_child(pause_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(440, 0)
	card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.12, 0.10, 0.96), Color("E6B85C"), 12))
	center.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)

	var title := _styled_label("PAUSED", 32, Color("FFD166"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var controls := _styled_label(
		"WASD: Move   •   Mouse / Arrow Keys (←→↑↓): Turn Camera\nShift: Sprint   •   Space: Jump   •   C: Crouch   •   Z: Prone   •   Q: Dodge\nLMB/F: Attack & Gather   •   E: Door / Interact   •   Tab: Crafting   •   V: Map   •   Alt: Cursor",
		14, Color("CED4DA")
	)
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(controls)

	var resume_btn := _menu_btn("Resume Game", func(): _toggle_pause(false))
	var save_btn := _menu_btn("Save Progress", _on_save_progress_pressed)
	var save_menu_btn := _menu_btn("Save & Exit to Main Menu", _on_save_and_menu_pressed)
	mute_btn = _menu_btn("Mute Audio (M)", func():
		var m := AudioManager.toggle_mute()
		mute_btn.text = "Unmute Audio (M)" if m else "Mute Audio (M)"
	)
	var restart_btn := _menu_btn("Restart Dungeon 1", _on_restart_level_pressed)
	box.add_child(resume_btn)
	box.add_child(save_btn)
	box.add_child(save_menu_btn)
	box.add_child(mute_btn)
	box.add_child(restart_btn)


func _build_end_overlay() -> void:
	end_overlay = ColorRect.new()
	end_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	end_overlay.color = Color(0.03, 0.05, 0.04, 0.84)
	end_overlay.visible = false
	ui_layer.add_child(end_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	end_overlay.add_child(center)

	var card := PanelContainer.new()
	end_card = card
	card.custom_minimum_size = Vector2(540, 0)
	card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.12, 0.10, 0.97), Color("E6B85C"), 14))
	center.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	card.add_child(box)

	end_title = _styled_label("", 34, Color("8CE99A"))
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(end_title)

	end_subtitle = _styled_label("", 18, Color("E9ECEF"))
	end_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(end_subtitle)

	end_stats = _styled_label("", 17, Color("FFE082"))
	end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(end_stats)

	continue_btn = _menu_btn("Continue (+1 Extra Life)", _on_continue_pressed) # TEMP_CONTINUE_FEATURE
	next_level_btn = _menu_btn("Enter Dungeon 2: Teacher's Hollow ->", _on_enter_level2_pressed)
	next_level_btn.visible = false
	bounce_btn = _menu_btn("Bounce Back (Retry Day Morning)", _on_bounce_back_pressed)
	var restart_btn := _menu_btn("Restart Dungeon 1 (Fresh Run)", _on_restart_level_pressed)
	var menu_btn := _menu_btn("Main Menu", _on_main_menu_pressed)
	box.add_child(continue_btn)
	box.add_child(next_level_btn)
	box.add_child(bounce_btn)
	box.add_child(restart_btn)
	box.add_child(menu_btn)


func _on_enter_level2_pressed() -> void:
	_victory_seq_id += 1
	AudioManager.play_sfx("portal_build", 0.04, -2.0)
	GameState.dungeon1_completed = true
	GameState.save_progression()
	GameState.reset_level2_state(true)
	get_tree().paused = false
	get_tree().change_scene_to_file("res://world_l2.tscn")


func _menu_btn(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(340, 48)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 19)
	b.pressed.connect(cb)
	return b

extends Node3D
## 7-Tier Upgradeable Medieval Castles / Shelters — unique architectural build for EVERY Night (Tier 1..7)
## using Village_Builder_Free & Medieval Village MegaKit[Standard] 3D modular assets.
## - Tier N protects against Night N. If House Tier < current_night at night, zombies attack & break it!
## - Door opens/closes cleanly with [E] (starts OPEN on build so you can walk straight inside).

signal tier_changed(new_tier: int, max_tier: int)
signal build_started(target_tier: int, name: String)
signal build_finished(new_tier: int, name: String)
signal house_damaged(hp: float, max_hp: float)
signal house_destroyed

const GameState = preload("game_state.gd")
const VfxHelper = preload("vfx_helper.gd")

const TIERS := [
	{"tier": 1, "name": "Village Thatch Hut", "wood": 14, "stone": 6, "hp": 120.0},
	{"tier": 2, "name": "Timber Watch Lodge", "wood": 20, "stone": 10, "hp": 150.0},
	{"tier": 3, "name": "Plaster Manor", "wood": 24, "stone": 14, "hp": 180.0},
	{"tier": 4, "name": "Brick Bastion", "wood": 28, "stone": 18, "hp": 220.0},
	{"tier": 5, "name": "Balconied Keep", "wood": 32, "stone": 22, "hp": 260.0},
	{"tier": 6, "name": "Spire Tower Castle", "wood": 36, "stone": 26, "hp": 310.0},
	{"tier": 7, "name": "Grand Royal Citadel", "wood": 42, "stone": 32, "hp": 380.0},
]

const HALF_SIZE := 2.2 ## 4.4m x 4.4m walk-in interior
const DOOR_HALF_W := 0.72 ## 1.44m wide doorway (hero width = 0.68m)

static var _asset_cache := {}

@export var decorative_house := false
@export var decorative_tier := 3

var house_tier := 0
var house_hp := 120.0
var house_max_hp := 120.0
var is_building := false
var door_open := true
var door_pivot: Node3D = null
var door_collider: CollisionShape3D = null
var blueprint_node: Node3D = null
var scaffolding_node: Node3D = null
var structure_root: Node3D = null
var plot_label: Label3D = null


func _ready() -> void:
	if decorative_house:
		structure_root = Node3D.new()
		structure_root.name = "Structure"
		add_child(structure_root)
		set_tier(decorative_tier, false)
		door_open = true
		if door_pivot != null:
			door_pivot.rotation_degrees.y = -95.0
		if door_collider != null:
			door_collider.disabled = true
		return
	GameState.ensure_world_randomized()
	global_position = GameState.house_pos
	add_to_group("house_builder")
	_build_blueprint()
	_build_plot_label()
	structure_root = Node3D.new()
	structure_root.name = "Structure"
	add_child(structure_root)

	if GameState.resume_from_save:
		door_open = GameState.saved_door_open
	if GameState.house_tier > 0:
		set_tier(GameState.house_tier, false)
		if GameState.resume_from_save:
			house_hp = minf(GameState.saved_house_hp, house_max_hp)


func get_next_tier_info() -> Dictionary:
	if house_tier >= TIERS.size():
		return {}
	return TIERS[house_tier]


func get_current_tier_info() -> Dictionary:
	if house_tier <= 0:
		return {}
	return TIERS[house_tier - 1]


func is_built() -> bool:
	return house_tier >= 1


func is_max_tier() -> bool:
	return house_tier >= TIERS.size()


func is_complete() -> bool:
	return is_built()


func is_strong_for_night(night_num: int, is_night: bool) -> bool:
	if house_tier <= 0:
		return false
	if not is_night:
		return true
	return house_tier >= maxi(night_num, 1)


func is_near_build_site(world_pos: Vector3, radius: float = 5.8) -> bool:
	return Vector2(world_pos.x - global_position.x, world_pos.z - global_position.z).length() <= radius


func is_near_door(world_pos: Vector3, radius: float = 3.5) -> bool:
	if house_tier <= 0:
		return false
	var door_world := global_position + Vector3(0.0, 0.0, HALF_SIZE)
	return Vector2(world_pos.x - door_world.x, world_pos.z - door_world.z).length() <= radius


func is_player_inside(world_pos: Vector3) -> bool:
	if house_tier <= 0:
		return false
	var local := world_pos - global_position
	return absf(local.x) < (HALF_SIZE - 0.35) and absf(local.z) < (HALF_SIZE - 0.35) and local.y < 3.8


func is_player_safe(world_pos: Vector3, night_num: int = 0, is_night: bool = false) -> bool:
	return house_tier >= 1 and is_player_inside(world_pos) and not door_open and is_strong_for_night(night_num, is_night)


func upgrade_house() -> Dictionary:
	if is_max_tier():
		return {"ok": false, "reason": "max"}
	var info: Dictionary = TIERS[house_tier]
	set_tier(house_tier + 1, true)
	AudioManager.play_sfx("build", 0.08, -2.0)
	VfxHelper.spawn_burst(self, Vector3(0.0, 1.5, 0.0), Color("D4A373"), 20, 5.8)
	return {"ok": true, "tier": house_tier, "name": info["name"]}


func upgrade_house_animated() -> Dictionary:
	if is_max_tier() or is_building:
		return {"ok": false, "reason": "busy_or_max"}
	var target_tier := house_tier + 1
	var info: Dictionary = TIERS[house_tier]
	is_building = true
	GameState.house_tier = target_tier
	if plot_label != null:
		plot_label.position.y = 4.6
		plot_label.modulate = Color("FFE082")
		plot_label.text = "CONSTRUCTING TIER %d: %s..." % [target_tier, info["name"]]
	build_started.emit(target_tier, String(info["name"]))
	_run_build_sequence(target_tier, String(info["name"]))
	return {"ok": true, "tier": target_tier, "name": info["name"], "animated": true}


func _run_build_sequence(target_tier: int, tier_name: String) -> void:
	_spawn_scaffolding()
	var ring := scaffolding_node.get_node_or_null("BuildRing") as Node3D if scaffolding_node != null else null
	if ring != null:
		var rtw := create_tween()
		rtw.tween_property(ring, "position:y", 3.1, 1.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	for beat in 3:
		if not is_inside_tree():
			is_building = false
			return
		AudioManager.play_sfx("craft", 0.10, -2.0)
		var spark_pos := Vector3(randf_range(-1.8, 1.8), 0.7 + float(beat) * 0.75, randf_range(-1.8, 1.8))
		VfxHelper.spawn_burst(self, spark_pos, Color("FFD166"), 14, 4.6)
		if structure_root != null and structure_root.get_child_count() > 0:
			VfxHelper.shake_node(structure_root, 0.05)
		await get_tree().create_timer(0.45).timeout

	if not is_inside_tree():
		is_building = false
		return

	_clear_scaffolding()
	set_tier(target_tier, true)
	AudioManager.play_sfx("build", 0.06, -1.0)
	if target_tier >= 2:
		AudioManager.play_sfx("objective_done", 0.02, -6.0)
	VfxHelper.spawn_sheet_fx(self, global_position + Vector3(0.0, 2.2, 0.0), "lightstreaks_6x5.png", 6, 5, Color("FFD166"), 4.2, 0.55)
	VfxHelper.spawn_sheet_fx(self, global_position + Vector3(0.0, 1.2, 0.0), "cloud_02_8x8.tga", 8, 8, Color(0.95, 0.92, 0.85, 0.7), 4.0, 0.65)
	VfxHelper.spawn_ground_ring(self, global_position, "circle_05_a.png", Color("FFD166"), 5.0, 0.70)
	VfxHelper.spawn_burst(self, Vector3(0.0, 2.0, 0.0), Color("FFD166"), 14, 6.4, "star_05_a.png")
	is_building = false
	build_finished.emit(house_tier, tier_name)


func _spawn_scaffolding() -> void:
	_clear_scaffolding()
	scaffolding_node = Node3D.new()
	scaffolding_node.name = "Scaffolding"
	add_child(scaffolding_node)

	var wood_mat := _make_mat(Color("A47148"), 0.85)
	var glow_mat := _make_mat(Color("FFD166"), 0.3, Color("FFB703"), 2.0)
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.albedo_color.a = 0.72

	var d := HALF_SIZE + 0.35
	for cx in [-d, d]:
		for cz in [-d, d]:
			_add_box(scaffolding_node, Vector3(cx, 1.75, cz), Vector3(0.14, 3.5, 0.14), wood_mat)
	for h in [1.2, 2.5]:
		_add_box(scaffolding_node, Vector3(0.0, h, -d), Vector3(d * 2.0, 0.10, 0.10), wood_mat)
		_add_box(scaffolding_node, Vector3(-d, h, 0.0), Vector3(0.10, 0.10, d * 2.0), wood_mat)
		_add_box(scaffolding_node, Vector3(d, h, 0.0), Vector3(0.10, 0.10, d * 2.0), wood_mat)

	var ring := Node3D.new()
	ring.name = "BuildRing"
	ring.position.y = 0.2
	scaffolding_node.add_child(ring)
	_add_box(ring, Vector3(0.0, 0.0, -d), Vector3(d * 2.04, 0.12, 0.12), glow_mat)
	_add_box(ring, Vector3(0.0, 0.0, d), Vector3(d * 2.04, 0.12, 0.12), glow_mat)
	_add_box(ring, Vector3(-d, 0.0, 0.0), Vector3(0.12, 0.12, d * 2.04), glow_mat)
	_add_box(ring, Vector3(d, 0.0, 0.0), Vector3(0.12, 0.12, d * 2.04), glow_mat)


func _clear_scaffolding() -> void:
	if scaffolding_node != null and is_instance_valid(scaffolding_node):
		scaffolding_node.queue_free()
		scaffolding_node = null


func set_tier(new_tier: int, animate: bool) -> void:
	house_tier = clampi(new_tier, 0, TIERS.size())
	GameState.house_tier = house_tier
	if house_tier > 0:
		var info: Dictionary = TIERS[house_tier - 1]
		house_max_hp = float(info["hp"])
		house_hp = house_max_hp
	else:
		house_max_hp = 120.0
		house_hp = 0.0
	_rebuild_tier_visuals(animate)
	tier_changed.emit(house_tier, TIERS.size())


func take_house_damage(amount: float) -> bool:
	if house_tier <= 0:
		return false
	house_hp = maxf(house_hp - amount, 0.0)
	VfxHelper.shake_node(structure_root, 0.04)
	house_damaged.emit(house_hp, house_max_hp)
	if house_hp <= 0.0:
		AudioManager.play_sfx("house_break", 0.08, -1.0)
		VfxHelper.spawn_sheet_fx(self, global_position + Vector3(0.0, 1.8, 0.0), "impact_white_6x4.png", 6, 4, Color("D4A373"), 3.6, 0.45)
		VfxHelper.spawn_burst(self, Vector3(0.0, 1.4, 0.0), Color("8D6E63"), 14, 6.5, "smoke_07_a.png", false)
		set_tier(0, false)
		house_destroyed.emit()
		return true
	return false


func toggle_door() -> bool:
	if house_tier <= 0 or door_pivot == null:
		return door_open
	door_open = not door_open
	AudioManager.play_sfx("door_open" if door_open else "door_close", 0.06, -2.0)
	if door_collider != null:
		door_collider.set_deferred("disabled", door_open)
	var target_deg := -100.0 if door_open else 0.0
	var tw := create_tween()
	tw.tween_property(door_pivot, "rotation_degrees:y", target_deg, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	return door_open


func get_attack_point_from(from_pos: Vector3) -> Vector3:
	var dir := from_pos - global_position
	dir.y = 0.0
	if dir.length() < 0.1:
		dir = Vector3.BACK
	dir = dir.normalized()
	return global_position + Vector3(clampf(dir.x * (HALF_SIZE + 0.5), -HALF_SIZE - 0.4, HALF_SIZE + 0.4), 0.0, clampf(dir.z * (HALF_SIZE + 0.5), -HALF_SIZE - 0.4, HALF_SIZE + 0.4))


func _rebuild_tier_visuals(animate: bool) -> void:
	for c in structure_root.get_children():
		structure_root.remove_child(c)
		c.queue_free()
	door_pivot = null
	door_collider = null

	if blueprint_node != null:
		blueprint_node.visible = house_tier == 0

	if house_tier > 0:
		_build_tier_structure(house_tier)
		if animate:
			var vis := structure_root.get_node_or_null("Visual") as Node3D
			if vis != null:
				vis.scale = Vector3(1.0, 0.06, 1.0)
				var tw := create_tween()
				tw.tween_property(vis, "scale", Vector3.ONE, 0.48).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_update_plot_label()


func _make_mat(col: Color, roughness: float = 0.85, emission_col: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission_col
		m.emission_energy_multiplier = emission_energy
	return m


func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _add_col(body: StaticBody3D, pos: Vector3, size: Vector3) -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position = pos
	body.add_child(col)


func _strip_embedded_colliders(node: Node) -> void:
	for child in node.get_children():
		if child is CollisionObject3D or child is CollisionShape3D:
			node.remove_child(child)
			child.queue_free()
		else:
			_strip_embedded_colliders(child)


func _load_asset(dir_path: String, file_name: String) -> Node3D:
	var p: String = dir_path + file_name
	var ps: PackedScene = _asset_cache.get(p)
	if ps == null and ResourceLoader.exists(p):
		ps = load(p) as PackedScene
		if ps != null:
			_asset_cache[p] = ps
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	if inst != null:
		_strip_embedded_colliders(inst)
	return inst


func _spawn_piece(parent: Node3D, dir_path: String, file_name: String, pos: Vector3,
		rot_deg: Vector3 = Vector3.ZERO, sc: Vector3 = Vector3.ONE) -> Node3D:
	var piece := _load_asset(dir_path, file_name)
	if piece == null:
		return null
	piece.position = pos
	piece.rotation_degrees = rot_deg
	piece.scale = sc
	parent.add_child(piece)
	return piece


func _build_blueprint() -> void:
	blueprint_node = Node3D.new()
	blueprint_node.name = "Blueprint"
	add_child(blueprint_node)

	var stake_mat := _make_mat(Color("E6B85C"), 0.7, Color("D49C38"), 0.7)
	var line_mat := _make_mat(Color("FFD27A"), 0.5, Color("FFB84D"), 1.1)
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_mat.albedo_color.a = 0.6

	for cx in [-HALF_SIZE, HALF_SIZE]:
		for cz in [-HALF_SIZE, HALF_SIZE]:
			var stake := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.06
			cyl.bottom_radius = 0.08
			cyl.height = 0.75
			cyl.material = stake_mat
			stake.mesh = cyl
			stake.position = Vector3(cx, 0.375, cz)
			blueprint_node.add_child(stake)

	_add_box(blueprint_node, Vector3(0.0, 0.03, -HALF_SIZE), Vector3(HALF_SIZE * 2.0, 0.04, 0.08), line_mat)
	_add_box(blueprint_node, Vector3(0.0, 0.03, HALF_SIZE), Vector3(HALF_SIZE * 2.0, 0.04, 0.08), line_mat)
	_add_box(blueprint_node, Vector3(-HALF_SIZE, 0.03, 0.0), Vector3(0.08, 0.04, HALF_SIZE * 2.0), line_mat)
	_add_box(blueprint_node, Vector3(HALF_SIZE, 0.03, 0.0), Vector3(0.08, 0.04, HALF_SIZE * 2.0), line_mat)


func _build_plot_label() -> void:
	plot_label = Label3D.new()
	plot_label.font_size = 36
	plot_label.modulate = Color("FFD166")
	plot_label.outline_modulate = Color.BLACK
	plot_label.outline_size = 7
	plot_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	plot_label.position = Vector3(0.0, 2.5, 0.0)
	add_child(plot_label)
	_update_plot_label()


func _update_plot_label() -> void:
	if plot_label == null:
		return
	if house_tier == 0:
		var t1: Dictionary = TIERS[0]
		plot_label.position.y = 2.4
		plot_label.modulate = Color("FFD166")
		plot_label.text = "HOUSE PLOT — Craft Tier 1 (%s) at Crafting Table (%dW, %dS)" % [t1["name"], int(t1["wood"]), int(t1["stone"])]
	elif house_tier < TIERS.size():
		var cur: Dictionary = TIERS[house_tier - 1]
		var nxt: Dictionary = TIERS[house_tier]
		plot_label.position.y = 5.4 if house_tier >= 5 else 4.6
		plot_label.modulate = Color("8CE99A")
		plot_label.text = "NIGHT %d CASTLE: %s\nUpgrade -> Tier %d %s (%dW, %dS)" % [house_tier, cur["name"], house_tier + 1, nxt["name"], int(nxt["wood"]), int(nxt["stone"])]
	else:
		plot_label.position.y = 6.8
		plot_label.modulate = Color("FFD166")
		plot_label.text = "GRAND ROYAL CITADEL (MAX TIER 7)"


func _build_tier_structure(tier: int) -> void:
	# 1. Shared walk-in physics shell (floor + 4 walls + 1.44m wide doorway + ceiling)
	var body := StaticBody3D.new()
	body.name = "HouseCollider"
	structure_root.add_child(body)

	_add_col(body, Vector3(0.0, 0.03, 0.0), Vector3(HALF_SIZE * 2.0 + 0.2, 0.06, HALF_SIZE * 2.0 + 0.2))

	var wall_h := 2.65
	var y_mid := 0.06 + wall_h * 0.5
	_add_col(body, Vector3(0.0, y_mid, -HALF_SIZE), Vector3(HALF_SIZE * 2.0 + 0.3, wall_h, 0.28))
	_add_col(body, Vector3(-HALF_SIZE, y_mid, 0.0), Vector3(0.28, wall_h, HALF_SIZE * 2.0 + 0.3))
	_add_col(body, Vector3(HALF_SIZE, y_mid, 0.0), Vector3(0.28, wall_h, HALF_SIZE * 2.0 + 0.3))
	var side_w := HALF_SIZE - DOOR_HALF_W + 0.14
	var side_cx := DOOR_HALF_W + side_w * 0.5
	_add_col(body, Vector3(-side_cx, y_mid, HALF_SIZE), Vector3(side_w, wall_h, 0.28))
	_add_col(body, Vector3(side_cx, y_mid, HALF_SIZE), Vector3(side_w, wall_h, 0.28))
	_add_col(body, Vector3(0.0, 2.46, HALF_SIZE), Vector3(DOOR_HALF_W * 2.0 + 0.2, 0.50, 0.28))
	_add_col(body, Vector3(0.0, 2.95, 0.0), Vector3(HALF_SIZE * 2.2, 0.35, HALF_SIZE * 2.2))

	# 2. Tier-specific 3D Medieval / Village Castle Visuals
	var vis := Node3D.new()
	vis.name = "Visual"
	structure_root.add_child(vis)

	match tier:
		1: _build_tier1_village_hut(vis)
		2: _build_tier2_timber_lodge(vis)
		3: _build_tier3_plaster_manor(vis)
		4: _build_tier4_brick_bastion(vis)
		5: _build_tier5_balconied_keep(vis)
		6: _build_tier6_tower_castle(vis)
		_: _build_tier7_grand_citadel(vis)

	# 3. Interactive Hinged 3D Door (starts OPEN so player walks straight in)
	_build_hinged_door(tier)


# ---------------------------------------------------------------- Modular Building Helpers

func _build_mv_story(vis: Node3D, wall_main: String, wall_win: String, wall_door: String,
		corner_file: String, floor_file: String, y_base: float, wall_sy: float, has_front_door: bool = true) -> void:
	var mv := GameState.MEDIEVAL_DIR
	if floor_file != "":
		for fx in [-1.1, 1.1]:
			for fz in [-1.1, 1.1]:
				_spawn_piece(vis, mv, floor_file, Vector3(fx, y_base + 0.055, fz), Vector3.ZERO, Vector3(1.12, 1.0, 1.12))

	# Back wall (-Z)
	_spawn_piece(vis, mv, wall_win, Vector3(-1.1, y_base, -HALF_SIZE), Vector3.ZERO, Vector3(1.12, wall_sy, 1.0))
	_spawn_piece(vis, mv, wall_main, Vector3(1.1, y_base, -HALF_SIZE), Vector3.ZERO, Vector3(1.12, wall_sy, 1.0))
	# Left wall (-X)
	_spawn_piece(vis, mv, wall_main, Vector3(-HALF_SIZE, y_base, -1.1), Vector3(0, 90, 0), Vector3(1.12, wall_sy, 1.0))
	_spawn_piece(vis, mv, wall_win, Vector3(-HALF_SIZE, y_base, 1.1), Vector3(0, 90, 0), Vector3(1.12, wall_sy, 1.0))
	# Right wall (+X)
	_spawn_piece(vis, mv, wall_win, Vector3(HALF_SIZE, y_base, -1.1), Vector3(0, -90, 0), Vector3(1.12, wall_sy, 1.0))
	_spawn_piece(vis, mv, wall_main, Vector3(HALF_SIZE, y_base, 1.1), Vector3(0, -90, 0), Vector3(1.12, wall_sy, 1.0))

	# Front wall (+Z)
	if has_front_door:
		_spawn_piece(vis, mv, wall_door, Vector3(0.0, y_base, HALF_SIZE + 0.14), Vector3(0, 180, 0), Vector3(1.16, wall_sy, 1.0))
		# Fill small side gaps between 2.32m wide door wall and ±2.2m corners cleanly
		_spawn_piece(vis, mv, wall_main, Vector3(-1.66, y_base, HALF_SIZE + 0.14), Vector3(0, 180, 0), Vector3(0.56, wall_sy, 1.0))
		_spawn_piece(vis, mv, wall_main, Vector3(1.66, y_base, HALF_SIZE + 0.14), Vector3(0, 180, 0), Vector3(0.56, wall_sy, 1.0))
	else:
		_spawn_piece(vis, mv, wall_win, Vector3(-1.1, y_base, HALF_SIZE), Vector3(0, 180, 0), Vector3(1.12, wall_sy, 1.0))
		_spawn_piece(vis, mv, wall_win, Vector3(1.1, y_base, HALF_SIZE), Vector3(0, 180, 0), Vector3(1.12, wall_sy, 1.0))

	if corner_file != "":
		for cx in [-HALF_SIZE, HALF_SIZE]:
			for cz in [-HALF_SIZE, HALF_SIZE]:
				_spawn_piece(vis, mv, corner_file, Vector3(cx, y_base, cz), Vector3.ZERO, Vector3(1.0, wall_sy, 1.0))


func _build_balcony_ring(vis: Node3D, straight_file: String, corner_file: String, y_pos: float) -> void:
	var mv := GameState.MEDIEVAL_DIR
	for sx in [-1.1, 1.1]:
		_spawn_piece(vis, mv, straight_file, Vector3(sx, y_pos, HALF_SIZE + 0.25), Vector3.ZERO, Vector3(1.1, 1.0, 1.0))
		_spawn_piece(vis, mv, straight_file, Vector3(sx, y_pos, -HALF_SIZE - 0.25), Vector3(0, 180, 0), Vector3(1.1, 1.0, 1.0))
	for sz in [-1.1, 1.1]:
		_spawn_piece(vis, mv, straight_file, Vector3(-HALF_SIZE - 0.25, y_pos, sz), Vector3(0, -90, 0), Vector3(1.1, 1.0, 1.0))
		_spawn_piece(vis, mv, straight_file, Vector3(HALF_SIZE + 0.25, y_pos, sz), Vector3(0, 90, 0), Vector3(1.1, 1.0, 1.0))
	_spawn_piece(vis, mv, corner_file, Vector3(-HALF_SIZE - 0.25, y_pos, HALF_SIZE + 0.25), Vector3.ZERO)
	_spawn_piece(vis, mv, corner_file, Vector3(HALF_SIZE + 0.25, y_pos, HALF_SIZE + 0.25), Vector3(0, 90, 0))
	_spawn_piece(vis, mv, corner_file, Vector3(HALF_SIZE + 0.25, y_pos, -HALF_SIZE - 0.25), Vector3(0, 180, 0))
	_spawn_piece(vis, mv, corner_file, Vector3(-HALF_SIZE - 0.25, y_pos, -HALF_SIZE - 0.25), Vector3(0, -90, 0))


# ---------------------------------------------------------------- 7 Distinct Night Castle Tiers

func _build_tier1_village_hut(vis: Node3D) -> void:
	# Tier 1: Rustic Village Thatch Hut (Village_Builder_Free)
	var vb := GameState.VILLAGE_DIR
	for fx in range(-2, 2):
		for fz in range(-1, 3):
			_spawn_piece(vis, vb, "mdvl_village_floor_wood_01.glb", Vector3(float(fx) * 1.1, 0.06, float(fz) * 1.1), Vector3.ZERO, Vector3(1.12, 1.0, 1.12))

	# Back & Side rustic plank walls (origin at 0..+2 along local X)
	_spawn_piece(vis, vb, "mdvl_village_wall_window_01.glb", Vector3(-2.2, 0.0, -HALF_SIZE), Vector3.ZERO, Vector3(1.1, 1.15, 1.0))
	_spawn_piece(vis, vb, "mdvl_village_wall_plain_01.glb", Vector3(0.0, 0.0, -HALF_SIZE), Vector3.ZERO, Vector3(1.1, 1.15, 1.0))
	_spawn_piece(vis, vb, "mdvl_village_wall_plain_01.glb", Vector3(-HALF_SIZE, 0.0, 2.2), Vector3(0, 90, 0), Vector3(1.1, 1.15, 1.0))
	_spawn_piece(vis, vb, "mdvl_village_wall_window_01.glb", Vector3(-HALF_SIZE, 0.0, 0.0), Vector3(0, 90, 0), Vector3(1.1, 1.15, 1.0))
	_spawn_piece(vis, vb, "mdvl_village_wall_window_01.glb", Vector3(HALF_SIZE, 0.0, -2.2), Vector3(0, -90, 0), Vector3(1.1, 1.15, 1.0))
	_spawn_piece(vis, vb, "mdvl_village_wall_plain_01.glb", Vector3(HALF_SIZE, 0.0, 0.0), Vector3(0, -90, 0), Vector3(1.1, 1.15, 1.0))

	# Front wall with centered doorway (scaled side panels leaving wide [-0.72..+0.72] doorway)
	_spawn_piece(vis, vb, "mdvl_village_wall_door_01.glb", Vector3(-1.16, 0.0, HALF_SIZE + 0.12), Vector3.ZERO, Vector3(1.16, 1.15, 1.0))
	_spawn_piece(vis, vb, "mdvl_village_wall_plain_01.glb", Vector3(-2.24, 0.0, HALF_SIZE + 0.12), Vector3.ZERO, Vector3(0.56, 1.15, 1.0))
	_spawn_piece(vis, vb, "mdvl_village_wall_plain_01.glb", Vector3(1.12, 0.0, HALF_SIZE + 0.12), Vector3.ZERO, Vector3(0.56, 1.15, 1.0))

	for cx in [-HALF_SIZE, HALF_SIZE]:
		for cz in [-HALF_SIZE, HALF_SIZE]:
			_spawn_piece(vis, vb, "mdvl_village_wall_corner_01.glb", Vector3(cx, 0.0, cz), Vector3.ZERO, Vector3(1.0, 1.15, 1.0))

	# Golden Thatch Roof slopes
	for rx in [-2.2, 0.0]:
		_spawn_piece(vis, vb, "mdvl_village_thatch_straight_01.glb", Vector3(rx, 2.55, 2.35), Vector3.ZERO, Vector3(1.15, 0.85, 1.05))
		_spawn_piece(vis, vb, "mdvl_village_thatch_straight_01.glb", Vector3(rx + 2.3, 2.55, -2.35), Vector3(0, 180, 0), Vector3(1.15, 0.85, 1.05))
		_spawn_piece(vis, vb, "mdvl_village_thatch_ridge_01.glb", Vector3(rx, 4.75, 0.0), Vector3.ZERO, Vector3(1.15, 0.9, 1.0))

	# Campfire outside entrance
	_spawn_piece(vis, vb, "mdvl_village_fire_01.glb", Vector3(1.7, 0.0, HALF_SIZE + 1.15), Vector3.ZERO, Vector3.ONE * 1.2)
	_add_lantern(vis, Vector3(1.7, 0.65, HALF_SIZE + 1.15), Color("FF9F4A"), 1.6, 8.0)


func _build_tier2_timber_lodge(vis: Node3D) -> void:
	# Tier 2: Tudor Timber Watch Lodge (Medieval Village WoodGrid + Wooden Shingle Roof + Porch Fence)
	var mv := GameState.MEDIEVAL_DIR
	_build_mv_story(vis, "Wall_Plaster_WoodGrid.gltf", "Wall_Plaster_Window_Wide_Flat.gltf",
		"Wall_Plaster_Door_Flat.gltf", "Corner_Exterior_Wood.gltf", "Floor_WoodLight.gltf", 0.0, 0.90)
	_spawn_piece(vis, mv, "DoorFrame_Flat_WoodDark.gltf", Vector3(0.0, 0.0, HALF_SIZE + 0.14), Vector3(0, 180, 0), Vector3(1.02, 0.98, 1.0))

	# Sloped Wooden Shingle Roof
	for rx in [-1.1, 1.1]:
		_spawn_piece(vis, mv, "Roof_Wooden_2x1.gltf", Vector3(rx, 2.75, 1.6), Vector3.ZERO, Vector3(1.18, 1.15, 1.2))
		_spawn_piece(vis, mv, "Roof_Wooden_2x1.gltf", Vector3(rx, 2.75, -1.6), Vector3(0, 180, 0), Vector3(1.18, 1.15, 1.2))

	# Porch wooden fences & hanging Inn sign
	_spawn_piece(vis, mv, "Prop_WoodenFence_Single.gltf", Vector3(-1.85, 0.0, HALF_SIZE + 1.05))
	_spawn_piece(vis, mv, "Prop_WoodenFence_Single.gltf", Vector3(1.85, 0.0, HALF_SIZE + 1.05))
	_spawn_piece(vis, GameState.VILLAGE_DIR, "mdvl_village_sign_inn_01.glb", Vector3(-1.6, 0.0, HALF_SIZE + 0.6), Vector3(0, 15, 0))
	_add_lantern(vis, Vector3(0.0, 2.25, 0.0), Color("FFB463"), 2.5, 9.0)


func _build_tier3_plaster_manor(vis: Node3D) -> void:
	# Tier 3: Plaster Manor + Terracotta Round-Tile Roof + Chimney + Hearth + Stone Well
	var mv := GameState.MEDIEVAL_DIR
	_build_mv_story(vis, "Wall_Plaster_Straight.gltf", "Wall_Plaster_Window_Wide_Flat.gltf",
		"Wall_Plaster_Door_Round.gltf", "Corner_Exterior_Wood.gltf", "Floor_WoodDark.gltf", 0.0, 0.90)
	_spawn_piece(vis, mv, "DoorFrame_Round_Brick.gltf", Vector3(0.0, 0.0, HALF_SIZE + 0.14), Vector3(0, 180, 0), Vector3(1.0, 0.95, 1.0))

	_spawn_piece(vis, mv, "Roof_RoundTiles_4x4.gltf", Vector3(0.0, 2.82, 0.0), Vector3.ZERO, Vector3(0.92, 0.85, 0.92))
	_spawn_piece(vis, mv, "Roof_Dormer_RoundTile.gltf", Vector3(0.0, 3.05, 1.65), Vector3.ZERO, Vector3(0.95, 0.95, 0.95))
	_spawn_piece(vis, mv, "Prop_Chimney.gltf", Vector3(1.45, 2.75, -1.35))
	_spawn_piece(vis, mv, "Prop_Crate.gltf", Vector3(2.55, 0.0, HALF_SIZE - 0.6))

	_spawn_piece(vis, GameState.VILLAGE_DIR, "mdvl_village_hearth_01.glb", Vector3(0.0, 0.06, -HALF_SIZE + 0.44), Vector3.ZERO, Vector3.ONE * 0.85)
	_spawn_piece(vis, GameState.VILLAGE_DIR, "mdvl_village_well_01.glb", Vector3(-3.15, 0.0, HALF_SIZE + 0.55), Vector3.ZERO, Vector3.ONE * 0.88)
	_add_lantern(vis, Vector3(0.0, 2.30, 0.0), Color("FFB463"), 2.6, 9.5)


func _build_tier4_brick_bastion(vis: Node3D) -> void:
	# Tier 4: Uneven Brick Bastion + Jetting Overhang Upper Hall + Wagon + Vines
	var mv := GameState.MEDIEVAL_DIR
	_build_mv_story(vis, "Wall_UnevenBrick_Straight.gltf", "Wall_UnevenBrick_Window_Wide_Round.gltf",
		"Wall_UnevenBrick_Door_Round.gltf", "Corner_Exterior_Brick.gltf", "Floor_Brick.gltf", 0.0, 0.90)
	_spawn_piece(vis, mv, "DoorFrame_Round_Brick.gltf", Vector3(0.0, 0.0, HALF_SIZE + 0.14), Vector3(0, 180, 0), Vector3(1.0, 0.95, 1.0))

	# Upper overhang & terracotta roof + roof dormer window
	_spawn_piece(vis, mv, "Overhang_UnevenBrick_Long.gltf", Vector3(0.0, 2.75, 0.0), Vector3.ZERO, Vector3(2.25, 0.65, 2.15))
	_spawn_piece(vis, mv, "Roof_RoundTiles_4x4.gltf", Vector3(0.0, 4.55, 0.0), Vector3.ZERO, Vector3(0.95, 0.80, 0.95))
	_spawn_piece(vis, mv, "Window_Roof_Wide.gltf", Vector3(0.0, 3.2, HALF_SIZE + 0.25))
	_spawn_piece(vis, mv, "Prop_Chimney2.gltf", Vector3(-1.4, 4.2, -1.2))
	_spawn_piece(vis, mv, "Prop_Vine1.gltf", Vector3(HALF_SIZE + 0.08, 0.0, -0.5), Vector3(0, -90, 0))
	_spawn_piece(vis, mv, "Prop_Wagon.gltf", Vector3(3.2, 0.0, 0.4), Vector3(0, -25, 0), Vector3.ONE * 0.88)
	_spawn_piece(vis, GameState.VILLAGE_DIR, "mdvl_village_hearth_01.glb", Vector3(0.0, 0.06, -HALF_SIZE + 0.44), Vector3.ZERO, Vector3.ONE * 0.85)

	_add_lantern(vis, Vector3(0.0, 2.35, 0.0), Color("FFB463"), 2.7, 10.0)
	_add_wall_torch(vis, Vector3(-1.35, 1.65, HALF_SIZE + 0.22))
	_add_wall_torch(vis, Vector3(1.35, 1.65, HALF_SIZE + 0.22))


func _build_tier5_balconied_keep(vis: Node3D) -> void:
	# Tier 5: Two-Story Balconied Keep (Brick Lower + WoodGrid Upper Turret + Cross Balconies + Arch)
	var mv := GameState.MEDIEVAL_DIR
	_build_mv_story(vis, "Wall_UnevenBrick_Straight.gltf", "Wall_UnevenBrick_Window_Wide_Round.gltf",
		"Wall_UnevenBrick_Door_Round.gltf", "Corner_ExteriorWide_Brick.gltf", "Floor_UnevenBrick.gltf", 0.0, 0.90)
	_spawn_piece(vis, mv, "Wall_Arch.gltf", Vector3(0.0, 0.0, HALF_SIZE + 0.55), Vector3(0, 180, 0), Vector3(1.15, 0.95, 1.0))

	# 2nd Floor Timber-Plaster Upper Keep + Wrap-around Cross Balconies
	_build_mv_story(vis, "Wall_Plaster_WoodGrid.gltf", "Wall_Plaster_Window_Wide_Flat2.gltf",
		"Wall_Plaster_Window_Wide_Flat.gltf", "Corner_Exterior_Wood.gltf", "Floor_WoodDark.gltf", 2.78, 0.72, false)
	_build_balcony_ring(vis, "Balcony_Cross_Straight.gltf", "Balcony_Cross_Corner.gltf", 2.78)
	_spawn_piece(vis, mv, "Roof_RoundTiles_4x4.gltf", Vector3(0.0, 4.95, 0.0), Vector3.ZERO, Vector3(0.95, 0.82, 0.95))

	# Stone perimeter fence & supply stall
	_spawn_piece(vis, mv, "Prop_ExteriorBorder_Straight1.gltf", Vector3(-2.6, 0.0, HALF_SIZE + 0.9))
	_spawn_piece(vis, mv, "Prop_ExteriorBorder_Straight2.gltf", Vector3(2.6, 0.0, HALF_SIZE + 0.9))
	_spawn_piece(vis, GameState.VILLAGE_DIR, "mdvl_village_stall_01.glb", Vector3(-3.3, 0.0, 0.0), Vector3(0, 90, 0), Vector3.ONE * 0.85)
	_spawn_piece(vis, GameState.VILLAGE_DIR, "mdvl_village_hearth_01.glb", Vector3(0.0, 0.06, -HALF_SIZE + 0.44), Vector3.ZERO, Vector3.ONE * 0.85)

	_add_lantern(vis, Vector3(0.0, 2.35, 0.0), Color("FFB463"), 2.8, 10.5)
	for pos: Vector3 in [Vector3(-1.35, 1.65, HALF_SIZE + 0.22), Vector3(1.35, 1.65, HALF_SIZE + 0.22),
			Vector3(-HALF_SIZE - 0.22, 1.65, 0.0), Vector3(HALF_SIZE + 0.22, 1.65, 0.0)]:
		_add_wall_torch(vis, pos)


func _build_tier6_tower_castle(vis: Node3D) -> void:
	# Tier 6: Spire Tower Castle (Double Brick Keep + Tall Pointed Spire Roof + Metal Fence + Stone Steps)
	var mv := GameState.MEDIEVAL_DIR
	_build_mv_story(vis, "Wall_UnevenBrick_Straight.gltf", "Wall_UnevenBrick_Window_Wide_Round.gltf",
		"Wall_UnevenBrick_Door_Round.gltf", "Corner_ExteriorWide_Brick.gltf", "Floor_RedBrick.gltf", 0.0, 0.90)
	_spawn_piece(vis, mv, "DoorFrame_Round_Brick.gltf", Vector3(0.0, 0.0, HALF_SIZE + 0.14), Vector3(0, 180, 0), Vector3(1.02, 0.96, 1.0))

	_build_mv_story(vis, "Wall_UnevenBrick_Straight.gltf", "Wall_UnevenBrick_Window_Wide_Round.gltf",
		"Wall_UnevenBrick_Window_Wide_Round.gltf", "Corner_Exterior_Brick.gltf", "Floor_Brick.gltf", 2.78, 0.78, false)
	_build_balcony_ring(vis, "Balcony_Simple_Straight.gltf", "Balcony_Simple_Corner.gltf", 2.78)
	_spawn_piece(vis, mv, "Roof_Tower_RoundTiles.gltf", Vector3(0.0, 5.15, 0.0), Vector3.ZERO, Vector3(0.92, 0.85, 0.92))
	_spawn_piece(vis, mv, "Prop_Chimney2.gltf", Vector3(1.5, 4.9, -1.4))

	# Stone stairs & Iron castle perimeter fence
	_spawn_piece(vis, mv, "Stairs_Exterior_Straight.gltf", Vector3(0.0, -0.35, HALF_SIZE + 0.65), Vector3(0, 180, 0), Vector3(0.85, 0.45, 0.55))
	for fx in [-2.7, 2.7]:
		_spawn_piece(vis, mv, "Prop_MetalFence_Simple.gltf", Vector3(fx, 0.0, HALF_SIZE + 0.95), Vector3.ZERO, Vector3(0.95, 0.75, 1.0))
	_spawn_piece(vis, GameState.VILLAGE_DIR, "mdvl_village_hearth_01.glb", Vector3(0.0, 0.06, -HALF_SIZE + 0.44), Vector3.ZERO, Vector3.ONE * 0.85)

	_add_lantern(vis, Vector3(0.0, 2.40, 0.0), Color("FFB463"), 3.0, 11.0)
	for pos: Vector3 in [Vector3(-1.35, 1.65, HALF_SIZE + 0.22), Vector3(1.35, 1.65, HALF_SIZE + 0.22),
			Vector3(-HALF_SIZE - 0.22, 1.65, 0.0), Vector3(HALF_SIZE + 0.22, 1.65, 0.0)]:
		_add_wall_torch(vis, pos)


func _build_tier7_grand_citadel(vis: Node3D) -> void:
	# Tier 7: Grand Royal Citadel (Monumental Brick & Timber Fortress + Royal Spire + Ornate Iron Palisade)
	var mv := GameState.MEDIEVAL_DIR
	_build_mv_story(vis, "Wall_UnevenBrick_Straight.gltf", "Wall_UnevenBrick_Window_Wide_Round.gltf",
		"Wall_UnevenBrick_Door_Round.gltf", "Corner_ExteriorWide_Brick.gltf", "Floor_RedBrick.gltf", 0.0, 0.90)
	_spawn_piece(vis, mv, "Wall_Arch.gltf", Vector3(0.0, 0.0, HALF_SIZE + 0.65), Vector3(0, 180, 0), Vector3(1.18, 0.98, 1.0))

	# 2nd Royal Story + Cross Balconies + Overhangs + Grand Spire
	_build_mv_story(vis, "Wall_Plaster_WoodGrid.gltf", "Wall_Plaster_Window_Wide_Round.gltf",
		"Wall_Plaster_Window_Wide_Round.gltf", "Corner_ExteriorWide_Wood.gltf", "Floor_RedBrick.gltf", 2.78, 0.88, false)
	_build_balcony_ring(vis, "Balcony_Cross_Straight.gltf", "Balcony_Cross_Corner.gltf", 2.78)
	_build_balcony_ring(vis, "Balcony_Cross_Straight.gltf", "Balcony_Cross_Corner.gltf", 5.42)
	_spawn_piece(vis, mv, "Roof_Tower_RoundTiles.gltf", Vector3(0.0, 5.45, 0.0), Vector3.ZERO, Vector3(0.96, 0.95, 0.96))
	_spawn_piece(vis, mv, "Roof_Dormer_RoundTile.gltf", Vector3(0.0, 5.6, 1.75), Vector3.ZERO, Vector3(0.9, 0.9, 0.9))
	_spawn_piece(vis, mv, "Prop_Chimney2.gltf", Vector3(-1.55, 5.2, -1.45))

	# Ornate Iron Battlement Fences, Well, Wagon & Branch Defenses
	for fx in [-2.7, 2.7]:
		_spawn_piece(vis, mv, "Prop_MetalFence_Ornament.gltf", Vector3(fx, 0.0, HALF_SIZE + 1.05), Vector3.ZERO, Vector3(0.95, 0.82, 1.0))
	_spawn_piece(vis, mv, "Prop_Wagon.gltf", Vector3(3.3, 0.0, 0.3), Vector3(0, -30, 0), Vector3.ONE * 0.9)
	_spawn_piece(vis, GameState.VILLAGE_DIR, "mdvl_village_well_01.glb", Vector3(-3.3, 0.0, 0.5), Vector3.ZERO, Vector3.ONE * 0.9)
	_spawn_piece(vis, GameState.VILLAGE_DIR, "mdvl_village_hearth_01.glb", Vector3(0.0, 0.06, -HALF_SIZE + 0.44), Vector3.ZERO, Vector3.ONE * 0.88)

	# Glowing Royal Crown Beacon at top of Citadel
	_add_box(vis, Vector3(0.0, 11.4, 0.0), Vector3(0.45, 0.65, 0.45), _make_mat(Color("FFD166"), 0.2, Color("FFAA33"), 3.2))
	_add_lantern(vis, Vector3(0.0, 2.45, 0.0), Color("FFD166"), 3.2, 12.0)
	for pos: Vector3 in [Vector3(-1.45, 1.65, HALF_SIZE + 0.25), Vector3(1.45, 1.65, HALF_SIZE + 0.25),
			Vector3(-HALF_SIZE - 0.25, 1.65, -1.0), Vector3(-HALF_SIZE - 0.25, 1.65, 1.0),
			Vector3(HALF_SIZE + 0.25, 1.65, -1.0), Vector3(HALF_SIZE + 0.25, 1.65, 1.0)]:
		_add_wall_torch(vis, pos)


# ---------------------------------------------------------------- Hinged Door & Lights

func _build_hinged_door(tier: int) -> void:
	door_pivot = Node3D.new()
	door_pivot.name = "DoorPivot"
	door_pivot.position = Vector3(-DOOR_HALF_W, 0.06, HALF_SIZE)
	door_pivot.rotation_degrees.y = -100.0 if door_open else 0.0
	structure_root.add_child(door_pivot)

	var door_body := StaticBody3D.new()
	door_pivot.add_child(door_body)
	door_collider = CollisionShape3D.new()
	var d_box := BoxShape3D.new()
	d_box.size = Vector3(DOOR_HALF_W * 2.0, 2.15, 0.16)
	door_collider.shape = d_box
	door_collider.position = Vector3(DOOR_HALF_W, 1.08, 0.0)
	door_collider.disabled = door_open
	door_body.add_child(door_collider)

	var placed_visual := false
	if tier == 1:
		var dp := _spawn_piece(door_pivot, GameState.VILLAGE_DIR, "mdvl_village_door_plank_01.glb",
			Vector3(0.02, 0.0, 0.0), Vector3.ZERO, Vector3(1.85, 1.05, 1.0))
		placed_visual = dp != null
	else:
		var door_files := {2: "Door_2_Flat.gltf", 3: "Door_4_Round.gltf", 4: "Door_4_Round.gltf",
			5: "Door_8_Round.gltf", 6: "Door_8_Round.gltf", 7: "Door_8_Flat.gltf"}
		var df: String = String(door_files.get(tier, "Door_4_Round.gltf"))
		var dp := _spawn_piece(door_pivot, GameState.MEDIEVAL_DIR, df,
			Vector3(0.02, 0.0, 0.0), Vector3.ZERO, Vector3(1.28, 1.02, 1.0))
		placed_visual = dp != null

	if not placed_visual:
		var door_mat := _make_mat(Color("5E3A1E") if tier < 5 else Color("495057"), 0.8)
		_add_box(door_pivot, Vector3(DOOR_HALF_W, 1.05, 0.0), Vector3(DOOR_HALF_W * 2.0 - 0.04, 2.08, 0.12), door_mat)


func _add_lantern(parent: Node3D, pos: Vector3, col: Color, energy: float, range_m: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = energy
	light.omni_range = range_m
	light.position = pos
	parent.add_child(light)
	_add_box(parent, pos + Vector3(0.0, 0.12, 0.0), Vector3(0.20, 0.24, 0.20), _make_mat(Color("FFE29A"), 0.3, col, 2.4))


func _add_wall_torch(parent: Node3D, pos: Vector3) -> void:
	_add_box(parent, pos, Vector3(0.08, 0.35, 0.08), _make_mat(Color("5A3B22"), 0.9))
	_add_box(parent, pos + Vector3(0, 0.22, 0), Vector3(0.14, 0.14, 0.14), _make_mat(Color("FFAA33"), 0.3, Color("FF7711"), 3.0))
	VfxHelper.attach_looping_flipbook(parent, pos + Vector3(0.0, 0.38, 0.0), "flame_02_15x4.tga", 15, 4, Color("FFB84D"), 0.85, 0.95)
	var l := OmniLight3D.new()
	l.light_color = Color("FF9F4A")
	l.light_energy = 1.8
	l.omni_range = 8.0
	l.position = pos + Vector3(0, 0.3, 0.25)
	parent.add_child(l)

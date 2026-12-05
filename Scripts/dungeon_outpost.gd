extends Node3D
## Nightly Safe Houses (1 per Night across Nights 8..13) using Level 1's HouseBuilder modular styles!
## Unlocks only when its Night arrives, gates passage to the next Zone until built & survived,
## and breaks if Hero hides inside an older Night's house on a later Night.

signal built_changed(outpost_index: int, is_built: bool)
signal outpost_damaged(hp: float, max_hp: float)
signal outpost_destroyed(outpost_index: int)

const GameState = preload("game_state.gd")
const VfxHelper = preload("vfx_helper.gd")
const HouseBuilderScript = preload("house_builder.gd")

const HALF_SIZE := 2.2
const DOOR_HALF_W := 0.72

const SPECS := [
	{"name": "Village Thatch Hut", "night": 8, "wood": 4, "stone": 4, "hp": 140.0, "tint": Color("FF9F4A")},
	{"name": "Timber Watch Lodge", "night": 9, "wood": 5, "stone": 5, "hp": 170.0, "tint": Color("64DFDF")},
	{"name": "Plaster Manor", "night": 10, "wood": 6, "stone": 6, "hp": 200.0, "tint": Color("B197FC")},
	{"name": "Brick Bastion", "night": 11, "wood": 7, "stone": 7, "hp": 230.0, "tint": Color("FF6B6B")},
	{"name": "Balconied Keep", "night": 12, "wood": 8, "stone": 8, "hp": 260.0, "tint": Color("51CF66")},
	{"name": "Spire Tower Castle", "night": 13, "wood": 9, "stone": 9, "hp": 300.0, "tint": Color("FFD166")},
]

@export var outpost_index := 1 ## 1..6 -> HouseBuilder Tiers 1..6 across Nights 8..13

var built := false
var was_built_once := false
var shattered := false
var is_building := false
var door_open := true
var hp := 0.0
var max_hp := 140.0

var house_view: Node3D = null
var blueprint_node: Node3D
var scaffolding_node: Node3D
var plot_label: Label3D


func _ready() -> void:
	add_to_group("dungeon_outposts")
	_build_blueprint()
	_build_plot_label()
	refresh_label(7, false)


func required_night() -> int:
	return 7 + clampi(outpost_index, 1, SPECS.size())


func get_spec() -> Dictionary:
	return SPECS[clampi(outpost_index - 1, 0, SPECS.size() - 1)]


func is_built() -> bool:
	return built


func is_unlocked(cur_night: int, is_night: bool = false) -> bool:
	# Buildable during THAT night's Day (cur_night + 1) OR during that Night itself, NOT earlier!
	var active_cycle_night := cur_night if is_night else (cur_night + 1)
	return active_cycle_night >= required_night()


func can_build_now(cur_night: int, is_night: bool) -> bool:
	return not built and not is_building and is_unlocked(cur_night, is_night)


func is_strong_for_night(cur_night: int, is_night: bool) -> bool:
	if not built:
		return false
	if not is_night:
		return true
	return cur_night <= required_night()


func is_near_build_site(world_pos: Vector3, radius: float = 6.2) -> bool:
	return Vector2(world_pos.x - global_position.x, world_pos.z - global_position.z).length() <= radius


func is_near_door(world_pos: Vector3, radius: float = 3.6) -> bool:
	if not built:
		return false
	var door_world := global_position + Vector3(0.0, 0.0, HALF_SIZE)
	return Vector2(world_pos.x - door_world.x, world_pos.z - door_world.z).length() <= radius


func is_player_inside(world_pos: Vector3) -> bool:
	if not built:
		return false
	var local := world_pos - global_position
	return absf(local.x) < (HALF_SIZE - 0.35) and absf(local.z) < (HALF_SIZE - 0.35) and local.y < 3.8


func get_attack_point_from(from_pos: Vector3) -> Vector3:
	var dir := from_pos - global_position
	dir.y = 0.0
	if dir.length() < 0.1:
		dir = Vector3.BACK
	dir = dir.normalized()
	return global_position + Vector3(
		clampf(dir.x * (HALF_SIZE + 0.5), -HALF_SIZE - 0.4, HALF_SIZE + 0.4),
		0.0,
		clampf(dir.z * (HALF_SIZE + 0.5), -HALF_SIZE - 0.4, HALF_SIZE + 0.4))


func interact() -> String:
	if not built:
		return ""
	var opened := toggle_door()
	return "Opened %s Door" % String(get_spec()["name"]) if opened else "Closed %s Door (SAFE ZONE)" % String(get_spec()["name"])


func get_prompt(world_pos: Vector3, cur_night: int = 7, is_night: bool = false) -> String:
	var spec := get_spec()
	var req := required_night()
	if not built:
		if not is_unlocked(cur_night, is_night):
			return "Night %d House (%s) — Unlocks on Day %d!" % [req, String(spec["name"]), req]
		return "[E] Build Night %d %s (%dW, %dS)" % [req, String(spec["name"]), int(spec["wood"]), int(spec["stone"])]
	if is_near_door(world_pos, 3.6) or is_player_inside(world_pos):
		return "[E] %s %s Door" % ["Close" if door_open else "Open", String(spec["name"])]
	return ""


func build_animated(instant: bool = false) -> void:
	if is_building or built:
		return
	var spec := get_spec()
	max_hp = float(spec["hp"])
	hp = max_hp
	if instant:
		_complete_build(false)
		return

	is_building = true
	if blueprint_node != null:
		blueprint_node.visible = false
	_spawn_scaffolding()
	AudioManager.play_sfx("craft", 0.06, -1.0)
	for beat in 2:
		if not is_inside_tree():
			is_building = false
			return
		AudioManager.play_sfx("craft", 0.10, -2.0)
		var spark_pos := Vector3(randf_range(-1.6, 1.6), 0.8 + float(beat) * 0.8, randf_range(-1.6, 1.6))
		VfxHelper.spawn_burst(self, spark_pos, Color(spec["tint"]), 14, 4.6)
		await get_tree().create_timer(0.32).timeout
	if not is_inside_tree():
		is_building = false
		return
	_clear_scaffolding()
	_complete_build(true)


func _complete_build(animate: bool) -> void:
	is_building = false
	built = true
	was_built_once = true
	shattered = false
	door_open = true
	var spec := get_spec()
	max_hp = float(spec["hp"])
	hp = max_hp
	if blueprint_node != null:
		blueprint_node.visible = false
	_rebuild_house_view(animate)
	AudioManager.play_sfx("build", 0.06, -1.0)
	VfxHelper.spawn_sheet_fx(self, global_position + Vector3(0.0, 2.2, 0.0), "lightstreaks_6x5.png", 6, 5, Color(spec["tint"]), 4.0, 0.55)
	VfxHelper.spawn_sheet_fx(self, global_position + Vector3(0.0, 1.4, 0.0), "cloud_02_8x8.tga", 8, 8, Color(0.90, 0.92, 0.95, 0.72), 4.2, 0.65)
	VfxHelper.spawn_ground_ring(self, global_position, "circle_05_a.png", Color(spec["tint"]), 5.2, 0.75)
	VfxHelper.spawn_burst(self, Vector3(0.0, 2.0, 0.0), Color(spec["tint"]), 14, 6.0, "star_05_a.png")
	built_changed.emit(outpost_index, true)


func take_house_damage(amount: float) -> bool:
	if not built:
		return false
	hp = maxf(hp - amount, 0.0)
	if house_view != null and is_instance_valid(house_view):
		VfxHelper.shake_node(house_view, 0.04)
	outpost_damaged.emit(hp, max_hp)
	if hp <= 0.0:
		AudioManager.play_sfx("house_break", 0.08, -1.0)
		VfxHelper.spawn_sheet_fx(self, global_position + Vector3(0.0, 1.8, 0.0), "impact_white_6x4.png", 6, 4, Color("D4A373"), 3.6, 0.45)
		VfxHelper.spawn_sheet_fx(self, global_position + Vector3(0.0, 1.6, 0.0), "explosion_02_8x8.tga", 8, 8, Color("FFB36B"), 4.2, 0.58)
		VfxHelper.spawn_ground_ring(self, global_position, "scorch_03_a.png", Color(0.42, 0.25, 0.16, 0.75), 4.5, 0.85)
		VfxHelper.spawn_burst(self, Vector3(0.0, 1.4, 0.0), Color("8D6E63"), 14, 6.5, "smoke_07_a.png", false)
		built = false
		shattered = true
		door_open = true
		_clear_house_view()
		if blueprint_node != null:
			blueprint_node.visible = true
		built_changed.emit(outpost_index, false)
		outpost_destroyed.emit(outpost_index)
		return true
	return false


func toggle_door() -> bool:
	if not built or house_view == null or not is_instance_valid(house_view):
		return door_open
	door_open = bool(house_view.call("toggle_door"))
	return door_open


func refresh_label(cur_night: int, is_night: bool) -> void:
	if plot_label == null:
		return
	var spec := get_spec()
	var req := required_night()
	if not built:
		plot_label.position.y = 2.4
		if shattered:
			plot_label.modulate = Color("FF8787")
			plot_label.text = "SHATTERED: %s\n(Night %d House Broken!)" % [String(spec["name"]), req]
		elif is_unlocked(cur_night, is_night):
			plot_label.modulate = Color("FFD166")
			plot_label.text = "NIGHT %d HOUSE PLOT: %s\n[E] Build (%dW, %dS)" % [req, String(spec["name"]), int(spec["wood"]), int(spec["stone"])]
		else:
			plot_label.modulate = Color("ADB5BD")
			plot_label.text = "LOCKED NIGHT %d HOUSE: %s\nUnlocks on Day %d" % [req, String(spec["name"]), req]
	else:
		plot_label.position.y = 5.4 if outpost_index >= 5 else 4.6
		if is_night and not is_strong_for_night(cur_night, is_night):
			plot_label.modulate = Color("FF6B6B")
			plot_label.text = "NIGHT %d %s [WEAK! %d/%d HP]\nMove to Night %d House!" % [req, String(spec["name"]), int(hp), int(max_hp), cur_night]
		else:
			plot_label.modulate = Color("8CE99A")
			plot_label.text = "NIGHT %d SAFE HOUSE: %s (%d/%d HP)" % [req, String(spec["name"]), int(hp), int(max_hp)]


func _rebuild_house_view(animate: bool) -> void:
	_clear_house_view()
	if not built:
		return
	house_view = Node3D.new()
	house_view.name = "HouseView"
	house_view.set_script(HouseBuilderScript)
	house_view.set("decorative_house", true)
	house_view.set("decorative_tier", clampi(outpost_index, 1, 6))
	add_child(house_view)
	door_open = true
	if animate:
		house_view.scale = Vector3(1.0, 0.06, 1.0)
		var tw := create_tween()
		tw.tween_property(house_view, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _clear_house_view() -> void:
	if house_view != null and is_instance_valid(house_view):
		house_view.get_parent().remove_child(house_view)
		house_view.queue_free()
		house_view = null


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
	plot_label.outline_modulate = Color.BLACK
	plot_label.outline_size = 7
	plot_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	plot_label.position = Vector3(0.0, 2.4, 0.0)
	add_child(plot_label)


func _spawn_scaffolding() -> void:
	_clear_scaffolding()
	scaffolding_node = Node3D.new()
	scaffolding_node.name = "Scaffolding"
	add_child(scaffolding_node)
	var wood_mat := _make_mat(Color("A47148"), 0.85)
	var d := HALF_SIZE + 0.35
	for cx in [-d, d]:
		for cz in [-d, d]:
			_add_box(scaffolding_node, Vector3(cx, 1.75, cz), Vector3(0.14, 3.5, 0.14), wood_mat)


func _clear_scaffolding() -> void:
	if scaffolding_node != null and is_instance_valid(scaffolding_node):
		scaffolding_node.queue_free()
		scaffolding_node = null


func _make_mat(col: Color, roughness: float = 0.85, emission_col: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission_col
		m.emission_energy_multiplier = emission_energy
	return m


func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)
	return mi

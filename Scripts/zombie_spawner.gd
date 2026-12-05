extends Node
## Spawns zombies in coordinated packs during each night and counts kills (goal: 50).

signal kills_changed(kills: int)
signal skeleton_kills_changed(skeleton_kills: int)
signal kill_goal_reached

const GameState = preload("game_state.gd")
const ZombieScript = preload("zombie.gd")

@export var level2_mode := false
@export var kill_goal := 50
@export var base_per_night := 5 ## zombies on night n = 5 + 5*n -> Night 1: 10, Night 2: 15, Night 3: 20 ... Night 7: 40
@export var extra_per_night := 5
@export var pack_size := 5 ## spawn together in packs so they attack as a group
@export var pack_interval := 4.5 ## seconds between pack spawns
@export var max_alive := 26
@export var spawn_min_distance := 14.0
@export var spawn_max_distance := 23.0
@export var arena_half := 228.0 ## Matches 480x480 map minus margin
@export var despawn_at_dawn := true
@export var show_hud := false

var kills := 0
var skeleton_kills := 0
var goal_reached := false
var night_quota := 0
var spawned_this_night := 0
var timer: Timer
var hud_label: Label


func _ready() -> void:
	if level2_mode:
		kill_goal = 80
		arena_half = 945.0
		max_alive = 32
		pack_size = 7
		pack_interval = 3.8
		skeleton_kills = GameState.l2_skeleton_kills
	kills = GameState.kills
	goal_reached = (skeleton_kills >= kill_goal) if level2_mode else (kills >= kill_goal)

	timer = Timer.new()
	timer.wait_time = pack_interval
	timer.timeout.connect(_spawn_pack)
	add_child(timer)

	if show_hud:
		_build_hud()
		_update_hud()

	await get_tree().process_frame
	if level2_mode:
		_spawn_level2_guards()
	var dn = get_node_or_null("../DayNight")
	if dn == null:
		push_warning("zombie_spawner: could not find ../DayNight")
		return
	dn.night_started.connect(_on_night_started)
	dn.day_started.connect(_on_day_started)


func _on_night_started(night_number: int) -> void:
	var n_rel := maxi(night_number - 7, 1) if level2_mode else night_number
	night_quota = (12 + 4 * n_rel) if level2_mode else (base_per_night + extra_per_night * night_number)
	spawned_this_night = 0
	_spawn_pack() # Immediate first pack when night begins!
	timer.start()


func _on_day_started(_day_number: int) -> void:
	timer.stop()
	if despawn_at_dawn:
		for z in get_tree().get_nodes_in_group("zombies"):
			z.call("despawn")


func _spawn_pack() -> void:
	var dn := get_node_or_null("../DayNight")
	if dn != null and not bool(dn.get("is_night")):
		timer.stop()
		return
	if spawned_this_night >= night_quota:
		timer.stop()
		return
	var alive := get_tree().get_nodes_in_group("zombies").size()
	var can_spawn := mini(pack_size, mini(night_quota - spawned_this_night, max_alive - alive))
	if can_spawn <= 0:
		return

	var base_angle := randf() * TAU
	for i in can_spawn:
		var offset_angle := base_angle + randf_range(-0.35, 0.35)
		if _spawn_one(offset_angle):
			spawned_this_night += 1


func _spawn_one(angle: float = -1.0) -> bool:
	var combat = get_tree().get_first_node_in_group("player_combat")
	if combat == null:
		return false
	var player := combat.get_parent() as Node3D
	if player == null:
		return false

	if angle < 0.0:
		angle = randf() * TAU
	var dist := randf_range(spawn_min_distance, spawn_max_distance)
	var pos := player.global_position + Vector3(cos(angle), 0.0, sin(angle)) * dist
	pos.x = clampf(pos.x, -arena_half, arena_half)
	pos.z = clampf(pos.z, -arena_half, arena_half)
	pos.y = 1.0
	if level2_mode and Vector2(pos.x - GameState.l2_castle_pos.x, pos.z - GameState.l2_castle_pos.z).length() < 32.0:
		# Regular night spawns gather outside the Castle Gatehouse; Castle Night Siege handles the interior wave!
		pos = GameState.l2_castle_door_pos + Vector3(randf_range(-7.5, 7.5), 1.0, randf_range(9.0, 14.0))

	if Vector2(pos.x - GameState.house_pos.x, pos.z - GameState.house_pos.z).length() < 6.5:
		pos.x = clampf(pos.x + 12.0, -arena_half, arena_half)

	var kind := "zombie"
	if level2_mode:
		kind = "skeleton" if randf() < 0.85 else "zombie"

	var z := CharacterBody3D.new()
	z.set_script(ZombieScript)
	z.set("enemy_kind", kind)
	get_parent().add_child(z)
	z.global_position = pos
	z.died.connect(_on_zombie_died.bind(kind))
	return true


func _spawn_level2_guards() -> void:
	var cp := GameState.l2_castle_pos
	# Trail & Ruin Skeleton patrols + Castle Zombies & Skeleton Guards inside the Castle!
	var guard_specs := [
		[Vector3(-540.0, 1.0, 540.0), "skeleton"],
		[Vector3(-390.0, 1.0, 390.0), "skeleton"],
		[Vector3(-280.0, 1.0, 280.0), "skeleton"],
		[Vector3(-60.0, 1.0, 60.0), "skeleton"],
		[Vector3(140.0, 1.0, -140.0), "skeleton"],
		[Vector3(360.0, 1.0, -360.0), "skeleton"],
		[Vector3(515.0, 1.0, -515.0), "skeleton"],
		[Vector3(555.0, 1.0, -545.0), "zombie"],
	]
	for gs in guard_specs:
		var gpos: Vector3 = gs[0]
		var kind: String = String(gs[1])
		var z := CharacterBody3D.new()
		z.set_script(ZombieScript)
		z.set("enemy_kind", kind)
		z.set("day_persist", true)
		get_parent().add_child(z)
		z.global_position = gpos
		z.died.connect(_on_zombie_died.bind(kind))


func spawn_castle_night_siege(count: int = 10) -> Array[Node]:
	var out: Array[Node] = []
	var cp := GameState.l2_castle_pos
	for i in count:
		var kind := "skeleton" if (i % 2 == 0) else "zombie"
		var ox := randf_range(-7.5, 7.5)
		if absf(ox) > 4.0 and absf(ox) < 6.4:
			ox = 0.0 if randf() < 0.5 else 7.6 * signf(ox)
		var pos := cp + Vector3(ox, 1.0, randf_range(-10.0, 11.0))
		var z := CharacterBody3D.new()
		z.set_script(ZombieScript)
		z.set("enemy_kind", kind)
		get_parent().add_child(z)
		z.global_position = pos
		z.died.connect(_on_zombie_died.bind(kind))
		out.append(z)
	return out


func _on_zombie_died(kind: String = "zombie") -> void:
	kills += 1
	GameState.kills = kills
	kills_changed.emit(kills)
	if kind == "skeleton":
		skeleton_kills += 1
		GameState.l2_skeleton_kills = skeleton_kills
		skeleton_kills_changed.emit(skeleton_kills)
	var tracked := skeleton_kills if level2_mode else kills
	if tracked >= kill_goal and not goal_reached:
		goal_reached = true
		kill_goal_reached.emit()
	_update_hud()


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	hud_label = Label.new()
	hud_label.position = Vector2(20, 52)
	hud_label.add_theme_font_size_override("font_size", 24)
	hud_label.add_theme_color_override("font_outline_color", Color.BLACK)
	hud_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(hud_label)
	add_child(layer)


func _update_hud() -> void:
	if hud_label == null:
		return
	if goal_reached:
		hud_label.text = "Zombies killed: %d  (goal of %d reached!)" % [kills, kill_goal]
	else:
		hud_label.text = "Zombies killed: %d / %d" % [kills, kill_goal]

extends Node
## Player melee attack + resource gathering + Hammer house building.

signal health_changed(current: float, maximum: float)
signal player_died
signal resource_hit_result(res_dict: Dictionary)

const VfxHelper = preload("vfx_helper.gd")

@export var max_health := 100.0
@export var attack_damage := 25.0
@export var attack_range := 3.2
@export var gather_range := 3.4
@export var attack_arc_deg := 150.0
@export var attack_cooldown := 0.44
@export var show_hud := false

var health := 100.0
var dead := false
var cooldown_left := 0.0
var bonus_damage := 0.0
var invuln_time := 0.0
var bounce_shield_time := 0.0
var _shield_dome: MeshInstance3D = null
var _projectiles: Array[Dictionary] = []
var hero: CharacterBody3D
var model: Node3D
var camera_pivot: Node3D
var hud_label: Label


func _ready() -> void:
	hero = get_parent() as CharacterBody3D
	if hero == null:
		push_warning("player_combat: this node must be a child of the Hero (CharacterBody3D)")
		set_process(false)
		return
	model = hero.get_node_or_null("Model") as Node3D
	camera_pivot = hero.get_node_or_null("CameraPivot") as Node3D
	if model == null or camera_pivot == null:
		push_warning("player_combat: Hero needs 'Model' and 'CameraPivot' child nodes")
		set_process(false)
		return

	hero.add_to_group("player")
	add_to_group("player_combat")
	health = max_health
	_ensure_input()
	if show_hud:
		_build_hud()
		_update_hud()


func _process(delta: float) -> void:
	if dead:
		return
	invuln_time = maxf(invuln_time - delta, 0.0)
	if bounce_shield_time > 0.0:
		bounce_shield_time = maxf(bounce_shield_time - delta, 0.0)
		if _shield_dome != null:
			_shield_dome.visible = bounce_shield_time > 0.0
			_shield_dome.rotation.y += delta * 2.5
	_update_projectiles(delta)
	if hero.get("input_locked") == true:
		return
	cooldown_left = maxf(cooldown_left - delta, 0.0)
	if (Input.is_action_just_pressed("attack") or Input.is_action_pressed("attack")) and cooldown_left <= 0.0:
		_attack()


func set_weapon_bonus(extra_dmg: float) -> void:
	bonus_damage = extra_dmg


func _attack() -> void:
	cooldown_left = attack_cooldown

	var lm := get_tree().get_first_node_in_group("level_manager")
	var slot := int(lm.get("equipped_slot")) if lm != null else 0

	# Face where the camera looks
	var fwd := -camera_pivot.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var yaw := atan2(fwd.x, fwd.z)
	if hero.get("model_faces_positive_z") == false:
		yaw += PI
	model.rotation.y = yaw

	if hero.has_method("play_attack"):
		hero.call("play_attack", slot)

	# Visual swing slash + spark in front so attack feedback is unmistakable
	var swing_pos := hero.global_position + Vector3(0.0, 1.15, 0.0) + fwd * 1.15
	var spark_col := Color("FF6B2B") if slot == 5 else (Color("5CE1E6") if slot == 4 else Color("FFF3BF"))
	if slot == 5:
		VfxHelper.spawn_slash_fx(hero.get_parent(), swing_pos, fwd, Color("FF7B2B"), 2.35, "slash_03_a.png")
		VfxHelper.spawn_sheet_fx(hero.get_parent(), swing_pos, "dithered_fire_6x5.png", 6, 5, Color("FF9F4A"), 1.9, 0.35)
		VfxHelper.spawn_ground_ring(hero.get_parent(), hero.global_position + fwd * 1.4, "scorch_02_a.png", Color(1.0, 0.45, 0.15, 0.72), 2.1, 0.48)
	elif slot == 4:
		VfxHelper.spawn_slash_fx(hero.get_parent(), swing_pos, fwd, Color("5CE1E6"), 1.75, "magic_03_a.png")
	else:
		VfxHelper.spawn_slash_fx(hero.get_parent(), swing_pos, fwd, Color("FFF3BF"), 1.55, "slash_02_a.png")
		if slot == 3 or slot == 2:
			VfxHelper.spawn_slash_fx(hero.get_parent(), swing_pos, fwd, Color("FFD470"), 1.45, "trace_03_a.png")
		else:
			VfxHelper.spawn_slash_fx(hero.get_parent(), swing_pos, fwd, Color("FFE08A"), 1.15, "muzzle_02_a.png")
	VfxHelper.spawn_burst(hero.get_parent(), swing_pos, spark_col, 8 if slot >= 4 else 4, 3.2 if slot >= 4 else 2.2)

	if slot == 4:
		_launch_projectile(hero.global_position + Vector3(0.0, 1.25, 0.0) + fwd * 0.9, fwd, 26.0, 14.0, 32.0, 1.8, Color("5CE1E6"), "spell_fire")

	var half_arc := deg_to_rad(attack_arc_deg * 0.5)
	var hit_any_zombie := false
	var dmg := attack_damage + bonus_damage
	var eff_range := attack_range + (0.85 if slot == 5 else 0.0)

	for z in get_tree().get_nodes_in_group("zombies"):
		var z3 := z as Node3D
		if z3 == null:
			continue
		var to := z3.global_position - hero.global_position
		to.y = 0.0
		var dist := to.length()
		if dist > eff_range:
			continue
		# Always hit point-blank zombies within 1.5m, or inside the wide front cone
		if dist > 1.5 and fwd.angle_to(to) > half_arc:
			continue
		z3.call("take_damage", dmg, hero.global_position)
		if slot == 5:
			VfxHelper.spawn_sheet_fx(hero.get_parent(), z3.global_position + Vector3(0.0, 1.05, 0.0), "fire_point_6x5.png", 6, 5, Color("FF7B2B"), 2.2, 0.38)
			VfxHelper.spawn_burst(hero.get_parent(), z3.global_position + Vector3(0.0, 1.0, 0.0), Color("FF5500"), 10, 4.2, "flame_02_a.png")
		else:
			VfxHelper.spawn_sheet_fx(hero.get_parent(), z3.global_position + Vector3(0.0, 1.05, 0.0), "big_hit_6x5.png", 6, 5, Color("FFD470"), 1.65, 0.28)
			if slot == 3:
				VfxHelper.spawn_sheet_fx(hero.get_parent(), z3.global_position + Vector3(0.0, 1.05, 0.0), "explosion_01_8x8.tga", 8, 8, Color("FFB347"), 1.9, 0.42)
				VfxHelper.spawn_sheet_fx(hero.get_parent(), z3.global_position + Vector3(0.0, 0.65, 0.0), "cloud_01_8x8.tga", 8, 8, Color(0.85, 0.85, 0.85, 0.6), 1.8, 0.45)
		hit_any_zombie = true

	if hit_any_zombie:
		AudioManager.play_sfx("hit_zombie", 0.08, -2.0)
		return

	# Check resource nodes (trees / rocks) in front cone
	var best_res: Node3D = null
	var best_dist := gather_range + 0.1
	for r in get_tree().get_nodes_in_group("resource_nodes"):
		var r3 := r as Node3D
		if r3 == null or r3.get("depleted") == true:
			continue
		var to := r3.global_position - hero.global_position
		to.y = 0.0
		var dist := to.length()
		if dist > gather_range:
			continue
		if dist > 1.3 and fwd.angle_to(to) > half_arc:
			continue
		if dist < best_dist:
			best_dist = dist
			best_res = r3

	if best_res != null:
		var has_axe := bool(lm.get("has_axe")) if lm != null else false
		var has_hammer := bool(lm.get("has_hammer")) if lm != null else false
		var has_pickaxe := bool(lm.get("has_pickaxe")) if lm != null else false
		var hit_pos := hero.global_position + Vector3(0.0, 1.0, 0.0) + fwd * clampf(best_dist * 0.8, 0.6, 2.0)
		var res: Dictionary = best_res.call("hit", has_axe, has_hammer, has_pickaxe, slot, hit_pos)
		resource_hit_result.emit(res)
		return

	# Check if hitting a decorative Green Tree -> give clear hint (O(1) spatial hash)
	var wb := hero.get_parent()
	if wb != null and wb.has_method("has_green_tree_in_front"):
		if bool(wb.call("has_green_tree_in_front", hero.global_position, fwd, gather_range, half_arc)):
			AudioManager.play_sfx("clink_locked", 0.08, -6.0)
			resource_hit_result.emit({"ok": false, "reason": "green_tree"})
			return

	AudioManager.play_sfx("swing", 0.1, -5.0)


func take_damage(amount: float) -> void:
	if dead or invuln_time > 0.0:
		return
	if bounce_shield_time > 0.0:
		AudioManager.play_sfx("spell_shield", 0.08, -2.0)
		VfxHelper.spawn_sheet_fx(hero.get_parent(), hero.global_position + Vector3(0.0, 1.05, 0.0), "electric_ring_6x5.png", 6, 5, Color("74EBD5"), 3.2, 0.42)
		VfxHelper.spawn_burst(hero.get_parent(), hero.global_position + Vector3(0.0, 1.1, 0.0), Color("74EBD5"), 12, 4.5, "magic_04_a.png")
		for z in get_tree().get_nodes_in_group("zombies"):
			var z3 := z as Node3D
			if z3 == null:
				continue
			var away := z3.global_position - hero.global_position
			away.y = 0.0
			if away.length() < 4.0:
				if away.length() < 0.05:
					away = Vector3.FORWARD
				z3.set("knockback", away.normalized() * 22.0)
				z3.call("take_damage", 25.0, hero.global_position)
		return
	health = maxf(health - amount, 0.0)
	health_changed.emit(health, max_health)
	_update_hud()
	AudioManager.play_sfx("player_hurt", 0.08, -2.0)
	AudioManager.set_low_health(health > 0.0 and health <= max_health * 0.30)
	if health <= 0.0:
		_die()
	elif hero != null and hero.has_method("play_hurt"):
		hero.call("play_hurt")


func revive_in_place() -> void:
	dead = false
	health = max_health
	invuln_time = 3.5
	cooldown_left = 0.0
	AudioManager.set_low_health(false)
	if hero != null and hero.has_method("revive"):
		hero.call("revive")
	# Push nearby zombies back so player has breathing room
	if hero != null:
		for z in get_tree().get_nodes_in_group("zombies"):
			var z3 := z as Node3D
			if z3 != null and z3.global_position.distance_to(hero.global_position) < 6.0:
				var away := (z3.global_position - hero.global_position)
				away.y = 0.0
				if away.length() < 0.1:
					away = Vector3.FORWARD
				z3.set("knockback", away.normalized() * 14.0)
	health_changed.emit(health, max_health)
	_update_hud()


func heal(amount: float) -> void:
	if dead or health >= max_health:
		return
	var prev := health
	health = minf(health + amount, max_health)
	AudioManager.set_low_health(health <= max_health * 0.30)
	if not is_equal_approx(prev, health):
		health_changed.emit(health, max_health)
		_update_hud()


func _die() -> void:
	dead = true
	AudioManager.set_low_health(false)
	AudioManager.play_sfx("defeat", 0.02, -1.0)
	if hero.has_method("play_death"):
		hero.call("play_death")
	hero.set_physics_process(false)
	hero.set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player_died.emit()

	if get_tree().get_first_node_in_group("level_manager") == null:
		await get_tree().create_timer(3.0).timeout
		get_tree().reload_current_scene()


func _ensure_input() -> void:
	if InputMap.has_action("attack"):
		return
	InputMap.add_action("attack")
	var m := InputEventMouseButton.new()
	m.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("attack", m)
	var k := InputEventKey.new()
	k.physical_keycode = KEY_F
	InputMap.action_add_event("attack", k)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	hud_label = Label.new()
	hud_label.position = Vector2(20, 88)
	hud_label.add_theme_font_size_override("font_size", 24)
	hud_label.add_theme_color_override("font_outline_color", Color.BLACK)
	hud_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(hud_label)
	add_child(layer)


func _update_hud() -> void:
	if hud_label != null and not dead:
		hud_label.text = "HP: %d / %d" % [int(health), int(max_health)]


# ---------------------------------------------------------------- Level 2 Magic Spells

func cast_fireball() -> void:
	if dead or hero == null or camera_pivot == null:
		return
	var fwd := -camera_pivot.global_basis.z
	fwd.y = 0.0
	if fwd.length() < 0.05:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	if hero.has_method("play_attack"):
		hero.call("play_attack", 4)
	AudioManager.play_sfx("spell_fire", 0.08, -1.0)
	var start := hero.global_position + Vector3(0.0, 1.25, 0.0) + fwd * 1.0
	_launch_projectile(start, fwd, 22.0, 20.0, 75.0, 4.2, Color("FF6B2B"), "spell_fire", true)


func cast_heal() -> void:
	if dead or hero == null:
		return
	AudioManager.play_sfx("spell_heal", 0.04, -2.0)
	heal(45.0)
	VfxHelper.spawn_sheet_fx(hero.get_parent(), hero.global_position + Vector3(0.0, 1.1, 0.0), "charge_7x6.png", 7, 6, Color("8CE99A"), 2.5, 0.55)
	VfxHelper.spawn_burst(hero.get_parent(), hero.global_position + Vector3(0.0, 1.0, 0.0), Color("8CE99A"), 14, 4.8, "magic_05_a.png")


func cast_bounce_shield() -> void:
	if dead or hero == null:
		return
	AudioManager.play_sfx("spell_shield", 0.05, -2.0)
	bounce_shield_time = 6.0
	if _shield_dome == null:
		_shield_dome = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.35
		sm.height = 2.7
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 0.92, 1.0, 0.25)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.emission_enabled = true
		mat.emission = Color("74EBD5")
		mat.emission_energy_multiplier = 1.8
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.material = mat
		_shield_dome.mesh = sm
		_shield_dome.position = Vector3(0.0, 1.05, 0.0)
		hero.add_child(_shield_dome)
	_shield_dome.visible = true
	VfxHelper.spawn_sheet_fx(hero.get_parent(), hero.global_position + Vector3(0.0, 1.1, 0.0), "electric_ring_6x5.png", 6, 5, Color("74EBD5"), 3.0, 0.48)
	VfxHelper.spawn_burst(hero.get_parent(), hero.global_position + Vector3(0.0, 1.0, 0.0), Color("74EBD5"), 12, 4.4, "star_04_a.png")


func _launch_projectile(origin: Vector3, dir: Vector3, speed: float, max_dist: float, dmg: float, splash_r: float, col: Color, _sfx: String, is_fireball: bool = false) -> void:
	var root_n := hero.get_parent()
	if root_n == null:
		return
	var orb := Node3D.new()
	orb.position = origin
	var mesh_i := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.28 if is_fireball else 0.16
	sph.height = sph.radius * 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.5
	sph.material = mat
	mesh_i.mesh = sph
	orb.add_child(mesh_i)

	var vfx_path := "res://assets/brackeys_vfx_bundle/brackeys_vfx_bundle/particles/alpha/fire_01_a.png" if is_fireball else "res://assets/brackeys_vfx_bundle/brackeys_vfx_bundle/particles/alpha/magic_01_a.png"
	if ResourceLoader.exists(vfx_path):
		var spr := Sprite3D.new()
		spr.texture = load(vfx_path) as Texture2D
		spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		spr.pixel_size = 0.0038 if is_fireball else 0.0024
		spr.modulate = col
		orb.add_child(spr)

	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 2.4
	l.omni_range = 8.0
	orb.add_child(l)
	root_n.add_child(orb)

	_projectiles.append({
		"node": orb,
		"dir": dir,
		"speed": speed,
		"traveled": 0.0,
		"max_dist": max_dist,
		"dmg": dmg,
		"splash": splash_r,
		"col": col,
		"fireball": is_fireball,
	})


func _update_projectiles(delta: float) -> void:
	for idx in range(_projectiles.size() - 1, -1, -1):
		var p: Dictionary = _projectiles[idx]
		var orb := p["node"] as Node3D
		if orb == null or not is_instance_valid(orb):
			_projectiles.remove_at(idx)
			continue
		var step: float = float(p["speed"]) * delta
		orb.position += (p["dir"] as Vector3) * step
		orb.rotation.z += delta * 6.0
		p["traveled"] = float(p["traveled"]) + step

		var hit := false
		for z in get_tree().get_nodes_in_group("zombies"):
			var z3 := z as Node3D
			if z3 != null and z3.global_position.distance_to(Vector3(orb.global_position.x, z3.global_position.y, orb.global_position.z)) < 1.35:
				hit = true
				break

		if hit or float(p["traveled"]) >= float(p["max_dist"]):
			var blast_r: float = float(p["splash"])
			var dmg: float = float(p["dmg"])
			for z in get_tree().get_nodes_in_group("zombies"):
				var z3 := z as Node3D
				if z3 != null and Vector2(z3.global_position.x - orb.global_position.x, z3.global_position.z - orb.global_position.z).length() <= blast_r:
					z3.call("take_damage", dmg, orb.global_position)
			if bool(p.get("fireball", false)):
				VfxHelper.spawn_sheet_fx(orb.get_parent(), orb.global_position, "explosion_6x5.png", 6, 5, Color("FFAE52"), 4.2, 0.48)
				VfxHelper.spawn_sheet_fx(orb.get_parent(), orb.global_position, "fire_ring_6x5.png", 6, 5, Color("FF6B2B"), 4.6, 0.42)
				VfxHelper.spawn_burst(orb.get_parent(), orb.global_position, p["col"] as Color, 14, 5.2, "flame_03_a.png")
			else:
				VfxHelper.spawn_sheet_fx(orb.get_parent(), orb.global_position, "wavy_blue_6x5.png", 6, 5, Color("5CE1E6"), 2.4, 0.36)
				VfxHelper.spawn_burst(orb.get_parent(), orb.global_position, p["col"] as Color, 12, 4.6, "magic_02_a.png")
			AudioManager.play_sfx("hit_zombie" if hit else "swing", 0.08, -3.0)
			orb.queue_free()
			_projectiles.remove_at(idx)

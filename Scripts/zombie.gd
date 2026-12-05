extends CharacterBody3D
## Zombie: coordinates in packs to swarm the player, and breaks outdated houses on Night 2+.

signal died

const GameState = preload("game_state.gd")
const AnimHelper = preload("anim_helper.gd")
const VfxHelper = preload("vfx_helper.gd")

@export var use_models := true
@export var enemy_kind := "zombie" ## "zombie" or "skeleton"
@export var day_persist := false ## Castle & Ruin guards stay alive in daytime
@export var max_health := 60.0
@export var move_speed := 2.9
@export var attack_damage := 10.0
@export var house_attack_damage := 12.0
@export var attack_range := 1.65
@export var attack_cooldown := 1.15
@export var turn_speed := 8.0

var health := 0.0
var dead := false
var attack_timer := 0.0
var groan_timer := 0.0
var knockback := Vector3.ZERO
var combat = null
var player: Node3D = null
var house: Node = null
var day_night: Node = null
var holder: Node3D = null
var flash_mat: StandardMaterial3D = null
var hp_label_3d: Label3D = null
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

var anim: AnimationPlayer = null
var a_idle := ""
var a_walk := ""
var a_attack := ""
var a_death := ""
var action_left := 0.0


func _ready() -> void:
	add_to_group("zombies")
	if enemy_kind == "skeleton":
		add_to_group("skeletons")
	collision_mask = 3
	_build_body()
	if get_parent() != null:
		day_night = get_parent().get_node_or_null("DayNight")
	var cur_night := int(day_night.get("current_night")) if day_night != null else 1
	max_health *= (1.0 + 0.10 * float(maxi(cur_night - 1, 0)))
	health = max_health
	groan_timer = randf_range(3.0, 10.0)

	hp_label_3d = Label3D.new()
	hp_label_3d.font_size = 36
	hp_label_3d.modulate = Color("FF6B6B")
	hp_label_3d.outline_modulate = Color.BLACK
	hp_label_3d.outline_size = 6
	hp_label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hp_label_3d.position = Vector3(0.0, 2.25, 0.0)
	hp_label_3d.visible = false
	add_child(hp_label_3d)

	flash_mat = StandardMaterial3D.new()
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.albedo_color = Color(1.0, 0.0, 0.0, 0.5)

	combat = get_tree().get_first_node_in_group("player_combat")
	if combat != null:
		player = combat.get_parent() as Node3D
	house = get_tree().get_first_node_in_group("house_builder")


func _build_body() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var cs := CollisionShape3D.new()
		cs.name = "CollisionShape3D"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.35
		cap.height = 1.8
		cs.shape = cap
		cs.position.y = 0.9
		add_child(cs)

	holder = Node3D.new()
	holder.name = "Visual"
	add_child(holder)

	var hp_mult := 1.0
	var speed_mult := 1.0
	var loaded := false
	if use_models:
		var zname := "Zombie_Ribcage" if enemy_kind == "skeleton" else GameState.random_zombie_name()
		var path: String = GameState.CHARACTERS_DIR + zname + ".gltf"
		if ResourceLoader.exists(path):
			var scene := load(path) as PackedScene
			if scene != null:
				holder.add_child(scene.instantiate())
				if enemy_kind == "skeleton":
					hp_mult = 0.82
					speed_mult = 1.18
				else:
					var mult: Array = GameState.ZOMBIES[zname]
					hp_mult = mult[0]
					speed_mult = mult[1]
				loaded = true
	if not loaded:
		_build_capsule_visual()

	max_health *= hp_mult
	move_speed *= speed_mult * randf_range(0.90, 1.12)
	_apply_night_visibility()
	_setup_animation()


func _apply_night_visibility() -> void:
	if holder == null:
		return
	var is_skel := enemy_kind == "skeleton"
	for m in holder.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for surf_idx in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(surf_idx)
			if mat is StandardMaterial3D:
				var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				if is_skel:
					var mname := mat.resource_name.to_lower()
					if mname.contains("skin") or mname.contains("rib") or mname.contains("bone") or surf_idx == 0:
						dup.albedo_color = Color("EDE6D3")
					dup.emission_enabled = true
					dup.emission = Color("527885")
					dup.emission_energy_multiplier = 0.35
				else:
					dup.emission_enabled = true
					dup.emission = Color("354D34")
					dup.emission_energy_multiplier = 0.28
				mi.set_surface_override_material(surf_idx, dup)

	# Small eerie glowing eyes attached to the Head bone (and Sword for Skeletons)
	var sks := holder.find_children("*", "Skeleton3D", true, false)
	if not sks.is_empty():
		var sk := sks[0] as Skeleton3D
		if sk.find_bone("Head") != -1:
			var ba := BoneAttachment3D.new()
			ba.bone_name = "Head"
			sk.add_child(ba)
			var eye_mat := StandardMaterial3D.new()
			eye_mat.albedo_color = Color("74EBD5") if is_skel else Color("FF5544")
			eye_mat.emission_enabled = true
			eye_mat.emission = Color("4DD0E1") if is_skel else Color("FF3B30")
			eye_mat.emission_energy_multiplier = 2.6
			var eye_mesh := SphereMesh.new()
			eye_mesh.radius = 0.026
			eye_mesh.height = 0.052
			eye_mesh.material = eye_mat
			for sx in [-0.075, 0.075]:
				var eye := MeshInstance3D.new()
				eye.mesh = eye_mesh
				eye.position = Vector3(sx, 0.13, 0.17)
				ba.add_child(eye)
		if is_skel and sk.find_bone("RightHand") != -1:
			var sword_path := "res://assets/PPs_Dungeon_LowPoly_AssetPack_Demo/PPs_Dungeon_LowPoly_AssetPack_Demo/fbx Files/Sword_Arming.fbx"
			if ResourceLoader.exists(sword_path):
				var sw_ps := load(sword_path) as PackedScene
				if sw_ps != null:
					var ba_sw := BoneAttachment3D.new()
					ba_sw.bone_name = "RightHand"
					sk.add_child(ba_sw)
					var sw := sw_ps.instantiate() as Node3D
					sw.scale = Vector3.ONE * 0.72
					sw.rotation_degrees = Vector3(0.0, -90.0, 0.0)
					sw.position = Vector3(0.0, -0.02, 0.14)
					ba_sw.add_child(sw)


func _build_capsule_visual() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("5C8A4A")
	var body_mesh := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.35
	cm.height = 1.8
	cm.material = mat
	body_mesh.mesh = cm
	body_mesh.position.y = 0.9
	holder.add_child(body_mesh)

	var nose := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.2, 0.2, 0.3)
	var nose_mat := StandardMaterial3D.new()
	nose_mat.albedo_color = Color("2B3A22")
	bm.material = nose_mat
	nose.mesh = bm
	nose.position = Vector3(0.0, 1.4, 0.35)
	holder.add_child(nose)


func _setup_animation() -> void:
	anim = AnimHelper.find_player(holder)
	if anim == null:
		return
	a_idle = AnimHelper.find_anim(anim, ["idle"])
	a_walk = AnimHelper.find_anim(anim, ["walk", "run"])
	a_attack = AnimHelper.find_anim(anim, ["attack", "bite", "punch", "scratch"])
	a_death = AnimHelper.find_anim(anim, ["death", "dead", "die"])
	AnimHelper.set_loop(anim, [a_idle, a_walk])
	AnimHelper.play(anim, a_idle if a_idle != "" else a_walk)


func _physics_process(delta: float) -> void:
	if dead:
		return

	# Night enemies vanish at dawn; Castle/Ruin guards (day_persist) stay on patrol
	if not day_persist and day_night != null and not bool(day_night.get("is_night")):
		despawn()
		return

	if day_persist and is_instance_valid(player) and health >= max_health * 0.99:
		var dx_s := global_position.x - player.global_position.x
		var dz_s := global_position.z - player.global_position.z
		if (dx_s * dx_s + dz_s * dz_s) > 1800.0:
			return

	if not is_on_floor():
		velocity.y -= gravity * delta
	attack_timer = maxf(attack_timer - delta, 0.0)
	groan_timer -= delta
	if groan_timer <= 0.0:
		groan_timer = randf_range(7.0, 16.0)
		if is_instance_valid(player) and global_position.distance_to(player.global_position) < 18.0:
			AudioManager.play_sfx("zombie_groan", 0.14, -10.0)

	var move := Vector3.ZERO
	var moving := false
	if is_instance_valid(player):
		var cur_night := int(day_night.get("current_night")) if day_night != null else 1
		var is_night := bool(day_night.get("is_night")) if day_night != null else true

		var active_house: Node = null
		if house != null and bool(house.call("is_built")) and bool(house.call("is_player_inside", player.global_position)) and not bool(house.get("door_open")):
			active_house = house
		else:
			for op in get_tree().get_nodes_in_group("dungeon_outposts"):
				if bool(op.call("is_built")) and bool(op.call("is_player_inside", player.global_position)) and not bool(op.get("door_open")):
					active_house = op
					break

		var house_strong := active_house != null and bool(active_house.call("is_strong_for_night", cur_night, is_night))

		# When player is inside an enclosed House / Outpost (door closed), enemies swarm & attack it!
		# Outdated outposts/houses (house_strong == false) take damage until shattered, then enemies enter!
		if active_house != null:
			var target_pt: Vector3 = active_house.call("get_attack_point_from", global_position)
			var to_h := target_pt - global_position
			to_h.y = 0.0
			var hd := to_h.length()
			if hd > 0.01:
				rotation.y = lerp_angle(rotation.y, atan2(to_h.x, to_h.z), turn_speed * delta)
			if hd > 1.35:
				move = to_h.normalized() * move_speed
				moving = true
			elif attack_timer <= 0.0:
				attack_timer = attack_cooldown
				_play_attack_anim()
				if not house_strong:
					active_house.call("take_house_damage", house_attack_damage)
					AudioManager.play_sfx("wood_hit", 0.12, -4.0)
				else:
					# Strong house/outpost resists damage — zombies bang harmlessly against the walls
					AudioManager.play_sfx("clink_locked", 0.12, -8.0)
		else:
			var target_pos := player.global_position
			var gate_blocked := false
			if GameState.current_level == 2:
				var cp_z := GameState.l2_castle_pos
				var p_in_hall := absf(player.global_position.x - cp_z.x) < 9.8 and absf(player.global_position.z - cp_z.z) < 13.8
				var z_outside := absf(global_position.x - cp_z.x) >= 10.0 or absf(global_position.z - cp_z.z) >= 14.0
				if p_in_hall and z_outside:
					var hall_door_open := false
					for cd in get_tree().get_nodes_in_group("castle_doors"):
						if is_instance_valid(cd) and (cd as Node3D) != null:
							var cd3 := cd as Node3D
							if absf(cd3.global_position.z - (cp_z.z + 14.0)) < 2.0:
								hall_door_open = bool(cd.get("door_open"))
								if not hall_door_open:
									target_pos = cd3.global_position + Vector3(0.0, 0.0, 1.5)
									gate_blocked = true
								else:
									target_pos = cd3.global_position
								break
			var to := target_pos - global_position
			to.y = 0.0
			var dist := to.length()
			var y_diff := absf(player.global_position.y - global_position.y)
			if day_persist and dist > 26.0 and health >= max_health * 0.99:
				# Guard waits calmly at outpost/castle until Hero gets close
				velocity.x = knockback.x
				velocity.z = knockback.z
				knockback = knockback.move_toward(Vector3.ZERO, 20.0 * delta)
				move_and_slide()
				_update_animation(delta, false)
				return
			if dist > 0.01:
				rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), turn_speed * delta)

			if gate_blocked:
				if dist > 1.8:
					move = to.normalized() * move_speed
					moving = true
				elif attack_timer <= 0.0:
					attack_timer = attack_cooldown
					_play_attack_anim()
					AudioManager.play_sfx("clink_locked", 0.12, -8.0)
			elif dist > attack_range or target_pos != player.global_position:
				move = to.normalized() * move_speed
				moving = true
			elif y_diff <= 2.2 and attack_timer <= 0.0 and combat != null and combat.has_method("take_damage"):
				attack_timer = attack_cooldown
				AudioManager.play_sfx("zombie_attack", 0.1, -4.0)
				combat.call("take_damage", attack_damage)
				_play_attack_anim()

	velocity.x = move.x + knockback.x
	velocity.z = move.z + knockback.z
	knockback = knockback.move_toward(Vector3.ZERO, 20.0 * delta)
	move_and_slide()
	_update_animation(delta, moving)


func _play_attack_anim() -> void:
	if anim == null or a_attack == "":
		return
	anim.speed_scale = 1.0
	anim.play(a_attack, 0.1)
	action_left = minf(AnimHelper.length(anim, a_attack), attack_cooldown * 0.9)


func _update_animation(delta: float, moving: bool) -> void:
	if anim == null:
		return
	if action_left > 0.0:
		action_left -= delta
		return
	var target := a_walk if moving else a_idle
	if target == "":
		target = a_walk if a_walk != "" else a_idle
	AnimHelper.play(anim, target, 0.15, 1.0)


func take_damage(amount: float, from_pos: Vector3 = Vector3.ZERO) -> void:
	if dead:
		return
	health -= amount

	var dir := global_position - from_pos
	dir.y = 0.0
	if dir.length() > 0.01:
		knockback = dir.normalized() * 5.0

	_flash()
	var hit_p := global_position + Vector3(0, 1.1, 0)
	VfxHelper.spawn_sheet_fx(get_parent(), hit_p, "blood_impact_6x5.png", 6, 5, Color.WHITE, 1.55, 0.34)
	VfxHelper.spawn_slash_fx(get_parent(), hit_p, Vector3.UP * 0.1, Color("FF8C8C"), 1.25, "scratch_01_a.png")
	VfxHelper.spawn_burst(get_parent(), hit_p, Color("8B1E1E"), 8, 3.8, "smoke_04_a.png", false)
	if hp_label_3d != null:
		hp_label_3d.visible = health > 0.0
		hp_label_3d.text = "HP: %d/%d" % [maxi(int(ceilf(health)), 0), int(max_health)]
	if health <= 0.0:
		_die()


func _flash() -> void:
	if holder == null:
		return
	var meshes := holder.find_children("*", "MeshInstance3D", true, false)
	for m in meshes:
		(m as MeshInstance3D).material_overlay = flash_mat
	await get_tree().create_timer(0.1).timeout
	for m in meshes:
		if is_instance_valid(m):
			(m as MeshInstance3D).material_overlay = null


func _die() -> void:
	_stop_being_a_target()
	died.emit()
	if anim != null and a_death != "":
		var a := anim.get_animation(a_death)
		a.loop_mode = Animation.LOOP_NONE
		anim.speed_scale = 1.0
		anim.play(a_death, 0.1)
		await get_tree().create_timer(a.length + 2.0).timeout
		queue_free()
	else:
		var tw := create_tween()
		tw.tween_property(self, "scale", Vector3(1.0, 0.05, 1.0), 0.4)
		tw.tween_callback(queue_free)


func despawn() -> void:
	if dead:
		return
	_stop_being_a_target()
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.5)
	tw.tween_callback(queue_free)


func _stop_being_a_target() -> void:
	dead = true
	remove_from_group("zombies")
	collision_layer = 0
	collision_mask = 0

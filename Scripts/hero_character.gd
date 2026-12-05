extends CharacterBody3D
## Third-person hero: move, look (mouse/touchpad/arrow keys), jump, sprint,
## visual Crouch [C], visual Prone [Z], dodge [Q], 5m daylight aura, and hand tool visuals.

const GameState = preload("game_state.gd")
const AnimHelper = preload("anim_helper.gd")
const ToolVisuals = preload("tool_visuals.gd")
const CharacterOutfitBuilder = preload("character_outfit_builder.gd")

enum Stance { STAND, CROUCH, PRONE }

@export_group("Movement")
@export var walk_speed := 4.4
@export var sprint_speed := 7.4
@export var crouch_speed := 2.3
@export var prone_speed := 1.35
@export var jump_velocity := 5.2
@export var acceleration := 20.0
@export var air_control := 0.35
@export var turn_speed := 9.4 ## radians/sec
@export var model_faces_positive_z := true

@export_group("Character")
@export var use_selected_character := true
@export var walk_anim_speed := 1.3

@export_group("Stances")
@export var standing_height := 1.92
@export var crouch_height := 1.15
@export var prone_height := 0.62

@export_group("Dodge")
@export var dodge_strength := 11.0
@export var dodge_duration := 0.25
@export var dodge_cooldown := 0.8

@export_group("Camera")
@export var mouse_sensitivity := 0.004
@export var key_turn_speed := 2.4
@export var min_pitch_deg := -70.0
@export var max_pitch_deg := 50.0

@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var model: Node3D = $Model
@onready var collision: CollisionShape3D = $CollisionShape3D

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var sprinting := false
var stance: Stance = Stance.STAND
var crouching := false
var prone := false
var can_dodge := true
var dodge_time_left := 0.0
var dodge_dir := Vector3.ZERO
var last_move_dir := Vector3.ZERO
var input_locked := false
var _step_timer := 0.0
var _cave_drip_timer := 6.0
var _was_on_floor := true
var _prev_vy := 0.0
var _day_aura_light: OmniLight3D = null
var _breath_active := false
var _cave_amb_active := false

# Animation state
var anim: AnimationPlayer = null
var a_idle := ""
var a_idle_torch := ""
var a_walk := ""
var a_run := ""
var a_duck := ""
var a_crouch_walk := ""
var a_roll := ""
var a_jump := ""
var a_death := ""
var a_hurt := ""
var a_punch := ""
var a_punch_alt := ""
var a_slash := ""
var a_stab := ""
var a_run_slash := ""
var _torch_lit_active := false
var action_time_left := 0.0
var is_dead := false

# Held equipment visuals
var weapon_hand_mount: Node3D = null
var offhand_mount: Node3D = null
var axe_vis: Node3D = null
var hammer_vis: Node3D = null
var pickaxe_vis: Node3D = null
var magic_stick_vis: Node3D = null
var fire_sword_vis: Node3D = null
var lantern_vis: Node3D = null
var torch_vis: Node3D = null
var torch_light: OmniLight3D = null
var torch_flame: MeshInstance3D = null
var torch_particles: CPUParticles3D = null
var _flicker_time := 0.0
var _house_ref: Node = null
var _house_checked := false
var _outposts_cache: Array[Node] = []
var _outposts_checked := false
var _zone_check_timer := 0.0
var _cached_inside_house := false
var _cached_house_tier := 0


func _ready() -> void:
	_ensure_input_actions()
	collision_mask = 3
	floor_snap_length = 0.25
	floor_stop_on_slope = true
	collision.shape = collision.shape.duplicate()
	if spring_arm != null:
		spring_arm.add_excluded_object(get_rid())
		spring_arm.collision_mask = 1
		spring_arm.margin = 0.25
	call_deferred("_cache_refs")
	call_deferred("_capture_mouse")
	if use_selected_character:
		_apply_selected_model()
	_setup_animation()
	_setup_hand_tools()
	_setup_day_aura()


func _cache_refs() -> void:
	_house_ref = get_tree().get_first_node_in_group("house_builder")


func _setup_day_aura() -> void:
	_day_aura_light = OmniLight3D.new()
	_day_aura_light.name = "CharDimLight"
	_day_aura_light.light_color = Color("B8CCE8")
	_day_aura_light.light_energy = 0.0
	_day_aura_light.omni_range = 7.5
	_day_aura_light.omni_attenuation = 1.6
	_day_aura_light.shadow_enabled = false
	_day_aura_light.position = Vector3(0.0, 2.0, 0.0)
	add_child(_day_aura_light)


func set_dim_light(fog_factor: float) -> void:
	if _day_aura_light != null:
		# Dim soft light near the character when fog/night arrives; 0 during clear bright day
		_day_aura_light.light_energy = 0.62 * fog_factor


func _capture_mouse() -> void:
	if not input_locked and not is_dead:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func set_input_locked(locked: bool) -> void:
	input_locked = locked
	if locked:
		if _breath_active:
			_breath_active = false
			AudioManager.set_sprinting_breath(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not is_dead:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _apply_selected_model() -> void:
	for c in model.get_children():
		model.remove_child(c)
		c.queue_free()
	var inst := CharacterOutfitBuilder.instantiate_hero(GameState.character)
	if inst == null:
		var path := GameState.model_path_for(GameState.character, false)
		if ResourceLoader.exists(path):
			var scene := load(path) as PackedScene
			if scene != null:
				inst = scene.instantiate() as Node3D
	if inst != null:
		model.add_child(inst)
		AnimHelper.hide_weapon_meshes(inst)


func _setup_animation() -> void:
	anim = AnimHelper.find_player(model)
	if anim == null:
		return
	AnimHelper.attach_ual1_library(anim)
	a_idle = AnimHelper.find_anim(anim, ["ual/Idle", "idle_neutral", "idle"])
	a_idle_torch = AnimHelper.find_anim(anim, ["ual/Idle_Torch"])
	a_walk = AnimHelper.find_anim(anim, ["ual/Walk", "walk"])
	a_run = AnimHelper.find_anim(anim, ["ual/Sprint", "ual/Jog_Fwd", "run"])
	a_duck = AnimHelper.find_anim(anim, ["ual/Crouch_Idle", "duck"])
	a_crouch_walk = AnimHelper.find_anim(anim, ["ual/Crouch_Fwd"])
	a_roll = AnimHelper.find_anim(anim, ["ual/Roll", "roll", "duck"])
	a_jump = AnimHelper.find_anim(anim, ["ual/Jump", "jump"])
	a_death = AnimHelper.find_anim(anim, ["ual/Death01", "death"])
	a_hurt = AnimHelper.find_anim(anim, ["ual/Hit_Chest", "hurt"])
	a_punch = AnimHelper.find_anim(anim, ["ual/Punch_Jab", "punch", "attack"])
	a_punch_alt = AnimHelper.find_anim(anim, ["ual/Punch_Cross"])
	a_slash = AnimHelper.find_anim(anim, ["ual/Sword_Attack", "slash", "attack"])
	a_stab = AnimHelper.find_anim(anim, ["ual/Sword_Attack", "stab", "attack"])
	a_run_slash = AnimHelper.find_anim(anim, ["ual/Sword_Attack", "run_slash", "slash", "attack"])
	if a_run == "":
		a_run = a_walk
	if a_walk == "":
		a_walk = a_run
	AnimHelper.set_loop(anim, [a_idle, a_idle_torch, a_walk, a_run, a_duck, a_crouch_walk, a_jump])
	AnimHelper.play(anim, a_idle)


func _setup_hand_tools() -> void:
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		var sk := skeletons[0] as Skeleton3D
		if sk.find_bone("hand_r") != -1:
			var ba_hr := BoneAttachment3D.new()
			ba_hr.bone_name = "hand_r"
			sk.add_child(ba_hr)
			weapon_hand_mount = Node3D.new()
			weapon_hand_mount.position = Vector3(0.0, 0.04, 0.04)
			weapon_hand_mount.rotation_degrees = Vector3(-16.0, 0.0, 180.0)
			ba_hr.add_child(weapon_hand_mount)
		elif sk.find_bone("RightHand") != -1:
			var ba_r := BoneAttachment3D.new()
			ba_r.bone_name = "RightHand"
			sk.add_child(ba_r)
			weapon_hand_mount = Node3D.new()
			weapon_hand_mount.position = Vector3(0.0, -0.04, 0.04)
			weapon_hand_mount.rotation_degrees = Vector3(12.0, 0.0, 0.0)
			ba_r.add_child(weapon_hand_mount)
		elif sk.find_bone("Middle1.L") != -1:
			var ba_l := BoneAttachment3D.new()
			ba_l.bone_name = "Middle1.L"
			sk.add_child(ba_l)
			weapon_hand_mount = Node3D.new()
			weapon_hand_mount.position = Vector3(0.012, 0.10, -0.045)
			weapon_hand_mount.rotation_degrees = Vector3(0.0, 90.0, 76.0)
			ba_l.add_child(weapon_hand_mount)

		if sk.find_bone("hand_l") != -1:
			var ba_hl := BoneAttachment3D.new()
			ba_hl.bone_name = "hand_l"
			sk.add_child(ba_hl)
			offhand_mount = Node3D.new()
			offhand_mount.position = Vector3(0.0, 0.04, 0.04)
			offhand_mount.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
			ba_hl.add_child(offhand_mount)
		elif sk.find_bone("LeftHand") != -1:
			var ba_off := BoneAttachment3D.new()
			ba_off.bone_name = "LeftHand"
			sk.add_child(ba_off)
			offhand_mount = Node3D.new()
			offhand_mount.position = Vector3(0.0, -0.04, 0.04)
			offhand_mount.rotation_degrees = Vector3(12.0, 0.0, 0.0)
			ba_off.add_child(offhand_mount)
		elif sk.find_bone("Middle1.R") != -1:
			var ba_r := BoneAttachment3D.new()
			ba_r.bone_name = "Middle1.R"
			sk.add_child(ba_r)
			offhand_mount = Node3D.new()
			offhand_mount.position = Vector3(-0.012, 0.10, -0.045)
			offhand_mount.rotation_degrees = Vector3(0.0, -90.0, -76.0)
			ba_r.add_child(offhand_mount)

	if weapon_hand_mount == null:
		weapon_hand_mount = Node3D.new()
		weapon_hand_mount.position = Vector3(-0.45, 1.05, 0.3)
		model.add_child(weapon_hand_mount)
	if offhand_mount == null:
		offhand_mount = Node3D.new()
		offhand_mount.position = Vector3(0.45, 1.05, 0.3)
		model.add_child(offhand_mount)

	axe_vis = ToolVisuals.create_axe_mesh()
	axe_vis.visible = false
	weapon_hand_mount.add_child(axe_vis)

	hammer_vis = ToolVisuals.create_hammer_mesh()
	hammer_vis.visible = false
	weapon_hand_mount.add_child(hammer_vis)

	pickaxe_vis = ToolVisuals.create_pickaxe_mesh()
	pickaxe_vis.visible = false
	weapon_hand_mount.add_child(pickaxe_vis)

	magic_stick_vis = ToolVisuals.create_magic_stick_mesh()
	magic_stick_vis.visible = false
	weapon_hand_mount.add_child(magic_stick_vis)

	fire_sword_vis = ToolVisuals.create_fire_sword_mesh()
	fire_sword_vis.visible = false
	weapon_hand_mount.add_child(fire_sword_vis)

	lantern_vis = ToolVisuals.create_magic_lantern_mesh()
	lantern_vis.visible = false
	offhand_mount.add_child(lantern_vis)

	var td := ToolVisuals.create_torch_mesh()
	torch_vis = td["root"] as Node3D
	torch_light = td["light"] as OmniLight3D
	torch_flame = td["flame"] as MeshInstance3D
	torch_particles = td["particles"] as CPUParticles3D
	torch_vis.visible = false
	torch_light.visible = false
	offhand_mount.add_child(torch_vis)


func update_tool_visuals(equipped_slot: int, has_axe: bool, has_hammer: bool, has_pickaxe: bool, has_torch: bool, torch_lit: bool, has_stick: bool = false, has_fire_sword: bool = false, has_lantern: bool = false) -> void:
	if axe_vis != null:
		axe_vis.visible = has_axe and equipped_slot == 1
	if hammer_vis != null:
		hammer_vis.visible = has_hammer and equipped_slot == 2
	if pickaxe_vis != null:
		pickaxe_vis.visible = has_pickaxe and equipped_slot == 3
	if magic_stick_vis != null:
		magic_stick_vis.visible = has_stick and equipped_slot == 4
	if fire_sword_vis != null:
		fire_sword_vis.visible = has_fire_sword and equipped_slot == 5
	if lantern_vis != null:
		lantern_vis.visible = has_lantern
	var show_torch := has_torch and torch_lit and not has_lantern
	_torch_lit_active = show_torch or has_lantern
	if torch_vis != null:
		torch_vis.visible = show_torch
	if torch_light != null:
		torch_light.visible = show_torch
	if torch_flame != null:
		torch_flame.visible = show_torch
	if torch_particles != null:
		torch_particles.emitting = show_torch


func _input(event: InputEvent) -> void:
	if is_dead or input_locked:
		return
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			camera_pivot.rotate_y(-event.relative.x * mouse_sensitivity)
			spring_arm.rotation.x = clampf(
				spring_arm.rotation.x - event.relative.y * mouse_sensitivity,
				deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	elif event is InputEventPanGesture:
		var pan := event as InputEventPanGesture
		camera_pivot.rotate_y(-pan.delta.x * 0.03)
		spring_arm.rotation.x = clampf(
			spring_arm.rotation.x - pan.delta.y * 0.02,
			deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if not is_dead and not input_locked:
		var yaw_in := 0.0
		if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_J):
			yaw_in += 1.0
		if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_L):
			yaw_in -= 1.0
		if yaw_in != 0.0:
			camera_pivot.rotate_y(yaw_in * key_turn_speed * delta)
		var pitch_in := 0.0
		if Input.is_key_pressed(KEY_UP):
			pitch_in += 1.0
		if Input.is_key_pressed(KEY_DOWN):
			pitch_in -= 1.0
		if pitch_in != 0.0:
			spring_arm.rotation.x = clampf(
				spring_arm.rotation.x + pitch_in * (key_turn_speed * 0.65) * delta,
				deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))

	if torch_light != null and torch_light.visible:
		_flicker_time += delta * 11.0
		var f := 0.88 + 0.14 * sin(_flicker_time) + 0.08 * sin(_flicker_time * 2.7)
		torch_light.light_energy = 3.2 * f
		if torch_flame != null:
			torch_flame.scale = Vector3.ONE * clampf(f, 0.85, 1.18)


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if input_locked:
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		_update_animation(delta)
		return

	if not is_on_floor():
		velocity.y -= gravity * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		if stance != Stance.STAND:
			_set_stance(Stance.STAND)
		else:
			velocity.y = jump_velocity
			AudioManager.play_sfx("jump", 0.08, -6.0)
	if Input.is_action_just_released("jump") and velocity.y > 0.0:
		velocity.y *= 0.5

	if Input.is_action_just_pressed("crouch") and is_on_floor():
		_set_stance(Stance.STAND if stance == Stance.CROUCH else Stance.CROUCH)
	if Input.is_action_just_pressed("prone") and is_on_floor():
		_set_stance(Stance.STAND if stance == Stance.PRONE else Stance.PRONE)

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := camera_pivot.global_basis * Vector3(input_dir.x, 0.0, input_dir.y)
	dir.y = 0.0
	dir = dir.normalized()
	if dir != Vector3.ZERO:
		last_move_dir = dir

	# Sprinting stands you up from crouch/prone automatically
	if Input.is_action_pressed("sprint") and dir != Vector3.ZERO:
		if stance != Stance.STAND:
			_set_stance(Stance.STAND)
		sprinting = true
	else:
		sprinting = false

	var speed := walk_speed
	if stance == Stance.PRONE:
		speed = prone_speed
	elif stance == Stance.CROUCH:
		speed = crouch_speed
	elif sprinting:
		speed = sprint_speed

	if Input.is_action_just_pressed("dodge") and can_dodge and is_on_floor() and stance == Stance.STAND:
		_start_dodge(dir)

	if dodge_time_left > 0.0:
		dodge_time_left -= delta
		velocity.x = dodge_dir.x * dodge_strength
		velocity.z = dodge_dir.z * dodge_strength
	else:
		var control := 1.0 if is_on_floor() else air_control
		var target := dir * speed
		velocity.x = move_toward(velocity.x, target.x, acceleration * control * delta)
		velocity.z = move_toward(velocity.z, target.z, acceleration * control * delta)

	var face_dir := dodge_dir if dodge_time_left > 0.0 else dir
	if face_dir != Vector3.ZERO and action_time_left <= 0.0:
		var target_yaw := atan2(face_dir.x, face_dir.z)
		if not model_faces_positive_z:
			target_yaw += PI
		model.rotation.y = lerp_angle(model.rotation.y, target_yaw, turn_speed * delta)

	# Smoothly animate visual posture & camera height for Stand / Crouch / Prone
	_update_stance_visuals(delta)

	_prev_vy = velocity.y
	move_and_slide()
	_update_movement_audio(delta)
	_update_animation(delta)


func _update_stance_visuals(delta: float) -> void:
	var target_cam_y := 1.6
	var target_model_y := 0.0
	var target_pitch_deg := 0.0
	if stance == Stance.CROUCH:
		target_cam_y = 1.05
		if a_crouch_walk == "":
			target_model_y = -0.36
			target_pitch_deg = 16.0 if model_faces_positive_z else -16.0
	elif stance == Stance.PRONE:
		target_cam_y = 0.65
		target_model_y = 0.28
		target_pitch_deg = 78.0 if model_faces_positive_z else -78.0

	camera_pivot.position.y = lerpf(camera_pivot.position.y, target_cam_y, 10.0 * delta)
	model.position.y = lerpf(model.position.y, target_model_y, 12.0 * delta)
	model.rotation_degrees.x = lerpf(model.rotation_degrees.x, target_pitch_deg, 12.0 * delta)


func _update_movement_audio(delta: float) -> void:
	var grounded := is_on_floor()
	if grounded and not _was_on_floor and _prev_vy < -2.5:
		AudioManager.play_sfx("land", 0.08, -5.0)
	_was_on_floor = grounded

	if not _house_checked:
		_house_checked = true
		_house_ref = get_tree().get_first_node_in_group("house_builder")
	if not _outposts_checked and GameState.current_level == 2:
		_outposts_checked = true
		for op in get_tree().get_nodes_in_group("dungeon_outposts"):
			_outposts_cache.append(op)
	_zone_check_timer -= delta
	if _zone_check_timer <= 0.0:
		_zone_check_timer = 0.15
		_cached_inside_house = _house_ref != null and bool(_house_ref.call("is_player_inside", global_position))
		_cached_house_tier = int(_house_ref.get("house_tier")) if _house_ref != null else 0
		if not _cached_inside_house and GameState.current_level == 2:
			for op in _outposts_cache:
				if is_instance_valid(op) and bool(op.call("is_built")) and bool(op.call("is_player_inside", global_position)):
					_cached_inside_house = true
					_cached_house_tier = int(op.get("outpost_index"))
					break
	var inside_house := _cached_inside_house
	var house_tier := _cached_house_tier
	var max_coord := maxf(absf(global_position.x), absf(global_position.z))
	var edge_zone_thresh := 952.0 if GameState.current_level == 2 else 232.0
	var cp_l2 := GameState.l2_castle_pos
	var on_castle_stone := GameState.current_level == 2 and ((absf(global_position.x - cp_l2.x) < 10.2 and global_position.z > cp_l2.z - 14.2 and global_position.z < cp_l2.z + 24.2) or global_position.y >= 1.2)
	var in_stone_zone := (inside_house and house_tier >= 3) or on_castle_stone or max_coord >= (edge_zone_thresh - 7.0)
	if in_stone_zone != _cave_amb_active:
		_cave_amb_active = in_stone_zone
		AudioManager.set_cave_ambience(_cave_amb_active)
	if _cave_amb_active:
		_cave_drip_timer -= delta
		if _cave_drip_timer <= 0.0:
			_cave_drip_timer = randf_range(6.0, 12.0)
			AudioManager.play_sfx("cave_drip", 0.12, -18.0)

	var h_speed := Vector2(velocity.x, velocity.z).length()
	var heavy_breath := (not is_dead and not input_locked) and ((sprinting and h_speed > 1.0 and grounded and dodge_time_left <= 0.0) or dodge_time_left > 0.0)
	if heavy_breath != _breath_active:
		_breath_active = heavy_breath
		AudioManager.set_sprinting_breath(_breath_active)

	if grounded and h_speed > 0.4 and dodge_time_left <= 0.0:
		_step_timer -= delta
		if _step_timer <= 0.0:
			var interval := 0.27 if sprinting else (0.72 if stance == Stance.PRONE else (0.56 if stance == Stance.CROUCH else 0.42))
			_step_timer = interval
			var step_sfx := "footstep_grass"
			var step_vol := -14.0
			if inside_house:
				step_sfx = "footstep_stone" if house_tier >= 3 else "footstep_wood"
				step_vol = -12.0
			elif on_castle_stone or max_coord >= edge_zone_thresh:
				step_sfx = "footstep_stone"
				step_vol = -14.0
			elif GameState.current_level != 2 and Vector2(global_position.x - GameState.house_pos.x, global_position.z - GameState.house_pos.z).length() < 6.5:
				step_sfx = "footstep_dirt"
				step_vol = -13.0
			AudioManager.play_sfx(step_sfx, 0.12, step_vol)
	else:
		_step_timer = minf(_step_timer, 0.08)


func _update_animation(delta: float) -> void:
	if anim == null or is_dead:
		return
	if action_time_left > 0.0:
		action_time_left -= delta
		return

	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	var target := a_idle_torch if (_torch_lit_active and a_idle_torch != "") else a_idle
	var playback_speed := 1.0

	if not is_on_floor():
		if a_jump == "":
			return
		target = a_jump
	elif stance == Stance.PRONE:
		if horizontal_speed > 0.2:
			target = a_walk
			playback_speed = 0.55
		else:
			target = a_idle
			playback_speed = 0.4
	elif stance == Stance.CROUCH:
		if horizontal_speed > 0.2:
			if a_crouch_walk != "":
				target = a_crouch_walk
			else:
				target = a_walk
				playback_speed = 0.65
		else:
			target = a_duck if a_duck != "" else a_idle
	elif horizontal_speed > 0.3:
		if sprinting:
			target = a_run
		else:
			target = a_walk
			playback_speed = walk_anim_speed

	AnimHelper.play(anim, target, 0.15, playback_speed)


func _play_action(anim_name: String, speed: float, lock_time: float) -> void:
	if anim == null or anim_name == "":
		return
	anim.stop()
	anim.speed_scale = speed
	anim.play(anim_name, 0.05)
	action_time_left = lock_time


func play_attack(equipped_slot: int = 0) -> void:
	if anim == null:
		return
	var chosen := ""
	if equipped_slot >= 1 and equipped_slot <= 5:
		var moving := Vector2(velocity.x, velocity.z).length() > 1.0
		if moving and a_run_slash != "":
			chosen = a_run_slash
		else:
			var opts: Array[String] = []
			if a_slash != "": opts.append(a_slash)
			if a_stab != "": opts.append(a_stab)
			if not opts.is_empty():
				chosen = opts.pick_random()
	if chosen == "":
		if a_punch != "" and a_punch_alt != "":
			chosen = a_punch if randf() < 0.5 else a_punch_alt
		else:
			chosen = a_punch if a_punch != "" else a_slash
	if chosen == "":
		return
	var length := AnimHelper.length(anim, chosen)
	var play_speed := clampf(length / 0.50, 1.5, 2.8)
	_play_action(chosen, play_speed, minf(length / play_speed, 0.48))


func play_hurt() -> void:
	if anim == null or is_dead or a_hurt == "":
		return
	var length := AnimHelper.length(anim, a_hurt)
	_play_action(a_hurt, 1.5, minf(length / 1.5, 0.34))


func play_death() -> void:
	is_dead = true
	if _breath_active:
		_breath_active = false
		AudioManager.set_sprinting_breath(false)
	if anim == null or a_death == "":
		return
	anim.get_animation(a_death).loop_mode = Animation.LOOP_NONE
	anim.speed_scale = 1.0
	anim.play(a_death, 0.1)


func revive() -> void:
	is_dead = false
	input_locked = false
	action_time_left = 0.0
	_set_stance(Stance.STAND)
	set_physics_process(true)
	set_process_unhandled_input(true)
	AnimHelper.play(anim, a_idle, 0.1, 1.0)
	call_deferred("_capture_mouse")


func _start_dodge(input_dir: Vector3) -> void:
	if input_dir != Vector3.ZERO:
		dodge_dir = input_dir
	else:
		var yaw := model.rotation.y
		if not model_faces_positive_z:
			yaw += PI
		dodge_dir = Vector3(sin(yaw), 0.0, cos(yaw))

	dodge_time_left = dodge_duration
	can_dodge = false
	AudioManager.play_sfx("dodge", 0.08, -4.0)

	if a_roll != "":
		var roll_len := AnimHelper.length(anim, a_roll)
		var roll_speed := clampf(roll_len / dodge_duration, 1.0, 3.0)
		_play_action(a_roll, roll_speed, dodge_duration)

	await get_tree().create_timer(dodge_cooldown).timeout
	can_dodge = true


func _set_stance(new_stance: Stance) -> void:
	stance = new_stance
	crouching = stance == Stance.CROUCH
	prone = stance == Stance.PRONE
	var capsule := collision.shape as CapsuleShape3D
	if capsule:
		var h := standing_height
		if stance == Stance.CROUCH:
			h = crouch_height
		elif stance == Stance.PRONE:
			h = prone_height
		capsule.height = h
		collision.position.y = h * 0.5


func get_stance_name() -> String:
	if stance == Stance.CROUCH:
		return "CROUCHING"
	if stance == Stance.PRONE:
		return "PRONE"
	return ""


func is_sprinting() -> bool:
	return sprinting

func is_dodging() -> bool:
	return dodge_time_left > 0.0

func is_crouching() -> bool:
	return crouching

func is_prone() -> bool:
	return prone


func _ensure_input_actions() -> void:
	var defaults := {
		"move_forward": KEY_W,
		"move_back": KEY_S,
		"move_left": KEY_A,
		"move_right": KEY_D,
		"jump": KEY_SPACE,
		"sprint": KEY_SHIFT,
		"crouch": KEY_C,
		"prone": KEY_Z,
		"dodge": KEY_Q,
	}
	for action: String in defaults:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var ev := InputEventKey.new()
		ev.physical_keycode = defaults[action]
		InputMap.action_add_event(action, ev)

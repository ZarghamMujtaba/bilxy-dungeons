extends Node3D
## Companion Cat guide for Dungeon 2 (assets/cat/3d_modelling_my_cat_fripouille.glb).
## Upright 7-bone skinned Cat that sits when Hero stops, walks when Hero walks,
## and runs/gallops fast ahead of Hero when Hero sprints.

const GameState = preload("game_state.gd")
const CAT_GLB := "res://assets/cat/3d_modelling_my_cat_fripouille.glb"

enum CatAnim { SIT, WALK, RUN }

var _sk: Skeleton3D = null
var _label: Label3D = null
var _cat_state: CatAnim = CatAnim.SIT
var _anim_t := 0.0
var _sit_blend := 1.0
var _meow_cd := 4.0
var _zig_t := 0.0
var _move_dir := Vector2.ZERO
var _avoid_bias := 1.0
var _avoid_timer := 0.0
var _world_ref: Node = null

# 7 clean upright bones:
# 0: Torso, 1: Head, 2: FrontR, 3: FrontL, 4: Tail, 5: BackR, 6: BackL
var _b_torso := 0
var _b_head := 1
var _b_fr := 2
var _b_fl := 3
var _b_tail := 4
var _b_br := 5
var _b_bl := 6


func _ready() -> void:
	add_to_group("guide_cat")
	_build_clean_rigged_cat()


func _map_raw_bone_to_cat7(raw_bi: int) -> int:
	if raw_bi >= 2 and raw_bi <= 6:
		return 1 # Head/Neck
	if raw_bi >= 7 and raw_bi <= 11:
		return 2 # FrontR
	if raw_bi >= 12 and raw_bi <= 16:
		return 3 # FrontL
	if raw_bi >= 17 and raw_bi <= 23:
		return 4 # Tail
	if raw_bi >= 24 and raw_bi <= 28:
		return 5 # BackR
	if raw_bi >= 29 and raw_bi <= 33:
		return 6 # BackL
	return 0 # Torso


func _build_clean_rigged_cat() -> void:
	var built := false
	if ResourceLoader.exists(CAT_GLB):
		var ps := load(CAT_GLB) as PackedScene
		if ps != null:
			var src := ps.instantiate()
			var obj9 := src.find_child("Object_9", true, false) as MeshInstance3D
			if obj9 != null and obj9.mesh != null:
				built = _create_upright_skinned_mesh(obj9)
			src.free()

	if not built:
		var fb := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.38, 0.50, 0.88)
		fb.mesh = bm
		fb.position.y = 0.34
		add_child(fb)

	var aura := OmniLight3D.new()
	aura.light_color = Color("FFD166")
	aura.light_energy = 1.15
	aura.omni_range = 5.5
	aura.position.y = 0.85
	add_child(aura)

	_label = Label3D.new()
	_label.text = "Guide Cat ([E] Talk)"
	_label.font_size = 36
	_label.modulate = Color("FFE066")
	_label.outline_modulate = Color.BLACK
	_label.outline_size = 5
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 1.32
	add_child(_label)


func _create_upright_skinned_mesh(obj9: MeshInstance3D) -> bool:
	var arr := obj9.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	if verts.is_empty() or indices.is_empty() or bones.is_empty():
		return false

	# Verified upright Cat transform: Raw Up = (0,-1,0), Raw Forward = (-741,0,-356).normalized()
	var fwd_raw := Vector3(-741.0, 0.0, -356.0).normalized()
	var up_raw := Vector3(0.0, -1.0, 0.0)
	var right_raw := up_raw.cross(fwd_raw).normalized()
	var b_raw_to_cat := Basis(right_raw, up_raw, fwd_raw).inverse()
	var sc := 0.00175

	var min_v := Vector3(1e9, 1e9, 1e9)
	var max_v := Vector3(-1e9, -1e9, -1e9)
	for v in verts:
		var cv := (b_raw_to_cat * v) * sc
		min_v = min_v.min(cv)
		max_v = max_v.max(cv)
	var off := Vector3(-(min_v.x + max_v.x) * 0.5, -min_v.y, -(min_v.z + max_v.z) * 0.5)

	var new_verts := PackedVector3Array()
	var new_norms := PackedVector3Array()
	var new_bones := PackedInt32Array()
	var new_weights := PackedFloat32Array()
	new_verts.resize(verts.size())
	new_norms.resize(norms.size())
	new_bones.resize(verts.size() * 4)
	new_weights.resize(verts.size() * 4)

	for vi in verts.size():
		new_verts[vi] = (b_raw_to_cat * verts[vi]) * sc + off
		if norms.size() > vi:
			new_norms[vi] = (b_raw_to_cat * norms[vi]).normalized()
		var part_w := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
		for k in 4:
			var w := weights[vi * 4 + k]
			if w > 0.0:
				var p7 := _map_raw_bone_to_cat7(bones[vi * 4 + k])
				part_w[p7] += w
		# Keep dominant part + up to 4 cleanly normalized weights
		var best_bi := 0
		var best_w := -1.0
		for p in 7:
			if part_w[p] > best_w:
				best_w = part_w[p]
				best_bi = p
		new_bones[vi * 4 + 0] = best_bi
		new_weights[vi * 4 + 0] = 1.0
		for k in range(1, 4):
			new_bones[vi * 4 + k] = 0
			new_weights[vi * 4 + k] = 0.0

	var new_arr := []
	new_arr.resize(Mesh.ARRAY_MAX)
	new_arr[Mesh.ARRAY_VERTEX] = new_verts
	if not new_norms.is_empty():
		new_arr[Mesh.ARRAY_NORMAL] = new_norms
	if not uvs.is_empty():
		new_arr[Mesh.ARRAY_TEX_UV] = uvs
	new_arr[Mesh.ARRAY_BONES] = new_bones
	new_arr[Mesh.ARRAY_WEIGHTS] = new_weights
	new_arr[Mesh.ARRAY_INDEX] = indices

	var cat_mesh := ArrayMesh.new()
	cat_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, new_arr)
	var src_mat := obj9.mesh.surface_get_material(0)
	if src_mat != null:
		cat_mesh.surface_set_material(0, src_mat)

	_sk = Skeleton3D.new()
	_sk.name = "CatSkeleton"
	add_child(_sk)

	var bone_specs := [
		["Torso", -1, Vector3(0.0, 0.34, 0.0)],
		["Head", 0, Vector3(0.0, 0.08, 0.25)],
		["FrontR", 0, Vector3(0.05, 0.0, 0.22)],
		["FrontL", 0, Vector3(-0.05, 0.0, 0.22)],
		["Tail", 0, Vector3(0.0, 0.01, -0.22)],
		["BackR", 0, Vector3(0.05, 0.0, -0.15)],
		["BackL", 0, Vector3(-0.05, 0.0, -0.15)],
	]
	for bspec in bone_specs:
		var bi := _sk.get_bone_count()
		_sk.add_bone(String(bspec[0]))
		var p_idx := int(bspec[1])
		if p_idx >= 0:
			_sk.set_bone_parent(bi, p_idx)
		_sk.set_bone_rest(bi, Transform3D(Basis.IDENTITY, bspec[2] as Vector3))
		_sk.reset_bone_pose(bi)

	var skin := Skin.new()
	for bi in _sk.get_bone_count():
		skin.add_bind(bi, _sk.get_bone_global_rest(bi).affine_inverse())

	var mi := MeshInstance3D.new()
	mi.mesh = cat_mesh
	mi.skin = skin
	_sk.add_child(mi)

	# Glowing cute Cat Eyes attached to Head bone
	var ba_head := BoneAttachment3D.new()
	ba_head.bone_name = "Head"
	_sk.add_child(ba_head)
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color("B8FF6E")
	eye_mat.emission_enabled = true
	eye_mat.emission = Color("94D82D")
	eye_mat.emission_energy_multiplier = 2.0
	var esph := SphereMesh.new()
	esph.radius = 0.018
	esph.height = 0.036
	esph.material = eye_mat
	for ex in [-0.035, 0.035]:
		var eye := MeshInstance3D.new()
		eye.mesh = esph
		eye.position = Vector3(ex, 0.05, 0.24)
		ba_head.add_child(eye)

	return true


func _get_goal_pos() -> Vector3:
	var dn := get_node_or_null("../DayNight")
	var cur_night := int(dn.get("current_night")) if dn != null else 7
	var day_num := int(dn.get("day_number")) if dn != null else 8

	var ops := get_tree().get_nodes_in_group("dungeon_outposts")
	ops.sort_custom(func(a: Node, b: Node) -> bool: return int(a.get("outpost_index")) < int(b.get("outpost_index")))
	for op in ops:
		var op3 := op as Node3D
		if op3 == null:
			continue
		var idx := int(op.get("outpost_index"))
		var built_once := bool(op.get("was_built_once"))
		var unlocked_past := built_once and ((day_num >= 8 + idx) if idx < 6 else (cur_night >= 14))
		if not unlocked_past:
			# On the way from Outpost 1 -> Outpost 2, stop briefly by Teacher's House first!
			if idx == 2 and not GameState.l2_teacher_met:
				return GameState.l2_teacher_pos + Vector3(-2.5, 0.0, 2.5)
			return op3.global_position + Vector3(-2.5, 0.0, 4.8)

	if not GameState.l2_teacher_met:
		return GameState.l2_teacher_pos + Vector3(-2.5, 0.0, 2.5)
	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	if player != null and Vector2(player.global_position.x - GameState.l2_castle_door_pos.x, player.global_position.z - GameState.l2_castle_door_pos.z).length() > 8.0:
		return GameState.l2_castle_door_pos
	if not GameState.l2_portal_built:
		return GameState.l2_portal_pos + Vector3(2.2, 0.0, 3.6)
	return GameState.l2_portal_pos


func _is_path_blocked(from_pos: Vector3, probe: Vector3, player_rid: RID, space: PhysicsDirectSpaceState3D) -> bool:
	if _world_ref == null:
		_world_ref = get_parent()
	if _world_ref != null and _world_ref.has_method("is_near_green_tree"):
		if bool(_world_ref.call("is_near_green_tree", probe, 1.35)):
			return true
	if space != null:
		var o := Vector3(from_pos.x, 0.85, from_pos.z)
		var t := Vector3(probe.x, 0.85, probe.z)
		var q := PhysicsRayQueryParameters3D.create(o, t, 3)
		if player_rid.is_valid():
			q.exclude = [player_rid]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			return true
	return false


func _steer_avoiding_trees(cat_2d: Vector2, goal_2d: Vector2, ply_to_goal: float, player: CharacterBody3D, delta: float) -> Vector2:
	var to_goal := (goal_2d - cat_2d).normalized()
	_zig_t += delta
	_avoid_timer = maxf(_avoid_timer - delta, 0.0)
	var dist_left := cat_2d.distance_to(goal_2d)

	# Alternating Zig-Zag winding waves & straight stretches through the forest!
	var desired := to_goal
	var phase := fmod(_zig_t, 9.5)
	if phase < 6.0 and ply_to_goal > 9.0 and dist_left > 9.0:
		var perp := Vector2(-to_goal.y, to_goal.x)
		var wave := sin(_zig_t * 1.35) * 0.78
		desired = (to_goal + perp * wave).normalized()

	var space := get_world_3d().direct_space_state
	var p_rid := player.get_rid() if player != null else RID()
	var angles := [0.0, 0.55 * _avoid_bias, -0.55 * _avoid_bias, 1.05 * _avoid_bias, -1.05 * _avoid_bias, 1.65 * _avoid_bias, -1.65 * _avoid_bias]
	var chosen := desired
	var found_clear := false
	for ang: float in angles:
		var cand := desired.rotated(ang).normalized()
		var p1 := Vector3(cat_2d.x + cand.x * 1.75, 0.0, cat_2d.y + cand.y * 1.75)
		var p2 := Vector3(cat_2d.x + cand.x * 3.10, 0.0, cat_2d.y + cand.y * 3.10)
		if not _is_path_blocked(global_position, p1, p_rid, space) and not _is_path_blocked(global_position, p2, p_rid, space):
			chosen = cand
			found_clear = true
			if absf(ang) > 0.2 and _avoid_timer <= 0.0:
				_avoid_bias = 1.0 if ang >= 0.0 else -1.0
				_avoid_timer = 0.65
			break
	if not found_clear:
		chosen = desired.rotated(1.9 * _avoid_bias).normalized()

	if _move_dir.length_squared() < 0.01:
		_move_dir = chosen
	else:
		_move_dir = _move_dir.lerp(chosen, minf(8.5 * delta, 1.0)).normalized()
	return _move_dir


func _process(delta: float) -> void:
	_meow_cd = maxf(_meow_cd - delta, 0.0)
	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	if player == null:
		return

	var goal := _get_goal_pos()
	var cat_2d := Vector2(global_position.x, global_position.z)
	var ply_2d := Vector2(player.global_position.x, player.global_position.z)
	var goal_2d := Vector2(goal.x, goal.z)

	var hero_vel := Vector2(player.velocity.x, player.velocity.z).length()
	var hero_sprinting := bool(player.get("sprinting")) or hero_vel > 5.4
	var dist_to_ply := cat_2d.distance_to(ply_2d)
	var dist_to_goal := cat_2d.distance_to(goal_2d)
	var ply_to_goal := ply_2d.distance_to(goal_2d)

	# Keep leading forward cleanly in Zig-Zag + Straight segments around all trees!
	if dist_to_goal < 3.2:
		_cat_state = CatAnim.SIT
		var look_p := ply_2d - cat_2d
		if look_p.length() > 0.2:
			rotation.y = lerp_angle(rotation.y, atan2(look_p.x, look_p.y), 6.0 * delta)
		if _label != null:
			_label.text = "Meow! Here!"
	elif dist_to_ply <= 26.0 and (hero_vel >= 0.25 or dist_to_goal > maxf(ply_to_goal - 11.0, 3.2)):
		var ahead_target := maxf(ply_to_goal - 11.0, 0.0)
		if dist_to_goal > ahead_target or dist_to_ply < 9.5 or hero_vel >= 0.25:
			var dir := _steer_avoiding_trees(cat_2d, goal_2d, ply_to_goal, player, delta)
			var move_spd := maxf(hero_vel * 1.18, 8.6) if hero_sprinting else maxf(hero_vel * 1.14, 5.2)
			_cat_state = CatAnim.RUN if (hero_sprinting or dist_to_ply < 6.0) else CatAnim.WALK
			var step := dir * move_spd * delta
			var nx := global_position.x + step.x
			var nz := global_position.z + step.y
			var space_chk := get_world_3d().direct_space_state
			if not _is_path_blocked(global_position, Vector3(nx, 0.0, nz), player.get_rid(), space_chk):
				global_position.x = nx
				global_position.z = nz
			else:
				var slide_dir := Vector2(-dir.y, dir.x) * _avoid_bias
				var sx := global_position.x + slide_dir.x * move_spd * delta
				var sz := global_position.z + slide_dir.y * move_spd * delta
				if not _is_path_blocked(global_position, Vector3(sx, 0.0, sz), player.get_rid(), space_chk):
					global_position.x = sx
					global_position.z = sz
			rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.y), 10.0 * delta)
			if _label != null:
				_label.text = "Follow Me! >>" if hero_sprinting else "Follow Me ->"
		else:
			_cat_state = CatAnim.SIT
			var look_p := ply_2d - cat_2d
			if look_p.length() > 0.2:
				rotation.y = lerp_angle(rotation.y, atan2(look_p.x, look_p.y), 6.0 * delta)
			if _label != null:
				_label.text = "Meow! Follow ->"
	elif hero_vel < 0.25 and dist_to_ply < 14.0:
		# Already ahead waiting for stopped Hero
		_cat_state = CatAnim.SIT
		var look_p := ply_2d - cat_2d
		if look_p.length() > 0.2:
			rotation.y = lerp_angle(rotation.y, atan2(look_p.x, look_p.y), 6.0 * delta)
		if _label != null:
			_label.text = "Guide Cat (Waiting)"
	else:
		# Hero fell far behind (>26m): Cat sits & calls politely
		_cat_state = CatAnim.SIT
		var dir_p := (ply_2d - cat_2d).normalized()
		rotation.y = lerp_angle(rotation.y, atan2(dir_p.x, dir_p.y), 5.0 * delta)
		if _label != null:
			_label.text = "Meow! Come Here!"
		if dist_to_ply < 36.0 and _meow_cd <= 0.0:
			_meow_cd = 10.0
			AudioManager.play_sfx("cat_meow", 0.14, -10.0)

	# Snap Y onto stairs/courtyard/ground cleanly using downward raycast
	var space := get_world_3d().direct_space_state
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(global_position.x, global_position.y + 4.5, global_position.z),
			Vector3(global_position.x, -4.0, global_position.z), 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			global_position.y = lerpf(global_position.y, float(hit["position"].y), clampf(12.0 * delta, 0.0, 1.0))

	_animate_skeleton(delta)


func _animate_skeleton(delta: float) -> void:
	if _sk == null:
		return
	var target_sit := 1.0 if _cat_state == CatAnim.SIT else 0.0
	_sit_blend = lerpf(_sit_blend, target_sit, 8.0 * delta)

	var spd := 3.2 if _cat_state == CatAnim.SIT else (16.0 if _cat_state == CatAnim.RUN else 9.5)
	_anim_t += delta * spd

	var torso_y := lerpf(0.34, 0.24, _sit_blend)
	var torso_pitch := lerpf(0.0, deg_to_rad(-22.0), _sit_blend)
	var head_pitch := lerpf(0.0, deg_to_rad(18.0), _sit_blend)
	var tail_pitch := lerpf(deg_to_rad(10.0), deg_to_rad(-20.0), _sit_blend)
	var tail_yaw := sin(_anim_t * 0.9) * (0.42 if _cat_state == CatAnim.SIT else 0.28)

	var fl_pitch := 0.0
	var fr_pitch := 0.0
	var bl_pitch := 0.0
	var br_pitch := 0.0
	var bob := 0.0

	if _cat_state == CatAnim.RUN:
		# Gallop bound: front legs reach together, back legs push opposite!
		var s := sin(_anim_t)
		var c := cos(_anim_t)
		fl_pitch = s * 0.72
		fr_pitch = sin(_anim_t + 0.35) * 0.72
		bl_pitch = -s * 0.78
		br_pitch = -sin(_anim_t + 0.35) * 0.78
		torso_pitch += c * 0.14
		bob = maxf(0.0, c) * 0.075
		head_pitch -= c * 0.10
	elif _cat_state == CatAnim.WALK:
		# Smooth alternating diagonal trot
		var s := sin(_anim_t)
		fl_pitch = s * 0.48
		br_pitch = s * 0.48
		fr_pitch = -s * 0.48
		bl_pitch = -s * 0.48
		bob = absf(sin(_anim_t)) * 0.03
	else:
		# Sitting: back thighs tucked forward cleanly on ground, front legs straight
		var sit_front := deg_to_rad(20.0) * _sit_blend
		var sit_back := deg_to_rad(58.0) * _sit_blend
		fl_pitch = sit_front
		fr_pitch = sit_front
		bl_pitch = sit_back
		br_pitch = sit_back
		head_pitch += sin(_anim_t * 0.7) * 0.06

	_sk.set_bone_pose_position(_b_torso, Vector3(0.0, torso_y - 0.34 + bob, 0.0))
	_sk.set_bone_pose_rotation(_b_torso, Quaternion.from_euler(Vector3(torso_pitch, 0.0, 0.0)))
	_sk.set_bone_pose_rotation(_b_head, Quaternion.from_euler(Vector3(head_pitch, sin(_anim_t * 0.5) * 0.12 if _cat_state == CatAnim.SIT else 0.0, 0.0)))
	_sk.set_bone_pose_rotation(_b_tail, Quaternion.from_euler(Vector3(tail_pitch, tail_yaw, 0.0)))
	_sk.set_bone_pose_rotation(_b_fr, Quaternion.from_euler(Vector3(fr_pitch, 0.0, 0.0)))
	_sk.set_bone_pose_rotation(_b_fl, Quaternion.from_euler(Vector3(fl_pitch, 0.0, 0.0)))
	_sk.set_bone_pose_rotation(_b_br, Quaternion.from_euler(Vector3(br_pitch, 0.0, 0.0)))
	_sk.set_bone_pose_rotation(_b_bl, Quaternion.from_euler(Vector3(bl_pitch, 0.0, 0.0)))

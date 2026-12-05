extends "world_builder.gd"
## Builds Dungeon 2 ("The Teacher's Hollow"):
## - Double-sized 960x960 lush Jungle with clean trail from Start Corner -> Teacher's House -> Massive Magic School Castle
## - Complete Teacher's Cottage House (HouseBuilder Tier 4) + Cauldron + Crafting Bench
## - Massive 64x64m Walk-In Magic School Castle Great Hall, Library, Alchemy Wing & Sanctum + 68x Citadel Backdrop
## - 5 Glowing Magic Crystals & Portal Shrine

const CASTLE_KIT_PATH := "res://assets/Castle Kit/source/StoneMansion_Kit_layout.fbx"
const PPS_DIR := "res://assets/PPs_Dungeon_LowPoly_AssetPack_Demo/PPs_Dungeon_LowPoly_AssetPack_Demo/fbx Files/"
const MV_DIR := "res://assets/Medieval Village MegaKit[Standard]/Medieval Village MegaKit[Standard]/glTF/"
const HouseBuilderScript := preload("house_builder.gd")
const DungeonOutpostScript := preload("dungeon_outpost.gd")
const CastleGateDoorScript := preload("castle_gate_door.gd")
const VfxHelper := preload("vfx_helper.gd")

var _trail_pts: Array[Vector2] = []
var _clear_pts_sq: Array[Vector3] = [] ## (x, z, r_sq)
var _trail_segs: Array[Dictionary] = []


func _ready() -> void:
	if GameState.current_level != 2:
		GameState.reset_level2_state(false)
	area_size = 1920.0
	green_tree_cell_size = 5.4
	dead_tree_count = 2000
	rock_count = 900
	pebble_count = 160
	wood_pickup_count = 140
	plant_count = 2400
	clear_radius = 12.0

	_trail_pts = [
		Vector2(GameState.l2_start_pos.x, GameState.l2_start_pos.z),
		Vector2(GameState.l2_teacher_pos.x, GameState.l2_teacher_pos.z),
		Vector2(0.0, 0.0),
		Vector2(GameState.l2_castle_door_pos.x, GameState.l2_castle_door_pos.z + 6.0),
	]
	_clear_pts_sq.clear()
	_clear_pts_sq.append(Vector3(GameState.l2_start_pos.x, GameState.l2_start_pos.z, 256.0))
	_clear_pts_sq.append(Vector3(GameState.l2_teacher_pos.x, GameState.l2_teacher_pos.z, 576.0))
	_clear_pts_sq.append(Vector3(GameState.l2_castle_door_pos.x, GameState.l2_castle_door_pos.z, 144.0))
	for op_pos: Vector3 in GameState.l2_outpost_positions:
		_clear_pts_sq.append(Vector3(op_pos.x, op_pos.z, 144.0))
		_clear_pts_sq.append(Vector3(op_pos.x + 36.0, op_pos.z - 36.0, 144.0))
	for cp_i: Vector3 in GameState.l2_crystal_positions:
		_clear_pts_sq.append(Vector3(cp_i.x, cp_i.z, 100.0))
	_trail_segs.clear()
	for i in range(_trail_pts.size() - 1):
		var a := _trail_pts[i]
		var b := _trail_pts[i + 1]
		var ab := b - a
		_trail_segs.append({"a": a, "ab": ab, "len_sq": maxf(ab.length_squared(), 0.01)})

	build_jungle_world()
	_build_teacher_outpost()
	_build_night_outposts()
	_build_magic_school_castle()
	_build_magic_crystals()


func _is_clear_zone(pos: Vector3, _sparse_house_zone: bool = true) -> bool:
	var px := pos.x
	var pz := pos.z
	var cpos := GameState.l2_castle_pos
	if absf(px - cpos.x) < 18.0 and pz > cpos.z - 21.0 and pz < cpos.z + 32.0:
		return true
	for cp3: Vector3 in _clear_pts_sq:
		var dx := px - cp3.x
		var dz := pz - cp3.y
		if (dx * dx + dz * dz) < cp3.z:
			return true
	return false


func _spawn_prop(parent: Node3D, path: String, pos: Vector3, rot_y_deg: float = 0.0, sc: Vector3 = Vector3.ONE, col_size: Vector3 = Vector3.ZERO, col_offset: Vector3 = Vector3.ZERO) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return null
	inst.position = pos
	inst.rotation_degrees.y = rot_y_deg
	inst.scale = sc
	parent.add_child(inst)
	if col_size != Vector3.ZERO:
		var sb := StaticBody3D.new()
		sb.position = pos + col_offset
		sb.rotation_degrees.y = rot_y_deg
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = col_size
		cs.shape = box
		sb.add_child(cs)
		parent.add_child(sb)
	return inst


func _tint_prop(inst: Node3D, col: Color, rough: float = 0.85, metal: float = 0.05) -> void:
	if inst == null:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = rough
	mat.metallic = metal
	for c in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi != null and mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				mi.set_surface_override_material(s, mat)


func _build_trail_markers() -> void:
	# Clean natural jungle trail (stepping stones + simple wooden trail lamps — NO loose castle wall chunks!)
	var trail := Node3D.new()
	trail.name = "JungleTrail"
	add_child(trail)

	var path_mat := StandardMaterial3D.new()
	path_mat.albedo_color = Color("5B5142")
	path_mat.roughness = 0.95

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color("5C3D24")
	post_mat.roughness = 0.90

	var lantern_mat := StandardMaterial3D.new()
	lantern_mat.albedo_color = Color("FFE082")
	lantern_mat.emission_enabled = true
	lantern_mat.emission = Color("FFAD42")
	lantern_mat.emission_energy_multiplier = 2.2

	var step_count := 88
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.6; cyl.bottom_radius = 3.0; cyl.height = 0.06
	cyl.radial_segments = 12; cyl.rings = 1
	cyl.material = path_mat
	var pm := CylinderMesh.new()
	pm.top_radius = 0.08; pm.bottom_radius = 0.11; pm.height = 2.5
	pm.radial_segments = 8; pm.rings = 1
	pm.material = post_mat
	var sm := SphereMesh.new()
	sm.radius = 0.18; sm.height = 0.36
	sm.radial_segments = 10; sm.rings = 6
	sm.material = lantern_mat
	for s in range(1, step_count):
		var frac := float(s) / float(step_count)
		var pos_2d := _trail_pts[0].lerp(_trail_pts[3], frac)
		var stone := MeshInstance3D.new()
		stone.mesh = cyl
		stone.visibility_range_end = 70.0
		stone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stone.position = Vector3(pos_2d.x, 0.02, pos_2d.y)
		trail.add_child(stone)

		# Simple wooden lantern post cleanly guiding along the path
		if s % 7 == 0 and pos_2d.distance_to(Vector2(GameState.l2_teacher_pos.x, GameState.l2_teacher_pos.z)) > 20.0:
			var side := Vector2(-1.0, -1.0).normalized() * (6.2 if (s % 14 == 0) else -6.2)
			var lp := Vector3(pos_2d.x + side.x, 0.0, pos_2d.y + side.y)
			var post := MeshInstance3D.new()
			post.mesh = pm
			post.visibility_range_end = 70.0
			post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			post.position = lp + Vector3(0.0, 1.25, 0.0)
			trail.add_child(post)

			var orb := MeshInstance3D.new()
			orb.mesh = sm
			orb.visibility_range_end = 70.0
			orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			orb.position = lp + Vector3(0.0, 2.6, 0.0)
			trail.add_child(orb)

			var l := OmniLight3D.new()
			l.light_color = Color("FFC069")
			l.light_energy = 1.2
			l.omni_range = 10.0
			l.position = orb.position
			trail.add_child(l)


func _build_teacher_outpost() -> void:
	var tp := GameState.l2_teacher_pos
	var root_n := Node3D.new()
	root_n.name = "TeacherOutpost"
	add_child(root_n)

	# Complete enclosed Medieval Teacher's House (Plaster & Brick Manor, Doorway open, Hearth, Well, Roof)
	var th := Node3D.new()
	th.name = "TeacherHouse"
	th.set_script(HouseBuilderScript)
	th.set("decorative_house", true)
	th.set("decorative_tier", 4)
	th.position = tp + Vector3(0.0, 0.0, -7.2)
	root_n.add_child(th)

	var h_lbl := Label3D.new()
	h_lbl.text = "TEACHER'S HOUSE"
	h_lbl.font_size = 40
	h_lbl.modulate = Color("8CE99A")
	h_lbl.outline_modulate = Color.BLACK
	h_lbl.outline_size = 6
	h_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	h_lbl.position = tp + Vector3(0.0, 5.2, -7.2)
	root_n.add_child(h_lbl)

	# Front yard courtyard pavers + Cauldron + Supply barrels
	for ox in [-3, -1, 1, 3]:
		for oz in [-2, 0, 2]:
			_spawn_prop(root_n, MV_DIR + "Floor_UnevenBrick.gltf", tp + Vector3(float(ox), 0.01, float(oz)))
	_spawn_prop(root_n, PPS_DIR + "Couldron.fbx", tp + Vector3(3.4, 0.0, -1.6), 0.0, Vector3.ONE * 1.15, Vector3(1.2, 0.8, 1.2), Vector3(0.0, 0.4, 0.0))
	_spawn_prop(root_n, PPS_DIR + "Barrel.fbx", tp + Vector3(-4.2, 0.0, -1.4), 0.0, Vector3.ONE, Vector3(0.9, 1.1, 0.9), Vector3(0.0, 0.55, 0.0))

	var camp_light := OmniLight3D.new()
	camp_light.light_color = Color("74EBD5")
	camp_light.light_energy = 2.4
	camp_light.omni_range = 18.0
	camp_light.position = tp + Vector3(0.0, 2.8, 0.0)
	root_n.add_child(camp_light)


func _build_night_outposts() -> void:
	var og := Node3D.new()
	og.name = "DungeonOutposts"
	add_child(og)
	for i in GameState.l2_outpost_positions.size():
		var idx := i + 1
		var op := Node3D.new()
		op.name = "DungeonOutpost_%d" % idx
		op.set_script(DungeonOutpostScript)
		op.set("outpost_index", idx)
		op.position = GameState.l2_outpost_positions[i]
		og.add_child(op)

		# Diagonal full-map Arcane Zone Barrier right past each Night Outpost so Hero CANNOT bypass!
		_build_zone_barrier(og, idx, GameState.l2_outpost_positions[i] + Vector3(36.0, 0.0, -36.0))


func _build_zone_barrier(parent: Node3D, idx: int, center: Vector3) -> void:
	var req_night := 7 + idx
	var sb := StaticBody3D.new()
	sb.name = "ZoneBarrier_%d" % idx
	sb.add_to_group("zone_barriers")
	sb.set_meta("barrier_index", idx)
	sb.position = center
	sb.rotation_degrees.y = -45.0 # Perpendicular to SW (-X,+Z) -> NE (+X,-Z) trail

	# Full-map boundary wall so Hero cannot skirt around through the forest
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3200.0, 24.0, 2.4)
	cs.shape = box
	cs.position = Vector3(0.0, 11.0, 0.0)
	sb.add_child(cs)

	# Visible glowing Arcane Gate Veil right across the trail
	var veil := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(24.0, 5.2, 0.35)
	var vmat := StandardMaterial3D.new()
	vmat.albedo_color = Color(0.95, 0.45, 0.25, 0.38) if idx < 6 else Color(0.55, 0.35, 1.0, 0.44)
	vmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vmat.emission_enabled = true
	vmat.emission = Color("FF6B6B") if idx < 6 else Color("845EF7")
	vmat.emission_energy_multiplier = 2.0
	vm.material = vmat
	veil.mesh = vm
	veil.position = Vector3(0.0, 2.6, 0.0)
	sb.add_child(veil)

	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color("494354")
	for px in [-12.0, 12.0]:
		var col_mesh := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(1.1, 6.2, 1.1)
		cm.material = pmat
		col_mesh.mesh = cm
		col_mesh.position = Vector3(px, 3.1, 0.0)
		sb.add_child(col_mesh)

	var lbl := Label3D.new()
	lbl.name = "BarrierLabel"
	if idx < 6:
		lbl.text = "ZONE %d SEALED\nBuild Night %d Outpost & survive to Day %d!" % [idx, req_night, req_night + 1]
	else:
		lbl.text = "CASTLE SEALED\nBuild Night 13 Outpost — Unlocks at Night 14!"
	lbl.font_size = 44
	lbl.modulate = Color("FFD166") if idx < 6 else Color("D0BFFF")
	lbl.outline_modulate = Color.BLACK
	lbl.outline_size = 7
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, 4.6, 0.0)
	sb.add_child(lbl)
	parent.add_child(sb)


func _mv_piece(parent: Node3D, piece_file: String, pos: Vector3, rot_y_deg: float = 0.0, sc: Vector3 = Vector3.ONE) -> Node3D:
	var path := MV_DIR + piece_file
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	inst.name = piece_file.get_basename()
	inst.position = pos
	inst.rotation_degrees.y = rot_y_deg
	inst.scale = sc
	parent.add_child(inst)
	return inst


func _build_brick_tower(parent: Node3D, base_pos: Vector3, width: float, stories: int, spire_scale: Vector3) -> void:
	# Builds a solid square multi-story stone/brick turret capped with a tall terracotta spire roof
	var s := width * 0.5
	var wall_sc := Vector3(s, 2.0, 1.5)
	for st in stories:
		var y := float(st) * 6.0
		_mv_piece(parent, "Wall_UnevenBrick_Straight.gltf", base_pos + Vector3(0.0, y, -s), 0.0, wall_sc)
		_mv_piece(parent, "Wall_UnevenBrick_Window_Wide_Round.gltf" if st > 0 else "Wall_UnevenBrick_Straight.gltf", base_pos + Vector3(0.0, y, s), 180.0, wall_sc)
		_mv_piece(parent, "Wall_UnevenBrick_Straight.gltf", base_pos + Vector3(-s, y, 0.0), 90.0, wall_sc)
		_mv_piece(parent, "Wall_UnevenBrick_Straight.gltf", base_pos + Vector3(s, y, 0.0), -90.0, wall_sc)
	var top_y := float(stories) * 6.0
	_mv_piece(parent, "Floor_UnevenBrick.gltf", base_pos + Vector3(0.0, top_y, 0.0), 0.0, Vector3(s, 1.0, s))
	_mv_piece(parent, "Roof_Tower_RoundTiles.gltf", base_pos + Vector3(0.0, top_y + 0.1, 0.0), 0.0, spire_scale)


func _build_magic_school_castle() -> void:
	var cp := GameState.l2_castle_pos
	var castle_root := Node3D.new()
	castle_root.name = "MagicSchoolCastle"
	add_child(castle_root)

	# Architectural dimensions:
	# - Grand 2-Story Keep Hall: X[-10..+10] (20m wide), Z[-14..+14] (28m deep), Walls 12.4m tall + Full Pitched Roof up to 21.8m!
	# - Enclosed Stone Courtyard & Twin-Tower Gatehouse: X[-10..+10], Z[+14..+24]
	var keep_sc := Vector3(2.0, 2.0, 2.0) # 4.0m wide x 6.24m tall solid 3D brick wall modules
	var y2 := 6.2

	# 1. Full Solid Brick Keep Floor (20m x 28m) + Front Courtyard Plaza (20m x 10m) + Royal Red Carpet
	for fx in [-8.0, -4.0, 0.0, 4.0, 8.0]:
		for fz in [-12.0, -8.0, -4.0, 0.0, 4.0, 8.0, 12.0]:
			var ft := "Floor_RedBrick.gltf" if (absf(fx) < 1.0) else "Floor_UnevenBrick.gltf"
			_mv_piece(castle_root, ft, cp + Vector3(fx, 0.03, fz), 0.0, Vector3(2.0, 1.0, 2.0))
	for fx in [-8.0, -4.0, 0.0, 4.0, 8.0]:
		for fz in [16.0, 20.0, 23.0]:
			_mv_piece(castle_root, "Floor_UnevenBrick.gltf", cp + Vector3(fx, 0.02, fz), 0.0, Vector3(2.0, 1.0, 2.0))
	# Front stone welcome threshold outside Outer Gatehouse
	_mv_piece(castle_root, "Floor_UnevenBrick.gltf", cp + Vector3(0.0, 0.015, 25.8), 0.0, Vector3(2.4, 1.0, 1.2))

	var carpet := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(3.4, 0.03, 24.0)
	var cmat := StandardMaterial3D.new(); cmat.albedo_color = Color("7D1B28"); cmat.roughness = 0.85
	cm.material = cmat
	carpet.mesh = cm
	carpet.position = cp + Vector3(0.0, 0.05, 1.0)
	castle_root.add_child(carpet)

	# 2. Solid 2-Story Keep Exterior & Interior Brick Walls (X = ±10.0, Z = ±14.0, total wall height = 12.4m)
	# Back North Wall (Z = -14.0) — solid stone corner bays (i=0,4) + arched middle windows
	for i in 5:
		var wx := -8.0 + float(i) * 4.0
		var is_corner_i := (i == 0 or i == 4)
		var w1 := "Wall_UnevenBrick_Straight.gltf" if (is_corner_i or i % 2 == 0) else "Wall_UnevenBrick_Window_Wide_Round.gltf"
		var w2 := "Wall_UnevenBrick_Straight.gltf" if is_corner_i else "Wall_UnevenBrick_Window_Wide_Round.gltf"
		_mv_piece(castle_root, w1, cp + Vector3(wx, 0.0, -14.0), 0.0, keep_sc)
		_mv_piece(castle_root, w2, cp + Vector3(wx, y2, -14.0), 0.0, keep_sc)
		_mv_piece(castle_root, "Balcony_Cross_Straight.gltf", cp + Vector3(wx, y2, -14.0), 180.0, Vector3(2.0, 1.2, 1.2))

	# West (-10.0) & East (+10.0) Side Walls — solid corner bays (j=0,6) so corners never show gaps
	for j in 7:
		var wz := -12.0 + float(j) * 4.0
		var is_corner_j := (j == 0 or j == 6)
		var w1 := "Wall_UnevenBrick_Straight.gltf" if (is_corner_j or j % 2 == 0) else "Wall_UnevenBrick_Window_Wide_Round.gltf"
		var w2 := "Wall_UnevenBrick_Straight.gltf" if is_corner_j else "Wall_UnevenBrick_Window_Wide_Round.gltf"
		_mv_piece(castle_root, w1, cp + Vector3(-10.0, 0.0, wz), 90.0, keep_sc)
		_mv_piece(castle_root, w2, cp + Vector3(-10.0, y2, wz), 90.0, keep_sc)
		_mv_piece(castle_root, "Balcony_Cross_Straight.gltf", cp + Vector3(-10.0, y2, wz), -90.0, Vector3(2.0, 1.2, 1.2))

		_mv_piece(castle_root, w1, cp + Vector3(10.0, 0.0, wz), -90.0, keep_sc)
		_mv_piece(castle_root, w2, cp + Vector3(10.0, y2, wz), -90.0, keep_sc)
		_mv_piece(castle_root, "Balcony_Cross_Straight.gltf", cp + Vector3(10.0, y2, wz), 90.0, Vector3(2.0, 1.2, 1.2))

	# Front South Keep Wall (Z = +14.0) with Arched Grand Double Doors at X = 0!
	for i in 5:
		var wx := -8.0 + float(i) * 4.0
		var is_corner_f := (i == 0 or i == 4)
		if i == 2:
			_mv_piece(castle_root, "Wall_UnevenBrick_Door_Round.gltf", cp + Vector3(0.0, 0.0, 14.0), 180.0, keep_sc)
			_mv_piece(castle_root, "DoorFrame_Round_Brick.gltf", cp + Vector3(0.0, 0.0, 14.0), 180.0, keep_sc)
		else:
			var fw1 := "Wall_UnevenBrick_Straight.gltf" if (is_corner_f or i % 2 == 0) else "Wall_UnevenBrick_Window_Wide_Round.gltf"
			_mv_piece(castle_root, fw1, cp + Vector3(wx, 0.0, 14.0), 180.0, keep_sc)
		var fw2 := "Wall_UnevenBrick_Straight.gltf" if is_corner_f else "Wall_UnevenBrick_Window_Wide_Round.gltf"
		_mv_piece(castle_root, fw2, cp + Vector3(wx, y2, 14.0), 180.0, keep_sc)
		_mv_piece(castle_root, "Balcony_Cross_Straight.gltf", cp + Vector3(wx, y2, 14.0), 0.0, Vector3(2.0, 1.2, 1.2))

	# Exterior Cut-Stone Corner Piers sealing Keep vertical junctions
	for c_pier in [
		[Vector3(-10.1, 0.0, -14.1), 0.0],
		[Vector3(10.1, 0.0, -14.1), -90.0],
		[Vector3(-10.1, 0.0, 14.1), 90.0],
		[Vector3(10.1, 0.0, 14.1), 180.0],
	]:
		_mv_piece(castle_root, "Corner_ExteriorWide_Brick.gltf", cp + c_pier[0], c_pier[1], Vector3(2.0, 2.05, 2.0))
		_mv_piece(castle_root, "Corner_ExteriorWide_Brick.gltf", cp + c_pier[0] + Vector3(0.0, y2, 0.0), c_pier[1], Vector3(2.0, 2.05, 2.0))

	# Exact Aligned Keep Wall Colliders (Clear Center Portal Doorway X: [-1.25..+1.25], Y: [0..4.6])
	_add_wall_collider(castle_root, cp + Vector3(0.0, 6.2, -14.0), Vector3(20.8, 12.4, 1.1))
	_add_wall_collider(castle_root, cp + Vector3(-10.0, 6.2, 0.0), Vector3(1.1, 12.4, 28.8))
	_add_wall_collider(castle_root, cp + Vector3(10.0, 6.2, 0.0), Vector3(1.1, 12.4, 28.8))
	_add_wall_collider(castle_root, cp + Vector3(-5.85, 6.2, 14.0), Vector3(9.2, 12.4, 1.1))
	_add_wall_collider(castle_root, cp + Vector3(5.85, 6.2, 14.0), Vector3(9.2, 12.4, 1.1))
	_add_wall_collider(castle_root, cp + Vector3(0.0, 8.6, 14.0), Vector3(2.8, 8.0, 1.1))

	# Interactive Hinged Keep Double Doors at Z = +14.0 ([E] Open/Close!)
	var main_gate := Node3D.new()
	main_gate.set_script(CastleGateDoorScript)
	main_gate.set("gate_title", "Castle Great Hall Doors")
	main_gate.set("door_width", 2.38)
	main_gate.set("door_height", 4.55)
	main_gate.set("is_iron_gate", false)
	main_gate.position = cp + Vector3(0.0, 0.0, 14.0)
	castle_root.add_child(main_gate)

	# 3. COMPLETE SOLID ROOF & INTERIOR CEILING ("Chat" covering 100% of the Keep with zero gable/eave seams!)
	_mv_piece(castle_root, "Roof_Front_Brick8.gltf", cp + Vector3(0.0, 12.2, 13.7), 180.0, Vector3(2.38, 1.72, 1.35))
	_mv_piece(castle_root, "Roof_Front_Brick8.gltf", cp + Vector3(0.0, 12.2, -13.7), 0.0, Vector3(2.38, 1.72, 1.35))
	# Full Terracotta Round-Tile Pitched Roof spanning the entire Keep seamlessly!
	_mv_piece(castle_root, "Roof_RoundTiles_8x14.gltf", cp + Vector3(0.0, 12.2, 0.0), 0.0, Vector3(2.38, 1.62, 1.94))
	_mv_piece(castle_root, "Prop_Chimney2.gltf", cp + Vector3(-5.5, 16.5, -6.0), 0.0, Vector3.ONE * 1.8)
	_mv_piece(castle_root, "Prop_Chimney2.gltf", cp + Vector3(5.5, 16.5, 5.0), 0.0, Vector3.ONE * 1.8)

	# Solid Interior Ceiling Deck + Cross Oak Timber Rafters at Y = 12.05m (overlapping full Keep walls so zero sky peeks)
	var ceil_mesh := MeshInstance3D.new()
	var ceil_box := BoxMesh.new()
	ceil_box.size = Vector3(21.4, 0.45, 29.4)
	var ceil_mat := StandardMaterial3D.new()
	ceil_mat.albedo_color = Color("3E2B1E")
	ceil_mat.roughness = 0.88
	ceil_box.material = ceil_mat
	ceil_mesh.mesh = ceil_box
	ceil_mesh.position = cp + Vector3(0.0, 12.1, 0.0)
	castle_root.add_child(ceil_mesh)
	_add_wall_collider(castle_root, cp + Vector3(0.0, 12.3, 0.0), Vector3(21.0, 0.6, 29.0))

	var beam_mat := StandardMaterial3D.new(); beam_mat.albedo_color = Color("2A1C12"); beam_mat.roughness = 0.85
	for bz in [-10.0, -6.0, -2.0, 2.0, 6.0, 10.0]:
		var beam := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(19.8, 0.55, 0.48); bm.material = beam_mat
		beam.mesh = bm
		beam.position = cp + Vector3(0.0, 11.75, bz)
		castle_root.add_child(beam)

	# 4. 4 Towering Corner Spire Bastions (reaching ~23m high!)
	for c_pt in [Vector3(-10.2, 0, -14.2), Vector3(10.2, 0, -14.2), Vector3(-10.2, 0, 14.2), Vector3(10.2, 0, 14.2)]:
		_build_brick_tower(castle_root, cp + c_pt, 4.2, 2, Vector3(1.12, 1.38, 1.12))
		var tl := OmniLight3D.new()
		tl.light_color = Color("FFA94D"); tl.light_energy = 1.6; tl.omni_range = 28.0
		tl.position = cp + c_pt + Vector3(0.0, 14.0, 0.0)
		castle_root.add_child(tl)

	# 5. Solid Stone Courtyard Battlements (sealed from Z=14 all the way to Z=24!) + Corner Turrets + Twin Gatehouse!
	for cz in [16.0, 20.0, 22.0]:
		_mv_piece(castle_root, "Wall_UnevenBrick_Straight.gltf", cp + Vector3(-10.0, 0.0, cz), 90.0, Vector3(2.0, 1.6, 1.6))
		_mv_piece(castle_root, "Wall_UnevenBrick_Straight.gltf", cp + Vector3(10.0, 0.0, cz), -90.0, Vector3(2.0, 1.6, 1.6))
	for bz_bal in [16.0, 20.0, 22.0]:
		_mv_piece(castle_root, "Balcony_Cross_Straight.gltf", cp + Vector3(-10.0, 4.95, bz_bal), -90.0, Vector3(2.0, 1.1, 1.1))
		_mv_piece(castle_root, "Balcony_Cross_Straight.gltf", cp + Vector3(10.0, 4.95, bz_bal), 90.0, Vector3(2.0, 1.1, 1.1))
	_add_wall_collider(castle_root, cp + Vector3(-10.0, 2.8, 19.0), Vector3(1.2, 5.6, 11.2))
	_add_wall_collider(castle_root, cp + Vector3(10.0, 2.8, 19.0), Vector3(1.2, 5.6, 11.2))

	for fx in [-8.0, -4.0, 4.0, 8.0]:
		_mv_piece(castle_root, "Wall_UnevenBrick_Straight.gltf", cp + Vector3(fx, 0.0, 24.0), 180.0, Vector3(2.0, 1.6, 1.6))
	for bfx in [-8.0, 8.0]:
		_mv_piece(castle_root, "Balcony_Cross_Straight.gltf", cp + Vector3(bfx, 4.95, 24.0), 0.0, Vector3(2.0, 1.1, 1.1))
	# Courtyard Front Outer Corner Turrets at X = ±10.0, Z = +24.0 so front & side walls join solidly!
	_build_brick_tower(castle_root, cp + Vector3(-10.0, 0.0, 24.0), 2.8, 1, Vector3(0.76, 0.92, 0.76))
	_build_brick_tower(castle_root, cp + Vector3(10.0, 0.0, 24.0), 2.8, 1, Vector3(0.76, 0.92, 0.76))
	# Grand Arched Gatehouse Entrance at Z = +24.0 with 2 Flanking Gatehouse Towers + Bridge Archway!
	_mv_piece(castle_root, "Wall_UnevenBrick_Door_Round.gltf", cp + Vector3(0.0, 0.0, 24.0), 180.0, Vector3(2.6, 2.1, 1.9))
	_mv_piece(castle_root, "DoorFrame_Round_Brick.gltf", cp + Vector3(0.0, 0.0, 24.0), 180.0, Vector3(2.6, 2.1, 1.9))
	_mv_piece(castle_root, "Wall_UnevenBrick_Window_Wide_Round.gltf", cp + Vector3(0.0, 6.2, 24.0), 180.0, Vector3(2.2, 1.35, 1.7))
	_mv_piece(castle_root, "Balcony_Cross_Straight.gltf", cp + Vector3(0.0, 10.4, 24.0), 0.0, Vector3(2.2, 1.1, 1.1))
	_build_brick_tower(castle_root, cp + Vector3(-3.6, 0.0, 24.2), 3.2, 2, Vector3(0.86, 1.15, 0.86))
	_build_brick_tower(castle_root, cp + Vector3(3.6, 0.0, 24.2), 3.2, 2, Vector3(0.86, 1.15, 0.86))
	_add_wall_collider(castle_root, cp + Vector3(-6.0, 2.8, 24.0), Vector3(9.4, 5.6, 1.2))
	_add_wall_collider(castle_root, cp + Vector3(6.0, 2.8, 24.0), Vector3(9.4, 5.6, 1.2))
	_add_wall_collider(castle_root, cp + Vector3(0.0, 6.2, 24.0), Vector3(3.6, 2.8, 1.2))

	# Outer Gatehouse Hinged Double Doors at Z = +24.0 ([E] Open/Close!)
	var outer_gate := Node3D.new()
	outer_gate.set_script(CastleGateDoorScript)
	outer_gate.set("gate_title", "Outer Castle Gatehouse Doors")
	outer_gate.set("door_width", 3.15)
	outer_gate.set("door_height", 4.85)
	outer_gate.set("is_iron_gate", false)
	outer_gate.position = cp + Vector3(0.0, 0.0, 24.0)
	castle_root.add_child(outer_gate)

	# Warm Exterior Facade, Torches & Courtyard Lights (un-washed rich lighting!)
	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color("FFAE42"); flame_mat.emission_enabled = true; flame_mat.emission = Color("FF7B1C"); flame_mat.emission_energy_multiplier = 3.2
	for tp_pt in [Vector3(-2.1, 3.0, 24.8), Vector3(2.1, 3.0, 24.8), Vector3(-1.8, 3.0, 14.8), Vector3(1.8, 3.0, 14.8)]:
		var orb := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 0.22; sm.height = 0.44; sm.material = flame_mat
		orb.mesh = sm; orb.position = cp + tp_pt; castle_root.add_child(orb)
		VfxHelper.attach_looping_flipbook(castle_root, cp + tp_pt + Vector3(0.0, 0.35, 0.0), "flame_01_16x4.tga", 16, 4, Color("FFB84D"), 1.35, 1.05)
	for chim_pt in [Vector3(-5.5, 22.8, -6.0), Vector3(5.5, 22.8, 5.0)]:
		VfxHelper.attach_looping_flipbook(castle_root, cp + chim_pt, "wispy_smoke_01_8x8.tga", 8, 8, Color(0.82, 0.85, 0.90, 0.48), 3.6, 2.1)
	for gx in [-4.5, 4.5]:
		var fl := OmniLight3D.new()
		fl.light_color = Color("FFB457"); fl.light_energy = 2.0; fl.omni_range = 36.0
		fl.position = cp + Vector3(gx, 4.8, 28.5)
		castle_root.add_child(fl)
	var courtyard_light := OmniLight3D.new()
	courtyard_light.light_color = Color("FFD08A"); courtyard_light.light_energy = 1.7; courtyard_light.omni_range = 28.0
	courtyard_light.position = cp + Vector3(0.0, 5.2, 19.0)
	castle_root.add_child(courtyard_light)

	# 6. Rich Dungeon Great Hall Interior (Tinted Stone Columns, Oak Bookcases, Chests, Royal Throne & Portal Sanctum!)
	for px in [-5.2, 5.2]:
		for pz in [-6.0, 2.0, 10.0]:
			var col_n := _spawn_prop(castle_root, PPS_DIR + "Column_Tall.fbx", cp + Vector3(px, 0.0, pz), 0.0, Vector3.ONE * 1.45, Vector3(1.2, 10.0, 1.2), Vector3(0.0, 5.0, 0.0))
			_tint_prop(col_n, Color("6B655D"), 0.88)
			var cl := OmniLight3D.new()
			cl.light_color = Color("FFD08A"); cl.light_energy = 1.4; cl.omni_range = 22.0
			cl.position = cp + Vector3(px * 0.7, 6.2, pz)
			castle_root.add_child(cl)

	for bz in [-6.0, 0.0, 6.0]:
		var b1 := _spawn_prop(castle_root, PPS_DIR + "BookShelves_Empty.fbx", cp + Vector3(-8.8, 0.03, bz), 90.0, Vector3.ONE * 1.25, Vector3(0.9, 2.6, 2.2), Vector3(0.0, 1.3, 0.0))
		_tint_prop(b1, Color("5A3A28"), 0.85)
		var b2 := _spawn_prop(castle_root, PPS_DIR + "BookShelves_Empty.fbx", cp + Vector3(8.8, 0.03, bz), -90.0, Vector3.ONE * 1.25, Vector3(0.9, 2.6, 2.2), Vector3(0.0, 1.3, 0.0))
		_tint_prop(b2, Color("5A3A28"), 0.85)
	var tbl := _spawn_prop(castle_root, PPS_DIR + "Wooden_Table.fbx", cp + Vector3(-7.5, 0.03, -4.0), 0.0, Vector3.ONE * 1.1)
	_tint_prop(tbl, Color("4E342E"), 0.85)
	var chst := _spawn_prop(castle_root, PPS_DIR + "Chest_Large.fbx", cp + Vector3(7.6, 0.03, -9.5), -35.0, Vector3.ONE * 1.2)
	_tint_prop(chst, Color("6D4C41"), 0.72, 0.25)
	var brl := _spawn_prop(castle_root, PPS_DIR + "Barrel.fbx", cp + Vector3(7.8, 0.03, 9.5), 0.0, Vector3.ONE * 1.2)
	_tint_prop(brl, Color("5D4037"), 0.82)

	# Sanctum Portal Dais & Royal Throne in North Great Hall (Z = -8.0 / -11.5)
	var dais := _spawn_prop(castle_root, PPS_DIR + "Elevation_Circle.fbx", GameState.l2_portal_pos + Vector3(0.0, -0.02, 0.0), 0.0, Vector3.ONE * 1.45)
	_tint_prop(dais, Color("473B5C"), 0.78, 0.15)
	var throne := _spawn_prop(castle_root, PPS_DIR + "Throne.fbx", cp + Vector3(0.0, 0.04, -11.6), 0.0, Vector3.ONE * 1.45, Vector3(1.8, 2.4, 1.4), Vector3(0.0, 1.2, 0.0))
	_tint_prop(throne, Color("6A2832"), 0.70, 0.20)
	var sanctum_light := OmniLight3D.new()
	sanctum_light.light_color = Color("B197FC"); sanctum_light.light_energy = 2.0; sanctum_light.omni_range = 28.0
	sanctum_light.position = GameState.l2_portal_pos + Vector3(0.0, 4.2, 0.0)
	castle_root.add_child(sanctum_light)

	var door_lbl := Label3D.new()
	door_lbl.text = "ROYAL CASTLE\n([E] Open/Close Doors • Enter Great Hall ->)"
	door_lbl.font_size = 56
	door_lbl.modulate = Color("FFD166")
	door_lbl.outline_modulate = Color.BLACK
	door_lbl.outline_size = 8
	door_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	door_lbl.position = cp + Vector3(0.0, 6.2, 24.4)
	castle_root.add_child(door_lbl)

	# Tall Sky Beacon Light rising from Castle Roof Apex (visible across the entire 1920x1920 forest!)
	var beacon_core := MeshInstance3D.new()
	beacon_core.name = "CastleSkyBeacon"
	var bc_mesh := CylinderMesh.new()
	bc_mesh.top_radius = 0.55
	bc_mesh.bottom_radius = 1.25
	bc_mesh.height = 140.0
	var bc_mat := StandardMaterial3D.new()
	bc_mat.albedo_color = Color(0.75, 0.92, 1.0, 0.40)
	bc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bc_mat.emission_enabled = true
	bc_mat.emission = Color("66E8FF")
	bc_mat.emission_energy_multiplier = 2.6
	bc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bc_mat.disable_fog = true
	bc_mesh.material = bc_mat
	beacon_core.mesh = bc_mesh
	beacon_core.position = cp + Vector3(0.0, 21.6 + 70.0, 0.0)
	castle_root.add_child(beacon_core)

	var beacon_aura := MeshInstance3D.new()
	var ba_mesh := CylinderMesh.new()
	ba_mesh.top_radius = 1.5
	ba_mesh.bottom_radius = 2.8
	ba_mesh.height = 140.0
	var ba_mat := StandardMaterial3D.new()
	ba_mat.albedo_color = Color(0.65, 0.48, 1.0, 0.16)
	ba_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ba_mat.emission_enabled = true
	ba_mat.emission = Color("B197FC")
	ba_mat.emission_energy_multiplier = 1.8
	ba_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ba_mat.disable_fog = true
	ba_mesh.material = ba_mat
	beacon_aura.mesh = ba_mesh
	beacon_aura.position = cp + Vector3(0.0, 21.6 + 70.0, 0.0)
	castle_root.add_child(beacon_aura)

	var apex_orb := MeshInstance3D.new()
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 1.35
	orb_mesh.height = 2.7
	var orb_mat := StandardMaterial3D.new()
	orb_mat.albedo_color = Color("B8F7FF")
	orb_mat.emission_enabled = true
	orb_mat.emission = Color("66E8FF")
	orb_mat.emission_energy_multiplier = 4.0
	orb_mat.disable_fog = true
	orb_mesh.material = orb_mat
	apex_orb.mesh = orb_mesh
	apex_orb.position = cp + Vector3(0.0, 22.2, 0.0)
	castle_root.add_child(apex_orb)

	# Cull distant Castle meshes beyond 240m (keep CastleSkyBeacon + apex_orb unlimited across 1,920m!)
	for c in castle_root.find_children("*", "GeometryInstance3D", true, false):
		var gi := c as GeometryInstance3D
		if gi != null and gi != beacon_core and gi != beacon_aura and gi != apex_orb:
			gi.visibility_range_end = 240.0


func _add_wall_collider(parent: Node3D, pos: Vector3, size: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.position = pos
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	sb.add_child(cs)
	parent.add_child(sb)


func _build_magic_crystals() -> void:
	var cg := Node3D.new()
	cg.name = "MagicCrystals"
	add_child(cg)

	var crystal_script := load("res://Scripts/magic_crystal.gd")
	for idx in GameState.l2_crystal_positions.size():
		var cid := "crystal_%d" % idx
		if GameState.l2_collected_crystals.has(cid):
			continue
		var cpos: Vector3 = GameState.l2_crystal_positions[idx]
		var cnode := Area3D.new()
		if crystal_script != null:
			cnode.set_script(crystal_script)
		cnode.name = cid
		cnode.set("crystal_id", cid)
		cnode.position = cpos
		cg.add_child(cnode)

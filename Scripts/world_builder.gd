extends Node3D
## Builds the 240x240 foggy jungle level:
## - Lush Green Trees (very dense forest; only sparse within ~10m of House)
## - Dead Trees (cuttable for Wood, spaced far apart, disappear permanently)
## - Boulders (compact size, breakable with Hammer/Pickaxe, disappear permanently)
## - Starter Pebbles + perimeter walls so character can never fall off edges

const GameState = preload("game_state.gd")
const ResourceNodeScript = preload("resource_node.gd")
const PebblePickupScript = preload("pebble_pickup.gd")

@export_group("Paths")
@export var nature_path := "res://assets/Stylized Nature MegaKit[Standard]/glTF/"

@export_group("World")
@export var area_size := 480.0 ## Double the 240x240 map -> huge 480x480 forest
@export var seed_value := 12345
@export var clear_radius := 7.5
@export var ground_color := Color("3D4A32")
@export var fog_color := Color("8CA0AC")
@export_range(0.0, 0.2, 0.005) var fog_density := 0.02
@export var ambient_energy := 0.85
@export var sun_energy := 1.15

@export_group("Scatter")
@export var green_tree_cell_size := 6.2 ## Tight grid + spatial radius check -> dense full forest with zero overlap
@export var dead_tree_count := 160 ## Cuttable Dead Trees, spaced far apart
@export var min_dead_tree_spacing := 22.0
@export var rock_count := 220
@export var pebble_count := 40
@export var wood_pickup_count := 40
@export var plant_count := 1800
@export var tree_trunk_radius := 0.5
@export var tree_trunk_height := 4.0

const HASH_CELL := 12.0

const GREEN_TREES := [
	"CommonTree_1", "CommonTree_3",
	"Pine_1", "Pine_3",
	"TwistedTree_1", "TwistedTree_3",
]
const DEAD_TREES := [
	"DeadTree_1", "DeadTree_2", "DeadTree_3", "DeadTree_4", "DeadTree_5",
]
const ROCKS := ["Rock_Medium_1", "Rock_Medium_2", "Rock_Medium_3"]
const PEBBLES := [
	"Pebble_Round_1", "Pebble_Round_2", "Pebble_Round_3", "Pebble_Round_4",
	"Pebble_Square_1", "Pebble_Square_2", "Pebble_Square_3",
]
const PLANTS := [
	"Bush_Common", "Bush_Common_Flowers", "Grass_Common_Tall", "Grass_Wispy_Tall",
	"Fern_1", "Plant_1", "Plant_7", "Mushroom_Common", "Clover_1",
]

var rng := RandomNumberGenerator.new()
var _occupied := {} ## Vector2i -> Array[Vector3] (x, z, radius)
var _green_tree_hash := {} ## Vector2i -> Array[Vector2]
var _green_tree_records: Array[Dictionary] = []
var _trunk_shape_cache := {} ## Vector2i(r_tenths, h_halves) -> CylinderShape3D
var _pending_trunk_sectors: Array[Dictionary] = []


func _ready() -> void:
	GameState.ensure_world_randomized()
	build_jungle_world()


func _process(_delta: float) -> void:
	if _pending_trunk_sectors.is_empty():
		set_process(false)
		return
	var batch := mini(6, _pending_trunk_sectors.size())
	for _i in batch:
		var item: Dictionary = _pending_trunk_sectors.pop_back()
		_attach_trunk_body(item["sector_node"] as Node3D, item["trunks"] as Array)


func ensure_all_trunks_built() -> void:
	while not _pending_trunk_sectors.is_empty():
		var item: Dictionary = _pending_trunk_sectors.pop_back()
		_attach_trunk_body(item["sector_node"] as Node3D, item["trunks"] as Array)
	set_process(false)


func _attach_trunk_body(sector_node: Node3D, trunks: Array) -> void:
	if not is_instance_valid(sector_node) or trunks.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "Trunks"
	body.collision_layer = 2
	body.collision_mask = 0
	var b_rid := body.get_rid()
	for tinfo: Dictionary in trunks:
		var cyl := _get_shared_cylinder(float(tinfo["r"]), float(tinfo["h"]))
		var tp: Vector3 = tinfo["pos"]
		PhysicsServer3D.body_add_shape(b_rid, cyl.get_rid(), Transform3D(Basis.IDENTITY, Vector3(tp.x, cyl.height * 0.5, tp.z)))
	sector_node.add_child(body)


func build_jungle_world() -> void:
	rng.seed = GameState.world_seed
	_occupied.clear()
	_green_tree_hash.clear()
	_green_tree_records.clear()
	_build_environment()
	_build_sun()
	_build_ground()

	var green_trees_node := _make_group("GreenTrees")
	var dead_trees_node := _make_group("DeadTrees")
	var rocks_node := _make_group("Rocks")
	var pebbles_node := _make_group("Pebbles")
	var wood_pickups_node := _make_group("WoodPickups")
	var plants_node := _make_group("Plants")

	# Place Dead Trees first so Green Trees naturally leave clear space around them (no overlap)
	_scatter(_load_models(DEAD_TREES), dead_tree_count, dead_trees_node, "cylinder", tree_trunk_radius, tree_trunk_height, 0.85, 1.18, "tree", min_dead_tree_spacing, true, 0.42)
	_scatter_grid(_load_models(GREEN_TREES), green_tree_cell_size, green_trees_node, tree_trunk_radius, tree_trunk_height, 0.85, 1.25)
	_scatter(_load_models(ROCKS), rock_count, rocks_node, "aabb", 0.0, 0.0, 0.55, 0.92, "rock", 0.0, true, 0.52)
	_scatter_pebbles(_load_models(PEBBLES), pebble_count, pebbles_node)
	_scatter_wood_pickups(wood_pickup_count, wood_pickups_node)
	_scatter(_load_models(PLANTS), plant_count, plants_node, "none", 0.0, 0.0, 0.8, 1.4, "", 0.0, false, 0.0)
	_build_grass_patches()


func _build_environment() -> void:
	var env := Environment.new()
	var sky_sh_p := "res://Scripts/day_night_sky_fast.gdshader"
	if ResourceLoader.exists(sky_sh_p):
		var sky_mat := ShaderMaterial.new()
		sky_mat.shader = load(sky_sh_p) as Shader
		var tx_dir := "res://assets/final assets/day_night_sky/textures/"
		if ResourceLoader.exists(tx_dir + "moon_texture_1k.jpg"):
			sky_mat.set_shader_parameter("moon_texture", load(tx_dir + "moon_texture_1k.jpg"))
		if ResourceLoader.exists(tx_dir + "star_map_texture_1k.jpg"):
			sky_mat.set_shader_parameter("stars_texture", load(tx_dir + "star_map_texture_1k.jpg"))
		if ResourceLoader.exists(tx_dir + "DefaultCloudMap.png"):
			sky_mat.set_shader_parameter("clouds_texture", load(tx_dir + "DefaultCloudMap.png"))
		sky_mat.set_shader_parameter("day_factor", 1.0)
		sky_mat.set_shader_parameter("clouds_opacity", 0.72)
		sky_mat.set_shader_parameter("stars_intensity", 2.8)
		sky_mat.set_shader_parameter("moon_dir", Vector3(0.28, 0.44, -0.85).normalized())
		var sky := Sky.new()
		sky.sky_material = sky_mat
		sky.radiance_size = Sky.RADIANCE_SIZE_32
		env.background_mode = Environment.BG_SKY
		env.sky = sky
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("9EC2D8")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.ambient_light_color = Color("CFE2D0")
	env.ambient_light_energy = ambient_energy
	# Pure full-light day has NO fog; DayNight enables smooth atmospheric depth fog 15s before nightfall
	env.fog_enabled = false
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = fog_color
	env.fog_light_energy = 1.15
	env.fog_sun_scatter = 0.45
	env.fog_aerial_perspective = 0.22
	env.fog_depth_begin = 8.5 ## 3.5m camera + 5m ahead of character
	env.fog_depth_end = 36.0
	env.fog_depth_curve = 0.55
	env.fog_sky_affect = 0.16

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)


func _build_sun() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	sun.light_energy = sun_energy
	sun.shadow_enabled = area_size <= 1000.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 52.0
	add_child(sun)


func _build_ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"

	var outer_size := area_size + 160.0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(outer_size, 1.0, outer_size)
	shape.shape = box
	shape.position.y = -0.5
	body.add_child(shape)

	# Outer wilderness skirt beyond playable boundary so map never cuts off into empty sky
	var outer_mesh := MeshInstance3D.new()
	var outer_plane := PlaneMesh.new()
	outer_plane.size = Vector2(outer_size, outer_size)
	var outer_mat := StandardMaterial3D.new()
	outer_mat.albedo_color = Color("252E1F")
	outer_plane.material = outer_mat
	outer_mesh.mesh = outer_plane
	outer_mesh.position.y = -0.02
	body.add_child(outer_mesh)

	var mesh_instance := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(area_size, area_size)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ground_color
	plane.material = mat
	mesh_instance.mesh = plane
	body.add_child(mesh_instance)

	# Tall thick invisible containment walls right at the trespassing fence so character & zombies never pass or fall
	var wall_h := 20.0
	var half := area_size * 0.5
	var bounds := [
		[Vector3(0.0, wall_h * 0.5, -half + 0.5), Vector3(area_size + 6.0, wall_h, 3.0)],
		[Vector3(0.0, wall_h * 0.5, half - 0.5), Vector3(area_size + 6.0, wall_h, 3.0)],
		[Vector3(-half + 0.5, wall_h * 0.5, 0.0), Vector3(3.0, wall_h, area_size + 6.0)],
		[Vector3(half - 0.5, wall_h * 0.5, 0.0), Vector3(3.0, wall_h, area_size + 6.0)],
	]
	for b in bounds:
		var w_col := CollisionShape3D.new()
		var w_box := BoxShape3D.new()
		w_box.size = b[1]
		w_col.shape = w_box
		w_col.position = b[0]
		body.add_child(w_col)

	add_child(body)
	_build_trespassing_perimeter(half)


func _build_trespassing_perimeter(half: float) -> void:
	var perim := Node3D.new()
	perim.name = "TrespassingPerimeter"
	add_child(perim)

	var fence_off := half - 1.6
	var warn_line_off := half - 8.0

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color("4A3525")
	post_mat.roughness = 0.9

	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color("D93829")
	rail_mat.roughness = 0.65
	rail_mat.emission_enabled = true
	rail_mat.emission = Color("8F1D14")
	rail_mat.emission_energy_multiplier = 0.45

	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.85, 0.22, 0.16, 0.55)
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_mat.roughness = 0.9

	var board_mat := StandardMaterial3D.new()
	board_mat.albedo_color = Color("FFE066")
	board_mat.roughness = 0.55
	board_mat.emission_enabled = true
	board_mat.emission = Color("D97706")
	board_mat.emission_energy_multiplier = 0.35

	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.11
	post_mesh.bottom_radius = 0.13
	post_mesh.height = 1.9
	post_mesh.radial_segments = 10
	post_mesh.rings = 1
	post_mesh.material = post_mat

	var board_mesh := BoxMesh.new()
	board_mesh.size = Vector3(1.9, 0.95, 0.10)
	board_mesh.material = board_mat

	# Continuous red hazard rail bars + inner warning ground stripe on all 4 sides
	var span := fence_off * 2.0
	var line_span := warn_line_off * 2.0
	var rail_defs := [
		[Vector3(0.0, 1.35, -fence_off), Vector3(span, 0.14, 0.12), Vector3(0.0, 0.015, -warn_line_off), Vector3(line_span, 0.02, 0.55)],
		[Vector3(0.0, 1.35, fence_off), Vector3(span, 0.14, 0.12), Vector3(0.0, 0.015, warn_line_off), Vector3(line_span, 0.02, 0.55)],
		[Vector3(-fence_off, 1.35, 0.0), Vector3(0.12, 0.14, span), Vector3(-warn_line_off, 0.015, 0.0), Vector3(0.55, 0.02, line_span)],
		[Vector3(fence_off, 1.35, 0.0), Vector3(0.12, 0.14, span), Vector3(warn_line_off, 0.015, 0.0), Vector3(0.55, 0.02, line_span)],
	]
	for rd in rail_defs:
		for ry in [0.75, 1.35]:
			var r_mi := MeshInstance3D.new()
			var r_bm := BoxMesh.new()
			r_bm.size = rd[1]
			r_bm.material = rail_mat
			r_mi.mesh = r_bm
			r_mi.position = Vector3(rd[0].x, ry, rd[0].z)
			perim.add_child(r_mi)
		var l_mi := MeshInstance3D.new()
		var l_bm := BoxMesh.new()
		l_bm.size = rd[3]
		l_bm.material = line_mat
		l_mi.mesh = l_bm
		l_mi.position = rd[2]
		perim.add_child(l_mi)

	# Posts every 48m + Warning Signboards around all 4 edges (fewer scene nodes)
	var step := 48.0 if area_size > 1000.0 else 24.0
	var coord := -fence_off
	var idx := 0
	while coord <= fence_off + 0.1:
		var edge_points := [
			[Vector3(coord, 0.0, -fence_off), 0.0],
			[Vector3(coord, 0.0, fence_off), 180.0],
			[Vector3(-fence_off, 0.0, coord), 90.0],
			[Vector3(fence_off, 0.0, coord), -90.0],
		]
		for ep in edge_points:
			var p_mi := MeshInstance3D.new()
			p_mi.mesh = post_mesh
			p_mi.visibility_range_end = 78.0
			p_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			p_mi.position = ep[0] + Vector3(0.0, 0.95, 0.0)
			perim.add_child(p_mi)
			if idx % 2 == 0 and absf(coord) < fence_off - 4.0:
				var sign_root := Node3D.new()
				sign_root.position = ep[0] + Vector3(0.0, 1.85, 0.0)
				sign_root.rotation_degrees.y = float(ep[1])
				perim.add_child(sign_root)

				var b_mi := MeshInstance3D.new()
				b_mi.mesh = board_mesh
				b_mi.visibility_range_end = 70.0
				b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				sign_root.add_child(b_mi)

				var lbl := Label3D.new()
				lbl.text = "TRESPASSING\nTURN BACK!"
				lbl.font_size = 34
				lbl.modulate = Color("9B111E")
				lbl.outline_modulate = Color.BLACK
				lbl.outline_size = 4
				lbl.visibility_range_end = 45.0
				lbl.position = Vector3(0.0, 0.0, 0.08)
				sign_root.add_child(lbl)
		coord += step
		idx += 1


func _make_group(group_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = group_name
	add_child(n)
	return n


func _load_models(names: Array) -> Array[PackedScene]:
	var out: Array[PackedScene] = []
	for n in names:
		var path: String = nature_path + str(n) + ".gltf"
		if ResourceLoader.exists(path):
			out.append(load(path))
		else:
			push_warning("world_builder: model not found: " + path)
	return out


func _is_clear_zone(pos: Vector3, sparse_house_zone: bool = true) -> bool:
	var d_spawn := Vector2(pos.x, pos.z).length()
	if d_spawn < clear_radius:
		return true
	var d_house := Vector2(pos.x - GameState.house_pos.x, pos.z - GameState.house_pos.z).length()
	if d_house < GameState.HOUSE_CLEAR_RADIUS:
		return true
	# Within 10m of the House, keep trees very sparse ("koi koi ho")
	if sparse_house_zone and d_house < 11.5:
		if rng.randf() > 0.10:
			return true
	var d_bench := Vector2(pos.x - GameState.bench_pos.x, pos.z - GameState.bench_pos.z).length()
	if d_bench < 2.2:
		return true
	return false


func _get_model_aabb(root: Node3D) -> AABB:
	var merged := AABB()
	var has_mesh := false
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var aabb := mi.mesh.get_aabb()
		var xform := Transform3D.IDENTITY
		var curr: Node = mi
		while curr != null and curr != root:
			if curr is Node3D:
				xform = (curr as Node3D).transform * xform
			curr = curr.get_parent()
		aabb = xform * aabb
		if not has_mesh:
			merged = aabb
			has_mesh = true
		else:
			merged = merged.merge(aabb)
	return merged


func _cell_key(p: Vector2) -> Vector2i:
	return Vector2i(int(floorf(p.x / HASH_CELL)), int(floorf(p.y / HASH_CELL)))


func _can_place_radius(pos: Vector3, radius: float, pad: float = 0.45) -> bool:
	var px := pos.x
	var pz := pos.z
	var ckx := int(floorf(px / HASH_CELL))
	var ckz := int(floorf(pz / HASH_CELL))
	var base_r := radius + pad
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var list: Array = _occupied.get(Vector2i(ckx + dx, ckz + dz), [])
			for item: Vector3 in list:
				var ddx := px - item.x
				var ddz := pz - item.y
				var min_d := base_r + item.z
				if (ddx * ddx + ddz * ddz) < (min_d * min_d):
					return false
	return true


func _register_occupied(pos: Vector3, radius: float) -> void:
	var ck := Vector2i(int(floorf(pos.x / HASH_CELL)), int(floorf(pos.z / HASH_CELL)))
	if not _occupied.has(ck):
		_occupied[ck] = []
	(_occupied[ck] as Array).append(Vector3(pos.x, pos.z, radius))


func _get_shared_cylinder(radius: float, height: float) -> CylinderShape3D:
	var rk := clampi(int(roundf(radius * 10.0)), 2, 40)
	var hk := clampi(int(roundf(height * 2.0)), 2, 40)
	var key := Vector2i(rk, hk)
	var cached = _trunk_shape_cache.get(key)
	if cached != null:
		return cached as CylinderShape3D
	var cyl := CylinderShape3D.new()
	cyl.radius = float(rk) * 0.1
	cyl.height = float(hk) * 0.5
	_trunk_shape_cache[key] = cyl
	return cyl


func get_green_tree_count() -> int:
	return _green_tree_records.size()


func get_green_tree_records() -> Array[Dictionary]:
	return _green_tree_records


func is_near_green_tree(world_pos: Vector3, radius: float) -> bool:
	var p := Vector2(world_pos.x, world_pos.z)
	var ck := _cell_key(p)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for tp: Vector2 in _green_tree_hash.get(Vector2i(ck.x + dx, ck.y + dz), []):
				if p.distance_to(tp) < radius:
					return true
	return false


func has_green_tree_in_front(world_pos: Vector3, fwd: Vector3, max_dist: float, half_arc: float) -> bool:
	var p := Vector2(world_pos.x, world_pos.z)
	var ck := _cell_key(p)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for tp: Vector2 in _green_tree_hash.get(Vector2i(ck.x + dx, ck.y + dz), []):
				var to := Vector3(tp.x - world_pos.x, 0.0, tp.y - world_pos.z)
				var d := to.length()
				if d <= max_dist and (d <= 1.3 or fwd.angle_to(to) <= half_arc):
					return true
	return false


func _extract_meshes(models: Array[PackedScene], radius_factor: float) -> Dictionary:
	var meshes: Array[Mesh] = []
	var radii: Array[float] = []
	var aabbs: Array[AABB] = []
	for ps in models:
		var inst := ps.instantiate() as Node3D
		var aabb := _get_model_aabb(inst)
		aabbs.append(aabb)
		var r := maxf(aabb.size.x, aabb.size.z) * radius_factor
		radii.append(maxf(r, 1.2))
		var found := inst.find_children("*", "MeshInstance3D", true, false)
		var m: Mesh = (found[0] as MeshInstance3D).mesh if not found.is_empty() else null
		meshes.append(m)
		inst.free()
	return {"meshes": meshes, "radii": radii, "aabbs": aabbs}


func _add_multimesh_sector(parent: Node3D, mesh: Mesh, xforms: Array[Transform3D],
		cast_shadow: GeometryInstance3D.ShadowCastingSetting, vis_end: float) -> void:
	if mesh == null or xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = cast_shadow
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 12.0
	parent.add_child(mmi)


func _scatter_grid(models: Array[PackedScene], cell_size: float, parent: Node3D,
		col_radius: float, col_height: float, scale_min: float, scale_max: float) -> void:
	if models.is_empty():
		return
	var info := _extract_meshes(models, 0.42)
	var meshes: Array[Mesh] = info["meshes"]
	var base_radii: Array[float] = info["radii"]
	var half := area_size * 0.5 - 4.0
	var jitter := cell_size * 0.20
	var cols := int(floor((half * 2.0) / cell_size))
	var sector_size := 64.0
	var sector_batches := {} ## Vector2i -> {model_idx: Array[Transform3D]}
	var sector_trunks := {}  ## Vector2i -> Array[{pos, r, h}]
	var spawn_pt := GameState.l2_start_pos if GameState.current_level == 2 else Vector3.ZERO
	_pending_trunk_sectors.clear()

	for gx in cols:
		var cx := -half + (float(gx) + 0.5) * cell_size
		for gz in cols:
			var cz := -half + (float(gz) + 0.5) * cell_size
			var pos := Vector3(cx + rng.randf_range(-jitter, jitter), 0.0, cz + rng.randf_range(-jitter, jitter))
			if _is_clear_zone(pos, true):
				continue

			var midx := rng.randi() % models.size()
			var s := rng.randf_range(0.46, 0.62) if base_radii[midx] > 4.0 else rng.randf_range(scale_min, scale_max)
			var footprint_r := base_radii[midx] * s

			if not _can_place_radius(pos, footprint_r, 0.35):
				continue

			_register_occupied(pos, footprint_r)
			var p2 := Vector2(pos.x, pos.z)
			var hkey := Vector2i(int(floorf(p2.x / HASH_CELL)), int(floorf(p2.y / HASH_CELL)))
			if not _green_tree_hash.has(hkey):
				_green_tree_hash[hkey] = []
			(_green_tree_hash[hkey] as Array).append(p2)
			_green_tree_records.append({"pos": pos, "r": footprint_r})

			var rot_y := rng.randf() * TAU
			var xform := Transform3D(Basis(Vector3.UP, rot_y).scaled(Vector3.ONE * s), pos)
			var skey := Vector2i(int(floorf(pos.x / sector_size)), int(floorf(pos.z / sector_size)))
			if not sector_batches.has(skey):
				sector_batches[skey] = {}
				sector_trunks[skey] = []
			if not sector_batches[skey].has(midx):
				sector_batches[skey][midx] = [] as Array[Transform3D]
			(sector_batches[skey][midx] as Array[Transform3D]).append(xform)
			(sector_trunks[skey] as Array).append({"pos": pos, "r": maxf(col_radius * s, 0.35), "h": col_height * s})

	# Create batched MultiMeshInstance3D visuals + build immediate trunk physics near Spawn (stream distant sectors smoothly!)
	for skey: Vector2i in sector_batches:
		var sector_node := Node3D.new()
		sector_node.name = "Sector_%d_%d" % [skey.x, skey.y]
		var by_model: Dictionary = sector_batches[skey]
		var tree_shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if area_size > 1000.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var tree_vis := 68.0 if area_size > 1000.0 else 95.0
		for midx: int in by_model:
			_add_multimesh_sector(sector_node, meshes[midx], by_model[midx], tree_shadow, tree_vis)
		parent.add_child(sector_node)
		var scx := (float(skey.x) + 0.5) * sector_size
		var scz := (float(skey.y) + 0.5) * sector_size
		var dist_spawn := Vector2(scx - spawn_pt.x, scz - spawn_pt.z).length()
		if dist_spawn <= 260.0 or GameState.current_level != 2:
			_attach_trunk_body(sector_node, sector_trunks[skey])
		else:
			_pending_trunk_sectors.append({"sector_node": sector_node, "trunks": sector_trunks[skey]})
	if not _pending_trunk_sectors.is_empty():
		set_process(true)


func _scatter(models: Array[PackedScene], count: int, parent: Node3D,
		col_mode: String, col_radius: float, col_height: float,
		scale_min: float, scale_max: float, resource_kind: String = "",
		min_spacing: float = 0.0, sparse_house_zone: bool = true,
		footprint_factor: float = 0.0) -> void:
	if models.is_empty():
		return
	var info: Dictionary = _extract_meshes(models, footprint_factor) if footprint_factor > 0.0 else _extract_meshes(models, 0.25)
	var meshes: Array[Mesh] = info["meshes"]
	var base_radii: Array[float] = info["radii"]
	var model_aabbs: Array[AABB] = info["aabbs"]
	var half := area_size * 0.5 - 4.0
	var placed: Array[Dictionary] = []
	var attempts := 0
	var max_attempts := count * 6
	var min_sp_sq := min_spacing * min_spacing
	while placed.size() < count and attempts < max_attempts:
		attempts += 1
		var pos := Vector3(rng.randf_range(-half, half), 0.0, rng.randf_range(-half, half))
		if _is_clear_zone(pos, sparse_house_zone):
			continue
		if min_spacing > 0.0:
			if (pos.x * pos.x + pos.z * pos.z) < 144.0:
				continue
			var too_close := false
			for prev in placed:
				var ppos: Vector3 = prev["pos"]
				var ddx := pos.x - ppos.x
				var ddz := pos.z - ppos.z
				if (ddx * ddx + ddz * ddz) < min_sp_sq:
					too_close = true
					break
			if too_close:
				continue
		var midx := rng.randi() % models.size()
		var s := rng.randf_range(scale_min, scale_max)
		var fr := (base_radii[midx] * s) if footprint_factor > 0.0 else 0.0
		if fr > 0.0:
			if not _can_place_radius(pos, fr, 0.4):
				continue
			_register_occupied(pos, fr)
		placed.append({"pos": pos, "midx": midx, "s": s, "fr": fr})

	# Fast MultiMeshInstance3D batching for decorative non-colliding plants
	if col_mode == "none":
		var sector_size := 80.0
		var plant_batches := {} ## Vector2i -> {model_idx: Array[Transform3D]}
		for item in placed:
			var pos: Vector3 = item["pos"]
			var midx: int = int(item["midx"])
			var s: float = float(item["s"])
			var rot_y := rng.randf_range(0.0, TAU)
			var skey := Vector2i(int(floorf(pos.x / sector_size)), int(floorf(pos.z / sector_size)))
			if not plant_batches.has(skey):
				plant_batches[skey] = {}
			if not plant_batches[skey].has(midx):
				plant_batches[skey][midx] = [] as Array[Transform3D]
			(plant_batches[skey][midx] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, rot_y).scaled(Vector3.ONE * s), pos))
		for skey: Vector2i in plant_batches:
			var sn := Node3D.new()
			sn.name = "PlantSector_%d_%d" % [skey.x, skey.y]
			parent.add_child(sn)
			var by_m: Dictionary = plant_batches[skey]
			var plant_vis := 28.0 if area_size > 1000.0 else 50.0
			for midx: int in by_m:
				_add_multimesh_sector(sn, meshes[midx], by_m[midx], GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, plant_vis)
		return

	var placed_idx := 0
	for item in placed:
		var pos: Vector3 = item["pos"]
		var model_idx: int = int(item["midx"])
		var s: float = float(item["s"])
		var rot_y := rng.randf_range(0.0, TAU)
		var res_id := ""
		if resource_kind != "":
			res_id = "%s_%d" % [resource_kind, placed_idx]
			placed_idx += 1
			if GameState.depleted_ids.has(res_id):
				continue

		var model: Node3D = models[model_idx].instantiate()
		var holder: Node3D

		if col_mode == "cylinder":
			var body := StaticBody3D.new()
			body.collision_layer = 2
			body.collision_mask = 0
			var cs := CollisionShape3D.new()
			var cyl := _get_shared_cylinder(maxf(col_radius * s, 0.35), col_height * s)
			cs.shape = cyl
			cs.position.y = cyl.height * 0.5
			model.scale = Vector3.ONE * s
			body.add_child(cs)
			body.add_child(model)
			body.set_meta("footprint_r", float(item["fr"]))
			holder = body
		elif col_mode == "aabb":
			var body := StaticBody3D.new()
			body.collision_layer = 2
			body.collision_mask = 0
			var aabb := model_aabbs[model_idx]
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(
				maxf(aabb.size.x * s * 0.9, 0.7),
				maxf(aabb.size.y * s * 0.95, 0.8),
				maxf(aabb.size.z * s * 0.9, 0.7)
			)
			cs.shape = box
			cs.position = aabb.get_center() * s
			model.scale = Vector3.ONE * s
			body.add_child(cs)
			body.add_child(model)
			holder = body
		else:
			model.scale = Vector3.ONE * s
			holder = model

		if resource_kind != "" and holder is StaticBody3D:
			holder.set_script(ResourceNodeScript)
			holder.set("kind", resource_kind)
			holder.set("max_hp", 5)
			holder.set("node_id", res_id)
		elif col_mode == "cylinder" and holder is StaticBody3D:
			holder.add_to_group("green_trees")

		holder.position = pos
		holder.rotation.y = rot_y
		if area_size > 1000.0:
			for c in model.find_children("*", "GeometryInstance3D", true, false):
				var gi := c as GeometryInstance3D
				if gi != null:
					gi.visibility_range_end = 46.0
					if col_mode == "aabb":
						gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(holder)


func _scatter_pebbles(models: Array[PackedScene], count: int, parent: Node3D) -> void:
	if models.is_empty():
		return
	var half := area_size * 0.5 - 8.0
	for i in count:
		var pos: Vector3
		if i < 12:
			var angle := (float(i) / 12.0) * TAU + rng.randf_range(-0.25, 0.25)
			var dist := rng.randf_range(7.0, 28.0)
			pos = Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		else:
			pos = Vector3(rng.randf_range(-half, half), 0.0, rng.randf_range(-half, half))

		if Vector2(pos.x - GameState.house_pos.x, pos.z - GameState.house_pos.z).length() < 4.0:
			continue
		var model_idx := rng.randi() % models.size()
		var rot_y := rng.randf_range(0.0, TAU)
		var peb_id := "pebble_%d" % i
		if GameState.depleted_ids.has(peb_id):
			continue

		var holder := Node3D.new()
		holder.set_script(PebblePickupScript)
		holder.set("resource_type", "stone")
		holder.set("node_id", peb_id)
		var model: Node3D = models[model_idx].instantiate()
		model.scale = Vector3.ONE * 1.45
		holder.add_child(model)
		holder.position = pos
		holder.rotation.y = rot_y
		if area_size > 1000.0:
			for c in model.find_children("*", "GeometryInstance3D", true, false):
				var gi := c as GeometryInstance3D
				if gi != null:
					gi.visibility_range_end = 36.0
					gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(holder)


func _scatter_wood_pickups(count: int, parent: Node3D) -> void:
	var wood_paths := [
		GameState.VILLAGE_DIR + "mdvl_village_beam_01.glb",
		"res://assets/Characters/Environment/glTF/Pallet_Broken.gltf",
	]
	var loaded: Array[PackedScene] = []
	for wp: String in wood_paths:
		if ResourceLoader.exists(wp):
			var ps := load(wp) as PackedScene
			if ps != null:
				loaded.append(ps)
	if loaded.is_empty():
		return

	var half := area_size * 0.5 - 8.0
	for i in count:
		var pos: Vector3
		if i < 10:
			var angle := (float(i) / 10.0) * TAU + rng.randf_range(-0.25, 0.25)
			var dist := rng.randf_range(6.5, 28.0)
			pos = Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		else:
			pos = Vector3(rng.randf_range(-half, half), 0.0, rng.randf_range(-half, half))

		if Vector2(pos.x - GameState.house_pos.x, pos.z - GameState.house_pos.z).length() < 4.0:
			continue
		var model_idx := rng.randi() % loaded.size()
		var rot_y := rng.randf_range(0.0, TAU)
		var wid := "wood_drop_%d" % i
		if GameState.depleted_ids.has(wid):
			continue

		var holder := Node3D.new()
		holder.set_script(PebblePickupScript)
		holder.set("resource_type", "wood")
		holder.set("node_id", wid)
		var model: Node3D = loaded[model_idx].instantiate()
		if model_idx == 0:
			# mdvl_village_beam_01.glb is 2m wide along +X; center & scale to ~1.1m log
			model.scale = Vector3.ONE * 0.55
			model.position = Vector3(-0.55, 0.02, 0.0)
		else:
			model.scale = Vector3.ONE * 0.72
		holder.add_child(model)
		holder.position = pos
		holder.rotation.y = rot_y
		if area_size > 1000.0:
			for c in model.find_children("*", "GeometryInstance3D", true, false):
				var gi := c as GeometryInstance3D
				if gi != null:
					gi.visibility_range_end = 36.0
					gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(holder)


func _build_grass_patches() -> void:
	var sh_p := "res://assets/final assets/shaderSTYLIZEDGRASS/grass.gdshader"
	var m1_p := "res://assets/final assets/stylizedGrassMeshes/grass.glb"
	var m2_p := "res://assets/final assets/stylizedGrassMeshes/grass2.glb"
	if not ResourceLoader.exists(sh_p) or not ResourceLoader.exists(m1_p) or not ResourceLoader.exists(m2_p):
		return

	var meshes: Array[Mesh] = []
	for gp: String in [m1_p, m2_p]:
		var ps := load(gp) as PackedScene
		if ps != null:
			var inst := ps.instantiate()
			for ch in inst.find_children("*", "MeshInstance3D", true, false):
				var mi := ch as MeshInstance3D
				if mi != null and mi.mesh != null:
					meshes.append(mi.mesh)
					break
			inst.free()
	if meshes.size() < 2:
		return

	var noise_fn := FastNoiseLite.new()
	noise_fn.seed = int(rng.randi())
	noise_fn.frequency = 0.025
	var n_img := noise_fn.get_image(128, 128, false, false, false)
	var n_tex := ImageTexture.create_from_image(n_img)

	var gmat := ShaderMaterial.new()
	gmat.shader = load(sh_p) as Shader
	var is_l2 := area_size > 1000.0
	gmat.set_shader_parameter("color", Color("527D38") if is_l2 else Color("6CA642"))
	gmat.set_shader_parameter("color2", Color("21381B") if is_l2 else Color("2C5220"))
	gmat.set_shader_parameter("noise", n_tex)
	gmat.set_shader_parameter("noiseScale", 22.0)

	var grass_script := preload("grass_field.gd")
	var grass_root := Node3D.new()
	grass_root.name = "StylizedGrass"
	grass_root.set_script(grass_script)
	add_child(grass_root)
	grass_root.call("setup", self, area_size, meshes[0], meshes[1], gmat)

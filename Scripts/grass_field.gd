extends Node3D
## World-locked streaming dense grass carpet covering the entire map from player's feet out to 64m horizon.

const GameState = preload("game_state.gd")

const NEAR_STEP := 1.25
const NEAR_RADIUS := 18 ## 0..22.5m dense foreground grass around hero/viewer
const FAR_STEP := 3.20
const FAR_RADIUS := 20 ## 21..64m wide distant grass horizon so grass stretches far past trees
const REBUILD_STEP := 4.40

var world_builder: Node = null
var half_extent := 170.0
var is_level2 := false
var wide_mmi: MultiMeshInstance3D = null
var tuft_mmi: MultiMeshInstance3D = null
var far_mmi: MultiMeshInstance3D = null
var _last_chunk := Vector2i(999999, 999999)
var _near_max := (NEAR_RADIUS * 2 + 1) * (NEAR_RADIUS * 2 + 1)
var _far_max := (FAR_RADIUS * 2 + 1) * (FAR_RADIUS * 2 + 1)


func setup(wb: Node, area_sz: float, wide_mesh: Mesh, tuft_mesh: Mesh, mat: Material) -> void:
	world_builder = wb
	half_extent = area_sz * 0.5 - 6.0
	is_level2 = area_sz > 1000.0

	var big_aabb := AABB(Vector3(-area_sz, -5.0, -area_sz), Vector3(area_sz * 2.0, 20.0, area_sz * 2.0))

	wide_mmi = _make_mmi("GrassWide", wide_mesh, mat, big_aabb, _near_max)
	tuft_mmi = _make_mmi("GrassTufts", tuft_mesh, mat, big_aabb, _near_max)
	far_mmi = _make_mmi("GrassFar", wide_mesh, mat, big_aabb, _far_max)
	add_child(wide_mmi)
	add_child(tuft_mmi)
	add_child(far_mmi)

	var init_pos := Vector3(-760.0, 0.0, 760.0) if is_level2 else Vector3.ZERO
	_rebuild_around(init_pos)


func _make_mmi(node_name: String, mesh: Mesh, mat: Material, aabb: AABB, max_cnt: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = max_cnt
	mm.visible_instance_count = 0

	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mmi.custom_aabb = aabb
	return mmi


func _process(_delta: float) -> void:
	var center := _get_viewer_pos()
	var chunk := Vector2i(int(floor(center.x / REBUILD_STEP)), int(floor(center.z / REBUILD_STEP)))
	if chunk != _last_chunk:
		_last_chunk = chunk
		_rebuild_around(Vector3(float(chunk.x) * REBUILD_STEP, 0.0, float(chunk.y) * REBUILD_STEP))


func force_refresh_at(pos: Vector3) -> void:
	_last_chunk = Vector2i(int(floor(pos.x / REBUILD_STEP)), int(floor(pos.z / REBUILD_STEP)))
	_rebuild_around(pos)


func _get_viewer_pos() -> Vector3:
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam != null:
		return cam.global_position
	var hero := get_tree().get_first_node_in_group("player") as Node3D
	if hero != null:
		return hero.global_position
	return Vector3.ZERO


func _is_grass_blocked(wx: float, wz: float) -> bool:
	if is_level2:
		var cp := GameState.l2_castle_pos
		if absf(wx - cp.x) < 11.5 and wz > cp.z - 15.0 and wz < cp.z + 27.0:
			return true
		var tp := GameState.l2_teacher_pos
		if absf(wx - tp.x) < 5.0 and wz > tp.z - 11.2 and wz < tp.z + 3.8:
			return true
		var sb := GameState.l2_start_pos + Vector3(-2.8, 0.0, -2.5)
		if (wx - sb.x) * (wx - sb.x) + (wz - sb.z) * (wz - sb.z) < 4.0:
			return true
		for op: Vector3 in GameState.l2_outpost_positions:
			var dx := wx - op.x
			var dz := wz - op.z
			if (dx * dx + dz * dz) < 17.64:
				return true
		return false
	else:
		var hp := GameState.house_pos
		if (wx - hp.x) * (wx - hp.x) + (wz - hp.z) * (wz - hp.z) < 14.44:
			return true
		var bp := GameState.bench_pos
		if (wx - bp.x) * (wx - bp.x) + (wz - bp.z) * (wz - bp.z) < 3.24:
			return true
		return false


func _rebuild_around(center: Vector3) -> void:
	if wide_mmi == null or tuft_mmi == null or far_mmi == null:
		return

	# 1. Near Dense Carpet (0..22.5m right from hero's feet!)
	var cx := int(round(center.x / NEAR_STEP))
	var cz := int(round(center.z / NEAR_STEP))
	var near_r := float(NEAR_RADIUS) * NEAR_STEP
	var near_r_sq := near_r * near_r

	var wide_mm := wide_mmi.multimesh
	var tuft_mm := tuft_mmi.multimesh
	var wide_cnt := 0
	var tuft_cnt := 0

	for dx in range(-NEAR_RADIUS, NEAR_RADIUS + 1):
		for dz in range(-NEAR_RADIUS, NEAR_RADIUS + 1):
			var ix := cx + dx
			var iz := cz + dz
			var h := ((ix * 73856093) ^ (iz * 19349663) ^ 0x5bd1e995) & 0x7fffffff
			var jx := (float(h & 255) / 255.0 - 0.5) * NEAR_STEP * 0.85
			var jz := (float((h >> 8) & 255) / 255.0 - 0.5) * NEAR_STEP * 0.85
			var wx := float(ix) * NEAR_STEP + jx
			var wz := float(iz) * NEAR_STEP + jz
			if absf(wx) > half_extent or absf(wz) > half_extent:
				continue
			var ddx := wx - center.x
			var ddz := wz - center.z
			if (ddx * ddx + ddz * ddz) > near_r_sq:
				continue
			if _is_grass_blocked(wx, wz):
				continue

			var pos := Vector3(wx, 0.0, wz)
			var yaw := (float((h >> 16) & 255) / 255.0) * TAU
			var svar := 0.85 + (float((h >> 24) & 63) / 63.0) * 0.34
			var b := Basis(Vector3.UP, yaw)
			if (h & 7) < 5:
				if wide_cnt < _near_max:
					b = b.scaled(Vector3(0.80 * svar, 0.22 * svar, 0.80 * svar))
					wide_mm.set_instance_transform(wide_cnt, Transform3D(b, pos))
					wide_cnt += 1
			else:
				if tuft_cnt < _near_max:
					b = b.scaled(Vector3(1.55 * svar, 0.52 * svar, 1.55 * svar))
					tuft_mm.set_instance_transform(tuft_cnt, Transform3D(b, pos))
					tuft_cnt += 1

	wide_mm.visible_instance_count = wide_cnt
	tuft_mm.visible_instance_count = tuft_cnt

	# 2. Far Horizon Grass Ring (21m..64m so distant forest floor looks green & grassy!)
	var fx := int(round(center.x / FAR_STEP))
	var fz := int(round(center.z / FAR_STEP))
	var far_min_sq := (near_r - 1.8) * (near_r - 1.8)
	var far_r := float(FAR_RADIUS) * FAR_STEP
	var far_r_sq := far_r * far_r
	var far_mm := far_mmi.multimesh
	var far_cnt := 0

	for dx in range(-FAR_RADIUS, FAR_RADIUS + 1):
		for dz in range(-FAR_RADIUS, FAR_RADIUS + 1):
			var ix := fx + dx
			var iz := fz + dz
			var h := ((ix * 83492791) ^ (iz * 2971215073) ^ 0x1b873593) & 0x7fffffff
			var jx := (float(h & 255) / 255.0 - 0.5) * FAR_STEP * 0.85
			var jz := (float((h >> 8) & 255) / 255.0 - 0.5) * FAR_STEP * 0.85
			var wx := float(ix) * FAR_STEP + jx
			var wz := float(iz) * FAR_STEP + jz
			if absf(wx) > half_extent or absf(wz) > half_extent:
				continue
			var ddx := wx - center.x
			var ddz := wz - center.z
			var dsq := ddx * ddx + ddz * ddz
			if dsq < far_min_sq or dsq > far_r_sq:
				continue
			if _is_grass_blocked(wx, wz):
				continue

			if far_cnt < _far_max:
				var yaw := (float((h >> 16) & 255) / 255.0) * TAU
				var svar := 0.90 + (float((h >> 24) & 63) / 63.0) * 0.35
				var b := Basis(Vector3.UP, yaw).scaled(Vector3(1.18 * svar, 0.25 * svar, 1.18 * svar))
				far_mm.set_instance_transform(far_cnt, Transform3D(b, Vector3(wx, 0.0, wz)))
				far_cnt += 1

	far_mm.visible_instance_count = far_cnt

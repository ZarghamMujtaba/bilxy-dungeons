extends RefCounted
## Lightweight 3D visual effects powered by brackeys_vfx_bundle sprites & sprite sheets.
## Use with: const VfxHelper = preload("vfx_helper.gd")

const VFX_ALPHA_DIR := "res://assets/brackeys_vfx_bundle/brackeys_vfx_bundle/particles/alpha/"
const VFX_SHEET_DIR := "res://assets/brackeys_vfx_bundle/brackeys_vfx_bundle/predrawn/"
const VFX_FLIPBOOK_DIR := "res://assets/brackeys_vfx_bundle/brackeys_vfx_bundle/flipbooks/"

static var _tex_cache := {}
static var _mat_cache := {}


static func _get_tex(path: String) -> Texture2D:
	var cached = _tex_cache.get(path)
	if cached != null:
		return cached as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var t := load(path) as Texture2D
	if t != null:
		_tex_cache[path] = t
	return t


static func spawn_burst(parent: Node, world_pos: Vector3, color: Color, count: int = 10, speed: float = 4.0, sprite_name: String = "spark_02_a.png", additive: bool = true) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = mini(count, 14)
	p.lifetime = 0.42
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed * 1.1
	p.gravity = Vector3(0.0, -9.5, 0.0)
	p.scale_amount_min = 0.75
	p.scale_amount_max = 1.35

	var tex := _get_tex(VFX_ALPHA_DIR + sprite_name)
	if tex != null:
		var qm := QuadMesh.new()
		qm.size = Vector2(0.36, 0.36)
		var key := "%s|%d|%s" % [sprite_name, int(additive), color.to_html()]
		var mat := _mat_cache.get(key) as StandardMaterial3D
		if mat == null:
			mat = StandardMaterial3D.new()
			mat.albedo_texture = tex
			mat.albedo_color = color
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			mat.billboard_keep_scale = true
			if additive:
				mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_mat_cache[key] = mat
		qm.material = mat
		p.mesh = qm
	else:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.11, 0.11, 0.11)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.85
		mesh.material = mat
		p.mesh = mesh

	parent.add_child(p)
	p.global_position = world_pos
	p.emitting = true
	p.finished.connect(p.queue_free)


static func _get_sheet_tex(sheet_file: String) -> Texture2D:
	if sheet_file.ends_with(".tga"):
		var fb := _get_tex(VFX_FLIPBOOK_DIR + sheet_file)
		if fb != null:
			return fb
	var t := _get_tex(VFX_SHEET_DIR + sheet_file)
	if t != null:
		return t
	return _get_tex(VFX_FLIPBOOK_DIR + sheet_file)


static func spawn_sheet_fx(parent: Node, world_pos: Vector3, sheet_file: String, cols: int, rows: int,
		tint: Color = Color.WHITE, size_m: float = 2.2, duration: float = 0.45, loop: bool = false) -> Sprite3D:
	if parent == null or not is_instance_valid(parent):
		return null
	var tex := _get_sheet_tex(sheet_file)
	if tex == null:
		return null
	var spr := Sprite3D.new()
	spr.texture = tex
	spr.hframes = cols
	spr.vframes = rows
	spr.frame = 0
	spr.modulate = tint
	spr.shaded = false
	spr.double_sided = true
	spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	var frame_px_w := maxf(float(tex.get_width()) / float(cols), 1.0)
	spr.pixel_size = size_m / frame_px_w
	parent.add_child(spr)
	spr.global_position = world_pos

	var total_frames := maxi(cols * rows - 1, 1)
	var tw := spr.create_tween()
	if loop:
		tw.set_loops()
	tw.tween_property(spr, "frame", total_frames, duration).from(0)
	if not loop:
		tw.tween_callback(spr.queue_free)
	return spr


static func spawn_slash_fx(parent: Node, world_pos: Vector3, fwd: Vector3, tint: Color = Color.WHITE, size_m: float = 1.9, sprite_file: String = "slash_02_a.png") -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var tex := _get_tex(VFX_ALPHA_DIR + sprite_file)
	if tex == null:
		return
	var spr := Sprite3D.new()
	spr.texture = tex
	spr.modulate = Color(tint.r, tint.g, tint.b, 0.92)
	spr.shaded = false
	spr.double_sided = true
	spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	spr.pixel_size = size_m / maxf(float(tex.get_width()), 1.0)
	parent.add_child(spr)
	spr.global_position = world_pos + fwd * 0.25
	var tw := spr.create_tween().set_parallel(true)
	tw.tween_property(spr, "scale", Vector3.ONE * 1.28, 0.16).from(Vector3.ONE * 0.72)
	tw.tween_property(spr, "modulate:a", 0.0, 0.18).set_delay(0.05)
	tw.chain().tween_callback(spr.queue_free)


static func shake_node(node: Node3D, strength: float = 0.08) -> void:
	if node == null or not is_instance_valid(node):
		return
	var orig_rot := node.rotation
	var tw := node.create_tween()
	tw.tween_property(node, "rotation:z", orig_rot.z + strength, 0.04)
	tw.tween_property(node, "rotation:z", orig_rot.z - strength * 0.8, 0.05)
	tw.tween_property(node, "rotation:z", orig_rot.z, 0.06)


static func attach_looping_flipbook(parent: Node3D, local_pos: Vector3, sheet_file: String, cols: int, rows: int,
		tint: Color = Color.WHITE, size_m: float = 1.6, duration: float = 0.9) -> Sprite3D:
	if parent == null or not is_instance_valid(parent):
		return null
	var tex := _get_sheet_tex(sheet_file)
	if tex == null:
		return null
	var spr := Sprite3D.new()
	spr.texture = tex
	spr.hframes = cols
	spr.vframes = rows
	spr.frame = 0
	spr.modulate = tint
	spr.shaded = false
	spr.double_sided = true
	spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	spr.pixel_size = size_m / maxf(float(tex.get_width()) / float(cols), 1.0)
	spr.position = local_pos
	parent.add_child(spr)
	var tw := spr.create_tween()
	tw.set_loops()
	tw.tween_property(spr, "frame", maxi(cols * rows - 1, 1), duration).from(0)
	return spr


static func spawn_ground_ring(parent: Node, world_pos: Vector3, sprite_name: String, tint: Color = Color.WHITE,
		size_m: float = 2.4, duration: float = 0.55) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var tex := _get_tex(VFX_ALPHA_DIR + sprite_name)
	if tex == null:
		return
	var spr := Sprite3D.new()
	spr.texture = tex
	spr.modulate = tint
	spr.shaded = false
	spr.double_sided = true
	spr.rotation_degrees.x = -90.0
	spr.pixel_size = size_m / maxf(float(tex.get_width()), 1.0)
	parent.add_child(spr)
	spr.global_position = Vector3(world_pos.x, world_pos.y + 0.06, world_pos.z)
	var tw := spr.create_tween().set_parallel(true)
	tw.tween_property(spr, "scale", Vector3.ONE * 1.35, duration).from(Vector3.ONE * 0.45)
	tw.tween_property(spr, "rotation_degrees:y", 140.0, duration)
	tw.tween_property(spr, "modulate:a", 0.0, duration * 0.65).set_delay(duration * 0.35)
	tw.chain().tween_callback(spr.queue_free)

extends RefCounted
## Builds clean 3D meshes for tools (Hammer, Pickaxe, Torch) and the Crafting Bench,
## aligned to the character skeleton's native weapon grip (+Z forward from hand bone).
## Use with: const ToolVisuals = preload("tool_visuals.gd")

const GameState = preload("game_state.gd")
const PPS_DIR := "res://assets/PPs_Dungeon_LowPoly_AssetPack_Demo/PPs_Dungeon_LowPoly_AssetPack_Demo/fbx Files/"
const FIRE_SWORD_TEX := "res://assets/fire_sword_free_pack/fire_sword_1.png"
const VFX_DIR := "res://assets/brackeys_vfx_bundle/"


static func _mat(col: Color, metallic: float = 0.0, roughness: float = 0.75, emission_col: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = roughness
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission_col
		m.emission_energy_multiplier = emission_energy
	return m


static func create_axe_mesh() -> Node3D:
	var root := Node3D.new()
	root.name = "ToolAxe"
	var path := "res://assets/Characters/Weapons/glTF/Axe.gltf"
	if ResourceLoader.exists(path):
		var ps := load(path) as PackedScene
		if ps != null:
			var inst := ps.instantiate() as Node3D
			inst.scale = Vector3.ONE * 0.78
			inst.position = Vector3(0.0, 0.0, 0.16)
			inst.rotation_degrees = Vector3(18.0, 0.0, -90.0)
			root.add_child(inst)
			return root

	var handle := MeshInstance3D.new()
	var h_cyl := CylinderMesh.new()
	h_cyl.top_radius = 0.028
	h_cyl.bottom_radius = 0.032
	h_cyl.height = 0.75
	h_cyl.material = _mat(Color("7A4B2A"), 0.0, 0.85)
	handle.mesh = h_cyl
	handle.rotation_degrees.x = 90.0
	handle.position = Vector3(0.0, 0.0, 0.30)
	root.add_child(handle)

	var head := MeshInstance3D.new()
	var h_box := BoxMesh.new()
	h_box.size = Vector3(0.05, 0.24, 0.16)
	h_box.material = _mat(Color("9AA7B5"), 0.85, 0.3)
	head.mesh = h_box
	head.position = Vector3(0.0, 0.08, 0.62)
	root.add_child(head)
	return root


static func create_hammer_mesh() -> Node3D:
	var root := Node3D.new()
	root.name = "ToolHammer"

	# Handle along +Z (matches Axe.gltf orientation in Characters_*.gltf)
	var handle := MeshInstance3D.new()
	var h_cyl := CylinderMesh.new()
	h_cyl.top_radius = 0.032
	h_cyl.bottom_radius = 0.036
	h_cyl.height = 0.72
	h_cyl.material = _mat(Color("7A4B2A"), 0.0, 0.85)
	handle.mesh = h_cyl
	handle.rotation_degrees.x = 90.0
	handle.position = Vector3(0.0, 0.0, 0.28)
	root.add_child(handle)

	var head := MeshInstance3D.new()
	var h_box := BoxMesh.new()
	h_box.size = Vector3(0.18, 0.30, 0.16)
	h_box.material = _mat(Color("747E8A"), 0.75, 0.32)
	head.mesh = h_box
	head.position = Vector3(0.0, 0.0, 0.62)
	root.add_child(head)

	return root


static func create_pickaxe_mesh() -> Node3D:
	var root := Node3D.new()
	root.name = "ToolPickaxe"

	var handle := MeshInstance3D.new()
	var h_cyl := CylinderMesh.new()
	h_cyl.top_radius = 0.03
	h_cyl.bottom_radius = 0.034
	h_cyl.height = 0.78
	h_cyl.material = _mat(Color("7A4B2A"), 0.0, 0.85)
	handle.mesh = h_cyl
	handle.rotation_degrees.x = 90.0
	handle.position = Vector3(0.0, 0.0, 0.30)
	root.add_child(handle)

	var collar := MeshInstance3D.new()
	var c_box := BoxMesh.new()
	c_box.size = Vector3(0.11, 0.14, 0.11)
	c_box.material = _mat(Color("5A626B"), 0.75, 0.35)
	collar.mesh = c_box
	collar.position = Vector3(0.0, 0.0, 0.64)
	root.add_child(collar)

	var metal_mat := _mat(Color("9AA7B5"), 0.85, 0.28)
	for side in [-1.0, 1.0]:
		var blade := MeshInstance3D.new()
		var b_prism := BoxMesh.new()
		b_prism.size = Vector3(0.055, 0.26, 0.065)
		b_prism.material = metal_mat
		blade.mesh = b_prism
		blade.position = Vector3(0.0, side * 0.16, 0.62)
		blade.rotation_degrees.x = -side * 16.0
		root.add_child(blade)

	return root


static func create_torch_mesh() -> Dictionary:
	var root := Node3D.new()
	root.name = "ToolTorch"

	var stick := MeshInstance3D.new()
	var s_cyl := CylinderMesh.new()
	s_cyl.top_radius = 0.038
	s_cyl.bottom_radius = 0.028
	s_cyl.height = 0.60
	s_cyl.material = _mat(Color("663D1F"), 0.0, 0.9)
	stick.mesh = s_cyl
	stick.rotation_degrees.x = 90.0
	stick.position = Vector3(0.0, 0.0, 0.24)
	root.add_child(stick)

	var wrap := MeshInstance3D.new()
	var w_cyl := CylinderMesh.new()
	w_cyl.top_radius = 0.055
	w_cyl.bottom_radius = 0.045
	w_cyl.height = 0.12
	w_cyl.material = _mat(Color("3B2A1E"), 0.0, 0.95)
	wrap.mesh = w_cyl
	wrap.rotation_degrees.x = 90.0
	wrap.position = Vector3(0.0, 0.0, 0.50)
	root.add_child(wrap)

	var flame := MeshInstance3D.new()
	var f_sphere := SphereMesh.new()
	f_sphere.radius = 0.085
	f_sphere.height = 0.18
	f_sphere.material = _mat(Color("FFAA33"), 0.0, 0.2, Color("FF7711"), 3.5)
	flame.mesh = f_sphere
	flame.position = Vector3(0.0, 0.0, 0.60)
	root.add_child(flame)

	var particles := CPUParticles3D.new()
	particles.amount = 10
	particles.lifetime = 0.50
	particles.direction = Vector3(0.0, 1.0, 0.0)
	particles.spread = 20.0
	particles.initial_velocity_min = 0.6
	particles.initial_velocity_max = 1.2
	particles.gravity = Vector3(0.0, 0.8, 0.0)
	var flame_tex_p := "res://assets/brackeys_vfx_bundle/brackeys_vfx_bundle/particles/alpha/flame_02_a.png"
	if ResourceLoader.exists(flame_tex_p):
		var qm := QuadMesh.new()
		qm.size = Vector2(0.24, 0.24)
		var qmat := StandardMaterial3D.new()
		qmat.albedo_texture = load(flame_tex_p) as Texture2D
		qmat.albedo_color = Color("FFAA33")
		qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		qmat.billboard_keep_scale = true
		qmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		qm.material = qmat
		particles.mesh = qm
	else:
		var pmesh := BoxMesh.new()
		pmesh.size = Vector3(0.05, 0.05, 0.05)
		pmesh.material = _mat(Color("FF9922"), 0.0, 0.4, Color("FF5500"), 2.5)
		particles.mesh = pmesh
	particles.position = Vector3(0.0, 0.0, 0.62)
	root.add_child(particles)

	var light := OmniLight3D.new()
	light.light_color = Color("FF9F4A")
	light.light_energy = 3.2
	light.omni_range = 16.0
	light.omni_attenuation = 1.1
	light.shadow_enabled = false
	light.position = Vector3(0.0, 0.0, 0.72)
	root.add_child(light)

	return {"root": root, "light": light, "flame": flame, "particles": particles}


static func create_crafting_bench_node() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "CraftingBench"
	body.add_to_group("crafting_benches")

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.5, 1.0, 1.2)
	col.shape = box
	col.position = Vector3(0.0, 0.5, 0.0)
	body.add_child(col)

	var visual := Node3D.new()
	body.add_child(visual)

	var table_path := GameState.DUNGEON_DIR + "table_med.glb"
	if ResourceLoader.exists(table_path):
		var ps := load(table_path) as PackedScene
		if ps != null:
			var t := ps.instantiate() as Node3D
			t.scale = Vector3.ONE * 4.6
			t.position = Vector3(0.0, 0.54, 0.0)
			visual.add_child(t)
	else:
		var top := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.4, 0.14, 1.0)
		bm.material = _mat(Color("6E4526"), 0.0, 0.85)
		top.mesh = bm
		top.position = Vector3(0.0, 0.85, 0.0)
		visual.add_child(top)

	var mini_hammer := create_hammer_mesh()
	mini_hammer.scale = Vector3.ONE * 0.8
	mini_hammer.position = Vector3(-0.32, 0.94, -0.15)
	mini_hammer.rotation_degrees = Vector3(0.0, 35.0, 0.0)
	visual.add_child(mini_hammer)

	var lantern := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.18, 0.24, 0.18)
	lm.material = _mat(Color("FFD27A"), 0.0, 0.3, Color("FF9C33"), 2.2)
	lantern.mesh = lm
	lantern.position = Vector3(0.42, 1.02, -0.22)
	visual.add_child(lantern)

	var light := OmniLight3D.new()
	light.light_color = Color("FFA952")
	light.light_energy = 1.9
	light.omni_range = 10.0
	light.omni_attenuation = 1.25
	light.position = Vector3(0.42, 1.25, -0.22)
	body.add_child(light)

	var sign_lbl := Label3D.new()
	sign_lbl.text = "CRAFTING BENCH [E]"
	sign_lbl.font_size = 34
	sign_lbl.modulate = Color("FFD166")
	sign_lbl.outline_modulate = Color.BLACK
	sign_lbl.outline_size = 6
	sign_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_lbl.position = Vector3(0.0, 1.75, 0.0)
	body.add_child(sign_lbl)

	return body


static func create_magic_stick_mesh() -> Node3D:
	var root := Node3D.new()
	root.name = "ToolMagicStick"

	var rod := MeshInstance3D.new()
	var rc := CylinderMesh.new()
	rc.top_radius = 0.025
	rc.bottom_radius = 0.032
	rc.height = 1.05
	rc.material = _mat(Color("5A3A22"), 0.1, 0.7)
	rod.mesh = rc
	rod.rotation_degrees.x = 90.0
	rod.position = Vector3(0.0, 0.0, 0.42)
	root.add_child(rod)

	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.10
	sm.height = 0.20
	sm.material = _mat(Color("74EBD5"), 0.2, 0.2, Color("4DD0E1"), 3.0)
	orb.mesh = sm
	orb.position = Vector3(0.0, 0.0, 0.98)
	root.add_child(orb)

	var l := OmniLight3D.new()
	l.light_color = Color("5CE1E6")
	l.light_energy = 1.4
	l.omni_range = 6.5
	l.position = orb.position
	root.add_child(l)
	return root


static func create_fire_sword_mesh() -> Node3D:
	var anim_script := load("res://Scripts/fire_sword_anim.gd") as Script
	var root := Node3D.new()
	if anim_script != null:
		root.set_script(anim_script)
	root.name = "ToolFireSword"

	var first_tex: Texture2D = null
	var p1 := "res://assets/fire_sword_free_pack/fire_sword_1.png"
	if ResourceLoader.exists(p1):
		first_tex = load(p1) as Texture2D

	var sprites: Array[Sprite3D] = []
	for angle_z in [0.0, 90.0]:
		var piv := Node3D.new()
		piv.rotation_degrees = Vector3(0.0, 0.0, angle_z)
		root.add_child(piv)

		var spr := Sprite3D.new()
		spr.name = "FireSwordSprite_%d" % int(angle_z)
		spr.texture = first_tex
		# 1024px * 0.00112 = ~1.15m bold blazing sword; hilt sits in hand_r, flame tip points +Z
		spr.pixel_size = 0.00112
		spr.shaded = false
		spr.double_sided = true
		spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		spr.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		spr.position = Vector3(0.0, 0.0, 0.37)
		piv.add_child(spr)
		sprites.append(spr)

	var fl := OmniLight3D.new()
	fl.light_color = Color("FF7A33")
	fl.light_energy = 1.65
	fl.omni_range = 7.0
	fl.position = Vector3(0.0, 0.04, 0.50)
	root.add_child(fl)

	if root.has_method("setup"):
		root.call("setup", sprites, fl)
	return root


static func create_magic_lantern_mesh() -> Node3D:
	var root := Node3D.new()
	root.name = "ToolMagicLantern"

	var l_path := PPS_DIR + "Lantern.fbx"
	if ResourceLoader.exists(l_path):
		var ps := load(l_path) as PackedScene
		if ps != null:
			var inst := ps.instantiate() as Node3D
			if inst != null:
				inst.scale = Vector3.ONE * 0.55
				inst.position = Vector3(0.0, -0.05, 0.26)
				inst.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				root.add_child(inst)

	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.10
	sm.height = 0.20
	sm.material = _mat(Color("FFE8A3"), 0.0, 0.15, Color("FFB347"), 3.5)
	core.mesh = sm
	core.position = Vector3(0.0, 0.0, 0.36)
	root.add_child(core)

	var light := OmniLight3D.new()
	light.light_color = Color("FFD480")
	light.light_energy = 3.2
	light.omni_range = 17.5
	light.omni_attenuation = 1.15
	light.position = core.position
	root.add_child(light)

	var flare_p := "res://assets/brackeys_vfx_bundle/brackeys_vfx_bundle/particles/alpha/flare_01_a.png"
	if ResourceLoader.exists(flare_p):
		var fspr := Sprite3D.new()
		fspr.texture = load(flare_p) as Texture2D
		fspr.modulate = Color(1.0, 0.86, 0.50, 0.72)
		fspr.shaded = false
		fspr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		fspr.pixel_size = 0.55 / maxf(float(fspr.texture.get_width()), 1.0)
		fspr.position = core.position
		root.add_child(fspr)
	return root


static func create_potion_bench_mesh(pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "PotionBench"
	body.position = pos
	body.add_to_group("potion_benches")

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 1.2, 1.5)
	col.shape = box
	col.position = Vector3(0.0, 0.6, 0.0)
	body.add_child(col)

	for item in [
		["Wooden_Table.fbx", Vector3.ZERO, 0.0, 0.95],
		["Couldron.fbx", Vector3(-0.55, 0.56, 0.0), 0.0, 0.58],
		["Potion_a_01.fbx", Vector3(0.32, 0.58, -0.15), 0.0, 0.85],
		["Potion_b_01.fbx", Vector3(0.62, 0.58, 0.12), 25.0, 0.85],
		["Potion_c_01.fbx", Vector3(0.18, 0.58, 0.25), -15.0, 0.85],
	]:
		var p: String = PPS_DIR + String(item[0])
		if ResourceLoader.exists(p):
			var ps := load(p) as PackedScene
			if ps != null:
				var inst := ps.instantiate() as Node3D
				inst.position = item[1]
				inst.rotation_degrees.y = float(item[2])
				inst.scale = Vector3.ONE * float(item[3])
				body.add_child(inst)

	var l := OmniLight3D.new()
	l.light_color = Color("B197FC")
	l.light_energy = 2.1
	l.omni_range = 9.0
	l.position = Vector3(0.0, 1.35, 0.0)
	body.add_child(l)

	var lbl := Label3D.new()
	lbl.text = "POTION BENCH [E] / [Tab]\nSpells & Brewing"
	lbl.font_size = 34
	lbl.modulate = Color("D0BFFF")
	lbl.outline_modulate = Color.BLACK
	lbl.outline_size = 6
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, 2.0, 0.0)
	body.add_child(lbl)
	return body


static func create_magic_portal_visual(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "MagicPortalVortex"
	root.position = pos

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.45
	tm.outer_radius = 1.95
	tm.material = _mat(Color("748FFC"), 0.4, 0.2, Color("9775FA"), 3.2)
	ring.mesh = tm
	ring.rotation_degrees.x = 90.0
	ring.position = Vector3(0.0, 2.1, 0.0)
	root.add_child(ring)

	var core := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.4
	cm.bottom_radius = 1.4
	cm.height = 0.08
	var cmat := _mat(Color("5CE1E6"), 0.0, 0.1, Color("74EBD5"), 2.8)
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.albedo_color.a = 0.65
	cm.material = cmat
	core.mesh = cm
	core.rotation_degrees.x = 90.0
	core.position = Vector3(0.0, 2.1, 0.0)
	root.add_child(core)

	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.4
	bm.bottom_radius = 1.4
	bm.height = 18.0
	var bmat := _mat(Color("B197FC"), 0.0, 0.2, Color("9775FA"), 1.6)
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_color.a = 0.28
	bm.material = bmat
	beam.mesh = bm
	beam.position = Vector3(0.0, 9.0, 0.0)
	root.add_child(beam)

	var l := OmniLight3D.new()
	l.light_color = Color("B197FC")
	l.light_energy = 4.0
	l.omni_range = 20.0
	l.position = Vector3(0.0, 2.2, 0.0)
	root.add_child(l)

	# Animated Brackeys Portal Vortex Sprite Sheet right inside the ring
	var vortex_p := "res://assets/brackeys_vfx_bundle/brackeys_vfx_bundle/predrawn/vortex_6x5.png"
	if ResourceLoader.exists(vortex_p):
		var v_tex := load(vortex_p) as Texture2D
		if v_tex != null:
			var vspr := Sprite3D.new()
			vspr.texture = v_tex
			vspr.hframes = 6
			vspr.vframes = 5
			vspr.modulate = Color("B197FC")
			vspr.shaded = false
			vspr.double_sided = true
			vspr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			vspr.pixel_size = 3.4 / maxf(float(v_tex.get_width()) / 6.0, 1.0)
			vspr.position = Vector3(0.0, 2.1, 0.0)
			root.add_child(vspr)
			var tw := vspr.create_tween()
			tw.set_loops()
			tw.tween_property(vspr, "frame", 29, 0.9).from(0)

	# Rotating Arcane Floor Sigil & Swirl from Brackeys Alpha VFX
	for sig_spec in [
		["circle_03_a.png", Color(0.55, 0.90, 1.0, 0.65), 4.6, 0.08, 12.0],
		["twirl_04_a.png", Color(0.75, 0.60, 1.0, 0.72), 3.6, 0.12, -26.0],
		["symbol_01_a.png", Color(1.0, 0.88, 0.45, 0.68), 2.8, 0.14, 18.0],
	]:
		var sp_path := VFX_DIR + "brackeys_vfx_bundle/particles/alpha/" + String(sig_spec[0])
		if ResourceLoader.exists(sp_path):
			var tex := load(sp_path) as Texture2D
			if tex != null:
				var gspr := Sprite3D.new()
				gspr.texture = tex
				gspr.modulate = sig_spec[1]
				gspr.shaded = false
				gspr.double_sided = true
				gspr.rotation_degrees.x = -90.0
				gspr.pixel_size = float(sig_spec[2]) / maxf(float(tex.get_width()), 1.0)
				gspr.position = Vector3(0.0, float(sig_spec[3]), 0.0)
				root.add_child(gspr)
				var gtw := gspr.create_tween()
				gtw.set_loops()
				gtw.tween_property(gspr, "rotation_degrees:z", 360.0 if float(sig_spec[4]) > 0.0 else -360.0, 8.0).as_relative()

	var lbl := Label3D.new()
	lbl.text = "MAGIC PORTAL TO SURFACE!\nWalk Inside to Bounce Back Up!"
	lbl.font_size = 46
	lbl.modulate = Color("8CE99A")
	lbl.outline_modulate = Color.BLACK
	lbl.outline_size = 7
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, 4.5, 0.0)
	root.add_child(lbl)
	return root

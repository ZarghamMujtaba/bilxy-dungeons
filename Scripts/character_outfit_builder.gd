extends RefCounted
## Combines the Modular Fantasy Outfits (65-bone Unreal/Godot rig + native UAL1 anims)
## with each playable Hero's sculpted Head/Face mesh so there is zero clothing clipping.

const GameState = preload("game_state.gd")

const OUTFITS_DIR := "res://assets/Modular Character Outfits - Fantasy[Standard]/Modular Character Outfits - Fantasy[Standard]/Exports/glTF (Godot-Unreal)/Outfits/"
const TEX_PEASANT_DIR := "res://assets/Modular Character Outfits - Fantasy[Standard]/Modular Character Outfits - Fantasy[Standard]/Textures/Peasant/"
const TEX_RANGER_DIR := "res://assets/Modular Character Outfits - Fantasy[Standard]/Modular Character Outfits - Fantasy[Standard]/Textures/Ranger/"

const OUTFIT_PROFILES := {
	"Male Survivor": {
		"outfit": "Male_Peasant.gltf",
		"tex": TEX_PEASANT_DIR + "T_Peasant_BaseColor.png",
		"hide_hood": false,
		"hide_hair": false,
		"skin_col": Color(0.613, 0.429, 0.305),
	},
	"Male Knight": {
		"outfit": "Male_Ranger.gltf",
		"tex": TEX_RANGER_DIR + "T_Ranger_3_BaseColor.png",
		"hide_hood": true,
		"hide_hair": false,
		"skin_col": Color(0.613, 0.429, 0.305),
	},
	"Male Wanderer": {
		"outfit": "Male_Ranger.gltf",
		"tex": TEX_RANGER_DIR + "T_Ranger_BaseColor.png",
		"hide_hood": false,
		"hide_hair": true,
		"skin_col": Color(0.613, 0.429, 0.305),
	},
	"Female Survivor": {
		"outfit": "Female_Peasant.gltf",
		"tex": TEX_PEASANT_DIR + "T_Peasant_2_BaseColor.png",
		"hide_hood": false,
		"hide_hair": false,
		"skin_col": Color(0.640, 0.450, 0.315),
	},
	"Female Knight": {
		"outfit": "Female_Ranger.gltf",
		"tex": TEX_RANGER_DIR + "T_Ranger_3_BaseColor.png",
		"hide_hood": true,
		"hide_hair": false,
		"skin_col": Color(0.640, 0.450, 0.315),
	},
	"Female Wanderer": {
		"outfit": "Female_Ranger.gltf",
		"tex": TEX_RANGER_DIR + "T_Ranger_BaseColor.png",
		"hide_hood": false,
		"hide_hair": true,
		"skin_col": Color(0.640, 0.450, 0.315),
	},
}

static var _head_cache := {} ## cache_key -> { "mesh": ArrayMesh, "offset": Vector3 }
static var _mat_cache := {} ## "matname|texpath" -> StandardMaterial3D


static func get_outfit_scene_paths() -> Array[String]:
	var paths: Array[String] = []
	for k in OUTFIT_PROFILES:
		var p: String = OUTFITS_DIR + String(OUTFIT_PROFILES[k]["outfit"])
		if not paths.has(p) and ResourceLoader.exists(p):
			paths.append(p)
	return paths


static func instantiate_hero(char_name: String) -> Node3D:
	var profile: Dictionary = OUTFIT_PROFILES.get(char_name, OUTFIT_PROFILES["Male Survivor"])
	var outfit_path: String = OUTFITS_DIR + String(profile["outfit"])
	var hero_path: String = GameState.model_path_for(char_name, false)

	if not ResourceLoader.exists(outfit_path):
		var fallback := load(hero_path) as PackedScene
		return fallback.instantiate() as Node3D if fallback != null else null

	var outfit_ps := load(outfit_path) as PackedScene
	if outfit_ps == null:
		return null
	var inst := outfit_ps.instantiate() as Node3D
	if inst == null:
		return null

	# Ensure AnimationPlayer exists on outfit root for UAL1 animations
	if inst.find_children("*", "AnimationPlayer", true, false).is_empty():
		var ap := AnimationPlayer.new()
		ap.name = "AnimationPlayer"
		inst.add_child(ap)

	# Swap cloth/armor texture palette & toggle hood if requested
	var tex_path: String = String(profile.get("tex", ""))
	var hide_hood := bool(profile.get("hide_hood", false))
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi == null:
			continue
		if hide_hood and mi.name.contains("Head_Hood"):
			mi.visible = false
			continue
		if tex_path != "" and mi.mesh != null:
			_apply_palette_to_mesh(mi, tex_path)

	# Extract Hero's Head-only mesh and attach cleanly to the Outfit's Head bone
	var sks := inst.find_children("*", "Skeleton3D", true, false)
	if not sks.is_empty() and ResourceLoader.exists(hero_path):
		var sk := sks[0] as Skeleton3D
		var head_idx := sk.find_bone("Head")
		if head_idx != -1:
			var hide_hair := bool(profile.get("hide_hair", false))
			var skin_col: Color = profile.get("skin_col", Color(0.613, 0.429, 0.305))
			var head_data := _get_head_mesh_data(hero_path, hide_hair, skin_col)
			var head_mesh: ArrayMesh = head_data.get("mesh") as ArrayMesh
			if head_mesh != null:
				var ba := BoneAttachment3D.new()
				ba.name = "HeroHeadAttachment"
				ba.bone_name = "Head"
				sk.add_child(ba)
				var head_mi := MeshInstance3D.new()
				head_mi.name = "HeroHead"
				head_mi.mesh = head_mesh
				var rest_basis := sk.get_bone_global_rest(head_idx).basis
				head_mi.transform = Transform3D(rest_basis.inverse(), Vector3.ZERO)
				ba.add_child(head_mi)

	return inst


static func _apply_palette_to_mesh(mi: MeshInstance3D, tex_path: String) -> void:
	if not ResourceLoader.exists(tex_path):
		return
	for si in mi.mesh.get_surface_count():
		var mat := mi.mesh.surface_get_material(si)
		if mat == null:
			continue
		if mat.resource_name != "MI_Peasant" and mat.resource_name != "MI_Ranger":
			continue
		var ckey := "%s|%s" % [mat.resource_name, tex_path]
		if not _mat_cache.has(ckey):
			var dup := mat.duplicate() as StandardMaterial3D
			if dup != null:
				var tex := load(tex_path) as Texture2D
				if tex != null:
					dup.albedo_texture = tex
				_mat_cache[ckey] = dup
		var cached: Material = _mat_cache.get(ckey) as Material
		if cached != null:
			mi.set_surface_override_material(si, cached)


static func _get_head_mesh_data(hero_path: String, skip_hair: bool, skin_col: Color) -> Dictionary:
	var ckey := "%s|%s|%s" % [hero_path, skip_hair, skin_col.to_html(false)]
	if _head_cache.has(ckey):
		return _head_cache[ckey]

	var res := {"mesh": null}
	var ps := load(hero_path) as PackedScene
	if ps == null:
		return res
	var hi := ps.instantiate()
	var sks := hi.find_children("*", "Skeleton3D", true, false)
	var mis := hi.find_children("*", "MeshInstance3D", true, false)
	if sks.is_empty() or mis.is_empty():
		hi.free()
		return res

	var sk := sks[0] as Skeleton3D
	var mi := mis[0] as MeshInstance3D
	var head_idx := sk.find_bone("Head")
	var neck_idx := sk.find_bone("Neck")
	if head_idx == -1 or mi.mesh == null:
		hi.free()
		return res

	var head_origin := sk.get_bone_global_rest(head_idx).origin
	var allowed := ["skin", "eye", "brow", "lip", "stubble"]
	if not skip_hair:
		allowed.append("hair")

	var out_mesh := ArrayMesh.new()
	for si in mi.mesh.get_surface_count():
		var mat := mi.mesh.surface_get_material(si)
		var mname := mat.resource_name if mat != null else ""
		if not allowed.has(mname):
			continue
		var arr := mi.mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var tangs: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT] if arr[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
		var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if verts.is_empty() or bones.is_empty() or indices.is_empty():
			continue

		var is_head := PackedByteArray()
		is_head.resize(verts.size())
		for vi in verts.size():
			var hw := 0.0
			for k in 4:
				var bi := bones[vi * 4 + k]
				if bi == head_idx or bi == neck_idx:
					hw += weights[vi * 4 + k]
			is_head[vi] = 1 if hw > 0.5 else 0

		var remap := {}
		var new_verts := PackedVector3Array()
		var new_norms := PackedVector3Array()
		var new_tangs := PackedFloat32Array()
		var new_uvs := PackedVector2Array()
		var new_indices := PackedInt32Array()

		for t in range(0, indices.size(), 3):
			var i0 := indices[t]
			var i1 := indices[t + 1]
			var i2 := indices[t + 2]
			if is_head[i0] == 0 or is_head[i1] == 0 or is_head[i2] == 0:
				continue
			for orig in [i0, i1, i2]:
				if not remap.has(orig):
					var ni := new_verts.size()
					remap[orig] = ni
					new_verts.append(verts[orig] - head_origin)
					if norms.size() > orig:
						new_norms.append(norms[orig])
					if uvs.size() > orig:
						new_uvs.append(uvs[orig])
					if tangs.size() >= (orig + 1) * 4:
						for tk in 4:
							new_tangs.append(tangs[orig * 4 + tk])
				new_indices.append(int(remap[orig]))

		if new_indices.is_empty():
			continue
		var new_arr := []
		new_arr.resize(Mesh.ARRAY_MAX)
		new_arr[Mesh.ARRAY_VERTEX] = new_verts
		if not new_norms.is_empty():
			new_arr[Mesh.ARRAY_NORMAL] = new_norms
		if not new_tangs.is_empty():
			new_arr[Mesh.ARRAY_TANGENT] = new_tangs
		if not new_uvs.is_empty():
			new_arr[Mesh.ARRAY_TEX_UV] = new_uvs
		new_arr[Mesh.ARRAY_INDEX] = new_indices

		var surf_idx := out_mesh.get_surface_count()
		out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, new_arr)
		if mat != null:
			var out_mat := mat.duplicate() as StandardMaterial3D
			if out_mat != null and mname == "skin":
				out_mat.albedo_color = skin_col
			out_mesh.surface_set_material(surf_idx, out_mat if out_mat != null else mat)

	hi.free()
	res["mesh"] = out_mesh
	_head_cache[ckey] = res
	return res

extends RefCounted
## Small helpers to find and play animations by keyword,
## so it works even if clip names look like "CharacterArmature|Walk".
## Use with:  const AnimHelper = preload("anim_helper.gd")


const UAL1_LIB_PATH := "res://assets/ual1_hero_anims.tres"
const UAL1_OUTFIT_LIB_PATH := "res://assets/ual1_outfit_anims.tres"


static func attach_ual1_library(player: AnimationPlayer) -> bool:
	if player == null:
		return false
	if player.has_animation_library("ual"):
		return true
	var lib_path := UAL1_LIB_PATH
	var parent := player.get_parent()
	if parent != null:
		var sks := parent.find_children("*", "Skeleton3D", true, false)
		if not sks.is_empty() and (sks[0] as Skeleton3D).find_bone("pelvis") != -1 and ResourceLoader.exists(UAL1_OUTFIT_LIB_PATH):
			lib_path = UAL1_OUTFIT_LIB_PATH
	if not ResourceLoader.exists(lib_path):
		return false
	var lib := load(lib_path) as AnimationLibrary
	if lib == null:
		return false
	player.add_animation_library("ual", lib)
	return true


static func find_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	var found := root.find_children("*", "AnimationPlayer", true, false)
	if found.is_empty():
		return null
	return found[0] as AnimationPlayer


static func _short(anim_name: String) -> String:
	return anim_name.get_slice("|", anim_name.get_slice_count("|") - 1).to_lower()


## Returns the first animation matching one of the wanted names (exact first, then "contains").
static func find_anim(player: AnimationPlayer, wanted: Array) -> String:
	if player == null:
		return ""
	var list := player.get_animation_list()
	for w in wanted:
		var key := String(w).to_lower()
		for a in list:
			if _short(a) == key:
				return a
	for w in wanted:
		var key := String(w).to_lower()
		for a in list:
			if _short(a).contains(key):
				return a
	return ""


static func set_loop(player: AnimationPlayer, names: Array) -> void:
	if player == null:
		return
	for n in names:
		var s := String(n)
		if s != "" and player.has_animation(s):
			player.get_animation(s).loop_mode = Animation.LOOP_LINEAR


static func length(player: AnimationPlayer, anim_name: String) -> float:
	if player == null or anim_name == "" or not player.has_animation(anim_name):
		return 0.0
	return player.get_animation(anim_name).length


static func play(player: AnimationPlayer, anim_name: String, blend: float = 0.15, speed: float = 1.0) -> void:
	if player == null or anim_name == "":
		return
	player.speed_scale = speed
	if player.current_animation == anim_name and player.is_playing():
		return
	player.play(anim_name, blend)


# ------------------------------------------------------------------ weapons

## Words that identify a weapon mesh by its node name
const WEAPON_WORDS := [
	"pistol", "revolver", "rifle", "shotgun", "smg", "sniper", "handgun", "machinegun",
	"knife", "axe", "shovel", "sword", "machete", "crowbar", "hammer", "pickaxe",
	"katana", "baseball", "wrench", "spear", "chainsaw", "flamethrower", "uzi",
	"hatchet", "cleaver", "weapon", "gun",
]
## Names that must never be hidden
const KEEP_WORDS := ["body", "head", "hair", "glass", "face", "eye", "skin", "cloth", "shirt", "pant", "shoe"]


## Hides/strips weapon meshes (both unskinned attachments and baked-in RightHand weapons in hero GLBs).
static var _unarmed_mesh_cache := {}


static func hide_weapon_meshes(root: Node) -> int:
	var hidden := 0
	var skeletons := root.find_children("*", "Skeleton3D", true, false)
	var sk: Skeleton3D = skeletons[0] as Skeleton3D if not skeletons.is_empty() else null
	var rh_idx := sk.find_bone("RightHand") if sk != null else -1

	for m in root.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi == null:
			continue
		if mi.skin != null and rh_idx != -1 and mi.mesh != null:
			hidden += _strip_baked_right_hand_weapon(mi, rh_idx)
			continue
		if _is_weapon(mi, root):
			mi.visible = false
			hidden += 1
	return hidden


static func _strip_baked_right_hand_weapon(mi: MeshInstance3D, rh_idx: int) -> int:
	var src := mi.mesh
	var cache_key := "%s_%d" % [src.resource_path, rh_idx]
	if src.resource_path != "" and _unarmed_mesh_cache.has(cache_key):
		mi.mesh = _unarmed_mesh_cache[cache_key] as Mesh
		return 1

	var has_weapon_surf := false
	for s in src.get_surface_count():
		var mat := src.surface_get_material(s)
		var mname := mat.resource_name.to_lower() if mat != null else ""
		if mname in ["blade", "gold", "leather"]:
			has_weapon_surf = true
			break
	if not has_weapon_surf:
		return 0

	var dst := ArrayMesh.new()
	var stripped_tris := 0
	for s in src.get_surface_count():
		var mat := src.surface_get_material(s)
		var mname := mat.resource_name.to_lower() if mat != null else ""
		if mname == "blade":
			stripped_tris += 1
			continue

		var arr := src.surface_get_arrays(s)
		if mname == "gold" or mname == "leather":
			var remove_verts := _find_weapon_verts(arr, rh_idx, mname == "leather")
			if not remove_verts.is_empty():
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				var kept := PackedInt32Array()
				for i in range(0, idx.size(), 3):
					var a := idx[i]
					var b := idx[i + 1]
					var c := idx[i + 2]
					if remove_verts[a] == 1 or remove_verts[b] == 1 or remove_verts[c] == 1:
						stripped_tris += 1
					else:
						kept.append(a)
						kept.append(b)
						kept.append(c)
				if kept.is_empty():
					continue
				arr[Mesh.ARRAY_INDEX] = kept

		dst.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var dst_surf := dst.get_surface_count() - 1
		if mat != null:
			dst.surface_set_material(dst_surf, mat)
		dst.surface_set_name(dst_surf, src.surface_get_name(s))

	if stripped_tris > 0:
		if src.resource_path != "":
			_unarmed_mesh_cache[cache_key] = dst
		mi.mesh = dst
		return 1
	return 0


static func _find_weapon_verts(arr: Array, rh_idx: int, small_islands_only: bool) -> PackedByteArray:
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var out := PackedByteArray()
	out.resize(verts.size())
	if bones.is_empty() or weights.is_empty():
		return out

	var stride := 4 if bones.size() == verts.size() * 4 else 8
	var rh_flags := PackedByteArray()
	rh_flags.resize(verts.size())
	var any_rh := false
	for v in verts.size():
		for k in stride:
			if bones[v * stride + k] == rh_idx and weights[v * stride + k] > 0.9:
				rh_flags[v] = 1
				any_rh = true
				break
	if not any_rh:
		return out

	if not small_islands_only:
		return rh_flags

	# For 'leather': strip only the compact hilt island (<= 40 verts), keeping any 154-vert hand glove!
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var adj := {}
	for i in range(0, idx.size(), 3):
		var a := idx[i]
		var b := idx[i + 1]
		var c := idx[i + 2]
		for u: int in [a, b, c]:
			if not adj.has(u):
				adj[u] = []
		adj[a].append(b); adj[a].append(c)
		adj[b].append(a); adj[b].append(c)
		adj[c].append(a); adj[c].append(b)

	var vis := PackedByteArray()
	vis.resize(verts.size())
	for v in verts.size():
		if rh_flags[v] == 0 or vis[v] == 1:
			continue
		var q: Array[int] = [v]
		vis[v] = 1
		var island: Array[int] = []
		while not q.is_empty():
			var cur: int = q.pop_back()
			island.append(cur)
			for nb: int in adj.get(cur, []):
				if vis[nb] == 0:
					vis[nb] = 1
					q.append(nb)
		if island.size() <= 40:
			for iv in island:
				out[iv] = 1
	return out


static func _is_weapon(mi: MeshInstance3D, root: Node) -> bool:
	var n := String(mi.name).to_lower()
	for w in WEAPON_WORDS:
		if n.contains(w):
			return true
	for k in KEEP_WORDS:
		if n.contains(k):
			return false
	# A mesh that is not skinned but attached to a bone is a held object (weapon)
	if mi.skin != null:
		return false
	var p := mi.get_parent()
	while p != null and p != root:
		if p is BoneAttachment3D:
			return true
		p = p.get_parent()
	return false

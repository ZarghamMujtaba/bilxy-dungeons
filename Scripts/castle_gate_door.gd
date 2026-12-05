extends Node3D
## Interactive Double Castle Door / Gate that smoothly swings open/closed on [E].

@export var gate_title := "Castle Gate"
@export var door_width := 5.0
@export var door_height := 5.2
@export var is_iron_gate := false
@export var door_open := false

var _pivot_l: Node3D
var _pivot_r: Node3D
var _col_l: CollisionShape3D
var _col_r: CollisionShape3D


func _ready() -> void:
	add_to_group("castle_doors")
	_build_gates()
	_apply_state(false)


func is_near_door(world_pos: Vector3, radius: float = 4.6) -> bool:
	return Vector2(world_pos.x - global_position.x, world_pos.z - global_position.z).length() <= radius


func get_prompt() -> String:
	return "[E] %s %s" % ["Close" if door_open else "Open", gate_title]


func interact() -> String:
	door_open = not door_open
	AudioManager.play_sfx("door_open" if door_open else "door_close", 0.06, -2.0)
	_apply_state(true)
	return "Opened %s" % gate_title if door_open else "Closed %s" % gate_title


func _apply_state(animate: bool) -> void:
	if _col_l != null:
		_col_l.set_deferred("disabled", door_open)
	if _col_r != null:
		_col_r.set_deferred("disabled", door_open)
	var deg_l := -96.0 if door_open else 0.0
	var deg_r := 96.0 if door_open else 0.0
	if animate:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_pivot_l, "rotation_degrees:y", deg_l, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(_pivot_r, "rotation_degrees:y", deg_r, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		_pivot_l.rotation_degrees.y = deg_l
		_pivot_r.rotation_degrees.y = deg_r


func _build_gates() -> void:
	var half_w := door_width * 0.5
	var leaf_w := half_w - 0.04

	_pivot_l = Node3D.new()
	_pivot_l.position = Vector3(-half_w, 0.0, 0.0)
	add_child(_pivot_l)
	_pivot_r = Node3D.new()
	_pivot_r.position = Vector3(half_w, 0.0, 0.0)
	add_child(_pivot_r)

	var body_l := StaticBody3D.new(); _pivot_l.add_child(body_l)
	var body_r := StaticBody3D.new(); _pivot_r.add_child(body_r)
	_col_l = CollisionShape3D.new(); _col_r = CollisionShape3D.new()
	var sh_l := BoxShape3D.new(); sh_l.size = Vector3(leaf_w, door_height, 0.26)
	var sh_r := BoxShape3D.new(); sh_r.size = Vector3(leaf_w, door_height, 0.26)
	_col_l.shape = sh_l; _col_l.position = Vector3(leaf_w * 0.5, door_height * 0.5, 0.0)
	_col_r.shape = sh_r; _col_r.position = Vector3(-leaf_w * 0.5, door_height * 0.5, 0.0)
	body_l.add_child(_col_l); body_r.add_child(_col_r)

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color("3E2723") if not is_iron_gate else Color("2C3238")
	wood_mat.roughness = 0.72 if not is_iron_gate else 0.45
	wood_mat.metallic = 0.15 if not is_iron_gate else 0.75

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color("545C64") if not is_iron_gate else Color("8B7355")
	trim_mat.metallic = 0.75
	trim_mat.roughness = 0.4

	if is_iron_gate:
		# Tall vertical iron gate bars + crossbars
		for p_idx in 2:
			var piv := _pivot_l if p_idx == 0 else _pivot_r
			var sign_x := 1.0 if p_idx == 0 else -1.0
			for b in 6:
				var frac := (float(b) + 0.5) / 6.0
				var bar := MeshInstance3D.new()
				var bm := BoxMesh.new(); bm.size = Vector3(0.09, door_height, 0.09); bm.material = wood_mat
				bar.mesh = bm; bar.position = Vector3(sign_x * frac * leaf_w, door_height * 0.5, 0.0)
				piv.add_child(bar)
			for ry in [0.55, door_height * 0.5, door_height - 0.35]:
				var rail := MeshInstance3D.new()
				var rm := BoxMesh.new(); rm.size = Vector3(leaf_w, 0.14, 0.14); rm.material = trim_mat
				rail.mesh = rm; rail.position = Vector3(sign_x * leaf_w * 0.5, ry, 0.0)
				piv.add_child(rail)
	else:
		# Sculpted Medieval Studded Double Doors (Door_8_Round.gltf)
		var door_path := "res://assets/Medieval Village MegaKit[Standard]/Medieval Village MegaKit[Standard]/glTF/Door_8_Round.gltf"
		var ps := load(door_path) as PackedScene if ResourceLoader.exists(door_path) else null
		for p_idx in 2:
			var piv := _pivot_l if p_idx == 0 else _pivot_r
			if ps != null:
				var d_inst := ps.instantiate() as Node3D
				d_inst.scale = Vector3(leaf_w / 1.09, door_height / 2.32, 1.45)
				if p_idx == 1:
					d_inst.rotation_degrees.y = 180.0
				piv.add_child(d_inst)
			else:
				var sign_x := 1.0 if p_idx == 0 else -1.0
				var panel := MeshInstance3D.new()
				var pm := BoxMesh.new(); pm.size = Vector3(leaf_w, door_height, 0.24); pm.material = wood_mat
				panel.mesh = pm; panel.position = Vector3(sign_x * leaf_w * 0.5, door_height * 0.5, 0.0)
				piv.add_child(panel)

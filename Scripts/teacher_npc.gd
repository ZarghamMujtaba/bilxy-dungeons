extends StaticBody3D
## Teacher NPC for Level 2 (uses assets/Teacher/wise_man_rigged_3d_model.glb).
## Long coat + magic stick guide who opens storyline dialogue & teaches magic.

signal interact_requested

const GameState = preload("game_state.gd")
const TEACHER_GLB := "res://assets/Teacher/wise_man_rigged_3d_model.glb"

var _prompt_lbl: Label3D = null
var _orb: MeshInstance3D = null
var _t := 0.0


func _ready() -> void:
	add_to_group("teacher_npc")
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.55
	cap.height = 1.9
	col.shape = cap
	col.position.y = 0.95
	add_child(col)

	if ResourceLoader.exists(TEACHER_GLB):
		var ps := load(TEACHER_GLB) as PackedScene
		if ps != null:
			var inst := ps.instantiate() as Node3D
			if inst != null:
				# Bring magic stick (Element Client-262db3b8_obj_001_2) closer to Teacher's hand
				var staff_parent := inst.find_child("Element Client-262db3b8_obj_001_2", true, false) as Node3D
				if staff_parent != null:
					staff_parent.position.x = -0.18
				add_child(inst)

	# Glowing magic orb atop Teacher's Magic Stick
	_orb = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.14
	sph.height = 0.28
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("74EBD5")
	mat.emission_enabled = true
	mat.emission = Color("5CE1E6")
	mat.emission_energy_multiplier = 3.2
	sph.material = mat
	_orb.mesh = sph
	_orb.position = Vector3(-0.62, 1.82, 0.22)
	add_child(_orb)

	var l := OmniLight3D.new()
	l.light_color = Color("5CE1E6")
	l.light_energy = 1.8
	l.omni_range = 7.0
	l.position = _orb.position
	add_child(l)

	_prompt_lbl = Label3D.new()
	_prompt_lbl.text = "The Teacher\n[E] Speak"
	_prompt_lbl.font_size = 42
	_prompt_lbl.modulate = Color("8CE99A")
	_prompt_lbl.outline_modulate = Color.BLACK
	_prompt_lbl.outline_size = 6
	_prompt_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt_lbl.position = Vector3(0.0, 2.35, 0.0)
	add_child(_prompt_lbl)


func _process(delta: float) -> void:
	_t += delta
	if _orb != null:
		_orb.position.y = 1.82 + sin(_t * 3.0) * 0.06
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null:
		var to_p := player.global_position - global_position
		to_p.y = 0.0
		if to_p.length() < 12.0 and to_p.length() > 0.2:
			rotation.y = lerp_angle(rotation.y, atan2(to_p.x, to_p.z), 4.0 * delta)
	if _prompt_lbl != null:
		_prompt_lbl.text = "The Teacher\n[E] Review Guidance" if GameState.l2_teacher_met else "The Teacher\n[E] Speak (Story)"

extends Area3D
## Collectible floating Magic Crystal for Level 2 (Find 5 Magic Crystals mission).

signal crystal_collected(crystal_id: String)

const GameState = preload("game_state.gd")
const VfxHelper = preload("vfx_helper.gd")

@export var crystal_id := "crystal_0"
var _visual: Node3D
var _collected := false
var _t := 0.0


func _ready() -> void:
	add_to_group("magic_crystals")
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 1.6
	col.shape = sph
	col.position.y = 1.1
	add_child(col)

	_visual = Node3D.new()
	add_child(_visual)

	var gem := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.02
	cyl.bottom_radius = 0.42
	cyl.height = 0.75
	cyl.radial_segments = 6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("74EBD5")
	mat.emission_enabled = true
	mat.emission = Color("4DD0E1")
	mat.emission_energy_multiplier = 2.8
	mat.roughness = 0.15
	mat.metallic = 0.2
	cyl.material = mat
	gem.mesh = cyl
	gem.position.y = 1.35
	_visual.add_child(gem)

	var gem_bot := MeshInstance3D.new()
	gem_bot.mesh = cyl
	gem_bot.rotation_degrees.x = 180.0
	gem_bot.position.y = 0.60
	_visual.add_child(gem_bot)

	# Tall faint sky beacon beam so crystals can be spotted across the forest/dungeon
	var beam := MeshInstance3D.new()
	var bcyl := CylinderMesh.new()
	bcyl.top_radius = 0.14
	bcyl.bottom_radius = 0.35
	bcyl.height = 14.0
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.45, 0.92, 1.0, 0.24)
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.emission_enabled = true
	bmat.emission = Color("5CE1E6")
	bmat.emission_energy_multiplier = 1.4
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bcyl.material = bmat
	beam.mesh = bcyl
	beam.position.y = 7.0
	_visual.add_child(beam)

	var l := OmniLight3D.new()
	l.light_color = Color("5CE1E6")
	l.light_energy = 2.2
	l.omni_range = 9.0
	l.position.y = 1.2
	_visual.add_child(l)


func _process(delta: float) -> void:
	if _collected:
		return
	_t += delta
	if _visual != null:
		_visual.rotation.y += delta * 1.6
		_visual.position.y = sin(_t * 2.5) * 0.16

	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null:
		var d := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length()
		if d <= 2.6:
			collect()


func collect() -> void:
	if _collected:
		return
	_collected = true
	remove_from_group("magic_crystals")
	GameState.l2_collected_crystals[crystal_id] = true
	GameState.l2_crystals_found = GameState.l2_collected_crystals.size()
	AudioManager.play_sfx("crystal_pickup", 0.08, -2.0)
	VfxHelper.spawn_sheet_fx(get_parent(), global_position + Vector3(0.0, 1.2, 0.0), "star_explosion_6x5.png", 6, 5, Color("74EBD5"), 2.8, 0.45)
	VfxHelper.spawn_sheet_fx(get_parent(), global_position + Vector3(0.0, 1.4, 0.0), "fire_02_8x8.tga", 8, 8, Color("5CE1E6"), 2.5, 0.55)
	VfxHelper.spawn_ground_ring(get_parent(), global_position, "twirl_01_a.png", Color("74EBD5"), 3.0, 0.65)
	VfxHelper.spawn_burst(get_parent(), global_position + Vector3(0.0, 1.1, 0.0), Color("5CE1E6"), 14, 5.8, "star_06_a.png")
	crystal_collected.emit(crystal_id)
	queue_free()

extends Node3D
## Collectible ground resource (Starter Stone Pebble or Fallen Wood Log).
## Yields +1 Stone or +1 Wood directly when walked over or pressed with [E].

signal picked_up(resource_type: String, amount: int)

const GameState = preload("game_state.gd")
const VfxHelper = preload("vfx_helper.gd")

@export_enum("stone", "wood") var resource_type := "stone"
@export var amount := 1
@export var auto_pickup_radius := 1.2
@export var interact_radius := 2.4

var node_id := ""
var collected := false
var ring_mesh: MeshInstance3D = null
var _time := 0.0
var _player_ref: Node3D = null


func _ready() -> void:
	add_to_group("pickups")
	add_to_group("pebbles" if resource_type == "stone" else "wood_pickups")
	_time = randf() * TAU
	_build_highlight()


func _build_highlight() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.28
	torus.outer_radius = 0.36
	torus.rings = 14
	torus.ring_segments = 6
	var mat := StandardMaterial3D.new()
	var col := Color("FFD470") if resource_type == "stone" else Color("E09F5A")
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 0.9
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.55
	torus.material = mat

	ring_mesh = MeshInstance3D.new()
	ring_mesh.mesh = torus
	ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_mesh.visibility_range_end = 26.0
	ring_mesh.position.y = 0.04
	add_child(ring_mesh)


func _process(delta: float) -> void:
	if collected:
		return
	if _player_ref == null or not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group("player") as Node3D
	if _player_ref == null:
		return
	var dx := _player_ref.global_position.x - global_position.x
	var dz := _player_ref.global_position.z - global_position.z
	var d_sq := dx * dx + dz * dz
	if d_sq > 625.0:
		return
	_time += delta * 2.5
	if ring_mesh != null:
		var s := 0.92 + 0.1 * sin(_time)
		ring_mesh.scale = Vector3(s, 1.0, s)
	if d_sq <= auto_pickup_radius * auto_pickup_radius:
		collect()


func collect() -> int:
	if collected:
		return 0
	collected = true
	if node_id != "":
		GameState.depleted_ids[node_id] = true
	remove_from_group("pickups")
	remove_from_group("pebbles")
	remove_from_group("wood_pickups")
	AudioManager.play_sfx("pickup", 0.1, -3.0)
	var burst_col := Color("D0D6DC") if resource_type == "stone" else Color("8D5B32")
	VfxHelper.spawn_burst(get_parent(), global_position + Vector3(0, 0.2, 0), burst_col, 8, 3.0)
	picked_up.emit(resource_type, amount)
	queue_free()
	return amount

extends StaticBody3D
## Gatherable Dead Tree or Rock resource node.
## - Dead Trees yield Wood when attacked (faster with Hammer) and disappear once depleted.
## - Boulders (Rocks) break with Hammer (or Pickaxe), yield Stone, and disappear once depleted.

signal harvested(resource_type: String, amount: int, depleted: bool)

const GameState = preload("game_state.gd")
const VfxHelper = preload("vfx_helper.gd")

@export_enum("tree", "rock") var kind := "tree"
@export var max_hp := 5

var node_id := ""
var hp := 5
var depleted := false
var base_scale := Vector3.ONE
var visual_node: Node3D = null
var col_shape: CollisionShape3D = null


func _ready() -> void:
	hp = max_hp
	add_to_group("resource_nodes")
	add_to_group("trees" if kind == "tree" else "rocks")
	col_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	for c in get_children():
		if c != col_shape and c is Node3D:
			visual_node = c as Node3D
			base_scale = visual_node.scale
			break


func hit(has_axe: bool, has_hammer: bool, has_pickaxe: bool, equipped_slot: int, hit_pos: Vector3) -> Dictionary:
	if depleted:
		return {"ok": false}

	if kind == "rock":
		var holding_stone_tool := (equipped_slot == 2 and has_hammer) or (equipped_slot == 3 and has_pickaxe)
		if not holding_stone_tool:
			AudioManager.play_sfx("clink_locked", 0.08, -3.0)
			VfxHelper.spawn_burst(get_parent(), hit_pos, Color("888888"), 5, 2.5)
			VfxHelper.shake_node(self, 0.03)
			return {"ok": false, "reason": "equip_stone_tool" if (has_hammer or has_pickaxe) else "need_hammer"}
		var dmg := 2
		var yield_amt := 4 if equipped_slot == 3 else 3
		hp = maxi(hp - dmg, 0)
		AudioManager.play_sfx("mine_stone", 0.1, -3.0)
		VfxHelper.spawn_burst(get_parent(), hit_pos, Color("A6ACB2"), 8, 4.2, "dirt_01_a.png", false)
		VfxHelper.shake_node(self, 0.05)
		var broke := hp <= 0
		if broke:
			AudioManager.play_sfx("rock_break", 0.08, -2.0)
			VfxHelper.spawn_sheet_fx(get_parent(), hit_pos, "impact_white_6x4.png", 6, 4, Color("CED4DA"), 2.1, 0.35)
			_deplete_permanently()
		harvested.emit("stone", yield_amt, broke)
		return {"ok": true, "type": "stone", "amount": yield_amt, "depleted": broke}

	# Dead Tree (ONLY cuttable while Axe is actually equipped in hand!)
	if not (has_axe and equipped_slot == 1):
		AudioManager.play_sfx("clink_locked", 0.08, -4.0)
		VfxHelper.spawn_burst(get_parent(), hit_pos, Color("8B6B4D"), 4, 2.2)
		VfxHelper.shake_node(self, 0.03)
		return {"ok": false, "reason": "equip_axe" if has_axe else "need_axe"}

	var tree_dmg := 2
	var wood_yield := 3
	hp = maxi(hp - tree_dmg, 0)
	AudioManager.play_sfx("chop_wood", 0.1, -3.0)
	VfxHelper.spawn_burst(get_parent(), hit_pos, Color("8D6B48"), 8, 4.2, "dirt_02_a.png", false)
	VfxHelper.shake_node(self, 0.07)
	var felled := hp <= 0
	if felled:
		VfxHelper.spawn_sheet_fx(get_parent(), hit_pos, "impact_white_6x4.png", 6, 4, Color("E9D8A6"), 2.4, 0.38)
		_deplete_permanently()
	harvested.emit("wood", wood_yield, felled)
	return {"ok": true, "type": "wood", "amount": wood_yield, "depleted": felled}


func _deplete_permanently() -> void:
	depleted = true
	if node_id != "":
		GameState.depleted_ids[node_id] = true
	remove_from_group("resource_nodes")
	remove_from_group("trees")
	remove_from_group("rocks")
	if col_shape != null:
		col_shape.set_deferred("disabled", true)
	if visual_node != null:
		var tw := create_tween()
		tw.tween_property(visual_node, "scale", base_scale * 0.04, 0.28)
		tw.tween_callback(queue_free)
	else:
		queue_free()

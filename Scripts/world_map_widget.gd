extends Control
## Top-center compact map widget (with rotating blue arrow pointing toward House / House Plot)
## + Click / [V] to expand full 240x240m map showing Player location, House, and Crafting Bench.

signal map_toggled(is_open: bool)

const GameState = preload("game_state.gd")

var hero: Node3D = null
var camera_pivot: Node3D = null
var house: Node = null
var level_manager: Node = null
var map_half_extent := 120.0

var is_expanded := false
var arrow_angle := 0.0
var house_distance := 0.0
var _last_arrow_angle := -999.0
var _last_dist_text := ""

var compact_btn: Button
var compact_arrow_canvas: Control
var compact_dist_lbl: Label
var expanded_overlay: ColorRect
var map_canvas: Control
var expanded_info_lbl: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_compact_bar()
	_build_expanded_modal()


func bind(p_hero: Node3D, p_house: Node, p_lm: Node, half_extent: float = 120.0) -> void:
	hero = p_hero
	camera_pivot = hero.get_node_or_null("CameraPivot") as Node3D if hero != null else null
	house = p_house
	level_manager = p_lm
	map_half_extent = half_extent


func toggle_expanded(open: bool = not is_expanded) -> void:
	is_expanded = open
	expanded_overlay.visible = open
	if open:
		_refresh_expanded_info()
		map_canvas.queue_redraw()
	map_toggled.emit(open)


func _get_target_world_pos() -> Vector3:
	if GameState.current_level == 2:
		if not GameState.l2_teacher_met:
			return GameState.l2_teacher_pos
		return GameState.l2_castle_pos
	return GameState.house_pos


func _get_target_label() -> String:
	if GameState.current_level == 2:
		return "Teacher" if not GameState.l2_teacher_met else "Castle"
	var built := house != null and bool(house.call("is_built"))
	return "House" if built else "House Plot"


func _process(_delta: float) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var to_house := _get_target_world_pos() - hero.global_position
	to_house.y = 0.0
	house_distance = to_house.length()

	var fwd := Vector3(0.0, 0.0, -1.0)
	var right := Vector3(1.0, 0.0, 0.0)
	if camera_pivot != null and is_instance_valid(camera_pivot):
		fwd = -camera_pivot.global_basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		right = camera_pivot.global_basis.x
		right.y = 0.0
		right = right.normalized()

	var screen_dir := Vector2(right.dot(to_house), -fwd.dot(to_house))
	if screen_dir.length_squared() > 0.0001:
		arrow_angle = screen_dir.angle() + PI * 0.5
	else:
		arrow_angle = 0.0

	if compact_dist_lbl != null:
		var target_name := _get_target_label()
		var next_txt := "%s • %dm" % [target_name, int(roundf(house_distance))]
		if next_txt != _last_dist_text:
			_last_dist_text = next_txt
			compact_dist_lbl.text = next_txt
	if compact_arrow_canvas != null and absf(arrow_angle - _last_arrow_angle) > 0.015:
		_last_arrow_angle = arrow_angle
		compact_arrow_canvas.queue_redraw()
	if is_expanded and map_canvas != null:
		_refresh_expanded_info()
		map_canvas.queue_redraw()


func _refresh_expanded_info() -> void:
	if hero == null or expanded_info_lbl == null:
		return
	var h_str := _get_target_label()
	if GameState.current_level != 2:
		var built := house != null and bool(house.call("is_built"))
		var tier := int(house.get("house_tier")) if house != null else 0
		h_str = ("House Tier %d" % tier) if built else "House Plot"
	expanded_info_lbl.text = "You: (%.0f, %.0f)   •   %s: %.0fm away" % [
		hero.global_position.x, hero.global_position.z, h_str, house_distance
	]


func _build_compact_bar() -> void:
	var anchor := HBoxContainer.new()
	anchor.anchor_left = 0.5
	anchor.anchor_right = 0.5
	anchor.offset_left = -115
	anchor.offset_right = 115
	anchor.offset_top = 14
	anchor.offset_bottom = 66
	anchor.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(anchor)

	compact_btn = Button.new()
	compact_btn.custom_minimum_size = Vector2(226, 52)
	compact_btn.focus_mode = Control.FOCUS_NONE
	compact_btn.tooltip_text = "Click or press [V] to open Map"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.11, 0.09, 0.88)
	sb.border_color = Color("339AF0")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	compact_btn.add_theme_stylebox_override("normal", sb)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.11, 0.17, 0.14, 0.95)
	compact_btn.add_theme_stylebox_override("hover", sb_h)
	compact_btn.add_theme_stylebox_override("pressed", sb_h)
	compact_btn.pressed.connect(func(): toggle_expanded(true))
	anchor.add_child(compact_btn)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compact_btn.add_child(row)

	var pad_l := Control.new()
	pad_l.custom_minimum_size = Vector2(6, 0)
	pad_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pad_l)

	compact_arrow_canvas = Control.new()
	compact_arrow_canvas.custom_minimum_size = Vector2(36, 36)
	compact_arrow_canvas.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	compact_arrow_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compact_arrow_canvas.draw.connect(_draw_compact_blue_arrow)
	row.add_child(compact_arrow_canvas)

	var txt_col := VBoxContainer.new()
	txt_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	txt_col.add_theme_constant_override("separation", 0)
	txt_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(txt_col)

	compact_dist_lbl = Label.new()
	compact_dist_lbl.text = "House Plot • 0m"
	compact_dist_lbl.add_theme_font_size_override("font_size", 15)
	compact_dist_lbl.add_theme_color_override("font_color", Color("74C0FC"))
	compact_dist_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt_col.add_child(compact_dist_lbl)

	var sub := Label.new()
	sub.text = "MAP  (Click / [V])"
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", Color("CED4DA"))
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt_col.add_child(sub)


func _draw_compact_blue_arrow() -> void:
	if compact_arrow_canvas == null:
		return
	var c := compact_arrow_canvas.size * 0.5
	compact_arrow_canvas.draw_circle(c, 16.0, Color(0.08, 0.16, 0.25, 0.9))
	compact_arrow_canvas.draw_arc(c, 16.0, 0.0, TAU, 24, Color("339AF0"), 2.0)

	# Blue directional arrow pointing toward House / House Plot
	var pts := PackedVector2Array([
		Vector2(0.0, -12.0),
		Vector2(8.0, 8.0),
		Vector2(0.0, 4.0),
		Vector2(-8.0, 8.0),
	])
	var rot_pts := PackedVector2Array()
	for p in pts:
		rot_pts.append(c + p.rotated(arrow_angle))
	compact_arrow_canvas.draw_colored_polygon(rot_pts, Color("339AF0"))
	compact_arrow_canvas.draw_polyline(rot_pts + PackedVector2Array([rot_pts[0]]), Color("A5D8FF"), 1.5)


func _build_expanded_modal() -> void:
	expanded_overlay = ColorRect.new()
	expanded_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	expanded_overlay.color = Color(0.0, 0.0, 0.0, 0.68)
	expanded_overlay.visible = false
	add_child(expanded_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	expanded_overlay.add_child(center)

	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.11, 0.09, 0.97)
	sb.border_color = Color("339AF0")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)

	var title := Label.new()
	title.text = "JUNGLE MAP"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("74C0FC"))
	box.add_child(title)

	expanded_info_lbl = Label.new()
	expanded_info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	expanded_info_lbl.add_theme_font_size_override("font_size", 15)
	expanded_info_lbl.add_theme_color_override("font_color", Color("FFE082"))
	box.add_child(expanded_info_lbl)

	map_canvas = Control.new()
	map_canvas.custom_minimum_size = Vector2(400, 400)
	map_canvas.draw.connect(_draw_full_map)
	box.add_child(map_canvas)

	var legend := Label.new()
	legend.text = "Blue Arrow: You   •   Gold House: Shelter / Plot   •   Orange: Table   •   Red Border: Trespassing Zone"
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.add_theme_font_size_override("font_size", 13)
	legend.add_theme_color_override("font_color", Color("CED4DA"))
	box.add_child(legend)

	var close_btn := Button.new()
	close_btn.text = "Close Map  [V / Esc]"
	close_btn.custom_minimum_size = Vector2(210, 40)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.add_theme_font_size_override("font_size", 16)
	close_btn.pressed.connect(func(): toggle_expanded(false))
	box.add_child(close_btn)


func _world_to_map(pos: Vector3, sz: Vector2) -> Vector2:
	var nx := clampf((pos.x + map_half_extent) / (map_half_extent * 2.0), 0.02, 0.98)
	var nz := clampf((pos.z + map_half_extent) / (map_half_extent * 2.0), 0.02, 0.98)
	return Vector2(nx * sz.x, nz * sz.y)


func _draw_full_map() -> void:
	if map_canvas == null:
		return
	var sz := map_canvas.size
	map_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color("162219"))
	map_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color("E03131"), false, 3.0)
	var inner_off := sz * (8.0 / maxf(map_half_extent * 2.0, 1.0))
	map_canvas.draw_rect(Rect2(inner_off, sz - inner_off * 2.0), Color(0.90, 0.22, 0.22, 0.55), false, 1.5)

	# Grid lines
	for g in range(1, 4):
		var p := float(g) * 0.25
		map_canvas.draw_line(Vector2(sz.x * p, 0), Vector2(sz.x * p, sz.y), Color(1, 1, 1, 0.08), 1.0)
		map_canvas.draw_line(Vector2(0, sz.y * p), Vector2(sz.x, sz.y * p), Color(1, 1, 1, 0.08), 1.0)

	var hp := _world_to_map(_get_target_world_pos(), sz)
	if GameState.current_level == 2:
		# Draw Teacher Outpost (green circle)
		var tp := _world_to_map(GameState.l2_teacher_pos, sz)
		map_canvas.draw_circle(tp, 8.0, Color("8CE99A"))
		# Draw remaining Magic Crystals (cyan diamonds)
		for i in GameState.l2_crystal_positions.size():
			var cid := "crystal_%d" % i
			if GameState.l2_collected_crystals.has(cid):
				continue
			var cp_m := _world_to_map(GameState.l2_crystal_positions[i], sz)
			map_canvas.draw_colored_polygon(PackedVector2Array([
				cp_m + Vector2(0, -6), cp_m + Vector2(6, 0), cp_m + Vector2(0, 6), cp_m + Vector2(-6, 0)
			]), Color("5CE1E6"))
		# Draw 6 Night Safe Houses (gold/green dots along progression)
		for op in get_tree().get_nodes_in_group("dungeon_outposts"):
			var op3 := op as Node3D
			if op3 != null:
				var om := _world_to_map(op3.global_position, sz)
				var oc := Color("8CE99A") if bool(op.call("is_built")) else Color("FFA94D")
				map_canvas.draw_circle(om, 5.5, oc)
		# Draw Magic School Castle
		var cas_m := _world_to_map(GameState.l2_castle_pos, sz)
		map_canvas.draw_rect(Rect2(cas_m - Vector2(12, 12), Vector2(24, 24)), Color("FFD166"))
		map_canvas.draw_rect(Rect2(cas_m - Vector2(12, 12), Vector2(24, 24)), Color.BLACK, false, 1.8)
	else:
		# Crafting Bench marker (if crafted)
		if level_manager != null and bool(level_manager.get("bench_crafted")):
			var bp := _world_to_map(GameState.bench_pos, sz)
			map_canvas.draw_rect(Rect2(bp - Vector2(6, 6), Vector2(12, 12)), Color("FFA94D"))

		# House / House Plot marker
		var house_pts := PackedVector2Array([
			hp + Vector2(0, -12),
			hp + Vector2(11, -2),
			hp + Vector2(8, -2),
			hp + Vector2(8, 10),
			hp + Vector2(-8, 10),
			hp + Vector2(-8, -2),
			hp + Vector2(-11, -2),
		])
		map_canvas.draw_colored_polygon(house_pts, Color("FFD166"))
		map_canvas.draw_polyline(house_pts + PackedVector2Array([house_pts[0]]), Color.BLACK, 1.5)

	# Player position + facing arrow
	if hero != null and is_instance_valid(hero):
		var pp := _world_to_map(hero.global_position, sz)
		# Dotted guide line from player to house
		map_canvas.draw_line(pp, hp, Color(0.20, 0.60, 0.94, 0.45), 2.0)

		var yaw := 0.0
		if camera_pivot != null and is_instance_valid(camera_pivot):
			var fwd := -camera_pivot.global_basis.z
			yaw = Vector2(fwd.x, fwd.z).angle() + PI * 0.5
		var p_pts := PackedVector2Array([
			Vector2(0, -11),
			Vector2(7, 8),
			Vector2(0, 4),
			Vector2(-7, 8),
		])
		var rot_p := PackedVector2Array()
		for pt in p_pts:
			rot_p.append(pp + pt.rotated(yaw))
		map_canvas.draw_colored_polygon(rot_p, Color("339AF0"))
		map_canvas.draw_polyline(rot_p + PackedVector2Array([rot_p[0]]), Color.WHITE, 1.5)

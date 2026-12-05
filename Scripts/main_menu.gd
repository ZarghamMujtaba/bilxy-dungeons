extends Control
## Loading screen -> main menu (Start Game / Select Character / Exit) -> character select.

const GameState = preload("game_state.gd")
const AnimHelper = preload("anim_helper.gd")
const CharacterOutfitBuilder = preload("character_outfit_builder.gd")
const STARTING_SCREEN_PATH := "res://assets/Starting screen.jpeg"
const LOADING_BG_PATH := "res://assets/final assets/WhatsApp Image 2026-12-04 at 6.40.53 PM.jpeg"

enum Phase { SPLASH, LOADING, MENU, SELECT }

@export var world_scene_path := "res://world.tscn"
@export var game_title := "Bilxy Dungeons"
@export var min_loading_time := 0.15
@export var background_color := Color("070B16")

var phase: Phase = Phase.SPLASH
var load_paths: Array[String] = []
var loading_elapsed := 0.0
var loading_finished := false
var pending_scene_path := ""
var _splash_pulse := 0.0
var _splash_ready_delay := 0.15

var splash_panel: Control
var splash_prompt: Label
var loading_panel: Control
var menu_panel: Control
var select_panel: Control
var progress_bar: ProgressBar
var loading_label: Label
var selected_label: Label
var d1_status_label: Label
var error_label: Label
var continue_btn: Button
var start_btn: Button
var l2_btn: Button
var preview_pivot: Node3D
var char_buttons := {}
var pending_char := ""
var _ornate_style_cache := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameState.with_weapon = false
	GameState.load_progression()

	var bg := ColorRect.new()
	bg.color = background_color
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	_build_splash()
	_build_loading()
	_build_menu()
	_build_select()
	if GameState.skip_splash_once:
		GameState.skip_splash_once = false
		AudioManager.start_menu_music()
		_show_phase(Phase.MENU)
	else:
		_show_phase(Phase.SPLASH)


# ---------------------------------------------------------------- UI helpers

func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	return l


func _button(text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(440, 64)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.08, 0.95))
	b.add_theme_constant_override("outline_size", 5)
	b.pressed.connect(callback)
	_style_action_button(b, Color("0A1738"), Color("163B8C"), Color("C99B3C"))
	return b


func _get_ornate_btn_tex(core_col: Color, glow_col: Color, border_gold: Color, active_glow: bool) -> ImageTexture:
	var key := "%s|%s|%s|%d" % [core_col.to_html(), glow_col.to_html(), border_gold.to_html(), int(active_glow)]
	if _ornate_style_cache.has(key):
		return _ornate_style_cache[key] as ImageTexture
	var w := 280
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var inset_x := 16.0
	var inset_y := 6.0
	var half_w := float(w) * 0.5
	var half_h := float(h) * 0.5
	var gold_hi := Color("FFF0AD")
	var gold_dark := Color("593D12")
	var gem_col := Color("58B8FF") if active_glow else Color("2E7DD1")

	for py in h:
		for px in w:
			var dx := absf(float(px) - half_w)
			var dy := absf(float(py) - half_h)
			# Subtle tapered heraldic shield silhouette at left/right ends
			var tip_pull := maxf(0.0, (dx - (half_w - inset_x - 16.0)) * 0.38)
			var ry := half_h - inset_y - tip_pull * 0.55
			var rx := half_w - inset_x
			if ry < 4.0:
				continue
			var norm_y := dy / ry
			var norm_x := dx / rx
			var edge_d := maxf(norm_x, norm_y)
			# Rounded end-cap curve
			if norm_x > 0.88 and norm_y > 0.65:
				var cx := (norm_x - 0.88) / 0.12
				var cy := (norm_y - 0.65) / 0.35
				edge_d = maxf(edge_d, 0.88 + sqrt(cx * cx + cy * cy) * 0.14)

			# Outer arcane blue halo when hovered/focused
			if edge_d > 1.0:
				if active_glow:
					var halo := clampf(1.0 - (edge_d - 1.0) * 6.5, 0.0, 1.0)
					if halo > 0.02:
						img.set_pixel(px, py, Color(glow_col.r, glow_col.g, glow_col.b, halo * 0.62))
				elif edge_d < 1.10:
					var sh := clampf(1.0 - (edge_d - 1.0) * 10.0, 0.0, 1.0)
					img.set_pixel(px, py, Color(0.0, 0.02, 0.06, sh * 0.48))
				continue

			# Beveled gold double-border layers
			var border_band := edge_d
			var vert_shade := clampf(1.0 - (float(py) / float(h)) * 0.45, 0.45, 1.1)
			if border_band > 0.94:
				img.set_pixel(px, py, gold_dark.lerp(border_gold, 0.45))
			elif border_band > 0.88:
				var gcol := border_gold.lerp(gold_hi, clampf(vert_shade - 0.35, 0.0, 1.0))
				if active_glow:
					gcol = gcol.lerp(glow_col, 0.32)
				img.set_pixel(px, py, gcol)
			elif border_band > 0.84:
				img.set_pixel(px, py, gold_dark)
			elif border_band > 0.80:
				var inner_g := gold_hi if not active_glow else glow_col.lerp(gold_hi, 0.45)
				img.set_pixel(px, py, inner_g)
			else:
				# Deep sapphire velvet radial fill + horizontal subtle filigree sheen
				var center_f := clampf(1.0 - (dx / rx) * 0.42 - (dy / ry) * 0.35, 0.0, 1.0)
				var base := core_col.darkened(0.45).lerp(core_col.lightened(0.28), center_f)
				if active_glow:
					base = base.lerp(glow_col, 0.25 * center_f)
				# Fine inner corner filigree accents
				if dx > rx - 30.0 and dx < rx - 14.0 and dy < 12.0:
					var d_gem := Vector2(dx - (rx - 22.0), dy).length()
					if d_gem < 3.6:
						base = gem_col.lightened(0.35 if d_gem < 1.8 else 0.0)
					elif d_gem < 5.6:
						base = border_gold
				img.set_pixel(px, py, Color(base.r, base.g, base.b, 0.96))

	# Diamond brass crest finials on left & right horizontal midpoint tips
	for sx in [10, w - 11]:
		for ox in range(-6, 7):
			for oy in range(-6, 7):
				var md := absf(float(ox)) + absf(float(oy))
				if md <= 6.0:
					var px := clampi(sx + ox, 0, w - 1)
					var py := clampi(int(half_h) + oy, 0, h - 1)
					if md <= 2.2:
						img.set_pixel(px, py, gem_col.lightened(0.25))
					elif md <= 4.5:
						img.set_pixel(px, py, gold_hi if oy <= 0 else border_gold)
					else:
						img.set_pixel(px, py, gold_dark)

	var tex := ImageTexture.create_from_image(img)
	_ornate_style_cache[key] = tex
	return tex


func _style_action_button(b: Button, normal_col: Color, hover_col: Color, border_col: Color = Color("C99B3C")) -> void:
	var n_tex := _get_ornate_btn_tex(normal_col, Color("3BA4FF"), border_col, false)
	var h_tex := _get_ornate_btn_tex(hover_col, Color("66C7FF"), Color("FFE89E"), true)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxTexture.new()
		sb.texture = h_tex if (state == "hover" or state == "pressed" or state == "focus") else n_tex
		sb.texture_margin_left = 44.0
		sb.texture_margin_right = 44.0
		sb.texture_margin_top = 14.0
		sb.texture_margin_bottom = 14.0
		sb.content_margin_left = 30.0
		sb.content_margin_right = 30.0
		sb.content_margin_top = 10.0
		sb.content_margin_bottom = 10.0
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", Color("F6E4B0"))
	b.add_theme_color_override("font_hover_color", Color("FFFFFF"))
	b.add_theme_color_override("font_focus_color", Color("FFFFFF"))
	b.add_theme_color_override("font_pressed_color", Color("FFF3C4"))


# ---------------------------------------------------------------- build screens

func _build_splash() -> void:
	var root_ctrl := Control.new()
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP

	var black_bg := ColorRect.new()
	black_bg.color = Color.BLACK
	black_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(black_bg)

	var img := TextureRect.new()
	img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(STARTING_SCREEN_PATH):
		img.texture = load(STARTING_SCREEN_PATH) as Texture2D
	root_ctrl.add_child(img)

	# Subtle bottom gradient strip for crisp small prompt legibility
	var strip := ColorRect.new()
	strip.color = Color(0.0, 0.0, 0.0, 0.45)
	strip.anchor_left = 0.0
	strip.anchor_right = 1.0
	strip.anchor_top = 1.0
	strip.anchor_bottom = 1.0
	strip.offset_top = -72.0
	strip.offset_bottom = 0.0
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(strip)

	splash_prompt = _label("Click anywhere or press any key to continue", 18)
	splash_prompt.add_theme_color_override("font_color", Color(0.96, 0.96, 0.92, 0.92))
	splash_prompt.add_theme_constant_override("outline_size", 5)
	splash_prompt.anchor_left = 0.0
	splash_prompt.anchor_right = 1.0
	splash_prompt.anchor_top = 1.0
	splash_prompt.anchor_bottom = 1.0
	splash_prompt.offset_top = -54.0
	splash_prompt.offset_bottom = -18.0
	splash_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(splash_prompt)

	add_child(root_ctrl)
	splash_panel = root_ctrl


func _build_loading() -> void:
	var root_ctrl := Control.new()
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bg_img := TextureRect.new()
	bg_img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists(LOADING_BG_PATH):
		bg_img.texture = load(LOADING_BG_PATH) as Texture2D
	root_ctrl.add_child(bg_img)

	# Bottom atmospheric scrim for legible golden progress bar over artwork
	var scrim := ColorRect.new()
	scrim.color = Color(0.03, 0.05, 0.11, 0.72)
	scrim.anchor_left = 0.0; scrim.anchor_right = 1.0
	scrim.anchor_top = 1.0; scrim.anchor_bottom = 1.0
	scrim.offset_top = -175.0; scrim.offset_bottom = 0.0
	root_ctrl.add_child(scrim)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.anchor_left = 0.5; box.anchor_right = 0.5
	box.anchor_top = 1.0; box.anchor_bottom = 1.0
	box.offset_left = -310.0; box.offset_right = 310.0
	box.offset_top = -142.0; box.offset_bottom = -28.0

	loading_label = _label("Loading Dungeon...", 24)
	loading_label.add_theme_color_override("font_color", Color("F6E4B0"))
	box.add_child(loading_label)

	progress_bar = ProgressBar.new()
	progress_bar.custom_minimum_size = Vector2(620, 32)
	progress_bar.max_value = 100.0
	progress_bar.show_percentage = false
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.05, 0.09, 0.20, 0.92)
	bar_bg.border_color = Color("C99B3C")
	bar_bg.set_border_width_all(3)
	bar_bg.set_corner_radius_all(8)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color("F5C443")
	bar_fill.border_color = Color("FFF3B0")
	bar_fill.set_border_width_all(1)
	bar_fill.set_corner_radius_all(6)
	progress_bar.add_theme_stylebox_override("background", bar_bg)
	progress_bar.add_theme_stylebox_override("fill", bar_fill)
	box.add_child(progress_bar)

	root_ctrl.add_child(box)
	add_child(root_ctrl)
	loading_panel = root_ctrl


func _build_menu() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	var title_lbl := _label(game_title, 70)
	title_lbl.add_theme_color_override("font_color", Color("F3D37A"))
	title_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.09, 0.24, 1.0))
	title_lbl.add_theme_constant_override("outline_size", 10)
	box.add_child(title_lbl)
	d1_status_label = _label("DUNGEON 1 COMPLETED!", 24)
	d1_status_label.add_theme_color_override("font_color", Color("8CE99A"))
	d1_status_label.visible = false
	box.add_child(d1_status_label)
	selected_label = _label("", 22)
	selected_label.add_theme_color_override("font_color", Color("E8DEC0"))
	box.add_child(selected_label)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 14)
	box.add_child(spacer)
	continue_btn = _button("Continue Saved Game", _on_continue_saved)
	_style_action_button(continue_btn, Color("0F3B2E"), Color("185E48"), Color("C99B3C"))
	box.add_child(continue_btn)
	start_btn = _button("Dungeon 1: Start Game", _on_start)
	_style_action_button(start_btn, Color("0A1738"), Color("163D8E"), Color("C99B3C"))
	box.add_child(start_btn)
	l2_btn = _button("Dungeon 2: The Teacher's Hollow", _on_start_level2)
	_style_action_button(l2_btn, Color("0D214D"), Color("1A4B9E"), Color("D4A646"))
	box.add_child(l2_btn)
	box.add_child(_button("Select Character", _on_open_select))
	var exit_b := _button("Exit", _on_exit)
	_style_action_button(exit_b, Color("20132A"), Color("3E1E3B"), Color("B88B38"))
	box.add_child(exit_b)
	error_label = _label("", 20)
	error_label.add_theme_color_override("font_color", Color("FF7777"))
	box.add_child(error_label)
	center.add_child(box)
	add_child(center)
	menu_panel = center


func _build_select() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 40)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 40)
	margin.add_child(row)

	# Left: 3D preview with its own little world
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(svc)

	var vp := SubViewport.new()
	vp.own_world_3d = true
	svc.add_child(vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("17241C")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("A0B0A5")
	env.ambient_light_energy = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)

	var light := DirectionalLight3D.new()
	light.light_energy = 1.25
	light.rotation_degrees = Vector3(-35.0, -30.0, 0.0)
	vp.add_child(light)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.0, 2.75)
	cam.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
	vp.add_child(cam)

	preview_pivot = Node3D.new()
	vp.add_child(preview_pivot)

	# Right: 6 new Hero character buttons in clean 2-column grid
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.custom_minimum_size = Vector2(460, 0)
	col.add_child(_label("Select Character", 40))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var group := ButtonGroup.new()
	for n in GameState.PLAYER_CHARACTERS:
		var b := Button.new()
		b.text = n
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(218, 52)
		b.add_theme_font_size_override("font_size", 19)
		_style_action_button(b, Color("0A1738"), Color("163B8C"), Color("C99B3C"))
		b.pressed.connect(_on_character_picked.bind(n))
		grid.add_child(b)
		char_buttons[n] = b
	col.add_child(grid)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	col.add_child(spacer)

	var select_btn := _button("Select", _on_select_confirm)
	_style_action_button(select_btn, Color("1F6E43"), Color("2A8C56"), Color("74C69D"))
	col.add_child(select_btn)

	var back_btn := _button("Back", _on_select_back)
	_style_action_button(back_btn, Color("6B2D2D"), Color("8C3B3B"), Color("E5989B"))
	col.add_child(back_btn)
	row.add_child(col)

	add_child(margin)
	select_panel = margin


# ---------------------------------------------------------------- loading

func _start_loading(target_scene: String = world_scene_path) -> void:
	load_paths.clear()
	loading_elapsed = 0.0
	loading_finished = false
	pending_scene_path = target_scene
	_collect_models(GameState.HEROES_DIR)
	_collect_models(GameState.NATURE_DIR)
	_collect_models(GameState.CHARACTERS_DIR)
	for anim_res: String in ["res://assets/ual1_hero_anims.tres", "res://assets/ual1_outfit_anims.tres"]:
		if ResourceLoader.exists(anim_res) and not load_paths.has(anim_res):
			load_paths.append(anim_res)
	var fs_dir := "res://assets/fire_sword_free_pack/separated_frames_clean/"
	for fi in range(1, 11):
		var fp := "%s%d.png" % [fs_dir, fi]
		if ResourceLoader.exists(fp) and not load_paths.has(fp):
			load_paths.append(fp)
	if target_scene.ends_with("world_l2.tscn"):
		for mf: String in ["Floor_UnevenBrick.gltf", "Floor_RedBrick.gltf", "Wall_UnevenBrick_Straight.gltf",
				"Wall_UnevenBrick_Window_Wide_Round.gltf", "Wall_UnevenBrick_Door_Round.gltf",
				"DoorFrame_Round_Brick.gltf", "Door_8_Round.gltf", "Balcony_Cross_Straight.gltf",
				"Roof_Front_Brick8.gltf", "Roof_RoundTiles_8x14.gltf", "Roof_Tower_RoundTiles.gltf",
				"Prop_Chimney2.gltf", "Stairs_Exterior_Straight.gltf"]:
			var mp := GameState.MEDIEVAL_DIR + mf
			if ResourceLoader.exists(mp) and not load_paths.has(mp):
				load_paths.append(mp)
		var pps_d := "res://assets/PPs_Dungeon_LowPoly_AssetPack_Demo/PPs_Dungeon_LowPoly_AssetPack_Demo/fbx Files/"
		for pf: String in ["Column_Tall.fbx", "BookShelves_Empty.fbx", "Wooden_Table.fbx", "Chest_Large.fbx", "Barrel.fbx", "Elevation_Circle.fbx", "Throne.fbx", "Couldron.fbx"]:
			var pp := pps_d + pf
			if ResourceLoader.exists(pp) and not load_paths.has(pp):
				load_paths.append(pp)
	for op in CharacterOutfitBuilder.get_outfit_scene_paths():
		if not load_paths.has(op):
			load_paths.append(op)
	if ResourceLoader.exists(target_scene):
		load_paths.append(target_scene)
	for p in load_paths:
		ResourceLoader.load_threaded_request(p)


func _collect_models(dir_path: String) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		push_warning("main_menu: folder not found: " + dir_path)
		return
	for f in d.get_files():
		var fname := f
		if fname.ends_with(".import"):
			fname = fname.trim_suffix(".import")
		elif fname.ends_with(".remap"):
			fname = fname.trim_suffix(".remap")
		if fname.ends_with(".gltf") or fname.ends_with(".glb"):
			var p := dir_path + fname
			if not load_paths.has(p):
				load_paths.append(p)


func _input(event: InputEvent) -> void:
	if phase != Phase.SPLASH or _splash_ready_delay > 0.0:
		return
	var triggered: bool = (event is InputEventMouseButton and event.is_pressed()) \
		or (event is InputEventKey and event.is_pressed() and not (event as InputEventKey).echo) \
		or (event is InputEventScreenTouch and event.is_pressed()) \
		or (event is InputEventJoypadButton and event.is_pressed())
	if triggered:
		get_viewport().set_input_as_handled()
		_advance_from_splash()


func _advance_from_splash() -> void:
	if phase != Phase.SPLASH:
		return
	AudioManager.play_sfx("ui_click")
	AudioManager.start_menu_music()
	_show_phase(Phase.MENU)


func _process(delta: float) -> void:
	if phase == Phase.LOADING and not loading_finished:
		_update_loading(delta)
	if phase == Phase.SPLASH:
		if _splash_ready_delay > 0.0:
			_splash_ready_delay = maxf(0.0, _splash_ready_delay - delta)
		_splash_pulse += delta * 2.6
		if splash_prompt != null:
			splash_prompt.modulate.a = 0.55 + 0.45 * (0.5 + 0.5 * sin(_splash_pulse))
	elif phase == Phase.SELECT and preview_pivot != null:
		preview_pivot.rotation.y += delta * 0.8


func _update_loading(delta: float) -> void:
	loading_elapsed += delta
	var done := 0
	for p in load_paths:
		if ResourceLoader.load_threaded_get_status(p) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			done += 1
	var total := load_paths.size()
	var pct := 100 if total == 0 else clampi(int(roundf(float(done) / float(total) * 100.0)), 0, 100)
	progress_bar.value = float(pct)
	loading_label.text = "Loading Dungeon... %d%%" % pct

	if done >= total and loading_elapsed >= min_loading_time and not loading_finished:
		loading_finished = true
		progress_bar.value = 100.0
		loading_label.text = "Loading Dungeon... 100%"
		for p in load_paths:
			if ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_LOADED:
				GameState.cache.append(ResourceLoader.load_threaded_get(p))
		AudioManager.play_sfx("objective_done", 0.0, -6.0)
		var scene_to_enter := pending_scene_path if pending_scene_path != "" else world_scene_path
		call_deferred("_enter_loaded_scene", scene_to_enter)


func _enter_loaded_scene(scene_to_enter: String) -> void:
	get_tree().change_scene_to_file(scene_to_enter)


# ---------------------------------------------------------------- phases / buttons

func _show_phase(p: Phase) -> void:
	phase = p
	if splash_panel != null:
		splash_panel.visible = p == Phase.SPLASH
	loading_panel.visible = p == Phase.LOADING
	menu_panel.visible = p == Phase.MENU
	select_panel.visible = p == Phase.SELECT
	if p == Phase.MENU:
		var has_save := GameState.has_save_file()
		if d1_status_label != null:
			d1_status_label.visible = GameState.dungeon1_completed
		if l2_btn != null:
			l2_btn.visible = GameState.dungeon1_completed
			if GameState.dungeon1_completed:
				l2_btn.text = "Continue to Dungeon 2"
				_style_action_button(l2_btn, Color("0E344A"), Color("1B5E86"), Color("E6BD5C"))
		if continue_btn != null:
			continue_btn.visible = has_save
			if has_save:
				var s := GameState.get_save_summary()
				continue_btn.text = "Continue (Day %d • Kills: %d)" % [int(s.get("day_number", 1)), int(s.get("kills", 0))]
		if start_btn != null:
			start_btn.text = "Dungeon 1: New Game" if has_save else "Dungeon 1: Start Game"
		selected_label.text = "Character: %s" % GameState.character


func _begin_loading_scene(target_scene: String) -> void:
	if not ResourceLoader.exists(target_scene):
		error_label.text = "Dungeon scene not found: " + target_scene
		return
	_show_phase(Phase.LOADING)
	_start_loading(target_scene)


func _on_continue_saved() -> void:
	AudioManager.play_sfx("ui_click")
	if not GameState.load_from_disk():
		error_label.text = "Could not load saved game."
		return
	var target_scene := "res://world_l2.tscn" if GameState.current_level == 2 else world_scene_path
	_begin_loading_scene(target_scene)


func _on_start() -> void:
	AudioManager.play_sfx("ui_click")
	GameState.delete_save_file()
	GameState.reset_level_state()
	_begin_loading_scene(world_scene_path)


func _on_start_level2() -> void:
	AudioManager.play_sfx("portal_build", 0.04, -3.0)
	GameState.delete_save_file()
	GameState.reset_level2_state(GameState.dungeon1_completed)
	_begin_loading_scene("res://world_l2.tscn")


func _on_exit() -> void:
	AudioManager.play_sfx("ui_click")
	get_tree().quit()


func _on_open_select() -> void:
	AudioManager.play_sfx("ui_open")
	pending_char = GameState.character
	for n in char_buttons:
		(char_buttons[n] as Button).set_pressed_no_signal(n == pending_char)
	_show_phase(Phase.SELECT)
	_refresh_preview()


func _on_character_picked(n: String) -> void:
	AudioManager.play_sfx("ui_click")
	pending_char = n
	_refresh_preview()


func _on_select_confirm() -> void:
	AudioManager.play_sfx("craft", 0.03, -5.0)
	GameState.character = pending_char
	GameState.with_weapon = false
	_show_phase(Phase.MENU)


func _on_select_back() -> void:
	AudioManager.play_sfx("ui_close")
	_show_phase(Phase.MENU)


func _refresh_preview() -> void:
	for c in preview_pivot.get_children():
		preview_pivot.remove_child(c)
		c.queue_free()
	var inst := CharacterOutfitBuilder.instantiate_hero(pending_char)
	if inst == null:
		return
	preview_pivot.add_child(inst)
	AnimHelper.hide_weapon_meshes(inst)
	var ap := AnimHelper.find_player(inst)
	if ap != null:
		AnimHelper.attach_ual1_library(ap)
		var idle := AnimHelper.find_anim(ap, ["ual/Idle", "idle_neutral", "idle"])
		AnimHelper.set_loop(ap, [idle])
		AnimHelper.play(ap, idle)

extends Node
## Day/night cycle + night counter (7 nights) + Bounce Back morning restore.
## Emits night_started, day_started, and all_nights_survived.
## Testing: hold the N key to fast-forward time.

signal night_started(night_number: int)
signal day_started(day_number: int)
signal all_nights_survived

const GameState = preload("game_state.gd")

@export_group("Time")
@export var total_nights := 7
@export var starting_day_number := 1
@export var starting_night_number := 0
@export var cycle_duration := 300.0 ## seconds for one full day + night
@export_range(0.0, 1.0) var start_time := 0.28 ## 0 = midnight, 0.25 = sunrise, 0.5 = noon, 0.75 = sunset
@export var fast_forward_speed := 30.0 ## speed while holding N

@export_group("Look")
@export var sun_day_energy := 1.15
@export var day_color := Color("9EC2D8") ## bright clear sky during day
@export var day_ambient_color := Color("CFE2D0")
@export var night_color := Color("0C1320") ## misty dark night
@export var night_ambient_color := Color("20304F")
@export var day_ambient := 0.85
@export var night_ambient := 0.24
@export var fog_lead_seconds := 15.0 ## Fog starts 15s before nightfall
@export var fog_start_from_player := 5.0 ## Fog begins 5m away from character (+3.5m camera)
@export var night_fog_end := 22.0

@export_group("HUD")
@export var show_hud := false

var time_of_day := 0.28 ## 0..1
var current_night := 0
var day_number := 1
var is_night := false
var finished := false
var lantern_fog_clear := false

var sun: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial = null
var hud_label: Label
var _hero_ref: Node = null
var _vis_timer := 0.0


func _ready() -> void:
	if GameState.resume_from_save:
		day_number = GameState.saved_day_number
		current_night = GameState.saved_night_number
		time_of_day = GameState.saved_time_of_day
		is_night = GameState.saved_is_night
	elif GameState.bounce_back_active:
		day_number = GameState.saved_day_number
		current_night = GameState.saved_night_number
		time_of_day = 0.28
		is_night = false
	else:
		day_number = starting_day_number
		current_night = starting_night_number
		time_of_day = start_time

	set_process(false)
	# world_builder.gd creates Sun and WorldEnvironment in its _ready(), so wait one frame.
	await get_tree().process_frame

	sun = get_node_or_null("../Sun") as DirectionalLight3D
	var we := get_node_or_null("../WorldEnvironment") as WorldEnvironment
	if sun == null or we == null or we.environment == null:
		push_warning("day_night_cycle: could not find ../Sun or ../WorldEnvironment")
		return
	env = we.environment
	if env.sky != null and env.sky.sky_material is ShaderMaterial:
		sky_mat = env.sky.sky_material as ShaderMaterial

	_update_visuals()
	AudioManager.set_level2_music(starting_day_number >= 8)
	AudioManager.start_music(is_night)
	AudioManager.set_rain_ambience(is_night and (current_night % 2 == 0))

	if show_hud:
		_build_hud()
	set_process(true)


func _process(delta: float) -> void:
	if finished:
		return
	var speed := fast_forward_speed if Input.is_key_pressed(KEY_N) else 1.0
	time_of_day = fposmod(time_of_day + delta * speed / cycle_duration, 1.0)
	_vis_timer += delta
	if _vis_timer >= 0.1 or speed > 1.0:
		_vis_timer = 0.0
		_update_visuals()
		_update_hud()
	_check_phase()


func _sun_height() -> float:
	# +1 at noon, 0 at sunrise/sunset, -1 at midnight
	return sin((time_of_day - 0.25) * TAU)


func _fog_factor() -> float:
	# 0.0 during pure daytime (no fog!), ramps 0->1 during the 15s before night (0.75), stays 1.0 at night,
	# and clears smoothly right after sunrise (0.25..0.27).
	var pre_night := clampf(fog_lead_seconds / maxf(cycle_duration, 1.0), 0.01, 0.2)
	if time_of_day >= 0.75 or time_of_day < 0.25:
		return 1.0
	if time_of_day >= (0.75 - pre_night):
		return clampf((time_of_day - (0.75 - pre_night)) / pre_night, 0.0, 1.0)
	if time_of_day < 0.27:
		return clampf(1.0 - (time_of_day - 0.25) / 0.02, 0.0, 1.0)
	return 0.0


func _update_visuals() -> void:
	if sun == null or env == null:
		return
	var day_factor := smoothstep(-0.12, 0.18, _sun_height()) # 0 = night, 1 = day
	var fog_f := _fog_factor()

	sun.rotation_degrees.x = -(time_of_day - 0.25) * 360.0
	sun.light_energy = sun_day_energy * day_factor

	var sky_col := night_color.lerp(day_color, day_factor)
	env.background_color = sky_col
	env.ambient_light_color = night_ambient_color.lerp(day_ambient_color, day_factor)
	env.ambient_light_energy = lerpf(night_ambient, day_ambient, day_factor)

	if sky_mat != null:
		sky_mat.set_shader_parameter("day_factor", day_factor)
		sky_mat.set_shader_parameter("stars_intensity", lerpf(2.8, 0.0, day_factor))
		sky_mat.set_shader_parameter("clouds_opacity", lerpf(0.55, 0.72, day_factor))
		sky_mat.set_shader_parameter("clouds_rotation", fposmod(time_of_day * 140.0, 360.0) - 180.0)
		var m_dir := Vector3(sin(time_of_day * TAU) * 0.35 + 0.25, 0.42, -0.82).normalized()
		sky_mat.set_shader_parameter("moon_dir", m_dir)

	# Full bright day: NO fog. Night: smooth misty atmospheric fog starting 5m from Hero (20m when holding Magic Lantern!).
	env.fog_enabled = fog_f > 0.01
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_curve = 0.55
	env.fog_aerial_perspective = 0.22
	env.fog_sun_scatter = 0.45
	env.fog_light_energy = 1.15
	env.fog_sky_affect = lerpf(0.0, 0.16, fog_f)
	env.fog_light_color = Color("1B2A47").lerp(Color("4C5778"), day_factor * 0.55)
	var eff_start := 20.0 if lantern_fog_clear else fog_start_from_player
	var eff_end := maxf(night_fog_end + 34.0, 56.0) if lantern_fog_clear else (night_fog_end + 12.0)
	env.fog_depth_begin = 3.5 + eff_start
	env.fog_depth_end = lerpf(115.0, eff_end, fog_f)

	# Dim character aura turns on gently during pre-night fog & night
	if _hero_ref == null or not is_instance_valid(_hero_ref):
		_hero_ref = get_tree().get_first_node_in_group("player")
	if _hero_ref != null and _hero_ref.has_method("set_dim_light"):
		_hero_ref.call("set_dim_light", fog_f)


func _check_phase() -> void:
	var night_now := _sun_height() < 0.0
	if night_now and not is_night:
		is_night = true
		current_night += 1
		AudioManager.play_sfx("night_start", 0.03, -3.0)
		AudioManager.set_night_music(true)
		AudioManager.set_rain_ambience(current_night % 2 == 0)
		night_started.emit(current_night)
	elif not night_now and is_night:
		is_night = false
		day_number += 1
		AudioManager.play_sfx("day_start", 0.02, -4.0)
		AudioManager.set_night_music(false)
		AudioManager.set_rain_ambience(false)
		day_started.emit(day_number)
		if current_night >= total_nights and not finished:
			finished = true
			all_nights_survived.emit()


func get_clock_string() -> String:
	var total_minutes := int(time_of_day * 24.0 * 60.0)
	return "%02d:%02d" % [total_minutes / 60, total_minutes % 60]


# TEMP_TEST_TOOLS: Helpers to jump straight to nightfall or skip full night to next morning.
func jump_to_night() -> void:
	if finished or is_night:
		return
	time_of_day = 0.76
	_update_visuals()
	_check_phase()
	_update_hud()


func skip_to_next_day() -> void:
	if finished:
		return
	if not is_night:
		time_of_day = 0.76
		_check_phase()
	time_of_day = 0.28
	_update_visuals()
	_check_phase()
	_update_hud()


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	hud_label = Label.new()
	hud_label.position = Vector2(20, 16)
	hud_label.add_theme_font_size_override("font_size", 24)
	hud_label.add_theme_color_override("font_outline_color", Color.BLACK)
	hud_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(hud_label)
	add_child(layer)


func _update_hud() -> void:
	if hud_label == null:
		return
	var clock := get_clock_string()
	if finished:
		hud_label.text = "You survived all %d nights!   %s" % [total_nights, clock]
	elif is_night:
		hud_label.text = "Night %d / %d   %s" % [current_night, total_nights, clock]
	else:
		hud_label.text = "Day %d   (Night %d / %d next)   %s" % [day_number, current_night + 1, total_nights, clock]

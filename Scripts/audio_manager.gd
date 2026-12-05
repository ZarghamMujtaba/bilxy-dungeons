extends Node
## AudioManager (Autoload): plays all game SFX (with multi-variation randomization),
## ambient Day/Night wind & crickets, Torch fire crackle, Low-HP heartbeat, and BGM.

const SAMPLE_RATE := 22050
const CUSTOM_AUDIO_DIR := "res://assets/audio/"
const SURVIVAL_SFX_DIR := "res://assets/sounds/"
const ALT_SFX_DIR := "res://assets/new assets/bilxydungeons_survival_sfx/sfx/"

const SFX_POOLS := {
	"chop_wood": ["chop_wood_1.wav", "chop_wood_2.wav", "chop_wood_3.wav"],
	"wood_hit": ["arrow_hit_wood.wav", "chop_wood_1.wav"],
	"mine_stone": ["mine_rock_1.wav", "mine_rock_2.wav", "mine_rock_3.wav"],
	"rock_break": ["rock_break_debris.wav"],
	"footstep_grass": ["footstep_grass_1.wav", "footstep_grass_2.wav", "footstep_grass_3.wav"],
	"footstep_dirt": ["footstep_dirt_1.wav", "footstep_dirt_2.wav", "footstep_dirt_3.wav"],
	"footstep_stone": ["footstep_stone_1.wav", "footstep_stone_2.wav", "footstep_stone_3.wav"],
	"footstep_wood": ["footstep_wood_1.wav", "footstep_wood_2.wav", "footstep_wood_3.wav"],
	"footstep_water": ["footstep_water_1.wav", "footstep_water_2.wav", "footstep_water_3.wav"],
	"water_splash": ["water_splash.wav"],
	"land": ["footstep_dirt_1.wav", "footstep_stone_1.wav"],
	"hit_zombie": ["hit_flesh_1.wav", "hit_flesh_2.wav", "hit_flesh_3.wav"],
	"swing": ["sword_swing_1.wav", "sword_swing_2.wav"],
	"bow_release": ["bow_release.wav"],
	"clink_locked": ["sword_clang_1.wav", "sword_clang_2.wav"],
	"equip": ["sword_unsheathe.wav"],
	"equip_cloth": ["item_equip_cloth.wav"],
	"craft": ["craft_hammer_1.wav", "craft_hammer_2.wav"],
	"build": ["craft_hammer_1.wav", "craft_hammer_2.wav"],
	"chest_open": ["chest_open.wav"],
	"door_open": ["door_creak.wav"],
	"door_close": ["door_creak.wav"],
	"torch_light": ["torch_ignite.wav"],
	"pickup": ["item_pickup.wav"],
	"eat_bite": ["eat_bite.wav"],
	"drink_gulp": ["drink_gulp.wav"],
	"player_hurt": ["player_hurt_1.wav"],
	"defeat": ["player_death_thud.wav"],
	"zombie_groan": ["monster_growl_1.wav", "monster_growl_2.wav"],
	"zombie_attack": ["monster_growl_1.wav", "monster_growl_2.wav", "hit_flesh_1.wav"],
	"zombie_die": ["monster_screech.wav"],
	"night_start": ["thunder.wav"],
	"cave_drip": ["cave_drip_1.wav", "cave_drip_2.wav", "cave_drip_3.wav"],
	"objective_done": ["level_up_chime.wav"],
	"victory": ["level_up_chime.wav"],
	"ui_click": ["ui_click.wav"],
	"spell_fire": ["torch_ignite.wav"],
	"spell_heal": ["level_up_chime.wav"],
	"spell_shield": ["sword_clang_1.wav"],
	"crystal_pickup": ["level_up_chime.wav", "item_pickup.wav"],
	"portal_build": ["thunder.wav", "level_up_chime.wav"],
	"cat_meow": ["item_pickup.wav"],
}

var _sfx_cache := {} ## sfx_name -> Array[AudioStream]
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_idx := 0

var _bgm_menu: AudioStreamPlayer
var _bgm_day: AudioStreamPlayer
var _bgm_night: AudioStreamPlayer
var _amb_day: AudioStreamPlayer
var _amb_night: AudioStreamPlayer
var _fire_loop: AudioStreamPlayer
var _heartbeat_loop: AudioStreamPlayer
var _breath_loop: AudioStreamPlayer
var _cave_loop: AudioStreamPlayer
var _rain_loop: AudioStreamPlayer
var _active_bgm := "" ## "menu", "day", "night", ""
var _level2_music := false
var _muted := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 16:
		var p := AudioStreamPlayer.new()
		p.volume_db = -4.0
		add_child(p)
		_sfx_players.append(p)

	_bgm_menu = _make_bgm_player(func(): return _active_bgm == "menu")
	_bgm_day = _make_bgm_player(func(): return _active_bgm == "day" or _active_bgm == "night")
	_bgm_night = _make_bgm_player(func(): return _active_bgm == "day" or _active_bgm == "night")
	_amb_day = _make_bgm_player(func(): return _active_bgm == "day" or _active_bgm == "night")
	_amb_night = _make_bgm_player(func(): return _active_bgm == "day" or _active_bgm == "night")
	_fire_loop = _make_loop_sfx_player(-21.0)
	_heartbeat_loop = _make_loop_sfx_player(-16.0)
	_breath_loop = _make_loop_sfx_player(-20.0)
	_cave_loop = _make_loop_sfx_player(-25.0)
	_rain_loop = _make_loop_sfx_player(-24.0)
	_preload_sfx()


func _make_bgm_player(should_loop: Callable) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.volume_db = -80.0
	p.finished.connect(func():
		if p.stream != null and should_loop.call():
			p.play()
	)
	add_child(p)
	return p


func _make_loop_sfx_player(vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.volume_db = vol_db
	p.finished.connect(func():
		if p.stream != null and p.get_meta("active", false):
			p.play()
	)
	add_child(p)
	return p


func _preload_sfx() -> void:
	var names := [
		"ui_click", "ui_open", "ui_close", "ui_error", "chest_open", "equip", "equip_cloth",
		"footstep_grass", "footstep_dirt", "footstep_stone", "footstep_wood", "footstep_water",
		"water_splash", "jump", "land", "dodge", "bow_release",
		"swing", "hit_zombie", "chop_wood", "wood_hit", "mine_stone", "rock_break", "clink_locked",
		"pickup", "eat_bite", "drink_gulp", "craft", "build", "house_break", "door_open", "door_close",
		"torch_light", "torch_off", "zombie_groan", "zombie_attack", "zombie_die",
		"player_hurt", "night_start", "day_start", "cave_drip", "objective_done",
		"victory", "defeat", "spell_fire", "spell_heal", "spell_shield",
		"crystal_pickup", "portal_build", "cat_meow",
	]
	for n: String in names:
		_sfx_cache[n] = _load_pool_or_synth(n)


func _ensure_bgm_loaded() -> void:
	if _bgm_menu.stream == null:
		_bgm_menu.stream = _prepare_loop(_load_or_synth_bgm("bgm_menu", false))
	if _bgm_day.stream == null:
		_bgm_day.stream = _prepare_loop(_load_or_synth_bgm("bgm_day", false))
	if _bgm_night.stream == null:
		_bgm_night.stream = _prepare_loop(_load_or_synth_bgm("bgm_night", true))
	if _amb_day.stream == null:
		_amb_day.stream = _prepare_loop(_load_survival_file("wind_loop.wav"))
	if _amb_night.stream == null:
		_amb_night.stream = _prepare_loop(_load_survival_file("night_crickets_loop.wav"))
	if _fire_loop.stream == null:
		_fire_loop.stream = _prepare_loop(_load_survival_file("fire_crackle_loop.wav"))
	if _heartbeat_loop.stream == null:
		_heartbeat_loop.stream = _prepare_loop(_load_survival_file("heartbeat_low_health_loop.wav"))
	if _breath_loop.stream == null:
		_breath_loop.stream = _prepare_loop(_load_survival_file("breathing_heavy_loop.wav"))
	if _cave_loop.stream == null:
		_cave_loop.stream = _prepare_loop(_load_survival_file("cave_ambience_loop.wav"))
	if _rain_loop.stream == null:
		_rain_loop.stream = _prepare_loop(_load_survival_file("rain_loop.wav"))


func _prepare_loop(stream: AudioStream) -> AudioStream:
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	return stream


func set_level2_music(enabled: bool) -> void:
	if _level2_music == enabled:
		return
	_level2_music = enabled
	_bgm_day.stop()
	_bgm_night.stop()
	if enabled:
		var rpg_day := "res://assets/Fantasy RPG Music Vol. 2/mp3/Light Ambient 1 (Loop).mp3"
		var rpg_night := "res://assets/Fantasy RPG Music Vol. 2/mp3/Night Ambient 2 (Loop).mp3"
		if ResourceLoader.exists(rpg_day):
			_bgm_day.stream = _prepare_loop(load(rpg_day) as AudioStream)
		if ResourceLoader.exists(rpg_night):
			_bgm_night.stream = _prepare_loop(load(rpg_night) as AudioStream)
	else:
		_bgm_day.stream = _prepare_loop(_load_or_synth_bgm("bgm_day", false))
		_bgm_night.stream = _prepare_loop(_load_or_synth_bgm("bgm_night", true))


func start_menu_music() -> void:
	_ensure_bgm_loaded()
	set_torch_ambience(false)
	set_low_health(false)
	set_sprinting_breath(false)
	set_cave_ambience(false)
	set_rain_ambience(false)
	if not _bgm_menu.playing and _bgm_menu.stream != null:
		_bgm_menu.play()
	_bgm_day.stop()
	_bgm_night.stop()
	_amb_day.stop()
	_amb_night.stop()
	_active_bgm = "menu"
	_bgm_menu.volume_db = -14.0


func start_music(night: bool = false) -> void:
	_ensure_bgm_loaded()
	_bgm_menu.stop()
	if not _bgm_day.playing and _bgm_day.stream != null:
		_bgm_day.play()
	if not _bgm_night.playing and _bgm_night.stream != null:
		_bgm_night.play()
	if not _amb_day.playing and _amb_day.stream != null:
		_amb_day.play()
	if not _amb_night.playing and _amb_night.stream != null:
		_amb_night.play()
	_active_bgm = "night" if night else "day"
	_bgm_day.volume_db = -80.0 if night else -16.0
	_bgm_night.volume_db = -14.0 if night else -80.0
	_amb_day.volume_db = -80.0 if night else -23.0
	_amb_night.volume_db = -19.0 if night else -80.0


func stop_music() -> void:
	_active_bgm = ""
	_bgm_menu.stop()
	_bgm_day.stop()
	_bgm_night.stop()
	_amb_day.stop()
	_amb_night.stop()
	set_torch_ambience(false)
	set_low_health(false)
	set_sprinting_breath(false)
	set_cave_ambience(false)
	set_rain_ambience(false)


func set_night_music(night: bool) -> void:
	var target := "night" if night else "day"
	if _active_bgm == target:
		return
	if _active_bgm != "day" and _active_bgm != "night":
		start_music(night)
		return
	_active_bgm = target
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_bgm_day, "volume_db", -80.0 if night else -16.0, 2.2)
	tw.tween_property(_bgm_night, "volume_db", -14.0 if night else -80.0, 2.2)
	tw.tween_property(_amb_day, "volume_db", -80.0 if night else -23.0, 2.2)
	tw.tween_property(_amb_night, "volume_db", -19.0 if night else -80.0, 2.2)


func set_torch_ambience(active: bool) -> void:
	_ensure_bgm_loaded()
	_set_loop_player_active(_fire_loop, active)


func set_low_health(active: bool) -> void:
	_ensure_bgm_loaded()
	_set_loop_player_active(_heartbeat_loop, active)


func set_sprinting_breath(active: bool) -> void:
	_ensure_bgm_loaded()
	_set_loop_player_active(_breath_loop, active)


func set_cave_ambience(active: bool) -> void:
	_ensure_bgm_loaded()
	_set_loop_player_active(_cave_loop, active)


func set_rain_ambience(active: bool) -> void:
	_ensure_bgm_loaded()
	_set_loop_player_active(_rain_loop, active)


func _set_loop_player_active(p: AudioStreamPlayer, active: bool) -> void:
	if p == null:
		return
	p.set_meta("active", active)
	if active:
		if not p.playing and p.stream != null:
			p.play()
	elif p.playing:
		p.stop()


func toggle_mute() -> bool:
	_muted = not _muted
	AudioServer.set_bus_mute(0, _muted)
	return _muted


func is_muted() -> bool:
	return _muted


func play_sfx(sfx_name: String, pitch_jitter: float = 0.08, volume_db: float = -4.0) -> void:
	if _muted:
		return
	if not _sfx_cache.has(sfx_name):
		_sfx_cache[sfx_name] = _load_pool_or_synth(sfx_name)
	var pool: Array = _sfx_cache.get(sfx_name, [])
	if pool.is_empty():
		return
	var stream := pool[randi() % pool.size()] as AudioStream
	if stream == null:
		return
	var p := _sfx_players[_sfx_idx]
	_sfx_idx = (_sfx_idx + 1) % _sfx_players.size()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.play()


func _load_survival_file(filename: String) -> AudioStream:
	for dir_path: String in [SURVIVAL_SFX_DIR, ALT_SFX_DIR]:
		var path := dir_path + filename
		if ResourceLoader.exists(path):
			var res := load(path)
			if res is AudioStream:
				return res
	return null


func _find_custom_audio(base_name: String) -> AudioStream:
	for ext: String in ["ogg", "wav", "mp3"]:
		var path: String = CUSTOM_AUDIO_DIR + base_name + "." + ext
		if ResourceLoader.exists(path):
			var res := load(path)
			if res is AudioStream:
				return res
	return null


func _load_pool_or_synth(sfx_name: String) -> Array[AudioStream]:
	var pool: Array[AudioStream] = []
	if SFX_POOLS.has(sfx_name):
		for fname: String in SFX_POOLS[sfx_name]:
			var s := _load_survival_file(fname)
			if s != null:
				pool.append(s)
	if pool.is_empty():
		var custom := _find_custom_audio(sfx_name)
		if custom != null:
			pool.append(custom)
	if pool.is_empty():
		pool.append(_make_chime([440.0], 0.08, 0.3))
	return pool


func _load_or_synth_bgm(_bgm_name: String, night: bool) -> AudioStream:
	var custom := _find_custom_audio(_bgm_name)
	if custom != null:
		return custom
	return _make_ambient_loop(night)


func _samples_to_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var v := clampf(samples[i], -1.0, 1.0)
		bytes.encode_s16(i * 2, int(v * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


func _make_chime(notes: Array, note_dur: float, amp: float) -> AudioStreamWAV:
	var per_note := int(note_dur * SAMPLE_RATE)
	var total := per_note * notes.size()
	var s := PackedFloat32Array()
	s.resize(total)
	for idx in notes.size():
		var freq := float(notes[idx])
		for j in per_note:
			var t := float(j) / float(per_note)
			var sec := float(j) / SAMPLE_RATE
			var env := minf(t * 14.0, 1.0) * pow(1.0 - t, 1.4)
			var sig := sin(TAU * freq * sec) * 0.75
			s[idx * per_note + j] = sig * env * amp
	return _samples_to_wav(s)


func _make_ambient_loop(night: bool) -> AudioStreamWAV:
	var dur := 6.0
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / SAMPLE_RATE
		var f := 55.0 if night else 110.0
		s[i] = sin(TAU * f * t) * 0.12
	return _samples_to_wav(s, true)

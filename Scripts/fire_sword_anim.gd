extends Node3D

var _frames: Array[Texture2D] = []
var _sprites: Array[Sprite3D] = []
var _light: OmniLight3D = null
var _t: float = 0.0
var _idx: int = 0

func setup(sprites: Array[Sprite3D], light: OmniLight3D) -> void:
	_sprites = sprites
	_light = light
	for i in range(1, 11):
		var p := "res://assets/fire_sword_free_pack/fire_sword_%d.png" % i
		if ResourceLoader.exists(p):
			var tex := load(p) as Texture2D
			if tex != null:
				_frames.append(tex)
	if not _frames.is_empty():
		for s in _sprites:
			if is_instance_valid(s):
				s.texture = _frames[0]

func _process(delta: float) -> void:
	if _frames.is_empty():
		return
	_t += delta
	var next_idx := int(_t * 12.0) % _frames.size()
	if next_idx != _idx:
		_idx = next_idx
		var tex := _frames[_idx]
		for s in _sprites:
			if is_instance_valid(s):
				s.texture = tex
	if _light != null and is_instance_valid(_light):
		_light.light_energy = 1.65 + sin(_t * 15.0) * 0.25

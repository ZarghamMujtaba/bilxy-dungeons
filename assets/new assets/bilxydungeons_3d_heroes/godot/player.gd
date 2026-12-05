extends CharacterBody3D
# Attach to a CharacterBody3D that has: CollisionShape3D + a child node "Model" (instance of a hero .glb).
# Controls (add these in Project Settings > Input Map): move_forward, move_back, move_left, move_right, run, attack
@export var walk_speed := 2.2
@export var run_speed := 5.2
@export var turn_speed := 10.0
var anim: AnimationPlayer
var attacking := false
var dead := false
@onready var model: Node3D = $Model

func _ready() -> void:
	model.rotation.y = PI            # glTF characters face +Z; Godot "forward" is -Z
	anim = model.find_child("AnimationPlayer", true, false)
	anim.animation_finished.connect(_on_anim_finished)
	_play("idle")

func _find(prefix: String) -> String:
	for n in anim.get_animation_list():
		if String(n).begins_with(prefix): return n
	return ""

func _play(prefix: String) -> void:
	var n := _find(prefix)
	if n != "" and anim.current_animation != n: anim.play(n, 0.15)

func take_hit() -> void:
	if dead: return
	attacking = true; anim.play(_find("hurt"), 0.05)

func die() -> void:
	dead = true; anim.play(_find("death"), 0.1)

func _physics_process(delta: float) -> void:
	if not is_on_floor(): velocity.y -= 20.0 * delta
	if dead:
		velocity.x = 0; velocity.z = 0; move_and_slide(); return
	if Input.is_action_just_pressed("attack") and not attacking:
		attacking = true; anim.play(_find("attack"), 0.05)
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := Vector3(input.x, 0, input.y)
	var speed := run_speed if Input.is_action_pressed("run") else walk_speed
	if attacking: speed *= 0.2
	if dir.length() > 0.01:
		dir = dir.normalized()
		velocity.x = dir.x * speed; velocity.z = dir.z * speed
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), turn_speed * delta)
		if not attacking: _play("run" if Input.is_action_pressed("run") else "walk")
	else:
		velocity.x = move_toward(velocity.x, 0, 20 * delta); velocity.z = move_toward(velocity.z, 0, 20 * delta)
		if not attacking: _play("idle")
	move_and_slide()

func _on_anim_finished(name: StringName) -> void:
	if String(name).begins_with("attack") or String(name).begins_with("hurt"): attacking = false

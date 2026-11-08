extends CharacterBody3D

const Rig = preload("res://scripts/character_rig.gd")
const WALK_SPEED := 2.2
const JOG_SPEED := 5.0

var enabled := true
var input_enabled := true
var camera: Camera3D
var visual: Node3D
var motion_velocity := Vector3.ZERO

func _ready() -> void:
	name = "Player"
	floor_snap_length = 0.35
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.8
	collision.shape = capsule
	collision.position.y = 0.9
	add_child(collision)
	visual = Rig.new()
	add_child(visual)

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	var input := Input.get_vector("left", "right", "forward", "back") if input_enabled else Vector2.ZERO
	var forward := -camera.global_basis.z
	forward.y = 0
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP)
	var direction := right * input.x - forward * input.y
	var speed := JOG_SPEED if input_enabled and Input.is_action_pressed("sprint") else WALK_SPEED
	var acceleration := 9.0 if input.length_squared() > 0.01 else 13.0
	var horizontal := Vector3(velocity.x, 0, velocity.z).move_toward(direction * speed, acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	velocity.y = -0.1 if is_on_floor() else velocity.y - 18 * delta
	var before := global_position
	move_and_slide()
	var actual := (global_position - before) / delta
	actual.y = 0
	if actual.length_squared() > 0.015:
		visual.rotation.y = rotate_toward(visual.rotation.y, atan2(-actual.x, -actual.z), 8 * delta)
	visual.animate(delta, actual, (actual - motion_velocity) / delta, is_on_floor())
	motion_velocity = actual

func set_enabled(value: bool) -> void:
	enabled = value
	visible = value
	collision_layer = 1 if value else 0
	collision_mask = 1 if value else 0
	velocity = Vector3.ZERO
	motion_velocity = Vector3.ZERO
	if value:
		visual.reset_feet()
		visual.pose(0)
		reset_physics_interpolation()

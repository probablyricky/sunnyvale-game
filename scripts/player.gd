extends CharacterBody3D

var enabled := true
var input_enabled := true
var camera: Camera3D
var visual: Node3D

func _ready() -> void:
	name = "Player"
	floor_snap_length = 0.35
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	collision.shape = capsule
	collision.position.y = 0.9
	add_child(collision)
	visual = Node3D.new()
	add_child(visual)
	SliceShapes.box(visual, Vector3(0.55, 0.65, 0.32), Vector3(0, 1.12, 0), Color("e4ad58"))
	SliceShapes.box(visual, Vector3(0.36, 0.37, 0.35), Vector3(0, 1.66, 0), Color("c69b7a"))
	SliceShapes.box(visual, Vector3(0.39, 0.12, 0.37), Vector3(0, 1.88, 0), Color("36494d"))
	for side in [-1, 1]:
		SliceShapes.box(visual, Vector3(0.20, 0.68, 0.26), Vector3(side * 0.15, 0.45, 0), Color("374f5a"))
		SliceShapes.box(visual, Vector3(0.16, 0.6, 0.22), Vector3(side * 0.36, 1.10, 0), Color("c69b7a"))
		SliceShapes.box(visual, Vector3(0.23, 0.16, 0.38), Vector3(side * 0.15, 0.11, -0.04), Color("344348"))

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	var input := Input.get_vector("left", "right", "forward", "back") if input_enabled else Vector2.ZERO
	var forward := -camera.global_basis.z
	forward.y = 0
	forward = forward.normalized()
	var right := camera.global_basis.x
	right.y = 0
	var direction := (right * input.x - forward * input.y).normalized()
	var speed := 7.8 if Input.is_action_pressed("sprint") else 4.5
	velocity.x = move_toward(velocity.x, direction.x * speed, 22 * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, 22 * delta)
	if not is_on_floor():
		velocity.y -= 18 * delta
	else:
		velocity.y = -0.1
	move_and_slide()
	if direction.length_squared() > 0.01:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-direction.x, -direction.z), 12 * delta)

func set_enabled(value: bool) -> void:
	enabled = value
	visible = value
	collision_layer = 1 if value else 0
	collision_mask = 1 if value else 0
	velocity = Vector3.ZERO

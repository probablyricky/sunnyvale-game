extends CharacterBody3D

var enabled := true
var input_enabled := true
var camera: Camera3D
var visual: Node3D
var legs: Array[Node3D] = []
var arms: Array[Node3D] = []
var stride := 0.0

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
	var jacket := Color("b95135")
	var trousers := Color("2c405a")
	var skin := Color("bd8d6e")
	var torso := MeshInstance3D.new()
	var torso_mesh := CylinderMesh.new()
	torso_mesh.top_radius = 0.25
	torso_mesh.bottom_radius = 0.18
	torso_mesh.height = 0.60
	torso_mesh.radial_segments = 12
	torso.mesh = torso_mesh
	torso.scale.z = 0.70
	torso.position.y = 1.16
	torso.material_override = SliceShapes.material(jacket)
	visual.add_child(torso)
	SliceShapes.ellipsoid(visual, Vector3(0.41, 0.30, 0.28), Vector3(0, 0.83, 0), trousers)
	SliceShapes.bone(visual, Vector3(0, 1.40, 0), Vector3(0, 1.55, 0), 0.075, skin)
	SliceShapes.ellipsoid(visual, Vector3(0.32, 0.42, 0.32), Vector3(0, 1.65, 0), skin)
	SliceShapes.ellipsoid(visual, Vector3(0.35, 0.21, 0.34), Vector3(0, 1.80, 0.01), Color("242e3c"))
	SliceShapes.ellipsoid(visual, Vector3(0.33, 0.28, 0.18), Vector3(0, 1.72, 0.11), Color("242e3c"))
	SliceShapes.bone(visual, Vector3(0, 0.92, -0.14), Vector3(0, 1.43, -0.17), 0.014, Color("efdcb0"))
	SliceShapes.ellipsoid(visual, Vector3(0.33, 0.29, 0.17), Vector3(-0.08, 1.00, 0.19), Color("3d5362"))
	SliceShapes.bone(visual, Vector3(-0.19, 1.43, 0.14), Vector3(0.17, 0.88, 0.14), 0.022, Color("27333c"))
	for side in [-1, 1]:
		SliceShapes.ellipsoid(visual, Vector3(0.07, 0.12, 0.08), Vector3(side * 0.16, 1.65, 0), skin)
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.11, 0.82, 0)
		visual.add_child(leg)
		SliceShapes.bone(leg, Vector3.ZERO, Vector3(0, -0.32, 0.01), 0.10, trousers)
		SliceShapes.bone(leg, Vector3(0, -0.30, 0.01), Vector3(0, -0.66, 0), 0.085, trousers)
		SliceShapes.ellipsoid(leg, Vector3(0.18, 0.14, 0.32), Vector3(0, -0.70, -0.06), Color("263341"))
		legs.append(leg)
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.25, 1.39, 0)
		visual.add_child(arm)
		var elbow := Vector3(side * 0.04, -0.25, 0)
		var wrist := Vector3(side * 0.04, -0.46, -0.03)
		SliceShapes.ellipsoid(arm, Vector3(0.17, 0.19, 0.18), Vector3.ZERO, jacket)
		SliceShapes.bone(arm, Vector3.ZERO, elbow, 0.08, jacket)
		SliceShapes.bone(arm, elbow, wrist, 0.065, jacket)
		SliceShapes.ellipsoid(arm, Vector3(0.105, 0.15, 0.11), wrist + Vector3.DOWN * 0.05, skin)
		arms.append(arm)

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
	var pace := Vector2(velocity.x, velocity.z).length()
	stride += pace * delta * 2.5
	for i in range(2):
		var swing := sin(stride + i * PI) * 0.5 * minf(pace / 4, 1.0)
		legs[i].rotation.x = lerpf(legs[i].rotation.x, swing, 1 - exp(-15 * delta))
		arms[i].rotation.x = lerpf(arms[i].rotation.x, -swing * 0.75, 1 - exp(-15 * delta))
	if direction.length_squared() > 0.01:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-direction.x, -direction.z), 12 * delta)

func set_enabled(value: bool) -> void:
	enabled = value
	visible = value
	collision_layer = 1 if value else 0
	collision_mask = 1 if value else 0
	velocity = Vector3.ZERO

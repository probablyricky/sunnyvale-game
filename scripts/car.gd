extends VehicleBody3D

var controlled := false
var input_enabled := true
var wheels: Array[VehicleWheel3D] = []
var rear_wheels: Array[VehicleWheel3D] = []
var spawn_transform: Transform3D

func _ready() -> void:
	name = "Vehicle"
	mass = 1050
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.45, 0)
	linear_damp = 0.08
	angular_damp = 1.8
	continuous_cd = true
	SliceShapes.collider(self, Vector3(1.78, 0.65, 3.8), Vector3(0, 0.05, 0))
	var paint := Color("367c7a")
	SliceShapes.box(self, Vector3(1.85, 0.48, 4.1), Vector3.ZERO, paint)
	SliceShapes.box(self, Vector3(1.58, 0.62, 1.95), Vector3(0, 0.51, -0.22), Color("c7d7ce"))
	SliceShapes.box(self, Vector3(1.61, 0.38, 1.65), Vector3(0, 0.49, -0.22), Color("354f59"))
	SliceShapes.box(self, Vector3(1.62, 0.10, 1.95), Vector3(0, 0.87, -0.22), paint)
	SliceShapes.box(self, Vector3(1.90, 0.15, 0.16), Vector3(0, -0.1, 2.08), Color("c4c8ba"))
	SliceShapes.box(self, Vector3(1.90, 0.15, 0.16), Vector3(0, -0.1, -2.08), Color("c4c8ba"))
	for side in [-1, 1]:
		SliceShapes.box(self, Vector3(0.46, 0.18, 0.04), Vector3(side * 0.60, 0.10, 2.07), Color("ffe3a0"))
		SliceShapes.box(self, Vector3(0.42, 0.16, 0.04), Vector3(side * 0.60, 0.10, -2.07), Color("b75c4d"))
		SliceShapes.box(self, Vector3(0.15, 0.14, 0.3), Vector3(side * 1.0, 0.48, 0.55), paint)
		for axle in [-1, 1]:
			var wheel := VehicleWheel3D.new()
			wheel.name = ("Front" if axle == 1 else "Rear") + ("Right" if side == 1 else "Left")
			wheel.position = Vector3(side * 0.89, -0.06, axle * 1.35)
			wheel.use_as_steering = axle == 1
			wheel.use_as_traction = true
			wheel.wheel_radius = 0.36
			wheel.wheel_rest_length = 0.3
			wheel.suspension_travel = 0.25
			wheel.suspension_stiffness = 35
			wheel.suspension_max_force = 10000
			wheel.damping_compression = 3.2
			wheel.damping_relaxation = 4.5
			wheel.wheel_friction_slip = 3.5
			wheel.wheel_roll_influence = 0.04
			add_child(wheel)
			wheels.append(wheel)
			if axle == -1:
				rear_wheels.append(wheel)
			var tire := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.36
			mesh.bottom_radius = 0.36
			mesh.height = 0.25
			mesh.radial_segments = 12
			tire.mesh = mesh
			tire.rotation.z = PI / 2
			tire.material_override = SliceShapes.material(Color("293437"))
			wheel.add_child(tire)
	spawn_transform = global_transform

func speed_kph() -> float:
	return linear_velocity.length() * 3.6

func _physics_process(delta: float) -> void:
	var active := controlled and input_enabled
	var throttle := Input.get_axis("back", "forward") if active else 0.0
	var turn := Input.get_axis("right", "left") if active else 0.0
	var forward_speed := linear_velocity.dot(global_basis.z)
	var target_steering := turn * lerpf(0.48, 0.18, clampf(absf(forward_speed) / 28, 0, 1))
	steering = move_toward(steering, target_steering, delta * 1.8)
	engine_force = throttle * (2600.0 if throttle > 0 else 1600.0)
	brake = 0.0 if active else 32.0
	if throttle * forward_speed < -0.5:
		brake = 45
		engine_force = 0
	if absf(forward_speed) > 29 and throttle * forward_speed > 0:
		engine_force = 0
	var handbrake := active and Input.is_action_pressed("handbrake")
	for wheel in rear_wheels:
		wheel.brake = 65 if handbrake else 0
		wheel.wheel_friction_slip = 1.2 if handbrake else 3.5
	# Modest speed-proportional downforce keeps the raycast wheels planted.
	apply_central_force(Vector3.DOWN * linear_velocity.length_squared() * 1.8)

func reset_to_spawn() -> void:
	global_transform = spawn_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()

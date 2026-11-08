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
	var paint := Color("307b88")
	SliceShapes.loft(self, [Vector4(0.78, -0.14, 0.20, -2.04), Vector4(0.90, -0.21, 0.29, -1.65), Vector4(0.92, -0.21, 0.29, 0.95), Vector4(0.85, -0.16, 0.20, 1.80), Vector4(0.77, -0.12, 0.14, 2.02)], paint)
	SliceShapes.loft(self, [Vector4(0.76, 0.27, 0.38, -1.55), Vector4(0.70, 0.28, 0.94, -0.95), Vector4(0.70, 0.28, 0.94, 0.35), Vector4(0.79, 0.27, 0.36, 1.05)], Color("233d54"))
	SliceShapes.loft(self, [Vector4(0.70, 0.87, 0.96, -0.97), Vector4(0.70, 0.87, 0.96, 0.36)], paint)
	SliceShapes.loft(self, [Vector4(0.84, -0.14, -0.04, -2.06), Vector4(0.88, -0.14, -0.04, -1.90)], Color("273849"))
	SliceShapes.loft(self, [Vector4(0.88, -0.14, -0.04, 1.90), Vector4(0.80, -0.14, -0.04, 2.06)], Color("273849"))
	for side in [-1, 1]:
		SliceShapes.box(self, Vector3(0.47, 0.095, 0.04), Vector3(side * 0.51, 0.08, 2.025), Color("f6e0a3"))
		SliceShapes.box(self, Vector3(0.52, 0.09, 0.04), Vector3(side * 0.51, 0.10, -2.045), Color("d66348"))
		SliceShapes.ellipsoid(self, Vector3(0.18, 0.12, 0.30), Vector3(side * 0.97, 0.48, 0.60), paint)
		SliceShapes.bone(self, Vector3(side * 0.76, 0.31, -1.48), Vector3(side * 0.67, 0.90, -0.94), 0.045, paint)
		SliceShapes.bone(self, Vector3(side * 0.78, 0.31, 1.02), Vector3(side * 0.67, 0.90, 0.35), 0.043, paint)
		SliceShapes.bone(self, Vector3(side * 0.78, 0.31, -0.18), Vector3(side * 0.70, 0.88, -0.18), 0.04, Color("273849"))
		SliceShapes.bone(self, Vector3(side * 0.926, 0.03, -1.02), Vector3(side * 0.926, 0.03, 0.95), 0.014, Color("1d4253"))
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
			var rim := MeshInstance3D.new()
			var rim_mesh := CylinderMesh.new()
			rim_mesh.top_radius = 0.235
			rim_mesh.bottom_radius = 0.235
			rim_mesh.height = 0.02
			rim_mesh.radial_segments = 12
			rim.mesh = rim_mesh
			rim.rotation.z = PI / 2
			rim.position.x = side * 0.135
			rim.material_override = SliceShapes.material(Color("b5bec2"))
			wheel.add_child(rim)
			SliceShapes.ellipsoid(wheel, Vector3(0.03, 0.14, 0.14), Vector3(side * 0.15, 0, 0), Color("344a60"))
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

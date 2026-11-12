extends VehicleBody3D

enum Gear { Drive, Reverse }
# VehicleBody3D applies this force to each traction wheel.
const DRIVE_FORCE := 1400.0
const REVERSE_FORCE := 800.0
const TOP_SPEED := 31.0
const REVERSE_SPEED := 7.0
const SERVICE_BRAKE := 42.0
const FRONT_GRIP := 2.4
const REAR_GRIP := 2.7

var controlled := false
var input_enabled := true
var wheels: Array[VehicleWheel3D] = []
var rear_wheels: Array[VehicleWheel3D] = []
var spawn_transform: Transform3D
var gear := Gear.Drive
var throttle := 0.0
var steer_input := 0.0
var brake_pressure := 0.0
var shift_wait := 0.0
var handbrake := false
var wheel_mounts: Array[Vector3] = []
var brake_lamps: Array[ShaderMaterial] = []
var power_level := 0
var grip_level := 0
var suspension_level := 0
var paint_parts: Array[ShaderMaterial] = []

func _ready() -> void:
	name = "Vehicle"
	mass = 1180
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.28, 0)
	gravity_scale = 0.7
	linear_damp = 0.03
	angular_damp = 0.8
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
		var lamp := SliceShapes.box(self, Vector3(0.52, 0.09, 0.04), Vector3(side * 0.51, 0.10, -2.045), Color("913e36"))
		brake_lamps.append(lamp.material_override)
		SliceShapes.ellipsoid(self, Vector3(0.18, 0.12, 0.30), Vector3(side * 0.97, 0.48, 0.60), paint)
		SliceShapes.bone(self, Vector3(side * 0.76, 0.31, -1.48), Vector3(side * 0.67, 0.90, -0.94), 0.045, paint)
		SliceShapes.bone(self, Vector3(side * 0.78, 0.31, 1.02), Vector3(side * 0.67, 0.90, 0.35), 0.043, paint)
		SliceShapes.bone(self, Vector3(side * 0.78, 0.31, -0.18), Vector3(side * 0.70, 0.88, -0.18), 0.04, Color("273849"))
		SliceShapes.bone(self, Vector3(side * 0.926, 0.03, -1.02), Vector3(side * 0.926, 0.03, 0.95), 0.014, Color("1d4253"))
		for axle in [-1, 1]:
			var wheel := VehicleWheel3D.new()
			wheel.name = ("Front" if axle == 1 else "Rear") + ("Right" if side == 1 else "Left")
			wheel.position = Vector3(side * 0.89, -0.06, axle * 1.35)
			wheel_mounts.append(wheel.position)
			wheel.use_as_steering = axle == 1
			wheel.use_as_traction = true
			wheel.wheel_radius = 0.36
			wheel.wheel_rest_length = 0.3
			wheel.suspension_travel = 0.25
			wheel.suspension_stiffness = 28
			wheel.suspension_max_force = 10000
			wheel.damping_compression = 4.0
			wheel.damping_relaxation = 5.2
			wheel.wheel_friction_slip = FRONT_GRIP if axle == 1 else REAR_GRIP
			wheel.wheel_roll_influence = 0.12
			add_child(wheel)
			wheels.append(wheel)
			if axle == -1:
				rear_wheels.append(wheel)
			var tire := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.36
			mesh.bottom_radius = 0.36
			mesh.height = 0.25
			mesh.radial_segments = 24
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

	collect_paint(self, Color("307b88"))
func collect_paint(node: Node, paint: Color) -> void:
	for child in node.get_children():
		if child is MeshInstance3D and child.material_override is ShaderMaterial:
			var tint = child.material_override.get_shader_parameter("tint")
			if tint is Color and tint.is_equal_approx(paint):
				paint_parts.append(child.material_override)
		collect_paint(child, paint)

func repaint(color: Color) -> void:
	for part in paint_parts:
		part.set_shader_parameter("tint", color)

func set_suspension(level: int) -> void:
	suspension_level = level
	for wheel in wheels:
		wheel.suspension_stiffness = 28 + 6 * level
		wheel.damping_compression = 1.9 + 0.3 * level
		wheel.damping_relaxation = 2.6 + 0.3 * level

func speed_kph() -> float:
	return Vector2(linear_velocity.x, linear_velocity.z).length() * 3.6

func gear_label() -> String:
	return "R" if gear == Gear.Reverse else "D"

func steering_limit(speed: float) -> float:
	# Cap the steady-state lateral load so held steering carves a street-sized arc.
	return clampf(atan(2.7 * 9.0 / maxf(speed * speed, 0.01)), 0.07, 0.44)

func _physics_process(delta: float) -> void:
	var active := controlled and input_enabled
	var pedal := Input.get_axis("back", "forward") if active else 0.0
	var turn := Input.get_axis("right", "left") if active else 0.0
	var forward_speed := linear_velocity.dot(global_basis.z)
	var speed := speed_kph() / 3.6
	steer_input = move_toward(steer_input, turn, delta * (4.5 if is_zero_approx(turn) else 3.0))
	steering = move_toward(steering, steer_input * steering_limit(speed), delta * lerpf(1.4, 0.75, clampf(speed / 25, 0, 1)))
	var requested := Gear.Reverse if pedal < 0 else Gear.Drive
	var opposing := absf(pedal) > 0.01 and (requested != gear or pedal * forward_speed < -0.25)
	if opposing and speed < 0.55:
		shift_wait += delta
		if shift_wait >= 0.14:
			gear = requested
			opposing = false
			shift_wait = 0
	else:
		shift_wait = 0
	var target_throttle := pedal if active and not opposing else 0.0
	throttle = move_toward(throttle, target_throttle, delta * (2.4 if absf(target_throttle) > absf(throttle) else 5.0))
	var target_brake := absf(pedal) if opposing else 0.0
	if not active:
		target_brake = 0.8
	brake_pressure = move_toward(brake_pressure, target_brake, delta * 6)
	var speed_limit := REVERSE_SPEED if gear == Gear.Reverse else TOP_SPEED * (1 + 0.08 * power_level)
	var torque := clampf(1 - pow(absf(forward_speed) / speed_limit, 2), 0, 1)
	engine_force = throttle * (REVERSE_FORCE if gear == Gear.Reverse else DRIVE_FORCE * (1 + 0.18 * power_level)) * torque
	if opposing or not active:
		engine_force = 0
	handbrake = active and Input.is_action_pressed("handbrake")
	brake = 0
	var grounded := 0
	for wheel in wheels:
		var rear := rear_wheels.has(wheel)
		wheel.brake = maxf(brake_pressure * SERVICE_BRAKE, 55.0 if rear and handbrake else 0.0)
		var grip := (REAR_GRIP if rear else FRONT_GRIP) * (1 + 0.08 * grip_level)
		wheel.wheel_friction_slip = move_toward(wheel.wheel_friction_slip, 1.05 if rear and handbrake else grip, delta * 7)
		if wheel.is_in_contact():
			grounded += 1
	for lamp in brake_lamps:
		lamp.set_shader_parameter("tint", Color("ff7958") if brake_pressure > 0.1 or handbrake else Color("913e36"))
	if grounded >= 2:
		var right := Vector3(global_basis.x.x, 0, global_basis.x.z).normalized()
		var lateral := linear_velocity.dot(right)
		apply_central_force(-right * clampf(lateral * mass * (0.35 if handbrake else 1.5), -mass * 8, mass * 8))
		if speed > 0.15:
			var horizontal := Vector3(linear_velocity.x, 0, linear_velocity.z).normalized()
			apply_central_force(-horizontal * (180 + speed * speed * 0.45))
		apply_central_force(-global_basis.y * speed * speed * 1.8)
		anti_roll(0, 2)
		anti_roll(1, 3)

func anti_roll(left: int, right: int) -> void:
	if not wheels[left].is_in_contact() or not wheels[right].is_in_contact():
		return
	var up := global_basis.y.normalized()
	var left_mount := to_global(wheel_mounts[left])
	var right_mount := to_global(wheel_mounts[right])
	var left_length := (left_mount - wheels[left].get_contact_point()).dot(up)
	var right_length := (right_mount - wheels[right].get_contact_point()).dot(up)
	var force := clampf((right_length - left_length) * 12000, -2600, 2600)
	apply_force(up * force, left_mount - global_position)
	apply_force(-up * force, right_mount - global_position)

func reset_to_spawn() -> void:
	global_transform = spawn_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	gear = Gear.Drive
	throttle = 0
	steer_input = 0
	steering = 0
	engine_force = 0
	brake_pressure = 0
	shift_wait = 0
	handbrake = false
	for wheel in wheels:
		wheel.brake = 0
		wheel.wheel_friction_slip = REAR_GRIP if rear_wheels.has(wheel) else FRONT_GRIP
	sleeping = false
	reset_physics_interpolation()

extends SceneTree

const Player = preload("res://scripts/player.gd")
const Car = preload("res://scripts/car.gd")
var failures := 0
var arena: Node3D
var player: CharacterBody3D
var car: VehicleBody3D

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, label: String) -> void:
	print("%s: %s" % ["PASS" if value else "FAIL", label])
	if not value:
		failures += 1

func ticks(count: int) -> void:
	for i in range(count):
		await physics_frame
		await process_frame

func run() -> void:
	for action in ["forward", "back", "left", "right", "handbrake", "sprint"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	arena = Node3D.new()
	root.add_child(arena)
	var ground := StaticBody3D.new()
	arena.add_child(ground)
	SliceShapes.collider(ground, Vector3(2000, 1, 2000), Vector3(0, -0.5, 0))
	player = Player.new()
	player.position.y = 0.1
	arena.add_child(player)
	var camera := Camera3D.new()
	arena.add_child(camera)
	player.camera = camera
	await ticks(50)
	await walk_checks()
	await transition_checks()
	player.queue_free()
	car = Car.new()
	car.position = Vector3(0, 1, 0)
	arena.add_child(car)
	await ticks(90)
	await driving_checks()
	print("MOTION RESULT: %d failures" % failures)
	arena.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)

func walk_checks() -> void:
	var rig: Node3D = player.visual
	var old_positions: Array[Vector3] = [rig.feet[0].position, rig.feet[1].position]
	var old_planted: Array[bool] = [true, true]
	var anchor_slip := 0.0
	var leg_error := 0.0
	var max_clearance := 0.0
	var min_sole := 1.0
	var contacts := [0, 0]
	var left_knee_min := PI
	var left_knee_max := 0.0
	var segment_error := 0.0
	var support_flex := PI
	var arm_error := 0.0
	var hip_step := 0.0
	var previous_hip: float = rig.body.position.y
	Input.action_press("forward")
	await ticks(30)
	previous_hip = rig.body.position.y
	old_positions = [rig.feet[0].position, rig.feet[1].position]
	old_planted = [rig.feet[0].planted, rig.feet[1].planted]
	for frame in range(240):
		await ticks(1)
		hip_step = maxf(hip_step, absf(rig.body.position.y - previous_hip))
		previous_hip = rig.body.position.y
		for i in range(2):
			var foot = rig.feet[i]
			if foot.planted and old_planted[i]:
				anchor_slip = maxf(anchor_slip, foot.position.distance_to(old_positions[i]))
			if foot.planted and not old_planted[i]:
				contacts[i] += 1
			old_positions[i] = foot.position
			old_planted[i] = foot.planted
			leg_error = maxf(leg_error, absf(foot.hip.distance_to(foot.knee) - rig.THIGH))
			leg_error = maxf(leg_error, absf(foot.knee.distance_to(foot.ankle) - rig.SHIN))
			segment_error = maxf(segment_error, absf(foot.upper.basis.y.length() - rig.THIGH))
			segment_error = maxf(segment_error, absf(foot.lower.basis.y.length() - rig.SHIN))
			max_clearance = maxf(max_clearance, foot.position.y)
			for sole in [Vector3(0, -rig.SOLE, 0.09), Vector3(0, -rig.SOLE, -0.20), Vector3(0, -rig.SOLE, 0)]:
				min_sole = minf(min_sole, (foot.shoe.global_transform * sole).y)
			if foot.planted:
				support_flex = minf(support_flex, PI - (foot.hip - foot.knee).angle_to(foot.ankle - foot.knee))
			arm_error = maxf(arm_error, absf(rig.arms[i].upper.basis.y.length() - rig.UPPER_ARM))
			arm_error = maxf(arm_error, absf(rig.arms[i].lower.basis.y.length() - rig.FOREARM))
			if i == 0:
				var bend: float = (foot.hip - foot.knee).angle_to(foot.ankle - foot.knee)
				left_knee_min = minf(left_knee_min, bend)
				left_knee_max = maxf(left_knee_max, bend)
	check(anchor_slip < 0.001, "Walk stance feet lock to world, not character root (%.4f m slip)" % anchor_slip)
	check(contacts[0] >= 4 and contacts[1] >= 4 and absi(contacts[0] - contacts[1]) <= 1, "Alternating heel contacts at distance-matched cadence")
	check(leg_error < 0.012, "Two-bone IK preserves thigh/shin lengths (%.4f m error)" % leg_error)
	check(segment_error < 0.012, "Rendered limb transforms preserve local bone axes")
	check(left_knee_max - left_knee_min > 0.5, "Knees flex through swing instead of rigid leg pendulums")
	check(max_clearance > 0.065 and max_clearance < 0.09, "Walk has low, ground-skimming recovery rather than marching (%.3f m)" % max_clearance)
	check(min_sole >= -0.025, "Shoe soles do not sink through floor (%.4f m)" % min_sole)
	check(support_flex > 0.14, "Support knee stays soft instead of locking (%.1f degrees minimum)" % rad_to_deg(support_flex))
	check(hip_step < 0.025, "Pelvis loads smoothly without frame-to-frame height snaps (%.4f m)" % hip_step)
	check(arm_error < 0.001, "Arm swing preserves upper-arm and forearm lengths (%.4f m)" % arm_error)
	check(rig.chest.rotation.y * rig.body.rotation.y < 0, "Chest counter-rotates against the pelvis")
	check(rig.feet[0].shoe.mesh.get_aabb().size.z > 0.27, "Procedural shoes retain a readable adult-length heel and toe")
	check(absf(player.motion_velocity.length() - player.WALK_SPEED) < 0.05, "Walk pace matches grounded animation speed")
	Input.action_press("sprint")
	var jog_error := 0.0
	var min_hip := 2.0
	for frame in range(120):
		await ticks(1)
		min_hip = minf(min_hip, rig.body.position.y)
		for foot in rig.feet:
			jog_error = maxf(jog_error, absf(foot.knee.distance_to(foot.ankle) - rig.SHIN))
	check(rig.jog_blend > 0.95 and absf(player.motion_velocity.length() - player.JOG_SPEED) < 0.05, "Shift blends into longer-stride, bent-arm jog")
	check(jog_error < 0.012 and min_hip > 0.73, "Jog keeps limb lengths without overextending or deep crouching (%.4f m, hip %.3f m)" % [jog_error, min_hip])
	Input.action_release("sprint")
	Input.action_release("forward")
	await ticks(90)
	check(rig.feet[0].planted and rig.feet[1].planted and rig.gait_blend == 0, "Stop finishes steps and settles into two-foot idle")
	old_positions = [rig.feet[0].position, rig.feet[1].position]
	await ticks(90)
	check(old_positions[0].distance_to(rig.feet[0].position) < 0.001 and old_positions[1].distance_to(rig.feet[1].position) < 0.001, "Idle breathing does not slide feet")
	player.global_position += Vector3(30, 0, 30)
	await ticks(5)
	check(rig.to_global(rig.feet[0].ankle).distance_to(player.global_position) < 0.5, "Teleport/recovery replants feet without stretched limbs")
	Input.action_press("forward")
	await ticks(45)
	Input.action_release("forward")
	Input.action_press("back")
	var turn_error := 0.0
	var lowest_hip := 2.0
	for frame in range(60):
		await ticks(1)
		lowest_hip = minf(lowest_hip, rig.body.position.y)
		for foot in rig.feet:
			turn_error = maxf(turn_error, absf(foot.knee.distance_to(foot.ankle) - rig.SHIN))
	Input.action_release("back")
	check(turn_error < 0.012 and lowest_hip > 0.70, "Direction reversal keeps planted legs within anatomical reach (error %.4f m, hip %.3f m)" % [turn_error, lowest_hip])
	await ticks(65)
	var wall := StaticBody3D.new()
	arena.add_child(wall)
	SliceShapes.collider(wall, Vector3(8, 3, 0.2), player.global_position + Vector3(0, 1, -1))
	Input.action_press("forward")
	await ticks(100)
	check(player.motion_velocity.length() < 0.05 and rig.gait_blend < 0.01, "Blocked movement stops gait instead of walking against wall")
	Input.action_release("forward")
	wall.queue_free()

func transition_checks() -> void:
	var rig: Node3D = player.visual
	await ticks(100)
	var idle_flex := 0.0
	for foot in rig.feet:
		idle_flex = maxf(idle_flex, PI - (foot.hip - foot.knee).angle_to(foot.ankle - foot.knee))
	check(idle_flex < 0.35 and rig.body.position.y > 0.967, "Relaxed idle stands taller than loaded gait without locking (%.1f degrees)" % rad_to_deg(idle_flex))
	var foot_step := 0.0
	var hip_step := 0.0
	var min_hip := 2.0
	var leg_error := 0.0
	var last_hip: float = rig.body.position.y
	var last_feet: Array[Vector3] = [rig.feet[0].shoe.global_position, rig.feet[1].shoe.global_position]
	var sequence := [["forward", 7, false], ["", 4, false], ["back", 10, false], ["", 8, false],
		["right", 25, false], ["left", 30, true], ["forward", 38, true], ["back", 38, true],
		["", 10, false], ["forward", 9, false], ["", 6, false], ["left", 18, false]]
	for entry in sequence:
		for action in ["forward", "back", "left", "right", "sprint"]:
			Input.action_release(action)
		if not entry[0].is_empty():
			Input.action_press(entry[0])
		if entry[2]:
			Input.action_press("sprint")
		for frame in range(entry[1]):
			await ticks(1)
			hip_step = maxf(hip_step, absf(rig.body.position.y - last_hip))
			min_hip = minf(min_hip, rig.body.position.y)
			last_hip = rig.body.position.y
			for i in range(2):
				var foot = rig.feet[i]
				foot_step = maxf(foot_step, foot.shoe.global_position.distance_to(last_feet[i]))
				last_feet[i] = foot.shoe.global_position
				leg_error = maxf(leg_error, absf(foot.knee.distance_to(foot.ankle) - rig.SHIN))
	check(foot_step < 0.28, "Rapid taps, restarts and 180-degree turns do not teleport shoes (%.3f m/frame)" % foot_step)
	check(hip_step < 0.035 and min_hip > 0.78, "Rapid transitions preserve smooth body loading without crouch pops (%.3f m/frame, hip %.3f m)" % [hip_step, min_hip])
	check(leg_error < 0.012, "Rapid turns preserve anatomical leg reach (%.4f m error)" % leg_error)
	for action in ["forward", "back", "left", "right", "sprint"]:
		Input.action_release(action)
	await ticks(120)
	check(rig.feet[0].planted and rig.feet[1].planted, "Interrupted stop/restart sequence returns to stable two-foot idle")

func driving_checks() -> void:
	car.controlled = true
	Input.action_press("forward")
	await ticks(1)
	check(car.engine_force > 0 and car.engine_force < car.DRIVE_FORCE * 0.2, "Throttle builds progressively, not instant full torque")
	await ticks(239)
	Input.action_release("forward")
	var initial_speed: float = car.speed_kph()
	check(initial_speed > 35 and initial_speed < 80, "Hatchback reaches useful city speed without instant rocket acceleration (%.1f km/h at 4 s)" % initial_speed)
	await ticks(30)
	check(car.speed_kph() > initial_speed * 0.85, "Released accelerator coasts instead of snapping to a halt")
	Input.action_press("back")
	await ticks(10)
	var all_braking := true
	for wheel in car.wheels:
		all_braking = all_braking and wheel.brake > 20
	check(all_braking and car.engine_force == 0 and car.gear == car.Gear.Drive, "S brakes all four wheels before engaging reverse")
	var stop_distance := car.global_position
	var stopped := false
	var reverse_shift_speed := 100.0
	for frame in range(240):
		await ticks(1)
		if car.speed_kph() < 2:
			stopped = true
		if car.gear == car.Gear.Reverse:
			reverse_shift_speed = car.speed_kph()
			break
	check(stopped and reverse_shift_speed < 2, "Reverse engages only after a deliberate near-stop")
	check(car.global_position.distance_to(stop_distance) < 28, "Service brake stops within a city-block approach")
	await ticks(420)
	check(car.linear_velocity.dot(car.global_basis.z) < -2 and car.speed_kph() < 26, "Reverse is usable and speed-limited")
	Input.action_release("back")
	Input.action_press("forward")
	await ticks(90)
	check(car.gear == car.Gear.Drive and car.linear_velocity.dot(car.global_basis.z) > 0, "W brakes reverse motion before returning to drive")
	Input.action_release("forward")
	car.reset_to_spawn()
	await ticks(70)
	Input.action_press("forward")
	await ticks(240)
	Input.action_press("left")
	await ticks(1)
	check(car.steering > 0 and car.steering < car.steering_limit(car.speed_kph() / 3.6) * 0.3, "Steering takes up progressively, not a digital snap")
	var heading := car.global_basis.z
	var max_roll := 0.0
	for frame in range(90):
		await ticks(1)
		max_roll = maxf(max_roll, acos(clampf(car.global_basis.y.dot(Vector3.UP), -1, 1)))
	check(heading.signed_angle_to(car.global_basis.z, Vector3.UP) > 0.1, "Held left input produces a controllable left turn")
	check(max_roll < 0.50, "Suspension/anti-roll keep sharp city-speed turn upright (%.1f degrees)" % rad_to_deg(max_roll))
	check(car.steering_limit(28) < car.steering_limit(5) * 0.5, "High-speed steering range is reduced for stability")
	var yaw_before := atan2(car.global_basis.z.x, car.global_basis.z.z)
	var travelled := 0.0
	var min_alignment := 1.0
	for frame in range(120):
		var before := car.global_position
		await ticks(1)
		travelled += Vector2(car.global_position.x - before.x, car.global_position.z - before.z).length()
		var planar := Vector3(car.linear_velocity.x, 0, car.linear_velocity.z)
		if planar.length() > 1:
			min_alignment = minf(min_alignment, absf(planar.normalized().dot(car.global_basis.z)))
	var turned := absf(angle_difference(yaw_before, atan2(car.global_basis.z.x, car.global_basis.z.z)))
	var radius := travelled / maxf(turned, 0.001)
	check(radius > 11 and radius < 45 and min_alignment > 0.97, "Held city-speed steering carves a street-sized arc without sliding (%.1f m radius, %.3f grip)" % [radius, min_alignment])
	Input.action_release("left")
	await ticks(25)
	check(absf(car.steering) < 0.01, "Steering self-centers after releasing input")
	Input.action_release("forward")
	Input.action_press("handbrake")
	await ticks(15)
	check(car.rear_wheels[0].brake > 50 and car.wheels[1].brake < 1, "Handbrake locks rear axle without applying front brake")
	check(car.rear_wheels[0].wheel_friction_slip < 1.1, "Handbrake releases rear grip for controllable rotation")
	Input.action_release("handbrake")
	await ticks(25)
	check(absf(car.rear_wheels[0].wheel_friction_slip - car.REAR_GRIP) < 0.01, "Rear grip returns smoothly after handbrake release")
	car.input_enabled = false
	await ticks(20)
	all_braking = true
	for wheel in car.wheels:
		all_braking = all_braking and wheel.brake > 25
	check(all_braking and car.engine_force == 0, "Released cursor/uncontrolled vehicle parks on all four wheels")
	car.reset_to_spawn()
	check(car.gear == car.Gear.Drive and car.throttle == 0 and car.steering == 0 and car.brake_pressure == 0, "Recovery clears latched steering, gear, and pedal state")

extends Node3D

const THIGH := 0.45
const SHIN := 0.45
const UPPER_ARM := 0.27
const FOREARM := 0.25
const HIP_WIDTH := 0.105
const SOLE := 0.08
const WALK_CYCLE := 1.5
const JOG_CYCLE := 2.9
const JACKET := Color("a84e38")
const TROUSERS := Color("2c4055")
const SKIN := Color("bd8d6e")

class Foot:
	var anchor := Vector3.ZERO
	var position := Vector3.ZERO
	var start := Vector3.ZERO
	var goal := Vector3.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var planted := true
	var settling := false
	var settle_progress := 1.0
	var stance := 0.60
	var lift_phase := 0.60
	var swing_progress := 1.0
	var carry := 0.0
	var contact_phase := 0.0
	var lift_pitch := 0.0
	var hip := Vector3.ZERO
	var knee := Vector3.ZERO
	var ankle := Vector3.ZERO
	var upper: MeshInstance3D
	var lower: MeshInstance3D
	var joint: MeshInstance3D
	var shoe: MeshInstance3D

var feet: Array[Foot] = []
var arms: Array[Dictionary] = []
var body: Node3D
var chest: Node3D
var head: Node3D
var phase := 0.12
var gait_blend := 0.0
var jog_blend := 0.0
var clock := 0.0
var lean := Vector2.ZERO
var lean_velocity := Vector2.ZERO
var head_turn := 0.0
var previous_root := Vector3.ZERO
var was_grounded := false
var was_moving := false

func _ready() -> void:
	body = Node3D.new()
	add_child(body)
	build_body()
	for i in range(2):
		var foot := Foot.new()
		foot.upper = segment(0.082, 0.065, TROUSERS)
		foot.lower = segment(0.063, 0.046, TROUSERS)
		foot.joint = SliceShapes.ellipsoid(self, Vector3(0.129, 0.13, 0.13), Vector3.ZERO, TROUSERS, false)
		foot.shoe = build_shoe()
		feet.append(foot)
		arms.append({"upper": segment(0.073, 0.058, JACKET), "lower": segment(0.057, 0.039, JACKET),
			"elbow": SliceShapes.ellipsoid(self, Vector3.ONE * 0.119, Vector3.ZERO, JACKET, false),
			"hand": SliceShapes.ellipsoid(self, Vector3(0.075, 0.135, 0.065), Vector3.ZERO, SKIN)})
	reset_feet()
	pose(0.0)

func build_body() -> void:
	SliceShapes.ellipsoid(body, Vector3(0.32, 0.23, 0.245), Vector3.ZERO, TROUSERS)
	chest = Node3D.new()
	body.add_child(chest)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	var profiles: Array[Vector3] = [Vector3(0.155, 0.115, 0.03), Vector3(0.17, 0.125, 0.14),
		Vector3(0.20, 0.13, 0.34), Vector3(0.205, 0.105, 0.44), Vector3(0.075, 0.075, 0.51)]
	for ring in range(profiles.size() - 1):
		for j in range(16):
			var points: Array[Vector3] = []
			for index: Vector2i in [Vector2i(ring, j), Vector2i(ring, (j + 1) % 16), Vector2i(ring + 1, (j + 1) % 16), Vector2i(ring + 1, j)]:
				var p := profiles[index.x]
				var angle := index.y * TAU / 16
				points.append(Vector3(cos(angle) * p.x, p.z, sin(angle) * p.y))
			for index in [0, 1, 2, 0, 2, 3]:
				tool.add_vertex(points[index])
	tool.generate_normals()
	var torso := MeshInstance3D.new()
	torso.mesh = tool.commit()
	torso.material_override = SliceShapes.material(JACKET)
	chest.add_child(torso)
	SliceShapes.bone(chest, Vector3(0, 0.49, 0), Vector3(0, 0.59, 0), 0.052, SKIN, false)
	SliceShapes.bone(chest, Vector3(0, 0.07, -0.12), Vector3(0, 0.44, -0.12), 0.006, Color("dfc6a1"), false)
	SliceShapes.ellipsoid(chest, Vector3(0.25, 0.22, 0.12), Vector3(-0.07, 0.16, 0.16), Color("374c59"))
	SliceShapes.bone(chest, Vector3(-0.16, 0.45, 0.09), Vector3(0.14, 0.05, 0.10), 0.012, Color("27333c"), false)
	head = Node3D.new()
	head.position.y = 0.67
	chest.add_child(head)
	SliceShapes.ellipsoid(head, Vector3(0.21, 0.28, 0.22), Vector3.ZERO, SKIN)
	SliceShapes.ellipsoid(head, Vector3(0.226, 0.125, 0.23), Vector3(0, 0.105, 0.01), Color("242e3c"))
	SliceShapes.ellipsoid(head, Vector3(0.22, 0.17, 0.10), Vector3(0, 0.04, 0.085), Color("242e3c"), false)
	SliceShapes.ellipsoid(head, Vector3(0.035, 0.05, 0.04), Vector3(0, -0.015, -0.108), SKIN, false)
	for side in [-1, 1]:
		SliceShapes.ellipsoid(head, Vector3(0.038, 0.065, 0.04), Vector3(side * 0.105, 0, 0), SKIN, false)
		SliceShapes.ellipsoid(head, Vector3(0.018, 0.012, 0.012), Vector3(side * 0.045, 0.02, -0.105), Color("27333c"), false)
		SliceShapes.ellipsoid(chest, Vector3(0.15, 0.17, 0.17), Vector3(side * 0.215, 0.42, 0), JACKET, false)

func build_shoe() -> MeshInstance3D:
	var shoe := SliceShapes.loft(self, [Vector4(0.052, -0.060, 0.025, 0.09),
		Vector4(0.070, -0.060, 0.045, 0.035), Vector4(0.074, -0.060, 0.020, -0.08),
		Vector4(0.065, -0.060, -0.005, -0.17), Vector4(0.045, -0.060, -0.025, -0.20)], Color("35434b"))
	SliceShapes.loft(shoe, [Vector4(0.054, -SOLE, -0.060, 0.09),
		Vector4(0.074, -SOLE, -0.060, 0.035), Vector4(0.078, -SOLE, -0.060, -0.08),
		Vector4(0.068, -SOLE, -0.060, -0.17), Vector4(0.047, -SOLE, -0.060, -0.20)], Color("b1b6ab"))
	SliceShapes.ellipsoid(shoe, Vector3(0.10, 0.095, 0.11), Vector3(0, 0.020, 0.015), TROUSERS, false)
	return shoe

func segment(top: float, bottom: float, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = 1
	mesh.radial_segments = 16
	node.mesh = mesh
	node.material_override = SliceShapes.material(color)
	add_child(node)
	return node

func ground_point(point: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.6, point + Vector3.DOWN * 1.2)
	query.exclude = [get_parent().get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if not hit.is_empty() else Vector3(point.x, global_position.y, point.z)

func rest_point(index: int) -> Vector3:
	# Contrapposto: weight on the left leg, right foot relaxed slightly forward and out.
	return ground_point(to_global(Vector3(-HIP_WIDTH, 0, 0.01) if index == 0 else Vector3(HIP_WIDTH + 0.03, 0, -0.08)))

func rest_toe_out(index: int) -> float:
	return -0.07 if index == 0 else 0.2

func reset_feet() -> void:
	phase = 0.12
	gait_blend = 0
	jog_blend = 0
	lean = Vector2.ZERO
	lean_velocity = Vector2.ZERO
	head_turn = 0
	was_moving = false
	previous_root = global_position
	for i in range(feet.size()):
		var foot := feet[i]
		foot.anchor = rest_point(i)
		foot.position = foot.anchor
		foot.yaw = global_rotation.y - rest_toe_out(i)
		foot.pitch = 0
		foot.planted = true
		foot.settling = false
		foot.stance = 0.60
		foot.lift_phase = 0.60
		foot.swing_progress = 1.0
		foot.contact_phase = 0.0
	body.position.y = 0.974

static func solve_joint(start: Vector3, end: Vector3, pole: Vector3, upper: float, lower: float) -> Vector3:
	var axis := (end - start).normalized()
	var distance := clampf(start.distance_to(end), 0.001, upper + lower - 0.001)
	var along := (upper * upper - lower * lower + distance * distance) / (2 * distance)
	var bend := (pole - axis * pole.dot(axis)).normalized()
	return start + axis * along + bend * sqrt(maxf(0, upper * upper - along * along))

func animate(delta: float, motion: Vector3, acceleration: Vector3, grounded: bool) -> void:
	clock += delta
	if global_position.distance_to(previous_root) > 2 or (grounded and not was_grounded):
		reset_feet()
	previous_root = global_position
	was_grounded = grounded
	var speed := motion.length()
	var moving := speed > 0.08 and grounded
	gait_blend = move_toward(gait_blend, minf(speed / 1.2, 1.0) if moving else 0.0, delta * 7)
	jog_blend = lerpf(jog_blend, smoothstep(2.4, 4.4, speed), 1 - exp(-8 * delta))
	var local_acceleration := global_basis.inverse() * acceleration
	var target_lean := Vector2(clampf(-local_acceleration.z * 0.008 + gait_blend * 0.035 + jog_blend * 0.08, -0.10, 0.18), clampf(-local_acceleration.x * 0.009, -0.10, 0.10))
	# Under-damped spring: the torso overshoots slightly on starts and stops.
	lean_velocity += ((target_lean - lean) * 70.0 - lean_velocity * 9.0) * delta
	lean += lean_velocity * delta
	var local_motion := global_basis.inverse() * motion
	var look := clampf(atan2(-local_motion.x, -local_motion.z), -0.4, 0.4) if speed > 0.3 else 0.0
	head_turn = lerpf(head_turn, look, 1 - exp(-6 * delta))
	if moving:
		if not was_moving and gait_blend < 0.25 and feet[0].planted and feet[1].planted:
			phase = 0.30
		var cycle_length := lerpf(WALK_CYCLE, JOG_CYCLE, jog_blend)
		var stance := lerpf(0.60, 0.31, jog_blend)
		# Once in full gait, keep a minimum cadence so a reversal through near-zero
		# speed steps through instead of freezing in a wide split stance.
		phase = fposmod(phase + maxf(speed, smoothstep(0.4, 0.8, gait_blend)) * delta / cycle_length, 1.0)
		for i in range(2):
			move_foot(i, delta, motion, fposmod(phase + i * 0.5, 1.0), stance, cycle_length)
	elif grounded:
		settle_feet(delta)
	else:
		for i in range(2):
			feet[i].position = to_global(Vector3((-1 if i == 0 else 1) * HIP_WIDTH, 0.06, 0))
			feet[i].pitch = 0
			feet[i].planted = false
			feet[i].swing_progress = 0.5
	was_moving = moving
	pose(delta)

func move_foot(index: int, delta: float, motion: Vector3, cycle: float, stance: float, cycle_length: float) -> void:
	var foot := feet[index]
	foot.stance = move_toward(foot.stance, stance, delta * 0.7)
	var side := (-1 if index == 0 else 1) * HIP_WIDTH
	var offset := to_local(foot.position) - Vector3(side, 0, 0)
	var reach_out := Vector2(offset.x, offset.z).length()
	# While the other foot is in the air, keep this one down as the pivot of a
	# sharp turn (instead of both lifting into a straddle) unless it's out of reach.
	var misplaced := (absf(offset.x) > 0.20 or reach_out > 0.50) and (feet[1 - index].planted or reach_out > 0.40)
	var in_stance := cycle < foot.stance and not misplaced and not foot.settling and (foot.planted or (cycle < foot.lift_phase and foot.swing_progress >= 1.0))
	if in_stance:
		if not foot.planted:
			foot.anchor = ground_point(foot.goal)
			foot.stance = stance
			foot.contact_phase = cycle
		foot.position = foot.anchor
		foot.planted = true
		foot.settling = false
		foot.swing_progress = 1.0
		var contact := fposmod(cycle - foot.contact_phase, 1.0) / maxf(0.01, foot.stance - foot.contact_phase)
		foot.pitch = lerpf(0.20, 0.10, jog_blend) * (1 - smoothstep(0.0, 0.24, contact)) - lerpf(0.48, 0.65, jog_blend) * smoothstep(0.60, 1.0, contact)
	else:
		if foot.planted or foot.settling:
			# Restarting from mid-air (e.g. a stop interrupted a step) continues
			# down from the current height instead of launching a fresh high arc.
			foot.start = ground_point(foot.position)
			foot.carry = maxf(foot.position.y - foot.start.y, 0)
			foot.goal = foot.position
			foot.lift_phase = cycle
			foot.lift_pitch = foot.pitch
			foot.swing_progress = 0
		foot.planted = false
		foot.settling = false
		var span := maxf(0.01, 1 - foot.lift_phase)
		var target_progress := clampf(fposmod(cycle - foot.lift_phase, 1.0) / span, 0, 1)
		foot.swing_progress = move_toward(foot.swing_progress, maxf(foot.swing_progress, target_progress), delta / 0.18)
		var progress := foot.swing_progress
		var remaining := (1 - progress) * maxf(0.18, span * cycle_length / maxf(motion.length(), 0.2))
		var direction := motion.normalized()
		var predicted := global_position + direction.cross(Vector3.UP) * side + direction * (cycle_length * stance * 0.5) + motion * remaining
		var goal := ground_point(predicted)
		foot.goal = goal if was_moving == false else foot.goal.lerp(goal, 1 - exp(-20 * delta))
		var recovery := lerpf(progress, smoothstep(0, 1, progress), 0.35)
		foot.position = foot.start.lerp(foot.goal, recovery)
		var clearance := lerpf(0.075, 0.16, jog_blend) * clampf(motion.length() / 1.6, 0.45, 1.0)
		foot.position.y += maxf(pow(sin(progress * PI), 1.3) * clearance, foot.carry * (1 - smoothstep(0.0, 0.6, progress)))
		foot.yaw = lerp_angle(foot.yaw, atan2(-motion.x, -motion.z) - signf(side) * 0.055, 1 - exp(-14 * delta))
		foot.pitch = foot.lift_pitch
		foot.pitch = lerpf(foot.pitch, lerpf(-0.12, -0.80, jog_blend), smoothstep(0.0, 0.42, progress))
		foot.pitch = lerpf(foot.pitch, lerpf(0.20, 0.10, jog_blend), smoothstep(0.42, 1.0, progress))

func settle_feet(delta: float) -> void:
	var stepping := -1
	for i in range(2):
		if feet[i].settling:
			stepping = i
	if stepping == -1:
		for i in range(2):
			if not feet[i].planted or feet[i].position.distance_to(rest_point(i)) > 0.09:
				stepping = i
				if not feet[i].planted:
					break
		if stepping != -1:
			var foot := feet[stepping]
			foot.start = foot.position
			foot.goal = rest_point(stepping)
			foot.settle_progress = 0
			foot.settling = true
			foot.planted = false
			foot.swing_progress = 0.5
	for i in range(2):
		var foot := feet[i]
		foot.pitch = move_toward(foot.pitch, 0, delta * 3)
		if i != stepping:
			continue
		foot.settle_progress = minf(1, foot.settle_progress + delta / 0.20)
		foot.position = foot.start.lerp(foot.goal, smoothstep(0, 1, foot.settle_progress))
		foot.position.y += sin(PI * foot.settle_progress) * 0.045
		foot.yaw = lerp_angle(foot.yaw, global_rotation.y - rest_toe_out(i), 1 - exp(-15 * delta))
		if foot.settle_progress >= 1:
			foot.anchor = foot.goal
			foot.position = foot.anchor
			foot.planted = true
			foot.settling = false

func fit_segment(node: MeshInstance3D, start: Vector3, end: Vector3) -> void:
	var rotation_basis := Basis(Quaternion(Vector3.UP, (start - end).normalized()))
	node.transform = Transform3D(rotation_basis * Basis.from_scale(Vector3(1, start.distance_to(end), 1)), (start + end) / 2)

func pose(delta: float) -> void:
	var cycle := phase * TAU
	var walk_height := 0.925 - cos(cycle * 2) * 0.025
	var jog_height := 0.94 - cos(cycle * 2 - 1.1) * 0.045
	var hip_height := lerpf(0.974, lerpf(walk_height, jog_height, jog_blend), gait_blend)
	hip_height += sin(clock * 2.2) * 0.0015 * (1 - gait_blend)
	# Slow incommensurate drift keeps consecutive strides from looking copy-pasted.
	var vary := 1 + sin(clock * 0.73) * 0.05 + sin(clock * 1.91 + 0.6) * 0.03
	var idle_shift := sin(clock * 0.8) * 0.014
	var breath := sin(clock * 2.2) * 0.012 * (1 - gait_blend)
	body.position.x = lerpf(-0.024 + idle_shift, -sin(cycle) * lerpf(0.026, 0.018, jog_blend), gait_blend)
	body.rotation = Vector3(-lean.x * 0.35, sin(cycle) * lerpf(0.065, 0.09, jog_blend) * gait_blend * vary, lean.y * 0.5 - sin(cycle) * 0.035 * gait_blend + (idle_shift * 1.2 - 0.03) * (1 - gait_blend))
	chest.rotation = Vector3(-lean.x * 0.65 + breath - 0.035, -sin(cycle - 0.2) * lerpf(0.115, 0.17, jog_blend) * gait_blend * vary + head_turn * 0.25, -body.rotation.z * 0.65)
	head.rotation = Vector3(lean.x * 0.9 - breath + 0.035, -chest.rotation.y * 0.25 + head_turn * 0.75, -body.rotation.z * 0.25)
	var hard_limit := 2.0
	for i in range(2):
		var side := -1 if i == 0 else 1
		var foot := feet[i]
		var foot_basis := Basis(Vector3.UP, foot.yaw - global_rotation.y) * Basis(Vector3.RIGHT, foot.pitch)
		var pivot := Vector3(0, -SOLE, 0.09 if foot.pitch > 0 else -0.20)
		var flat_pivot := Basis(Vector3.UP, foot.yaw - global_rotation.y) * Vector3(pivot.x, 0, pivot.z)
		foot.ankle = to_local(foot.position) - foot_basis * pivot + flat_pivot
		var hip_offset := body.basis * Vector3(side * HIP_WIDTH, 0, 0)
		var horizontal := Vector2(body.position.x + hip_offset.x - foot.ankle.x, body.position.z + hip_offset.z - foot.ankle.z).length_squared()
		var reach := THIGH + SHIN - lerpf(0.002, 0.012, gait_blend)
		var landing := 1.0 if foot.planted else smoothstep(0.60, 0.95, foot.swing_progress)
		var limit := foot.ankle.y + sqrt(maxf(0.01, reach * reach - horizontal)) - hip_offset.y
		hip_height = minf(hip_height, lerpf(hip_height, limit, landing))
		if foot.planted:
			hard_limit = minf(hard_limit, foot.ankle.y + sqrt(maxf(0.01, pow(THIGH + SHIN - lerpf(0.002, 0.006, gait_blend), 2) - horizontal)) - hip_offset.y)
		foot.shoe.basis = foot_basis
	body.position.y = minf(lerpf(body.position.y, hip_height, 1 - exp(-20 * delta)) if delta > 0 else hip_height, hard_limit)
	for i in range(2):
		var side := -1 if i == 0 else 1
		var foot := feet[i]
		foot.hip = body.transform * Vector3(side * HIP_WIDTH, 0, 0)
		if not foot.planted:
			foot.ankle = foot.hip + (foot.ankle - foot.hip).limit_length(THIGH + SHIN - 0.006)
		foot.shoe.position = foot.ankle
		var knee_pole := Vector3.FORWARD * 0.55 + Basis(Vector3.UP, foot.yaw - global_rotation.y) * Vector3.FORWARD * 0.45
		foot.knee = solve_joint(foot.hip, foot.ankle, knee_pole, THIGH, SHIN)
		fit_segment(foot.upper, foot.hip, foot.knee)
		fit_segment(foot.lower, foot.knee, foot.ankle)
		foot.joint.position = foot.knee
		var upper_body := body.transform * chest.transform
		var shoulder := upper_body * Vector3(side * 0.215, 0.42, 0)
		var swing := 0.05 - cos(cycle - 0.25 + i * PI) * lerpf(0.34, 0.50, jog_blend) * gait_blend * vary
		# Elbows flex more as the arm comes forward; the hand never rises past chest height.
		var forward := clampf(swing / 0.5, 0, 1)
		var bend := lerpf(0.26, 1.05, jog_blend) + forward * lerpf(0.22, 0.30, jog_blend) * gait_blend
		bend = minf(bend, 1.45 - swing)
		shoulder += upper_body.basis * Vector3(0, 0, -swing * 0.04)
		var elbow := shoulder + upper_body.basis * Vector3(side * lerpf(0.16, 0.10, gait_blend), -cos(swing), -sin(swing)).normalized() * UPPER_ARM
		var hand := elbow + upper_body.basis * Vector3(0, -cos(swing + bend), -sin(swing + bend)) * FOREARM
		fit_segment(arms[i].upper, shoulder, elbow)
		fit_segment(arms[i].lower, elbow, hand)
		arms[i].elbow.position = elbow
		arms[i].hand.position = hand + (hand - elbow).normalized() * 0.035
		arms[i].hand.basis = Basis(Quaternion(Vector3.DOWN, (hand - elbow).normalized())) * Basis.from_scale(Vector3(0.075, 0.135, 0.065))

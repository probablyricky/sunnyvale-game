extends Node3D

const THIGH := 0.45
const SHIN := 0.45
const UPPER_ARM := 0.27
const FOREARM := 0.25
const HIP_WIDTH := 0.105
const SOLE := 0.08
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
var head: Node3D
var phase := 0.12
var gait_blend := 0.0
var jog_blend := 0.0
var clock := 0.0
var lean := Vector2.ZERO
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
		foot.shoe = SliceShapes.ellipsoid(self, Vector3(0.115, 0.12, 0.285), Vector3.ZERO, Color("25313d"))
		feet.append(foot)
		arms.append({"upper": segment(0.073, 0.058, JACKET), "lower": segment(0.057, 0.039, JACKET),
			"elbow": SliceShapes.ellipsoid(self, Vector3.ONE * 0.119, Vector3.ZERO, JACKET, false),
			"hand": SliceShapes.ellipsoid(self, Vector3(0.075, 0.135, 0.065), Vector3.ZERO, SKIN)})
	reset_feet()
	pose(0.0)

func build_body() -> void:
	SliceShapes.ellipsoid(body, Vector3(0.32, 0.23, 0.245), Vector3.ZERO, TROUSERS)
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
	body.add_child(torso)
	SliceShapes.bone(body, Vector3(0, 0.49, 0), Vector3(0, 0.59, 0), 0.052, SKIN, false)
	SliceShapes.bone(body, Vector3(0, 0.07, -0.12), Vector3(0, 0.44, -0.12), 0.006, Color("dfc6a1"), false)
	SliceShapes.ellipsoid(body, Vector3(0.25, 0.22, 0.12), Vector3(-0.07, 0.16, 0.16), Color("374c59"))
	SliceShapes.bone(body, Vector3(-0.16, 0.45, 0.09), Vector3(0.14, 0.05, 0.10), 0.012, Color("27333c"), false)
	head = Node3D.new()
	head.position.y = 0.67
	body.add_child(head)
	SliceShapes.ellipsoid(head, Vector3(0.21, 0.28, 0.22), Vector3.ZERO, SKIN)
	SliceShapes.ellipsoid(head, Vector3(0.226, 0.125, 0.23), Vector3(0, 0.105, 0.01), Color("242e3c"))
	SliceShapes.ellipsoid(head, Vector3(0.22, 0.17, 0.10), Vector3(0, 0.04, 0.085), Color("242e3c"), false)
	SliceShapes.ellipsoid(head, Vector3(0.035, 0.05, 0.04), Vector3(0, -0.015, -0.108), SKIN, false)
	for side in [-1, 1]:
		SliceShapes.ellipsoid(head, Vector3(0.038, 0.065, 0.04), Vector3(side * 0.105, 0, 0), SKIN, false)
		SliceShapes.ellipsoid(head, Vector3(0.018, 0.012, 0.012), Vector3(side * 0.045, 0.02, -0.105), Color("27333c"), false)
		SliceShapes.ellipsoid(body, Vector3(0.15, 0.17, 0.17), Vector3(side * 0.215, 0.42, 0), JACKET, false)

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
	return ground_point(to_global(Vector3((-1 if index == 0 else 1) * HIP_WIDTH, 0, 0)))

func reset_feet() -> void:
	phase = 0.12
	gait_blend = 0
	jog_blend = 0
	lean = Vector2.ZERO
	was_moving = false
	previous_root = global_position
	for i in range(feet.size()):
		var foot := feet[i]
		foot.anchor = rest_point(i)
		foot.position = foot.anchor
		foot.yaw = global_rotation.y
		foot.pitch = 0
		foot.planted = true
		foot.settling = false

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
	jog_blend = lerpf(jog_blend, smoothstep(2.5, 4.7, speed), 1 - exp(-8 * delta))
	var local_acceleration := global_basis.inverse() * acceleration
	var target_lean := Vector2(clampf(-local_acceleration.z * 0.008 + jog_blend * 0.1, -0.10, 0.18), clampf(-local_acceleration.x * 0.009, -0.10, 0.10))
	lean = lean.lerp(target_lean, 1 - exp(-8 * delta))
	if moving:
		var cycle_length := lerpf(1.32, 2.6, jog_blend)
		var stance := lerpf(0.58, 0.36, jog_blend)
		phase = fposmod(phase + speed * delta / cycle_length, 1.0)
		for i in range(2):
			move_foot(i, delta, motion, fposmod(phase + i * 0.5, 1.0), stance, cycle_length)
	elif grounded:
		settle_feet(delta)
	else:
		for i in range(2):
			feet[i].position = to_global(Vector3((-1 if i == 0 else 1) * HIP_WIDTH, 0.06, 0))
			feet[i].pitch = 0
			feet[i].planted = false
	was_moving = moving
	pose(delta)

func move_foot(index: int, delta: float, motion: Vector3, cycle: float, stance: float, cycle_length: float) -> void:
	var foot := feet[index]
	var in_stance := cycle < stance
	if in_stance:
		if not foot.planted:
			foot.anchor = ground_point(foot.goal)
			foot.yaw = global_rotation.y
		foot.position = foot.anchor
		foot.planted = true
		foot.settling = false
		var contact := cycle / stance
		foot.pitch = (0.20 * (1 - smoothstep(0.0, 0.22, contact)) - 0.38 * smoothstep(0.68, 1.0, contact)) * (1 - jog_blend * 0.7)
	else:
		if foot.planted or foot.settling:
			foot.start = foot.position
			foot.goal = foot.position
		foot.planted = false
		foot.settling = false
		var progress := (cycle - stance) / (1 - stance)
		var remaining := (1 - cycle) * cycle_length / maxf(motion.length(), 0.2)
		var side := (-1 if index == 0 else 1) * HIP_WIDTH
		var predicted := global_position + global_basis.x * side + motion.normalized() * (cycle_length * stance * 0.5) + motion * remaining
		var goal := ground_point(predicted)
		foot.goal = goal if was_moving == false else foot.goal.lerp(goal, 1 - exp(-20 * delta))
		foot.position = foot.start.lerp(foot.goal, smoothstep(0, 1, progress))
		foot.position.y += sin(progress * PI) * lerpf(0.12, 0.27, jog_blend)
		foot.yaw = lerp_angle(foot.yaw, global_rotation.y, 1 - exp(-14 * delta))
		foot.pitch = lerpf(-0.25, 0.20, progress) * (1 - jog_blend * 0.7)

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
	for i in range(2):
		var foot := feet[i]
		foot.pitch = move_toward(foot.pitch, 0, delta * 3)
		if i != stepping:
			continue
		foot.settle_progress = minf(1, foot.settle_progress + delta / 0.20)
		foot.position = foot.start.lerp(foot.goal, smoothstep(0, 1, foot.settle_progress))
		foot.position.y += sin(PI * foot.settle_progress) * 0.045
		foot.yaw = lerp_angle(foot.yaw, global_rotation.y, 1 - exp(-15 * delta))
		if foot.settle_progress >= 1:
			foot.anchor = foot.goal
			foot.position = foot.anchor
			foot.planted = true
			foot.settling = false

func fit_segment(node: MeshInstance3D, start: Vector3, end: Vector3) -> void:
	var rotation_basis := Basis(Quaternion(Vector3.UP, (start - end).normalized()))
	node.transform = Transform3D(rotation_basis * Basis.from_scale(Vector3(1, start.distance_to(end), 1)), (start + end) / 2)

func pose(_delta: float) -> void:
	var cycle := phase * TAU
	var hip_height := lerpf(0.99, lerpf(0.945, 0.92, jog_blend) - cos(cycle * 2) * lerpf(0.025, 0.075, jog_blend), gait_blend)
	body.position = Vector3(sin(cycle) * 0.012 * gait_blend, hip_height + sin(clock * 2.2) * 0.003 * (1 - gait_blend), 0)
	body.rotation = Vector3(-lean.x, sin(cycle) * 0.045 * gait_blend, lean.y + sin(cycle) * 0.025 * gait_blend)
	head.rotation.x = lean.x * 0.7
	for i in range(2):
		var side := -1 if i == 0 else 1
		var foot := feet[i]
		var foot_basis := Basis(Vector3.UP, foot.yaw - global_rotation.y) * Basis(Vector3.RIGHT, foot.pitch)
		var pivot := Vector3(0, -SOLE, 0.075 if foot.pitch > 0 else -0.175)
		var flat_pivot := Basis(Vector3.UP, foot.yaw - global_rotation.y) * Vector3(pivot.x, 0, pivot.z)
		foot.ankle = to_local(foot.position) - foot_basis * pivot + flat_pivot
		var hip_offset := body.basis * Vector3(side * HIP_WIDTH, 0, 0)
		var horizontal := Vector2(body.position.x + hip_offset.x - foot.ankle.x, body.position.z + hip_offset.z - foot.ankle.z).length_squared()
		var reach := THIGH + SHIN - 0.002
		body.position.y = minf(body.position.y, foot.ankle.y + sqrt(maxf(0.01, reach * reach - horizontal)) - hip_offset.y)
		foot.shoe.position = foot.ankle + foot_basis * Vector3(0, -0.02, -0.045)
		foot.shoe.basis = foot_basis * Basis.from_scale(Vector3(0.115, 0.12, 0.285))
	for i in range(2):
		var side := -1 if i == 0 else 1
		var foot := feet[i]
		foot.hip = body.transform * Vector3(side * HIP_WIDTH, 0, 0)
		foot.knee = solve_joint(foot.hip, foot.ankle, Vector3.FORWARD, THIGH, SHIN)
		fit_segment(foot.upper, foot.hip, foot.knee)
		fit_segment(foot.lower, foot.knee, foot.ankle)
		foot.joint.position = foot.knee
		var shoulder := body.transform * Vector3(side * 0.215, 0.42, 0)
		var hand := body.transform * Vector3(side * 0.26, lerpf(-0.055, 0.25, jog_blend), cos(cycle + i * PI) * lerpf(0.17, 0.26, jog_blend) * gait_blend - 0.025)
		var elbow := solve_joint(shoulder, hand, Vector3(side * 0.08, -0.35, 1), UPPER_ARM, FOREARM)
		fit_segment(arms[i].upper, shoulder, elbow)
		fit_segment(arms[i].lower, elbow, hand)
		arms[i].elbow.position = elbow
		arms[i].hand.position = hand + (hand - elbow).normalized() * 0.035
		arms[i].hand.rotation.x = -0.15

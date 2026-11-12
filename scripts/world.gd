extends Node3D

enum PlayerState { OnFoot, Driving }
const Player = preload("res://scripts/player.gd")
const Car = preload("res://scripts/car.gd")
const Streamer = preload("res://scripts/chunk_streamer.gd")
const HUD = preload("res://scripts/hud.gd")
const Taxi = preload("res://scripts/taxi.gd")
var state := PlayerState.OnFoot
var player: CharacterBody3D
var car: VehicleBody3D
var camera: Camera3D
var streamer: Node3D
var hud: Control
var taxi: Node3D
var manifest: Dictionary
var yaw := 0.0
var pitch := 0.32
var mouse_idle := 0.0
var message := ""
var message_time := 0.0
var input_captured := true
var camera_focus := Vector3.ZERO
var camera_reach := 100.0
var camera_debug := OS.has_environment("SLICE_CAMERA_DEBUG")
var wall_lift := 0.0
var camera_probe := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	setup_input()
	var file := FileAccess.open("res://assets/map/manifest.json", FileAccess.READ)
	if file == null:
		push_error("Missing map. Run python tools/import_osm.py first.")
		get_tree().quit(1)
		return
	manifest = JSON.parse_string(file.get_as_text())
	setup_environment()
	setup_ground()
	car = Car.new()
	car.position = Vector3(float(manifest.spawn[0]), 1.0, float(manifest.spawn[1]))
	car.rotation.y = float(manifest.heading)
	add_child(car)
	player = Player.new()
	player.position = car.position + car.basis.x * 3.2
	player.position.y = 0.2
	add_child(player)
	camera = Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.fov = 64
	camera.far = 1800
	camera.current = true
	add_child(camera)
	player.camera = camera
	var camera_shape := SphereShape3D.new()
	camera_shape.radius = 0.24
	camera_probe.shape = camera_shape
	camera_probe.margin = 0.04
	yaw = car.rotation.y + PI
	streamer = Streamer.new()
	add_child(streamer)
	streamer.configure(manifest, player)
	taxi = Taxi.new()
	taxi.world = self
	add_child(taxi)
	hud = HUD.new()
	hud.world = self
	var canvas := CanvasLayer.new()
	canvas.add_child(hud)
	add_child(canvas)
	set_mouse_capture(true)
	update_camera(1.0)

func set_mouse_capture(captured: bool) -> void:
	input_captured = captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
	player.input_enabled = captured
	car.input_enabled = captured

func setup_input() -> void:
	var keys := {"forward": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D, "interact": KEY_E, "handbrake": KEY_SPACE, "sprint": KEY_SHIFT, "reset": KEY_R, "release_mouse": KEY_ESCAPE, "upgrade_1": KEY_1, "upgrade_2": KEY_2, "upgrade_3": KEY_3, "upgrade_4": KEY_4}
	for action: String in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var event := InputEventKey.new()
		event.physical_keycode = keys[action]
		InputMap.action_add_event(action, event)

func setup_environment() -> void:
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("558daa")
	sky_material.sky_horizon_color = Color("b7d6db")
	sky_material.ground_horizon_color = Color("b7d6db")
	sky_material.ground_bottom_color = Color("9fa27c")
	sky.sky_material = sky_material
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d5e3dc")
	env.ambient_light_energy = 0.22
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color("b6cdd4")
	env.fog_density = 0.00025
	environment.environment = env
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-36, -28, 0)
	sun.light_color = Color("fff4df")
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220
	add_child(sun)

func setup_ground() -> void:
	var bounds: Array = manifest.bounds
	var width := float(bounds[2]) - float(bounds[0])
	var depth := float(bounds[3]) - float(bounds[1])
	var center := Vector3((float(bounds[0]) + float(bounds[2])) / 2, -0.5, (float(bounds[1]) + float(bounds[3])) / 2)
	var body := StaticBody3D.new()
	add_child(body)
	SliceShapes.collider(body, Vector3(width, 1, depth), center)
	SliceShapes.box(body, Vector3(width, 1, depth), center, Color("899c78"))
	# Physical perimeter: the prototype ends at the imported extract, never at an invisible fall.
	for side in [-1, 1]:
		var z := float(bounds[1]) if side == -1 else float(bounds[3])
		SliceShapes.collider(body, Vector3(width, 3, 1), Vector3(center.x, 1.5, z))
		SliceShapes.box(body, Vector3(width, 0.65, 1), Vector3(center.x, 0.325, z), Color("cbbd98"))
		var x := float(bounds[0]) if side == -1 else float(bounds[2])
		SliceShapes.collider(body, Vector3(1, 3, depth), Vector3(x, 1.5, center.z))
		SliceShapes.box(body, Vector3(1, 0.65, depth), Vector3(x, 0.325, center.z), Color("cbbd98"))

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("release_mouse"):
		set_mouse_capture(not input_captured)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		set_mouse_capture(true)
	if event is InputEventMouseMotion and input_captured:
		yaw -= event.relative.x * 0.003
		pitch = clampf(pitch + event.relative.y * 0.003, -0.10, 1.05)
		mouse_idle = 0
	if event.is_action_pressed("interact") and input_captured:
		interact()
	if event.is_action_pressed("reset"):
		reset_game()

func active_body() -> Node3D:
	return car if state == PlayerState.Driving else player

func can_enter() -> bool:
	return player.global_position.distance_to(car.global_position) < 4.5 and car.linear_velocity.length() < 1.5

func interact() -> void:
	if state == PlayerState.OnFoot:
		if not can_enter():
			return
		state = PlayerState.Driving
		player.set_enabled(false)
		car.controlled = true
		streamer.target = car
		yaw = car.rotation.y + PI
	else:
		if car.linear_velocity.length() > 1.5:
			toast("Stop the car before getting out")
			return
		var exit_position := find_exit()
		if exit_position == Vector3.INF:
			toast("No room to exit — move away from the wall")
			return
		state = PlayerState.OnFoot
		car.controlled = false
		player.global_position = exit_position
		player.set_enabled(true)
		streamer.target = player
	streamer.refresh()

func find_exit() -> Vector3:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	for offset: Vector3 in [Vector3(2.5, 0, 0), Vector3(-2.5, 0, 0), Vector3(0, 0, -3.3)]:
		var pos := car.global_position + car.global_basis.orthonormalized() * offset
		var ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 4, pos + Vector3.DOWN * 5)
		ray.exclude = [car.get_rid(), player.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y < 0.7:
			continue
		pos = hit.position + Vector3.UP * 0.08
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform = Transform3D(Basis.IDENTITY, pos + Vector3.UP * 0.95)
		query.exclude = [player.get_rid()]
		if get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return pos
	return Vector3.INF

func reset_game() -> void:
	car.reset_to_spawn()
	if state == PlayerState.OnFoot:
		player.global_position = car.global_position + car.global_basis.x * 3.2
		player.global_position.y = 0.15
		player.velocity = Vector3.ZERO
		player.motion_velocity = Vector3.ZERO
		player.visual.reset_feet()
		player.visual.pose(0)
		player.reset_physics_interpolation()
	streamer.refresh()
	toast("Back at the starting street")

func toast(text: String) -> void:
	message = text
	message_time = 3.0

func _process(delta: float) -> void:
	if not is_instance_valid(camera):
		return
	mouse_idle += delta
	message_time = maxf(0, message_time - delta)
	update_camera(delta)
	if active_body().global_position.y < -8:
		reset_game()

func update_camera(delta: float) -> void:
	var driving := state == PlayerState.Driving
	camera_probe.exclude = [player.get_rid(), car.get_rid()] if driving else [player.get_rid()]
	var body_transform := active_body().get_global_transform_interpolated()
	var body_focus := body_transform.origin + Vector3.UP * (1.1 if driving else 1.0)
	var target := body_focus
	var speed: float = car.speed_kph() / 3.6 if driving else 0.0
	if driving:
		target += Vector3(car.linear_velocity.x, 0, car.linear_velocity.z).limit_length(22) * 0.12
		target = clip_camera(body_focus, target)
	if driving and mouse_idle > 1.6 and car.linear_velocity.length() > 2:
		yaw = lerp_angle(yaw, atan2(body_transform.basis.z.x, body_transform.basis.z.z) + PI, 1 - exp(-2.8 * delta))
	var back_gap := 99.0
	if not driving:
		# Back pressed to a wall: slide the focus off it so the camera has room
		# to look down over the shoulder instead of collapsing into the body.
		var behind := PhysicsRayQueryParameters3D.create(body_focus, body_focus + Vector3(sin(yaw), 0, cos(yaw)) * 1.6, 0xFFFFFFFF, [player.get_rid()])
		var wall_hit := get_world_3d().direct_space_state.intersect_ray(behind)
		if not wall_hit.is_empty():
			back_gap = body_focus.distance_to(wall_hit.position)
			var away: Vector3 = wall_hit.normal * Vector3(1, 0, 1)
			if away.length() > 0.1:
				target += away.normalized() * (1.6 - body_focus.distance_to(wall_hit.position)) * 0.8
	if camera_focus.distance_to(target) > 15 or delta >= 1:
		camera_focus = target
	else:
		camera_focus = camera_focus.lerp(target, 1 - exp(-9 * delta))
	camera_focus = clip_camera(body_focus, camera_focus)
	camera.fov = lerpf(camera.fov, 64 + minf(speed / 31, 1.0) * 5, 1 - exp(-3 * delta))
	var distance := 8.4 + speed * 0.055 if driving else 5.8
	var minimum := 3.8 if driving else 2.8
	# Near walls, rise over the player's chosen side and look down instead of
	# auto-orbiting, so camera-relative WASD keeps its meaning.
	var high := maxf(pitch, 0.95 if driving else 1.2)
	var head := body_transform.origin + Vector3.UP * 1.65
	var room := camera_focus.distance_to(camera_orbit(yaw, pitch, distance))
	var lift_target := 0.0
	# A shorter over-the-shoulder view still frames the whole body; only lift
	# when even that doesn't fit.
	var tight := 3.0 if driving else 2.2
	# Standing still with your back flush to a wall, any view from behind looks
	# straight down onto the shoulders. Once both the player and the mouse are
	# idle, ease the camera along the wall towards a side view with the legs in
	# sight; it never turns while a movement key or the mouse is in use.
	if not driving and back_gap < 0.5 and room < tight and mouse_idle > 0.6 and Input.get_vector("left", "right", "forward", "back").length() < 0.1 and delta < 1:
		var knees := body_transform.origin + Vector3.UP * 0.5
		for swing in [0.6, -0.6, 1.0, -1.0]:
			var side_view := camera_orbit(yaw + swing, pitch, distance)
			var sight := PhysicsRayQueryParameters3D.create(side_view, knees, 0xFFFFFFFF, [player.get_rid()])
			if camera_focus.distance_to(side_view) > tight + 0.3 and get_world_3d().direct_space_state.intersect_ray(sight).is_empty():
				yaw = lerp_angle(yaw, yaw + swing, 1 - exp(-1.2 * delta))
				break
	if room < tight:
		# Rise only as far as it actually buys room: lifting into an eave or
		# overhang would collapse the camera into the character.
		for t in [0.33, 0.66, 1.0, 1.25]:
			var candidate := camera_orbit(yaw, lerpf(pitch, high, t), distance)
			var lifted := camera_focus.distance_to(candidate)
			# Never trade a tight shoulder view for one parked on top of the head.
			if lifted > room + 0.15 and (driving or candidate.distance_to(head) > 0.9):
				room = lifted
				lift_target = t
				# Stop at the shallowest lift with comfortable room; steeper views hide the feet.
				if room > tight + 0.3:
					break
	wall_lift = lift_target if delta >= 1 else lerpf(wall_lift, lift_target, 1 - exp(-(8.0 if lift_target > wall_lift else 2.0) * delta))
	var desired := camera_orbit(yaw, lerpf(pitch, high, wall_lift), distance)
	var eased := desired if delta >= 1 else camera.global_position.lerp(desired, 1 - exp(-12 * delta))
	var clipped := clip_camera(camera_focus, eased)
	var reach := camera_focus.distance_to(clipped)
	# Pull in instantly for collision safety, but ease back out so brief
	# obstructions during quick reversals don't pump the framing in and out.
	camera_reach = reach if delta >= 1 or reach < camera_reach else lerpf(camera_reach, reach, 1 - exp(-2.5 * delta))
	camera.global_position = camera_focus + (clipped - camera_focus).normalized() * minf(camera_reach, reach)
	if not driving:
		# Last resort in a tight spot: hide the character rather than fill the
		# screen with the inside of its head.
		var head_gap := camera.global_position.distance_to(head)
		if head_gap < 0.55:
			player.visual.visible = false
		elif head_gap > 0.8:
			player.visual.visible = true
	if camera_debug and camera.global_position.distance_to(camera_focus) < 1.2 and Engine.get_process_frames() % 30 == 0:
		print("camera crowded: gap=%.2f lift=%.2f yaw=%.2f pitch=%.2f player=%s" % [camera.global_position.distance_to(camera_focus), wall_lift, yaw, pitch, body_transform.origin])
	if camera.global_position.distance_to(camera_focus) > 0.1:
		camera.look_at(camera_focus)

func camera_orbit(angle: float, elevation: float, distance: float) -> Vector3:
	var offset := Vector3(sin(angle) * cos(elevation), sin(elevation), cos(angle) * cos(elevation)) * distance
	return clip_camera(camera_focus, camera_focus + offset)

func clip_camera(focus: Vector3, desired: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	# When the player is pressed against a wall or the car the probe starts in
	# contact and the sweep stalls at the focus; nudge the start off the surface.
	var start := focus
	camera_probe.motion = Vector3.ZERO
	for attempt in range(3):
		camera_probe.transform = Transform3D(Basis.IDENTITY, start)
		var rest := space.get_rest_info(camera_probe)
		if rest.is_empty():
			break
		start += rest.normal * 0.06
	camera_probe.transform = Transform3D(Basis.IDENTITY, start)
	camera_probe.motion = desired - start
	return start.lerp(desired, space.cast_motion(camera_probe)[0])

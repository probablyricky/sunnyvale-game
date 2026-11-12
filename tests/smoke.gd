extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS: " + label)
	else:
		push_error("FAIL: " + label)
		failures += 1

func ticks(count: int) -> void:
	for i in range(count):
		await physics_frame
		await process_frame

func run() -> void:
	var scene := load("res://scenes/world.tscn") as PackedScene
	var world = scene.instantiate()
	root.add_child(world)
	await ticks(100)
	check(world.manifest.stats.buildings > 100, "Real OSM buildings loaded")
	check(world.streamer.loaded.size() >= 9, "Spawn neighborhood tiles streamed")
	var street_names := 0
	for tile: Node in world.streamer.loaded.values():
		for child in tile.get_children():
			if child is Label3D:
				street_names += 1
	check(street_names > 0, "Real street names are labelled on nearby roads (%d)" % street_names)
	check(world.taxi.streets.size() > 100, "Taxi fares can target real named streets (%d)" % world.taxi.streets.size())
	check(world.player.is_on_floor(), "Character grounded on map")
	var tile_key: String = world.streamer.loaded.keys()[0]
	var file := FileAccess.open("res://assets/map/chunks/%s.json" % tile_key, FileAccess.READ)
	var tile: Dictionary = JSON.parse_string(file.get_as_text())
	if not tile.buildings.is_empty():
		var footprint: Array = tile.buildings[0].points
		var a := Vector3(float(footprint[0][0]), 1.5, float(footprint[0][1]))
		var b := Vector3(float(footprint[1][0]), 1.5, float(footprint[1][1]))
		var side := Vector3((b - a).z, 0, -(b - a).x).normalized()
		var middle := (a + b) / 2
		var query := PhysicsRayQueryParameters3D.create(middle + side, middle - side)
		query.exclude = [world.car.get_rid(), world.player.get_rid()]
		var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(query)
		check(not hit.is_empty(), "OSM building walls have physical collision")
	else:
		check(false, "Spawn tile contains buildings for collision check")
	check(world.car.wheels.size() == 4, "Four raycast wheels configured")
	var contacts := 0
	for wheel in world.car.wheels:
		if wheel.is_in_contact():
			contacts += 1
	check(contacts >= 3, "Vehicle suspension contacts ground")
	var start: Vector3 = world.player.global_position
	Input.action_press("forward")
	await ticks(45)
	Input.action_release("forward")
	check(world.player.global_position.distance_to(start) > 1.0, "WASD moves CharacterBody3D")
	world.reset_game()
	await ticks(60)
	check(world.can_enter(), "Nearby vehicle is interactable")
	world.interact()
	check(world.state == world.PlayerState.Driving and not world.player.visible, "OnFoot switches to Driving")
	start = world.car.global_position
	Input.action_press("forward")
	await ticks(180)
	Input.action_release("forward")
	check(world.car.global_position.distance_to(start) > 5, "Engine drives car along actual road")
	check(world.car.speed_kph() > 8, "Vehicle accelerates above walking speed")
	world.interact()
	check(world.state == world.PlayerState.Driving, "Moving vehicle cannot be exited")
	Input.action_press("left")
	Input.action_press("forward")
	var heading: Vector3 = world.car.global_basis.z
	await ticks(45)
	Input.action_release("left")
	Input.action_release("forward")
	var turn: float = heading.signed_angle_to(world.car.global_basis.z, Vector3.UP)
	check(turn > 0.02, "Left steering changes vehicle heading in correct direction")
	Input.action_press("handbrake")
	await ticks(5)
	check(world.car.rear_wheels[0].brake > 0, "Space engages rear-wheel handbrake")
	Input.action_release("handbrake")
	world.car.linear_velocity = Vector3.ZERO
	world.car.angular_velocity = Vector3.ZERO
	await ticks(5)
	world.interact()
	check(world.state == world.PlayerState.OnFoot and world.player.visible, "Driving switches to OnFoot at clear exit")
	await ticks(25)
	check(world.player.is_on_floor(), "Exited character stands on ground")
	world.set_mouse_capture(false)
	start = world.player.global_position
	Input.action_press("forward")
	await ticks(25)
	Input.action_release("forward")
	check(world.player.global_position.distance_to(start) < 0.2, "Released cursor disables locomotion")
	world.set_mouse_capture(true)
	var old_keys: Array = world.streamer.loaded.keys()
	world.player.global_position += Vector3(1250, 0, 0)
	world.streamer.refresh()
	await ticks(70)
	var removed := false
	for key in old_keys:
		if not world.streamer.loaded.has(key):
			removed = true
	check(removed, "Distant tiles unloaded after relocation")
	check(world.streamer.loaded.size() > 0, "Destination tiles loaded")
	check(world.streamer.loaded.size() <= 49, "Tile residency stays bounded")
	world.reset_game()
	await ticks(40)
	check(world.player.global_position.distance_to(world.car.global_position) < 5, "Recovery returns character and car to spawn")
	world.yaw = world.car.rotation.y + PI
	world.pitch = 0.32
	Input.action_press("left")
	await ticks(360)
	Input.action_release("left")
	Input.action_press("back")
	await ticks(180)
	var held_yaw: float = world.yaw
	await ticks(90)
	check(absf(angle_difference(held_yaw, world.yaw)) < 0.01, "Camera never swings along a wall while a movement key is held")
	Input.action_release("back")
	await ticks(60)
	var point := PhysicsPointQueryParameters3D.new()
	point.position = world.camera.global_position
	var gap: float = world.camera.global_position.distance_to(world.camera_focus)
	check(gap > 1.0 and world.get_world_3d().direct_space_state.intersect_point(point, 1).is_empty(), "Camera does not collapse into the character with its back to a building (%.2f m)" % gap)
	world.reset_game()
	await ticks(40)
	await camera_checks(world)
	await taxi_checks(world)
	print("SMOKE RESULT: %d failures" % failures)
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)

func camera_checks(world: Node3D) -> void:
	world.player.set_physics_process(false)
	world.player.global_position = Vector3(5000, 0, 5000)
	world.player.reset_physics_interpolation()
	world.streamer.set_process(false)
	var wall := StaticBody3D.new()
	world.add_child(wall)
	SliceShapes.collider(wall, Vector3(8, 5, 0.5), world.player.global_position + Vector3(0, 2, 1))
	await ticks(2)
	world.yaw = 0
	world.pitch = 0.32
	world.camera.global_position = world.player.global_position + Vector3(0, 2, 4)
	world.update_camera(1.0)
	for frame in range(60):
		world.update_camera(1.0 / 60)
	var offset: Vector3 = world.camera.global_position - world.camera_focus
	check(offset.z > 0 and absf(offset.x) < 0.05, "Near-wall camera keeps the player's chosen side instead of swapping orbit")
	var sight := PhysicsRayQueryParameters3D.create(world.camera.global_position, world.player.global_position + Vector3.UP * 0.05, 0xFFFFFFFF, [world.player.get_rid()])
	check(offset.y > 1.0 and world.get_world_3d().direct_space_state.intersect_ray(sight).is_empty(), "Near-wall camera rises over the shoulder with feet in clear view (%.2f m up)" % offset.y)
	var yaws: Array[float] = []
	for frame in range(60):
		world.update_camera(1.0 / 60)
		var o: Vector3 = world.camera.global_position - world.camera_focus
		yaws.append(atan2(o.x, o.z))
	check(absf(yaws.max() - yaws.min()) < 0.01, "Camera holds steady against a wall without mouse input")
	var clear := true
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.20
	query.shape = sphere
	for frame in range(80):
		world.yaw += 0.08
		world.update_camera(1.0 / 60)
		query.transform = world.camera.global_transform
		clear = clear and world.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
	check(clear, "Orbit smoothing never interpolates the camera inside a wall")
	wall.queue_free()
	var side_wall := StaticBody3D.new()
	world.add_child(side_wall)
	SliceShapes.collider(side_wall, Vector3(0.5, 5, 8), world.player.global_position + Vector3(0.28 + 0.25, 2, 0))
	await ticks(2)
	world.yaw = 0
	world.pitch = 0.32
	world.update_camera(1.0)
	for frame in range(90):
		world.update_camera(1.0 / 60)
	check(world.camera.global_position.distance_to(world.camera_focus) > 2.0, "Camera stays out of the character when shoulder-to-wall (%.2f m)" % world.camera.global_position.distance_to(world.camera_focus))
	side_wall.queue_free()

func taxi_checks(world: Node3D) -> void:
	var taxi: Node3D = world.taxi
	var saved_state = world.state
	world.state = world.PlayerState.Driving
	var car: VehicleBody3D = world.car
	await ticks(150)
	check(taxi.fare == taxi.Fare.Pickup and taxi.callout != "", "Taxi offers a fare with a big callout once driving")
	var start: int = taxi.roads.get_closest_point(taxi.target)
	var stranded: Array = taxi.streets.filter(func(s): return s.ends.is_empty() or taxi.roads.get_id_path(start, s.ends[0]).is_empty())
	check(stranded.is_empty(), "Every taxi stop is on the connected street network (%d stops, %d stranded)" % [taxi.streets.size(), stranded.size()])
	var straight: float = Vector2(car.global_position.x - taxi.target.x, car.global_position.z - taxi.target.z).length()
	check(taxi.route.size() > 2 and taxi.route_length() > straight * 0.95, "Taxi route follows the street graph (%d points, %.0f m vs %.0f m direct)" % [taxi.route.size(), taxi.route_length(), straight])
	var leg: Vector3 = (taxi.route[2] - taxi.route[1]).normalized()
	var stray: Vector3 = (taxi.route[1] + taxi.route[2]) / 2 + leg.cross(Vector3.UP) * 25
	var aim: Vector3 = taxi.route_aim(stray)
	var back := Geometry3D.get_closest_point_to_segment(stray, taxi.route[1], taxi.route[2])
	check(aim.distance_to(back) < 6, "Off-road directions point back to the street first (%.1f m from nearest road point)" % aim.distance_to(back))
	car.global_position = taxi.target + Vector3.UP * 0.6
	car.linear_velocity = Vector3.ZERO
	taxi.last_speed = 0
	await ticks(20)
	check(taxi.fare == taxi.Fare.Riding and taxi.time_left > 20, "Stopping at the pickup boards the passenger")
	car.global_position = taxi.target + Vector3.UP * 0.6
	car.linear_velocity = Vector3.ZERO
	taxi.last_speed = 0
	await ticks(20)
	check(taxi.fare == taxi.Fare.Idle and taxi.cash > 0 and taxi.rides == 1, "Dropping off pays fare and tip ($%d)" % taxi.cash)
	taxi.cash = 1000
	var base_force := 0.0
	check(taxi.buy(0) and world.car.power_level == 1 and taxi.cash == 940, "Garage sells an engine upgrade")
	check(taxi.buy(2) and world.car.wheels[0].suspension_stiffness > 28, "Garage stiffens suspension")
	check(taxi.buy(3) and not world.car.paint_parts.is_empty(), "Garage repaints the car (%d panels)" % world.car.paint_parts.size())
	taxi.cash = 0
	check(not taxi.buy(1), "Garage refuses upgrades you can't afford")
	world.state = saved_state

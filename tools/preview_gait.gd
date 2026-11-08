extends SceneTree

const Player = preload("res://scripts/player.gd")
var stage: Node3D
var camera: Camera3D

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	stage = Node3D.new()
	stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(stage)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("233541")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("d5e3dc")
	settings.ambient_light_energy = 0.25
	environment.environment = settings
	stage.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 135, 0)
	light.shadow_enabled = true
	stage.add_child(light)
	var ground := StaticBody3D.new()
	stage.add_child(ground)
	SliceShapes.collider(ground, Vector3(100, 1, 100), Vector3(0, -0.5, 0))
	SliceShapes.box(ground, Vector3(100, 1, 100), Vector3(0, -0.5, 0), Color("58666b"))
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.35
	camera.position = Vector3(3.4, 2.2, -4.4)
	stage.add_child(camera)
	camera.look_at(Vector3(0, 0.9, 0))
	if OS.get_cmdline_user_args().has("--loop"):
		await render_loop()
		stage.queue_free()
		await process_frame
		quit()
		return
	var characters: Array[CharacterBody3D] = []
	for i in range(4):
		var player := Player.new()
		player.position = Vector3((i - 1.5) * 1.4, 0, 0)
		stage.add_child(player)
		player.set_physics_process(false)
		player.visual.phase = 0.06 + i * 0.25
		player.visual.was_grounded = true
		characters.append(player)
	await physics_frame
	for frame in range(150):
		for player in characters:
			player.position.z -= Player.WALK_SPEED / 60
			player.visual.animate(1.0 / 60, Vector3(0, 0, -Player.WALK_SPEED), Vector3.ZERO, true)
		if frame == 149:
			camera.position.z = characters[0].position.z - 4.4
			camera.look_at(Vector3(0, 0.9, characters[0].position.z))
	camera.size = 5.9
	await process_frame
	await RenderingServer.frame_post_draw
	var output := OS.get_environment("GAIT_PREVIEW")
	if output.is_empty():
		output = "user://gait-preview.png"
	root.get_texture().get_image().save_png(output)
	print("Gait poses: " + output)
	stage.queue_free()
	await process_frame
	quit()

func render_loop() -> void:
	var player := Player.new()
	stage.add_child(player)
	player.set_physics_process(false)
	camera.size = 2.65
	var canvas := CanvasLayer.new()
	stage.add_child(canvas)
	var title := Label.new()
	title.position = Vector2(34, 28)
	title.add_theme_font_size_override("font_size", 22)
	title.text = "GOLDEN HOUR  /  LOCOMOTION STUDY"
	canvas.add_child(title)
	var caption := Label.new()
	caption.position = Vector2(34, 62)
	caption.add_theme_font_size_override("font_size", 16)
	canvas.add_child(caption)
	var line := SurfaceTool.new()
	line.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(-35, 10):
		var z := float(i)
		SliceShapes.face(line, Vector3(-3, 0.003, z), Vector3(3, 0.003, z), Vector3(3, 0.003, z + 0.01))
		SliceShapes.face(line, Vector3(-3, 0.003, z), Vector3(3, 0.003, z + 0.01), Vector3(-3, 0.003, z + 0.01))
	var lines := MeshInstance3D.new()
	lines.mesh = line.commit()
	lines.material_override = SliceShapes.material(Color("67777c"), false)
	stage.add_child(lines)
	await physics_frame
	var previous_speed := 0.0
	for frame in range(420):
		var time := frame / 60.0
		var speed := Player.WALK_SPEED * smoothstep(0.3, 0.65, time)
		speed = lerpf(speed, Player.JOG_SPEED, smoothstep(3.0, 3.5, time))
		speed *= 1 - smoothstep(5.5, 5.9, time)
		player.position.z -= speed / 60
		player.visual.animate(1.0 / 60, Vector3(0, 0, -speed), Vector3(0, 0, -(speed - previous_speed) * 60), true)
		previous_speed = speed
		camera.position = player.position + Vector3(3.8, 1.9, -1.8)
		camera.look_at(player.position + Vector3.UP * 0.9)
		caption.text = "WALK  /  planted stance, knee flexion, heel-to-toe roll" if time < 3 else "JOG  /  longer stride, bent arms, weight transfer"
		if time > 5.8:
			caption.text = "STOP  /  finish the step, settle into idle"
		await process_frame
		await RenderingServer.frame_post_draw

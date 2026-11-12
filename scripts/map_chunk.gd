extends Node3D

const PALETTE := [Color("e0c6a1"), Color("c8795e"), Color("86a6a1"), Color("e5d7b7"), Color("8797b0"), Color("b4a2ba")]
var surface: SurfaceTool
var solid: SurfaceTool
var solid_faces := PackedVector3Array()

func build(data: Dictionary) -> void:
	surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	solid = SurfaceTool.new()
	solid.begin(Mesh.PRIMITIVE_TRIANGLES)
	for road: Dictionary in data.roads:
		road_mesh(road)
	for building: Dictionary in data.buildings:
		building_mesh(building)
	if not data.roads.is_empty():
		finish_mesh(surface, "Street surfaces")
	if not data.buildings.is_empty():
		finish_mesh(solid, "Buildings")
		if not solid_faces.is_empty():
			var body := StaticBody3D.new()
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(solid_faces)
			shape.backface_collision = true
			var collision := CollisionShape3D.new()
			collision.shape = shape
			body.add_child(collision)
			add_child(body)
	solid_faces.clear()
	add_trees(data)
	add_street_names(data)
	add_street_lamps(data)

func finish_mesh(tool: SurfaceTool, label: String) -> void:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = tool.commit()
	instance.material_override = SliceShapes.material(Color.WHITE, label == "Buildings", true)
	add_child(instance)

func triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, collision := false) -> void:
	var normal := (b - a).cross(c - a).normalized()
	for vertex: Vector3 in [c, b, a]:
		tool.set_color(color)
		tool.set_normal(normal)
		tool.add_vertex(vertex)
	if collision:
		# ConcavePolygonShape3D expects clockwise front faces.
		solid_faces.append_array(PackedVector3Array([c, b, a]))

func quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, collision := false) -> void:
	triangle(tool, a, b, c, color, collision)
	triangle(tool, a, c, d, color, collision)

func point(p: Array, y: float) -> Vector3:
	return Vector3(float(p[0]), y, float(p[1])) - position

func strip(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var side := Vector3(-(b - a).z, 0, (b - a).x).normalized() * width * 0.5
	quad(surface, a - side, a + side, b + side, b - side, color)

func disc(at: Vector3, radius: float, color: Color) -> void:
	for i in range(10):
		var p := at + Vector3(cos(i * TAU / 10), 0, sin(i * TAU / 10)) * radius
		var q := at + Vector3(cos((i + 1) * TAU / 10), 0, sin((i + 1) * TAU / 10)) * radius
		triangle(surface, at, q, p, color)

func road_mesh(road: Dictionary) -> void:
	var a := point(road.a, 0.04)
	var b := point(road.b, 0.04)
	var width := float(road.width)
	var asphalt := Color("4b5557")
	var shoulder := Color("b9b4a0")
	strip(a - Vector3(0, 0.025, 0), b - Vector3(0, 0.025, 0), width + 3.0, shoulder)
	strip(a, b, width, asphalt)
	disc(a, width * 0.5, asphalt)
	disc(b, width * 0.5, asphalt)
	if not road.mark:
		return
	var direction := (b - a).normalized()
	var side := Vector3(-direction.z, 0, direction.x)
	var length := a.distance_to(b)
	var cursor := -fposmod(float(road.phase), 9.0)
	while cursor < length:
		var start := maxf(0, cursor)
		var end := minf(length, cursor + 4.0)
		if end > start:
			strip(a + direction * start + Vector3.UP * 0.012, a + direction * end + Vector3.UP * 0.012, 0.13, Color("e4c56c"))
		cursor += 9.0
	for sign_value: float in [-1.0, 1.0]:
		var offset := side * (width * 0.5 - 0.4) * sign_value + Vector3.UP * 0.008
		strip(a + offset, b + offset, 0.09, Color("dbd5bd"))

func building_mesh(building: Dictionary) -> void:
	var polygon := PackedVector2Array()
	for p: Array in building.points:
		polygon.append(Vector2(float(p[0]) - position.x, float(p[1]) - position.z))
	if Geometry2D.is_polygon_clockwise(polygon):
		polygon.reverse()
	var indices := Geometry2D.triangulate_polygon(polygon)
	if indices.is_empty():
		return
	var height := float(building.height)
	var color: Color = PALETTE[int(building.style)]
	for i in range(0, indices.size(), 3):
		var a := polygon[indices[i]]
		var b := polygon[indices[i + 1]]
		var c := polygon[indices[i + 2]]
		triangle(solid, Vector3(a.x, height, a.y), Vector3(c.x, height, c.y), Vector3(b.x, height, b.y), color.lightened(0.13), true)
	for i in range(polygon.size()):
		var a := Vector3(polygon[i].x, 0, polygon[i].y)
		var p := polygon[(i + 1) % polygon.size()]
		var b := Vector3(p.x, 0, p.y)
		var up := Vector3.UP * height
		quad(solid, a, a + up, b + up, b, color, true)
		var edge := b - a
		var outward := Vector3(edge.z, 0, -edge.x).normalized() * 0.025
		var count := mini(int(edge.length() / 4.0), 16)
		# Human-scale cues: a 2.2 m door on longer facades, framed windows and a
		# roofline band, so a 1.75 m person reads against the walls.
		var door := count / 2 if edge.length() > 8.0 else -1
		var along := edge.normalized()
		var trim := color.lightened(0.28)
		for window in range(count):
			var center := a.lerp(b, (window + 0.5) / count) + outward
			var frame_center := center - outward * 0.4
			for level in range(mini(6, int(height / 3.2))):
				if level == 0 and window == door:
					quad(solid, frame_center - along * 0.68, frame_center + Vector3.UP * 2.32 - along * 0.68, frame_center + Vector3.UP * 2.32 + along * 0.68, frame_center + along * 0.68, trim)
					quad(solid, center - along * 0.55, center + Vector3.UP * 2.2 - along * 0.55, center + Vector3.UP * 2.2 + along * 0.55, center + along * 0.55, Color("3b4446"))
					continue
				var base := center + Vector3.UP * (1.1 + level * 3.2)
				var frame_base := frame_center + Vector3.UP * (1.0 + level * 3.2)
				quad(solid, frame_base - along * 0.75, frame_base + Vector3.UP * 1.4 - along * 0.75, frame_base + Vector3.UP * 1.4 + along * 0.75, frame_base + along * 0.75, trim)
				quad(solid, base - along * 0.65, base + Vector3.UP * 1.2 - along * 0.65, base + Vector3.UP * 1.2 + along * 0.65, base + along * 0.65, Color("526a6b"))
		var band := outward * 0.6
		quad(solid, a + up - Vector3.UP * 0.45 + band, a + up + band, b + up + band, b + up - Vector3.UP * 0.45 + band, color.darkened(0.2))

func add_street_lamps(data: Dictionary) -> void:
	var poles: Array[Transform3D] = []
	var globes: Array[Transform3D] = []
	for road: Dictionary in data.roads:
		if not road.mark:
			continue
		var a := point(road.a, 0)
		var b := point(road.b, 0)
		var length := a.distance_to(b)
		var direction := (b - a).normalized()
		var side := Vector3(-direction.z, 0, direction.x)
		var cursor := 38.0 - fposmod(float(road.phase), 38.0)
		while cursor < length - 4:
			var sign_value := 1.0 if int((float(road.phase) + cursor) / 38.0) % 2 == 0 else -1.0
			var spot := a + direction * cursor + side * sign_value * (float(road.width) / 2 + 1.1)
			cursor += 38.0
			var blocked := false
			for other: Dictionary in data.roads:
				if other == road:
					continue
				if Geometry3D.get_closest_point_to_segment(spot, point(other.a, 0), point(other.b, 0)).distance_to(spot) < float(other.width) / 2 + 0.8:
					blocked = true
					break
			if blocked:
				continue
			poles.append(Transform3D(Basis(), spot + Vector3.UP * 2.6))
			globes.append(Transform3D(Basis(), spot + Vector3.UP * 5.25 - side * sign_value * 0.45))
	if poles.is_empty():
		return
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.06
	pole_mesh.bottom_radius = 0.09
	pole_mesh.height = 5.2
	pole_mesh.radial_segments = 6
	var globe_mesh := SphereMesh.new()
	globe_mesh.radius = 0.24
	globe_mesh.height = 0.36
	globe_mesh.radial_segments = 8
	globe_mesh.rings = 4
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("fbe7a6")
	for layer in [[pole_mesh, poles, SliceShapes.material(Color("39474b"))], [globe_mesh, globes, glow]]:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = layer[0]
		multi.instance_count = layer[1].size()
		for i in range(layer[1].size()):
			multi.set_instance_transform(i, layer[1][i])
		var instance := MultiMeshInstance3D.new()
		instance.name = "Street lamps"
		instance.multimesh = multi
		instance.material_override = layer[2]
		add_child(instance)

func add_street_names(data: Dictionary) -> void:
	for street: Dictionary in data.get("labels", []):
		# One copy per side of the centre line, so the name reads from either direction.
		for flip: float in [0.0, PI]:
			var label := Label3D.new()
			label.name = "Street name"
			label.text = String(street.text).to_upper()
			label.font_size = 48
			label.outline_size = 10
			label.pixel_size = 0.016
			label.modulate = Color(0.96, 0.95, 0.88, 0.9)
			label.outline_modulate = Color(0.12, 0.14, 0.16, 0.8)
			label.shaded = false
			label.basis = Basis(Vector3.UP, -(float(street.angle) + flip)) * Basis(Vector3.RIGHT, -PI / 2)
			var toward_reader := label.basis * Vector3.DOWN
			label.position = point(street.at, 0.07) + toward_reader * float(street.get("width", 8.0)) * 0.27
			add_child(label)

func add_trees(data: Dictionary) -> void:
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.18
	trunk_mesh.bottom_radius = 0.24
	trunk_mesh.height = 2.5
	trunk_mesh.radial_segments = 5
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 2.1
	crown_mesh.height = 5.0
	crown_mesh.radial_segments = 7
	crown_mesh.rings = 3
	var spots: Array[Vector3] = []
	for index in range(0, data.roads.size(), 4):
		var road: Dictionary = data.roads[index]
		var a := point(road.a, 0)
		var b := point(road.b, 0)
		if a.distance_to(b) < 22:
			continue
		var side := Vector3(-(b - a).z, 0, (b - a).x).normalized()
		var spot := (a + b) / 2 + side * (float(road.width) / 2 + 5)
		var blocked := false
		for other: Dictionary in data.roads:
			var p := point(other.a, 0)
			var q := point(other.b, 0)
			if Geometry3D.get_closest_point_to_segment(spot, p, q).distance_to(spot) < float(other.width) / 2 + 2.5:
				blocked = true
				break
		if blocked:
			continue
		for building: Dictionary in data.buildings:
			var footprint := PackedVector2Array()
			for p: Array in building.points:
				footprint.append(Vector2(float(p[0]) - position.x, float(p[1]) - position.z))
			if Geometry2D.is_point_in_polygon(Vector2(spot.x, spot.z), footprint):
				blocked = true
				break
		if not blocked:
			spots.append(spot)
	for layer in range(2):
		var instance := MultiMeshInstance3D.new()
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = trunk_mesh if layer == 0 else crown_mesh
		multi.instance_count = spots.size()
		for i in range(spots.size()):
			multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, spots[i] + Vector3.UP * (1.25 if layer == 0 else 4.5)))
		instance.multimesh = multi
		instance.material_override = SliceShapes.material(Color("80785a") if layer == 0 else Color("63856b"))
		add_child(instance)

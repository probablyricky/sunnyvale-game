class_name SliceShapes
extends RefCounted

const CEL = preload("res://assets/shaders/cel.gdshader")
const INK = preload("res://assets/shaders/ink.gdshader")

static func material(color: Color, outlined := true, vertex_paint := false) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = CEL
	result.set_shader_parameter("tint", color)
	result.set_shader_parameter("use_vertex_paint", vertex_paint)
	if outlined:
		var ink := ShaderMaterial.new()
		ink.shader = INK
		result.next_pass = ink
	return result

static func box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material(color)
	node.position = at
	parent.add_child(node)
	return node

static func ellipsoid(parent: Node3D, size: Vector3, at: Vector3, color: Color, outlined := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 16
	mesh.rings = 8
	node.mesh = mesh
	node.scale = size
	node.position = at
	node.material_override = material(color, outlined)
	parent.add_child(node)
	return node

static func bone(parent: Node3D, start: Vector3, end: Vector3, radius: float, color: Color, outlined := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.85
	mesh.bottom_radius = radius
	mesh.height = start.distance_to(end)
	mesh.radial_segments = 12
	node.mesh = mesh
	node.position = (start + end) / 2
	node.basis = Basis(Quaternion(Vector3.UP, (end - start).normalized()))
	node.material_override = material(color, outlined)
	parent.add_child(node)
	return node

static func face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (b - a).cross(c - a).normalized()
	for vertex: Vector3 in [c, b, a]:
		tool.set_normal(normal)
		tool.add_vertex(vertex)

static func loft(parent: Node3D, sections: Array[Vector4], color: Color) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	for section in sections:
		var w := section.x
		var low := section.y
		var high := section.z
		var bevel := minf(0.1, (high - low) * 0.3)
		var ring := PackedVector3Array()
		for p: Vector2 in [Vector2(-w + bevel, low), Vector2(w - bevel, low), Vector2(w, low + bevel), Vector2(w, high - bevel), Vector2(w - bevel, high), Vector2(-w + bevel, high), Vector2(-w, high - bevel), Vector2(-w, low + bevel)]:
			ring.append(Vector3(p.x, p.y, section.w))
		rings.append(ring)
	for index in range(rings.size() - 1):
		for j in range(8):
			var a := rings[index][j]
			var b := rings[index][(j + 1) % 8]
			var c := rings[index + 1][(j + 1) % 8]
			var d := rings[index + 1][j]
			face(tool, a, b, c)
			face(tool, a, c, d)
	for index in [0, rings.size() - 1]:
		var center := Vector3(0, (sections[index].y + sections[index].z) / 2, sections[index].w)
		for j in range(8):
			if index == 0:
				face(tool, center, rings[index][(j + 1) % 8], rings[index][j])
			else:
				face(tool, center, rings[index][j], rings[index][(j + 1) % 8])
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = material(color)
	parent.add_child(node)
	return node

static func collider(parent: Node3D, size: Vector3, at: Vector3) -> CollisionShape3D:
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	node.shape = shape
	node.position = at
	parent.add_child(node)
	return node

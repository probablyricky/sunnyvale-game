extends Node3D

const Chunk = preload("res://scripts/map_chunk.gd")
const LOAD_RADIUS := 2
const UNLOAD_RADIUS := 3
var manifest: Dictionary
var target: Node3D
var loaded: Dictionary = {}
var available: Dictionary = {}
var pending: Array[Vector2i] = []
var center := Vector2i(999999, 999999)
var tile_size := 250.0

func configure(data: Dictionary, focus: Node3D) -> void:
	manifest = data
	target = focus
	tile_size = float(data.tile_size)
	for key: String in data.chunks:
		available[key] = true
	refresh()
	# Build the spawn tile synchronously so collision exists before play starts.
	if not pending.is_empty():
		load_tile(pending.pop_front())

func tile_at(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / tile_size), floori(at.z / tile_size))

func key_for(tile: Vector2i) -> String:
	return "%d_%d" % [tile.x, tile.y]

func refresh() -> void:
	if not is_instance_valid(target):
		return
	center = tile_at(target.global_position)
	pending.clear()
	for x in range(center.x - LOAD_RADIUS, center.x + LOAD_RADIUS + 1):
		for z in range(center.y - LOAD_RADIUS, center.y + LOAD_RADIUS + 1):
			var tile := Vector2i(x, z)
			var key := key_for(tile)
			if available.has(key) and not loaded.has(key):
				pending.append(tile)
	pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(center) < b.distance_squared_to(center))
	for key: String in loaded.keys():
		var parts := key.split("_")
		var tile := Vector2i(int(parts[0]), int(parts[1]))
		if maxi(absi(tile.x - center.x), absi(tile.y - center.y)) > UNLOAD_RADIUS:
			loaded[key].queue_free()
			loaded.erase(key)

func _process(_delta: float) -> void:
	if is_instance_valid(target) and tile_at(target.global_position) != center:
		refresh()
	if not pending.is_empty():
		load_tile(pending.pop_front())

func load_tile(tile: Vector2i) -> void:
	var key := key_for(tile)
	var file := FileAccess.open("res://assets/map/chunks/%s.json" % key, FileAccess.READ)
	if file == null:
		push_error("Missing map tile " + key)
		return
	var data: Variant = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("Invalid map tile " + key)
		return
	var chunk := Chunk.new()
	chunk.name = "Tile_" + key
	chunk.position = Vector3(tile.x * tile_size, 0, tile.y * tile_size)
	add_child(chunk)
	chunk.build(data)
	loaded[key] = chunk

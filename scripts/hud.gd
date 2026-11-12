extends Control

var world: Node3D
var font: Font
var nearby_roads: Array = []
var map_focus := Vector2.INF
const INK := Color("f0ebd8")
const MUTED := Color("c3d1c5")
const ACCENT := Color("f1c475")
const PANEL := Color(0.08, 0.16, 0.17, 0.90)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font

func _process(_delta: float) -> void:
	if is_instance_valid(world) and is_instance_valid(world.active_body()):
		var body: Node3D = world.active_body()
		var focus := Vector2(body.global_position.x, body.global_position.z)
		if map_focus == Vector2.INF or focus.distance_to(map_focus) > 40:
			map_focus = focus
			nearby_roads.clear()
			var area := Rect2(focus - Vector2(550, 470), Vector2(1100, 940))
			for road: Array in world.manifest.roads:
				var a := Vector2(float(road[0][0]), float(road[0][1]))
				var b := Vector2(float(road[1][0]), float(road[1][1]))
				if Rect2(a.min(b), (b - a).abs()).grow(1).intersects(area):
					nearby_roads.append(road)
	queue_redraw()

func text(at: Vector2, value: String, size_value := 18, color := INK) -> void:
	draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size_value, color)

func centered(at: Vector2, value: String, size_value := 18, color := INK) -> void:
	text(at - Vector2(font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size_value).x / 2, 0), value, size_value, color)

func _draw() -> void:
	if not is_instance_valid(world) or font == null:
		return
	var view := get_viewport_rect().size
	var driving: bool = world.state == world.PlayerState.Driving
	draw_rect(Rect2(28, 28, 318, 106), PANEL)
	draw_rect(Rect2(28, 28, 4, 106), ACCENT)
	text(Vector2(50, 53), "A REAL-MAP DRIVING STUDY", 12, ACCENT)
	text(Vector2(48, 91), "GOLDEN HOUR", 31)
	text(Vector2(50, 115), "SUNNYVALE, CA   /   DOWNTOWN SLICE", 12, MUTED)
	var status_x := view.x - 250
	draw_rect(Rect2(status_x, 28, 222, 67), PANEL)
	text(Vector2(status_x + 18, 53), "17:24  /  CLEAR SKIES", 15, ACCENT)
	text(Vector2(status_x + 18, 77), "%02d TILES  ·  %s" % [world.streamer.loaded.size(), "DRIVING" if driving else "ON FOOT"], 12, MUTED)
	draw_map(Vector2(28, view.y - 270))
	var right := view.x - 250
	draw_rect(Rect2(right, view.y - 183, 222, 127), PANEL)
	text(Vector2(right + 18, view.y - 157), "VEHICLE" if driving else "EXPLORE", 12, ACCENT)
	if driving:
		text(Vector2(right + 16, view.y - 100), "%03d" % roundi(world.car.speed_kph()), 52)
		text(Vector2(right + 133, view.y - 106), "KM/H", 15, MUTED)
		var gear: String = world.car.gear_label()
		text(Vector2(right + 19, view.y - 75), "%s   /   SPACE  HANDBRAKE" % gear, 12, MUTED)
	else:
		text(Vector2(right + 18, view.y - 119), "Take the long way.", 20)
		text(Vector2(right + 18, view.y - 91), "WASD   WALK", 13, MUTED)
		text(Vector2(right + 18, view.y - 71), "SHIFT   JOG", 13, MUTED)
	var prompt := ""
	if world.message_time > 0:
		prompt = world.message
	elif driving:
		prompt = "E   EXIT VEHICLE" if world.car.linear_velocity.length() < 1.5 else "Slow down to exit  ·  S to brake"
	elif world.can_enter():
		prompt = "E   ENTER VEHICLE"
	else:
		prompt = "Walk up to the teal car to drive"
	var panel_width := maxf(330, font.get_string_size(prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 48)
	draw_rect(Rect2((view.x - panel_width) / 2, view.y - 113, panel_width, 53), PANEL)
	centered(Vector2(view.x / 2, view.y - 80), prompt, 18)
	draw_rect(Rect2(0, view.y - 48, view.x, 48), PANEL)
	centered(Vector2(view.x / 2, view.y - 30), "WASD  MOVE / DRIVE     MOUSE  LOOK     E  INTERACT     R  RECOVER     ESC  CURSOR", 12, MUTED)
	text(Vector2(28, view.y - 12), "Map © OpenStreetMap contributors  ·  ODbL 1.0  ·  openstreetmap.org/copyright", 10, MUTED)
	draw_taxi(view)
	if not world.input_captured:
		draw_rect(Rect2(Vector2.ZERO, view), Color(0.04, 0.10, 0.12, 0.65))
		centered(view / 2 - Vector2(0, 15), "TAKE YOUR TIME", 36)
		centered(view / 2 + Vector2(0, 25), "Click or press Esc to capture the mouse and continue", 18, ACCENT)

func draw_taxi(view: Vector2) -> void:
	var taxi = world.taxi
	if taxi == null:
		return
	var status_x := view.x - 250
	draw_rect(Rect2(status_x, 103, 222, 67), PANEL)
	text(Vector2(status_x + 18, 128), "$%d   ·   %d RIDES" % [taxi.cash, taxi.rides], 18, ACCENT)
	var status := "GARAGE  ·  %s" % taxi.garage_name.to_upper() if taxi.in_garage else "HOP IN THE CAB"
	if taxi.fare == taxi.Fare.Pickup:
		status = "PICKUP  ·  %s" % taxi.target_name.to_upper()
	elif taxi.fare == taxi.Fare.Riding:
		status = "%02d s  ·  %s" % [ceili(taxi.time_left), taxi.target_name.to_upper()]
	text(Vector2(status_x + 18, 152), status.left(30), 12, MUTED)
	if taxi.in_garage:
		draw_rect(Rect2(view.x / 2 - 230, view.y - 330, 460, 196), PANEL)
		draw_rect(Rect2(view.x / 2 - 230, view.y - 330, 460, 4), Color("7dff6a"))
		centered(Vector2(view.x / 2, view.y - 298), "SPRAY-O-RAMA GARAGE", 24, Color("7dff6a"))
		for index in range(4):
			var upgrade: Dictionary = taxi.UPGRADES[index]
			var lvl: int = taxi.level(index)
			var owned := "" if index == 3 else "  " + "■".repeat(lvl) + "□".repeat(upgrade.max - lvl)
			text(Vector2(view.x / 2 - 205, view.y - 262 + index * 30), "%d   %s%s" % [index + 1, upgrade.name, owned], 17)
			text(Vector2(view.x / 2 + 140, view.y - 262 + index * 30), "MAX" if index < 3 and lvl >= upgrade.max else "$%d" % taxi.price(index), 17, ACCENT)
	if taxi.line_time > 0:
		var width := maxf(420, font.get_string_size(taxi.line, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 48)
		draw_rect(Rect2((view.x - width) / 2, 150, width, 46), PANEL)
		centered(Vector2(view.x / 2, 180), taxi.line, 20)
	if taxi.callout_time > 0 and taxi.callout != "":
		# Dreamcast-style slam-in: oversized for a beat, then settles.
		var punch := clampf((taxi.callout_time - 1.9) / 0.3, 0, 1)
		var size_value := int(72 + punch * 60)
		var natural := font.get_string_size(taxi.callout, HORIZONTAL_ALIGNMENT_LEFT, -1, size_value).x
		if natural > view.x * 0.9:
			size_value = int(size_value * view.x * 0.9 / natural)
		var color := Color("ffe14a")
		if taxi.callout_kind == "bad":
			color = Color("ff5a4a")
		elif taxi.callout_kind == "go":
			color = Color("7dff6a")
		var at := Vector2(view.x / 2, view.y * 0.36)
		for offset in [Vector2(-5, 0), Vector2(5, 0), Vector2(0, -5), Vector2(0, 6), Vector2(6, 8)]:
			centered(at + offset, taxi.callout, size_value, Color(0.05, 0.05, 0.12))
		centered(at, taxi.callout, size_value, color)

func draw_map(top_left: Vector2) -> void:
	var extent := Vector2(220, 210)
	draw_rect(Rect2(top_left, extent), PANEL)
	text(top_left + Vector2(14, 24), "NEIGHBORHOOD", 12, ACCENT)
	text(top_left + Vector2(197, 24), "N", 12)
	var origin := top_left + Vector2(110, 117)
	var active: Node3D = world.active_body()
	var focus := Vector2(active.global_position.x, active.global_position.z)
	var scale_value := 0.22
	var map_rect := Rect2(top_left + Vector2(10, 36), Vector2(200, 162))
	for road: Array in nearby_roads:
		var a := origin + (Vector2(float(road[0][0]), float(road[0][1])) - focus) * scale_value
		var b := origin + (Vector2(float(road[1][0]), float(road[1][1])) - focus) * scale_value
		# Clip map lines rather than drawing through the surrounding HUD.
		var segment := clip_line(a, b, map_rect)
		if segment.size() == 2:
			draw_line(segment[0], segment[1], Color("77958d"), maxf(1, float(road[2]) * scale_value), true)
	var taxi = world.taxi
	if taxi != null and taxi.fare != taxi.Fare.Idle:
		var trail := PackedVector2Array([origin + (Vector2(active.global_position.x, active.global_position.z) - focus) * scale_value])
		for i in range(taxi.route_index, taxi.route.size()):
			trail.append(origin + (Vector2(taxi.route[i].x, taxi.route[i].z) - focus) * scale_value)
		for i in range(trail.size() - 1):
			var leg := clip_line(trail[i], trail[i + 1], map_rect)
			if leg.size() == 2:
				draw_line(leg[0], leg[1], Color("ffe14a"), 3, true)
		var goal := origin + (Vector2(taxi.target.x, taxi.target.z) - focus) * scale_value
		if map_rect.has_point(goal):
			draw_circle(goal, 5, Color("ffe14a"))
	var car_pos := origin + (Vector2(world.car.global_position.x, world.car.global_position.z) - focus) * scale_value
	if map_rect.has_point(car_pos):
		draw_circle(car_pos, 4, ACCENT)
	draw_circle(origin, 4, INK)
	var forward: Vector3 = -world.camera.global_basis.z
	var arrow := Vector2(forward.x, forward.z).normalized()
	draw_line(origin, origin + arrow * 12, INK, 2, true)
	text(top_left + Vector2(14, 199), "REAL STREETS /  0        200 M", 10, MUTED)

func clip_line(a: Vector2, b: Vector2, rect: Rect2) -> PackedVector2Array:
	var low := 0.0
	var high := 1.0
	var delta := b - a
	for axis in range(2):
		if absf(delta[axis]) < 0.0001:
			if a[axis] < rect.position[axis] or a[axis] > rect.end[axis]:
				return PackedVector2Array()
			continue
		var p := (rect.position[axis] - a[axis]) / delta[axis]
		var q := (rect.end[axis] - a[axis]) / delta[axis]
		low = maxf(low, minf(p, q))
		high = minf(high, maxf(p, q))
		if low > high:
			return PackedVector2Array()
	return PackedVector2Array([a + delta * low, a + delta * high])

extends Node3D
## Arcade taxi loop: pick up a parody passenger, race them to a real street, get paid.

enum Fare { Idle, Pickup, Riding }

const PASSENGERS := [
	{"name": "CHAD, FOUNDER", "hello": "I'm building Uber for toast. Drive like a unicorn!", "fast": "THIS IS MY SERIES A ENERGY!", "slow": "My runway is shorter than this ride.", "bye": "Tip? I'll pay you in equity."},
	{"name": "GRANDMA DOT", "hello": "Floor it, sweetie. I've got bingo.", "fast": "WHEEE! FASTER!", "slow": "I've seen glaciers with more hustle.", "bye": "Not bad. My late husband was faster."},
	{"name": "KYLE, COSPLAYER", "hello": "The convention starts in five! My foam sword is melting!", "fast": "MY WIG IS FLYING OFF!", "slow": "My costume is going out of style.", "bye": "Five stars. Maybe six."},
	{"name": "DR. BEEP", "hello": "I am definitely a human. Please drive to the address.", "fast": "ERROR: FUN DETECTED.", "slow": "Calculating... you are slow.", "bye": "Beep. Thank you, fellow human."},
	{"name": "TINA, INFLUENCER", "hello": "Can you drive more aesthetic? I'm live.", "fast": "CHAT IS GOING CRAZY!", "slow": "I'm losing followers in real time.", "bye": "Like and subscribe, driver."},
	{"name": "GARY, LOST TOURIST", "hello": "Is this San Francisco? I paid for San Francisco.", "fast": "IS THIS THE GOLDEN GATE?!", "slow": "My hotel checkout was yesterday.", "bye": "Still not San Francisco, but okay."},
	{"name": "COACH BRICK", "hello": "LET'S GO! GIVE ME A HUNDRED AND TEN PERCENT!", "fast": "THAT'S WHAT I'M TALKING ABOUT!", "slow": "MY GRANDMA DRIVES FASTER AND SHE'S A GHOST!", "bye": "HIT THE SHOWERS, DRIVER!"},
	{"name": "MAYA, BARISTA", "hello": "Shift starts in eight minutes. No pressure.", "fast": "I'm awake! I'm SO awake!", "slow": "I could brew a pour-over during this ride.", "bye": "Free latte if you ever come by."},
]
const STRAIGHT := ["STAY STRAIGHT!", "STRAIGHT AHEAD, GENIUS!", "JUST... GO STRAIGHT!", "EVEN YOU CAN'T MESS UP STRAIGHT!"]
const LEFT := ["TAKE A LEFT, DUMMY!", "LEFT! LEFT! THE OTHER LEFT!", "HANG A LEFT, HOTSHOT!"]
const RIGHT := ["TAKE A RIGHT, DUMMY!", "RIGHT! NOW! RIGHT NOW!", "HANG A RIGHT, ACE!"]
const BACK := ["TURN AROUND, GENIUS!", "WRONG WAY, CHAMP!", "U-TURN! U-TURN!"]

var world: Node3D
var streets: Array = []
var fare := Fare.Idle
var passenger: Dictionary = {}
var target := Vector3.ZERO
var target_name := ""
var time_left := 0.0
var cash := 0
var rides := 0
var fare_value := 0
var mood := 1.0
var callout := ""
var callout_time := 0.0
var callout_kind := ""
var line := ""
var line_time := 0.0
var idle_time := 0.0
var last_speed := 0.0
var marker: MeshInstance3D
var garage := Vector3.ZERO
var garage_name := ""
var in_garage := false
var paint_index := 0
var drift_time := 0.0
var roads := AStar3D.new()
var road_nodes := {}
var route := PackedVector3Array()
var route_index := 0
var target_ends: Array = []
var last_reroute_ms := 0
const PAINTS := [Color("307b88"), Color("f2c230"), Color("e0482f"), Color("7a4fd0"), Color("f4f1e6"), Color("2f9e4f")]
const UPGRADES := [
	{"name": "TURBO ENGINE", "max": 3, "price": 60},
	{"name": "STICKY TIRES", "max": 3, "price": 50},
	{"name": "SPORT SUSPENSION", "max": 3, "price": 40},
	{"name": "FRESH PAINT", "max": 99, "price": 25},
]
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 1999
	for key: String in world.manifest.chunks:
		var file := FileAccess.open("res://assets/map/chunks/%s.json" % key, FileAccess.READ)
		if file == null:
			continue
		var data: Dictionary = JSON.parse_string(file.get_as_text())
		for road: Dictionary in data.roads:
			if not road.mark:
				continue
			var a := road_node(Vector3(float(road.a[0]), 0, float(road.a[1])))
			var b := road_node(Vector3(float(road.b[0]), 0, float(road.b[1])))
			if a != b:
				roads.connect_points(a, b)
		for label: Dictionary in data.get("labels", []):
			streets.append({"text": String(label.text), "at": Vector3(float(label.at[0]), 0, float(label.at[1]))})
	keep_main_network()
	snap_streets()
	marker = MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 3.0
	mesh.bottom_radius = 3.0
	mesh.height = 40.0
	marker.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.85, 0.1, 0.35)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	marker.material_override = material
	marker.visible = false
	add_child(marker)
	var spawn := Vector3(float(world.manifest.spawn[0]), 0, float(world.manifest.spawn[1]))
	var garage_street := pick_street(spawn, 40, 160)
	garage = garage_street.at
	garage_name = garage_street.text
	var sign := MeshInstance3D.new()
	sign.mesh = mesh.duplicate()
	sign.mesh.top_radius = 4.0
	sign.mesh.bottom_radius = 4.0
	sign.mesh.height = 6.0
	var garage_material := material.duplicate()
	garage_material.albedo_color = Color(0.3, 1.0, 0.45, 0.3)
	sign.material_override = garage_material
	sign.position = garage + Vector3.UP * 3
	add_child(sign)

func level(index: int) -> int:
	return [world.car.power_level, world.car.grip_level, world.car.suspension_level, paint_index][index]

func price(index: int) -> int:
	return UPGRADES[index].price * (1 + (level(index) if index < 3 else 0))

func buy(index: int) -> bool:
	var car = world.car
	if index < 3 and level(index) >= UPGRADES[index].max or cash < price(index):
		shout("BROKE! GO DRIVE!" if cash < price(index) else "MAXED OUT, SPEED DEMON!", "bad")
		return false
	cash -= price(index)
	match index:
		0: car.power_level += 1
		1: car.grip_level += 1
		2: car.set_suspension(car.suspension_level + 1)
		3:
			paint_index += 1
			car.repaint(PAINTS[paint_index % PAINTS.size()])
	shout("%s! SICK!" % UPGRADES[index].name, "go")
	return true

func driving() -> bool:
	return world.state == world.PlayerState.Driving

func pick_street(near: Vector3, min_dist: float, max_dist: float) -> Dictionary:
	var options := streets.filter(func(s): var d: float = s.at.distance_to(near); return d > min_dist and d < max_dist)
	if options.is_empty():
		options = streets
	if options.is_empty():
		return {"at": near, "text": "the curb"}
	return options[rng.randi() % options.size()]

func road_node(at: Vector3) -> int:
	var key := Vector2i(roundi(at.x * 2), roundi(at.z * 2))
	if not road_nodes.has(key):
		road_nodes[key] = road_nodes.size()
		roads.add_point(road_nodes[key], at)
	return road_nodes[key]

## Disable road islands (e.g. a cul-de-sac with no through street in the extract) so every fare is reachable.
func keep_main_network() -> void:
	var seen := {}
	var main: Array = []
	for id in roads.get_point_ids():
		if seen.has(id):
			continue
		var group: Array = [id]
		seen[id] = true
		var i := 0
		while i < group.size():
			for next in roads.get_point_connections(group[i]):
				if not seen.has(next):
					seen[next] = true
					group.append(next)
			i += 1
		if group.size() > main.size():
			main = group
	var keep := {}
	for id in main:
		keep[id] = true
	for id in roads.get_point_ids():
		if not keep.has(id):
			roads.set_point_disabled(id)

## Put each fare stop on its own routable street, remembering the segment it sits on.
func snap_streets() -> void:
	if roads.get_point_count() == 0:
		return
	var kept: Array = []
	for street: Dictionary in streets:
		var on := roads.get_closest_position_in_segment(street.at)
		if on.distance_to(street.at) > 12:
			continue
		var near := roads.get_closest_point(on)
		var ends: Array = [near]
		for next in roads.get_point_connections(near):
			if not roads.is_point_disabled(next) and Geometry3D.get_closest_point_to_segment(on, roads.get_point_position(near), roads.get_point_position(next)).distance_to(on) < 0.05:
				ends = [near, next]
				break
		street.at = on
		street.ends = ends
		kept.append(street)
	if not kept.is_empty():
		streets = kept

func path_length(path: PackedVector3Array, from := 0) -> float:
	var total := 0.0
	for i in range(from, path.size() - 1):
		total += path[i].distance_to(path[i + 1])
	return total

func plan_route(from: Vector3) -> void:
	route = PackedVector3Array()
	if roads.get_point_count() > 0:
		var start := roads.get_closest_point(from)
		var ends: Array = target_ends if not target_ends.is_empty() else [roads.get_closest_point(target)]
		var best := INF
		for end in ends:
			var path := roads.get_point_path(start, end)
			if not path.is_empty() and path_length(path) + path[-1].distance_to(target) < best:
				best = path_length(path) + path[-1].distance_to(target)
				route = path
	route.append(target)
	route_index = 0
	last_reroute_ms = Time.get_ticks_msec()

func route_length() -> float:
	return path_length(route, route_index)

## Point ~28 m ahead along the street route, so directions follow real roads.
func route_aim(at: Vector3) -> Vector3:
	at.y = 0
	# Track progress by the nearest route segment, not vertex, so long straights don't pull you back.
	var off := 0.0 if route.size() < 2 else INF
	var aim := at
	for i in range(maxi(route_index - 1, 0), mini(route.size() - 1, route_index + 12)):
		var on := Geometry3D.get_closest_point_to_segment(at, route[i], route[i + 1])
		if on.distance_to(at) < off:
			off = on.distance_to(at)
			aim = on
			route_index = i + 1
	if off > 45 and Time.get_ticks_msec() - last_reroute_ms > 1500:
		plan_route(at)
		return route_aim(at)
	# Off the road (after a spin or a shortcut): point back at the street first, not past buildings.
	var left := 28.0 if off < 12 else 4.0
	for i in range(route_index, route.size()):
		var step := aim.distance_to(route[i])
		if step >= left:
			return aim + (route[i] - aim).normalized() * left
		left -= step
		aim = route[i]
	return target

func set_target(street: Dictionary) -> void:
	target = street.at
	target_name = street.text
	target_ends = street.get("ends", [])
	plan_route(world.car.global_position)
	marker.position = target + Vector3.UP * 20
	marker.visible = true

func say(text: String, seconds := 3.5) -> void:
	line = text
	line_time = seconds

func shout(text: String, kind: String) -> void:
	callout = text
	callout_kind = kind
	callout_time = 2.2

func _physics_process(delta: float) -> void:
	if streets.is_empty() or not is_instance_valid(world.car):
		return
	line_time = maxf(0, line_time - delta)
	callout_time = maxf(0, callout_time - delta)
	var car: VehicleBody3D = world.car
	var speed := car.linear_velocity.length()
	var crash := last_speed - speed > 6.0
	last_speed = speed
	var flat_garage := car.global_position - garage
	flat_garage.y = 0
	in_garage = driving() and fare != Fare.Riding and flat_garage.length() < 10 and speed < 3
	if in_garage:
		for index in range(4):
			if Input.is_action_just_pressed("upgrade_%d" % (index + 1)):
				buy(index)
	match fare:
		Fare.Idle:
			if driving():
				idle_time += delta
				if idle_time > 1.5:
					idle_time = 0
					passenger = PASSENGERS[rng.randi() % PASSENGERS.size()]
					set_target(pick_street(car.global_position, 60, 450))
					fare = Fare.Pickup
					shout("FARE UP! GO GO GO!", "go")
					say("%s is waiting on %s" % [passenger.name, target_name])
		Fare.Pickup:
			if arrived(car):
				var drop := pick_street(target, 250, 900)
				var pickup := target
				set_target(drop)
				var ride := maxf(route_length(), pickup.distance_to(target))
				time_left = 25.0 + ride / 8.0
				fare_value = 8 + int(ride * 0.03)
				mood = 1.0
				fare = Fare.Riding
				shout("HOP IN!", "go")
				say("%s: %s" % [passenger.name, passenger.hello], 5.0)
			else:
				direct(car)
		Fare.Riding:
			time_left -= delta
			if crash:
				mood = maxf(0, mood - 0.2)
				shout("WATCH IT, HOTSHOT!", "bad")
			var slide := absf(car.linear_velocity.dot(car.global_basis.x))
			if slide > 3.5 and speed > 8:
				drift_time += delta
			elif drift_time > 0.6:
				var bonus := int(drift_time * 4)
				cash += bonus
				mood = minf(1.2, mood + 0.05)
				shout("CRAZY DRIFT! +$%d" % bonus, "go")
				drift_time = 0
			else:
				drift_time = 0
			if line_time <= 0 and rng.randf() < delta * 0.15:
				say("%s: %s" % [passenger.name, passenger.fast if speed > 14 else passenger.slow])
			if time_left <= 0:
				fare = Fare.Idle
				marker.visible = false
				shout("TOO SLOW! THEY BAILED!", "bad")
				say("%s: %s" % [passenger.name, passenger.slow], 4.0)
			elif arrived(car):
				var tip := int(time_left * 0.6 * mood)
				cash += fare_value + tip
				rides += 1
				fare = Fare.Idle
				marker.visible = false
				shout("$%d! TIP $%d!" % [fare_value, tip], "go")
				say("%s: %s" % [passenger.name, passenger.bye], 4.0)
			else:
				direct(car)

func arrived(car: VehicleBody3D) -> bool:
	var flat := car.global_position - target
	flat.y = 0
	return driving() and flat.length() < 9.0 and car.linear_velocity.length() < 3.0

func direct(car: VehicleBody3D) -> void:
	if callout_kind in ["go", "bad"] and callout_time > 0:
		return
	var to := target - car.global_position
	to.y = 0
	if to.length() < 25:
		if callout_kind != "near":
			shout("RIGHT HERE! STOP!", "near")
		return
	to = route_aim(car.global_position) - car.global_position
	to.y = 0
	var forward := car.global_basis.z
	forward.y = 0
	var angle := forward.normalized().signed_angle_to(to.normalized(), Vector3.UP)
	var kind := "straight"
	if absf(angle) > 2.2:
		kind = "back"
	elif angle > 0.5:
		kind = "left"
	elif angle < -0.5:
		kind = "right"
	if kind != callout_kind or callout_time <= 0:
		var pool: Array = {"straight": STRAIGHT, "left": LEFT, "right": RIGHT, "back": BACK}[kind]
		shout(pool[rng.randi() % pool.size()], kind)
		callout_time = 3.0 if kind != callout_kind else 2.2
		callout_time += 2.0 if kind == "straight" else 0.0

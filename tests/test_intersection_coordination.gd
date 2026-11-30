extends SceneTree
var failures := 0
var checks := 0
var level: Node3D
var controller: Node3D
var car_scene: PackedScene
var junction_scene: PackedScene

func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)
func frames(count: int) -> void:
	for i in count: await physics_frame
func reset(signalized: bool = true, offset: float = 0) -> void:
	if is_instance_valid(level): level.free()
	level = Node3D.new()
	root.add_child(level)
	current_scene = level
	controller = junction_scene.instantiate()
	controller.position.y = 2.3
	controller.signalized = signalized
	controller.initial_phase_offset = offset
	level.add_child(controller)
func vehicle(points: Array[Vector3]):
	var path := Path3D.new()
	path.curve = Curve3D.new()
	for point in points: path.curve.add_point(point + Vector3.UP * 2.3)
	level.add_child(path)
	var car = car_scene.instantiate()
	car.path_node = path
	level.add_child(car)
	return car
func north(): return vehicle([Vector3(-1,0,-20),Vector3(-1,0,20)])
func west(): return vehicle([Vector3(-20,0,1),Vector3(20,0,1)])
func blocker(position: Vector3):
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2,2,2)
	collision.shape = box
	body.add_child(collision)
	body.position = position + Vector3.UP * 2.3
	level.add_child(body)
	return body
func park(car, position: Vector3) -> void:
	car.set_physics_process(false)
	car.global_position = position + Vector3.UP * 2.3
	for i in car.path_points.size():
		if car.path_points[i].z >= position.z:
			car.current_point_index = i
			break

func run() -> void:
	car_scene = load("res://3D/Scenes/NPC/npc_vehicle_1.tscn")
	junction_scene = load("res://3D/Scenes/Environment/UnsignalizedJunction.tscn")
	Engine.time_scale = 3.0
	reset()
	controller.green_time = 1000
	controller._set_phase(controller.Phase.EAST_WEST_GREEN)
	var car = north()
	await frames(120)
	check(car.current_speed < 0.1 and car.global_position.z < -5.8 and car.is_waiting_for_traffic(), "red holds the car before the stop line")
	controller._set_phase(controller.Phase.NORTH_SOUTH_GREEN)
	await frames(30)
	check(car.current_speed > 0.5, "green admits the waiting car")
	await frames(20)
	controller._set_phase(controller.Phase.EAST_WEST_GREEN)
	await frames(140)
	check(not is_instance_valid(car), "committed vehicle clears and despawns despite signal transition")
	check(controller.junction.holder == 0, "endpoint despawn releases reservation")
	reset()
	controller.green_time = 1000
	controller._set_phase(controller.Phase.NORTH_SOUTH_GREEN)
	var obstacle = blocker(Vector3(-1,0,7))
	car = north()
	await frames(140)
	check(car.global_position.z < -5.8 and car.current_speed < 0.1, "blocked downstream exit prevents green-light entry")
	check(controller.junction.waiting[car.get_instance_id()].reason == &"exit_blocked", "blocked exit denial is observable")
	obstacle.free()
	await frames(170)
	check(not is_instance_valid(car), "traffic resumes when downstream blockage clears")
	reset(false)
	var player = blocker(Vector3.ZERO)
	player.add_to_group("Player")
	car = north()
	await frames(130)
	check(car.global_position.z < -5.8, "player occupancy blocks entry without taking a reservation")
	player.free()
	await frames(180)
	check(not is_instance_valid(car) and controller.junction.holder == 0, "removing player blockage leaves no stale reservation")
	reset()
	controller._set_phase(controller.Phase.NORTH_SOUTH_YELLOW)
	car = north()
	park(car, Vector3(-1,0,-12))
	car.current_speed = 6.4
	controller.junction.approach(car, controller.north_stop_zone, &"north")
	controller.junction.speed_limit(car)
	check(not controller.junction.waiting[car.get_instance_id()].yellow_go, "yellow stops an approach with sufficient braking distance")
	car.free()
	car = north()
	park(car, Vector3(-1,0,-6.1))
	car.current_speed = 6.4
	controller.junction.approach(car, controller.north_stop_zone, &"north")
	controller.junction.speed_limit(car)
	check(controller.junction.waiting[car.get_instance_id()].yellow_go, "yellow permits a car too close to brake safely")
	car.free()
	check(controller.junction.holder == 0, "removing a reserved car releases ownership immediately")
	reset(true, 9)
	check(controller.current_phase == controller.Phase.NORTH_SOUTH_YELLOW and absf(controller.phase_timer.time_left-1)<0.05, "phase offset starts at correct state and remaining duration")
	reset(true, 9)
	check(controller.current_phase == controller.Phase.NORTH_SOUTH_YELLOW, "phase offset is deterministic after reload")
	reset(false)
	car = north()
	var minor = west()
	await frames(55)
	check(controller.junction.holder == car.get_instance_id(), "yield road defers to simultaneous priority approach")
	await frames(220)
	check(not is_instance_valid(car) and not is_instance_valid(minor), "unsignalized crossing serializes conflicting vehicles and releases both")
	reset(false)
	controller.west_rule = 3
	minor = west()
	var stopped_frames := 0
	for i in 140:
		await physics_frame
		if is_instance_valid(minor) and minor.current_speed < 0.1: stopped_frames += 1
	check(stopped_frames >= 18, "stop-controlled approach observes the configured stationary dwell")
	await frames(100)
	check(not is_instance_valid(minor), "stop-controlled vehicle eventually crosses")
	reset(false)
	controller.fairness_wait = 2
	car = north()
	minor = west()
	await frames(50)
	car.free()
	await frames(200)
	check(not is_instance_valid(minor), "waiting minor road recovers after a competing vehicle is removed")
	check(controller.junction.waiting.is_empty() and controller.junction.holder == 0, "waiting registry and reservations drain completely")
	reset()
	controller.north_rule = 0
	car = north()
	await frames(100)
	check(car.current_speed < 0.1 and car.global_position.z < -5, "disabled approach does not admit NPC traffic")
	controller.east_stop_zone = null
	controller.west_stop_zone = null
	controller.north_rule = 1
	controller._start_cycle()
	check(controller.current_phase == controller.Phase.NORTH_SOUTH_GREEN and controller.phase_timer.is_stopped(), "missing road axis has no phantom conflicting phase")
	reset()
	controller.east_rule = 0
	controller.east_stop_zone = null
	controller._start_cycle()
	car = north()
	minor = west()
	await frames(360)
	check(not is_instance_valid(car) and not is_instance_valid(minor), "T-junction cycles existing approaches without an east signal or zone")
	reset(false)
	car = north()
	park(car, Vector3(-1,0,-8))
	controller.junction.approach(car, controller.north_stop_zone, &"north")
	controller.junction.speed_limit(car)
	await frames(120)
	check(controller.junction.holder == 0, "unused entry lease expires without deleting the stationary vehicle")
	reset(false)
	controller.fairness_wait = 2
	car = north()
	await frames(15)
	minor = west()
	for i in 420:
		await physics_frame
		if i % 20 == 0:
			var clear := true
			for body in get_nodes_in_group("npc_vehicles"):
				if body.global_position.distance_to(Vector3(-1,2.3,-20)) < 4:
					clear = false
			if clear: north()
	check(not is_instance_valid(minor), "aging admits a minor-road vehicle under sustained priority demand")
	check(root.get_node("TrafficPopulation").vehicles.size() <= 40, "extended intersection simulation preserves the population cap")
	reset()
	controller._set_phase(controller.Phase.EAST_WEST_GREEN)
	player = load("res://3D/Scenes/Player/Player.tscn").instantiate()
	level.add_child(player)
	player.set_physics_process(false)
	player.global_position = Vector3(-1,2.3,-6)
	var hud = load("res://3D/Scenes/HUD/HUD.tscn").instantiate()
	level.add_child(hud)
	var before: float = hud.time_left
	controller._track_player_crossing(player, controller.north_stop_zone, &"north_south", &"north")
	player.global_position.z = -4
	var entry = controller._player_crossings[controller._crossing_key(player, controller.north_stop_zone)]
	controller._check_player_crossing(entry)
	check(absf(before - hud.time_left - 5.0) < 0.001, "player red-light crossing still emits the existing five-second HUD penalty")
	level.free()
	print("JUNCTION CHECKS: %d; FAILURES: %d" % [checks, failures])
	quit(1 if failures else 0)

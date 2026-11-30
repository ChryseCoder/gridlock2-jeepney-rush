extends SceneTree

var failures := 0
var checks := 0
var fixture: Node3D
var scene := preload("res://3D/Scenes/NPC/npc_vehicle_1.tscn")

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + description)
	else:
		print("PASS: ", description)

func _initialize() -> void:
	call_deferred("run")

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func reset() -> void:
	if is_instance_valid(fixture):
		fixture.free()
	fixture = Node3D.new()
	root.add_child(fixture)
	current_scene = fixture

func route(points: Array[Vector3]) -> Path3D:
	var path := Path3D.new()
	path.curve = Curve3D.new()
	for p in points:
		path.curve.add_point(p)
	fixture.add_child(path)
	return path

func car(path: Path3D, model_scale: float = 3.2) -> CharacterBody3D:
	var vehicle = scene.instantiate()
	vehicle.scale = Vector3.ONE * model_scale
	vehicle.path_node = path
	fixture.add_child(vehicle)
	return vehicle

func place_on_route(vehicle: CharacterBody3D, distance: float) -> void:
	var target: Vector3 = vehicle.path_node.to_global(vehicle.path_node.curve.sample_baked(distance))
	var best := 0
	for i in vehicle.path_points.size():
		if vehicle.path_points[i].distance_squared_to(target) < vehicle.path_points[best].distance_squared_to(target):
			best = i
	vehicle.global_position = vehicle.path_points[best]
	vehicle.current_point_index = best + 1

func run() -> void:
	Engine.time_scale = 3.0
	reset()
	var a = car(route([Vector3.ZERO, Vector3(0, 0, -200)]))
	var b = car(route([Vector3(20, 0, 0), Vector3(20, 0, -200)]), 1.0)
	await frames(100)
	check(absf(a.current_speed - 6.4) < 0.02, "configured sedan cruises at 6.4 world units/s")
	check(absf(a.global_position.z - b.global_position.z) < 0.02, "root scale does not change distance travelled")
	check(absf(a.current_speed - b.current_speed) < 0.02, "root scale does not change measured speed")

	reset()
	var curved = car(route([Vector3.ZERO, Vector3(0, 0, -8), Vector3(8, 0, -8), Vector3(8, 0, -16)]))
	curved.max_speed = 18.0
	curved.acceleration = 60.0
	var finish: Array[Vector3] = []
	curved.tree_exiting.connect(func(): finish.append(curved.global_position))
	var deviation := 0.0
	for i in 240:
		await physics_frame
		if not is_instance_valid(curved):
			break
		var p: Vector3 = curved.global_position
		var error := minf(Vector2(p.x, p.z).distance_to(Vector2(0, clampf(p.z, -8, 0))), minf(Vector2(p.x, p.z).distance_to(Vector2(clampf(p.x, 0, 8), -8)), Vector2(p.x, p.z).distance_to(Vector2(8, clampf(p.z, -16, -8)))))
		deviation = maxf(deviation, error)
	check(not is_instance_valid(curved), "single vehicle completes a turning route and despawns")
	check(deviation < 0.01, "dense waypoints retain corners without cutting or circling")
	check(not finish.is_empty() and finish[0].distance_to(Vector3(8, 0, -16)) < 0.01, "despawn occurs at the authored endpoint")

	reset()
	var shared_path := route([Vector3(0, 0, 10), Vector3(0, 0, -200)])
	var lead = car(shared_path)
	place_on_route(lead, 22.0)
	lead.max_speed = 3.0
	var follower = car(shared_path)
	place_on_route(follower, 10.0)
	follower.following_distance = 2.2
	var rear = car(shared_path)
	var minimum_gap := INF
	for i in 240:
		await physics_frame
		minimum_gap = minf(minimum_gap, follower.global_position.distance_to(lead.global_position))
	check(minimum_gap > 2.5, "moving follower maintains a safe bumper gap")
	check(absf(follower.current_speed - lead.current_speed) < 0.5, "follower slows to a moving leader's speed")
	# Use the real intersection controller's NPC command path.
	var controller = load("res://3D/Scenes/Environment/intersection_controller.tscn").instantiate()
	var stop_zone := Area3D.new()
	var zone_collision := CollisionShape3D.new()
	var zone_box := BoxShape3D.new()
	zone_box.size = Vector3(3, 3, 5)
	zone_collision.shape = zone_box
	stop_zone.add_child(zone_collision)
	stop_zone.position = lead.global_position + Vector3(0, 0, -1)
	controller.add_child(stop_zone)
	controller.north_stop_zone = stop_zone
	controller.green_time = 1000.0
	fixture.add_child(controller)
	controller._set_phase(controller.Phase.EAST_WEST_GREEN)
	await frames(180)
	check(lead.current_speed < 0.05 and follower.current_speed < 0.1 and rear.current_speed < 0.1, "red light produces a stopped three-car queue")
	check(follower.global_position.distance_to(lead.global_position) > 3.8, "Inspector following distance controls the stopped gap")
	check(follower.is_waiting_for_traffic() and rear.is_waiting_for_traffic(), "followers expose queue-stop state")
	check(rear.global_position.distance_to(follower.global_position) > 2.5, "rear queue member preserves spacing")
	controller._set_phase(controller.Phase.NORTH_SOUTH_GREEN)
	await frames(160)
	check(lead.current_speed > 2.5 and follower.current_speed > 2.0 and rear.current_speed > 2.0, "green light releases the entire queue without a latched stop")

	reset()
	var player = load("res://3D/Scenes/Player/Player.tscn").instantiate()
	player.position = Vector3(0, 0, -12)
	fixture.add_child(player)
	player.set_physics_process(false)
	var npc = car(route([Vector3.ZERO, Vector3(0, 0, -200)]))
	await frames(200)
	check(npc.current_speed < 0.1 and npc.global_position.z > -10, "NPC brakes behind an obstructing player jeepney")
	check(absf(npc.global_position.x) < 0.01, "obstruction never triggers sideways swerving")
	player.global_position.x = 20
	await frames(80)
	check(npc.current_speed > 6.0, "NPC resumes when the player clears the lane")

	# Disable sensing to isolate physical collision speed reconciliation.
	reset()
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5, 2, 0.3)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0, 0, -8)
	fixture.add_child(wall)
	var blocked = car(route([Vector3.ZERO, Vector3(0, 0, -100)]))
	blocked.shape_cast.collision_mask = 0
	await frames(160)
	check(blocked.current_speed < 0.1, "physical obstruction reduces reported speed instead of retaining throttle speed")
	wall.free()
	await frames(80)
	check(blocked.current_speed > 6.0, "vehicle recovers after physical blockage is removed")
	fixture.free()
	print("VEHICLE MOVEMENT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

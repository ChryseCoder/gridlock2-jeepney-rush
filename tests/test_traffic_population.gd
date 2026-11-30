extends SceneTree

var failures := 0
var checks := 0
var level: Node3D
var camera: Camera3D
var manager: Node
var car_scene := preload("res://3D/Scenes/NPC/npc_vehicle_1.tscn")

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)

func _initialize() -> void:
	call_deferred("run")

func reset() -> void:
	if is_instance_valid(level):
		level.free()
	level = Node3D.new()
	root.add_child(level)
	current_scene = level
	manager.max_vehicles = 40
	manager.spawning_enabled = true
	manager.spawn_interval_multiplier = 1.0
	camera = Camera3D.new()
	level.add_child(camera)
	camera.position = Vector3(0, 1000, 0)
	camera.look_at(Vector3(0, 2000, 0), Vector3.FORWARD)

func path(x: float = 0.0, length: float = 200.0) -> Path3D:
	var p := Path3D.new()
	p.curve = Curve3D.new()
	p.curve.add_point(Vector3.ZERO)
	p.curve.add_point(Vector3(0, 0, -length))
	p.position.x = x
	level.add_child(p)
	return p

func spawn(p: Path3D, token: int = 0) -> CharacterBody3D:
	var car = car_scene.instantiate()
	car.path_node = p
	car.spawn_reservation = token
	level.add_child(car)
	return car

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func run() -> void:
	Engine.time_scale = 4.0
	manager = root.get_node("TrafficPopulation")
	reset()
	await frames(2)
	var p := path()
	var q := path(10)
	var r := path(20)
	manager.max_vehicles = 2
	var a: Dictionary = manager.request_spawn(p, camera, car_scene)
	var b: Dictionary = manager.request_spawn(q, camera, car_scene)
	check(not a.is_empty() and not b.is_empty(), "separate entrances reserve available slots")
	check(manager.request_spawn(r, camera, car_scene).is_empty(), "pending same-frame requests count toward the cap")
	var first := spawn(p, a.get("token", 0))
	var second := spawn(q, b.get("token", 0))
	check(manager.vehicles.size() == 2, "reserved vehicles register exactly once")
	check(manager.register_vehicle(first), "registration is idempotent")
	first.free()
	check(manager.vehicles.size() == 1, "explicit removal immediately releases capacity")
	var resumed: Dictionary = manager.request_spawn(r, camera, car_scene)
	check(not resumed.is_empty(), "requests resume when a slot becomes available")
	manager.cancel_spawn(resumed.get("token", 0))
	check(not manager.request_spawn(r, camera, car_scene).is_empty(), "cancelled requests return their slot and entrance")
	reset()
	check(manager.vehicles.is_empty() and manager.snapshot().routes == 0, "level teardown clears vehicles and cached routes")
	await frames(2)
	p = path()
	a = manager.request_spawn(p, camera, car_scene)
	check(not a.is_empty(), "valid off-camera entrance is accepted")
	check(manager.request_spawn(p, camera, car_scene).is_empty(), "shared entrance rejects a same-frame duplicate reservation")
	first = spawn(p, a.get("token", 0))
	var duplicate := Node3D.new()
	check(not manager.register_vehicle(duplicate, a.get("token", 0)), "a consumed reservation cannot be reused")
	duplicate.free()
	check(manager.request_spawn(p, camera, car_scene).is_empty(), "committed entrance remains reserved before physics synchronization")
	first.global_position.z = -20
	await frames(2)
	check(not manager.request_spawn(p, camera, car_scene).is_empty(), "entrance reservation releases once the car clears it")
	reset()
	await frames(3) # pending requests expire even if their caller disappears
	await frames(2)
	p = path()
	# A long vehicle's tail intersects the entrance even with its center far away.
	var blocker := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 1, 8)
	shape.shape = box
	blocker.add_child(shape)
	blocker.position.z = -4
	level.add_child(blocker)
	await frames(2)
	check(manager.request_spawn(p, camera, car_scene).is_empty(), "localized shape query checks full dimensions, not vehicle centers")
	blocker.free()
	await frames(2)
	a = manager.request_spawn(p, camera, car_scene)
	check(not a.is_empty(), "entrance becomes available after physical blockage clears")
	manager.cancel_spawn(a.get("token", 0))
	manager.spawning_enabled = false
	check(manager.request_spawn(p, camera, car_scene).is_empty(), "central switch disables new spawns")
	manager.spawning_enabled = true
	camera.position = Vector3(0, 5, 5)
	camera.look_at(Vector3.ZERO)
	await frames(2)
	check(manager.request_spawn(p, camera, car_scene).is_empty(), "camera-visible entrance still rejects spawning")
	check(manager.request_spawn(null, camera, car_scene).is_empty(), "missing route fails safely")
	var before: int = manager.stats.cache_builds
	var cached: PackedVector3Array = manager.route_points(p)
	manager.route_points(p)
	check(manager.stats.cache_builds == before, "unchanged route reuses its existing world-space cache")
	q = path(10)
	q.curve = p.curve
	var other: PackedVector3Array = manager.route_points(q)
	check(other[0].x - cached[0].x == 10, "shared Curve3D nodes retain distinct world transforms")
	q.position.x = 30
	other = manager.route_points(q)
	check(other[0].x == 30, "transform edits rebuild world-space samples")
	p.curve.set_point_position(1, Vector3(0, 0, -100))
	cached = manager.route_points(p)
	check(cached[-1].z == -100, "curve edits invalidate cached samples")
	first = spawn(p)
	second = spawn(p)
	second.set_physics_process(false)
	second.global_position.x = 20
	await frames(10)
	check(first.current_point_index != second.current_point_index, "vehicles sharing samples maintain independent route progress")
	reset()
	await frames(3)
	check(manager.vehicles.is_empty() and manager.snapshot().routes == 0, "repeated level replacement leaves no population or route cache")
	await frames(2)
	p = path()
	a = manager.request_spawn(p, camera, car_scene)
	await frames(4)
	b = manager.request_spawn(p, camera, car_scene)
	check(not b.is_empty(), "abandoned uncommitted request expires without leaking a slot")
	manager.cancel_spawn(b.get("token", 0))
	a = manager.request_spawn(p, camera, car_scene)
	p.curve.set_point_position(1, Vector3(0, 0, -80))
	var stale := Node3D.new()
	check(not manager.register_vehicle(stale, a.get("token", 0)), "route edits cancel admission checked against stale geometry")
	stale.free()
	reset()
	await frames(2)
	manager.max_vehicles = 3
	manager.spawn_interval_multiplier = 2.0
	for i in 8:
		var spawner = load("res://3D/Scenes/NPC/TrafficSpawner.tscn").instantiate()
		spawner.traffic_path = path(i * 8, 20)
		spawner.camera = camera
		spawner.spawn_interval = 0.2
		level.add_child(spawner)
		check(spawner.spawn_timer.time_left >= 0.32 and spawner.spawn_timer.time_left <= 0.49, "density multiplier preserves each timer's interval with bounded jitter")
	var bounded := true
	for i in 1000:
		await physics_frame
		bounded = bounded and manager.vehicles.size() <= 3
	check(bounded, "population stays bounded through a 66-second accelerated session")
	check(manager.stats.despawned > 10, "endpoint despawns replenish slots over repeated spawn cycles")
	check(manager.snapshot().rejected.has(&"capacity"), "debug snapshot includes rejection reasons")
	level.free()
	check(manager.vehicles.is_empty() and manager.snapshot().routes == 0, "final shutdown releases registrations and caches")
	print("POPULATION CHECKS: %d; FAILURES: %d" % [checks, failures])
	quit(1 if failures else 0)

extends SceneTree
var checks := 0
var failures := 0
var level: Node3D
var car: CharacterBody3D
var manager: Node
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)
func frames(n: int) -> void:
	for i in n: await physics_frame
func reset() -> void:
	if is_instance_valid(level): level.free()
	level = Node3D.new()
	root.add_child(level)
	current_scene = level
	var path := Path3D.new()
	path.curve = Curve3D.new()
	path.curve.add_point(Vector3(0,2.3,0))
	path.curve.add_point(Vector3(0,2.3,-200))
	level.add_child(path)
	car = load("res://3D/Scenes/NPC/npc_vehicle_1.tscn").instantiate()
	car.path_node = path
	level.add_child(car)
	car.stuck_after = 1.0
	car.recovery_cooldown = 1.0
	car.max_recovery_attempts = 2
	car.unrecoverable_after = 3.0
func run() -> void:
	manager = root.get_node("TrafficPopulation")
	Engine.time_scale = 4
	reset()
	car.set_traffic_light_stop(true)
	await frames(120)
	check(car.recovery.attempts == 0 and car.recovery.state == &"signal_wait", "long red signal never triggers recovery")
	car.set_traffic_light_stop(false)
	car.current_point_index = 999999
	var original: Vector3 = car.global_position
	await frames(100)
	check(car.current_point_index < car.path_points.size() and car.global_position.z < original.z-1, "invalid route cursor is repaired and driving resumes")
	check(manager.level_diagnostics.target_repairs == 1, "target repair is diagnosed separately from despawning")
	car.path_points = PackedVector3Array()
	await frames(80)
	check(car.path_points.size() > 1 and car.current_speed > 0, "lost runtime samples recover from the original cached authored route")
	reset()
	car.set_physics_process(false)
	car.allow_recovery_despawn = true
	car.obstruction_reason = &"vehicle"
	car.traffic_queue_stop = true
	for i in 600: car.recovery.update(0.5, 0.0)
	check(car.recovery.attempts == 0 and not car.is_queued_for_deletion(), "five-minute legitimate vehicle queue is never recovered or deleted")
	car.intersection_waiting = true
	car.obstruction_reason = &"clear"
	for i in 200: car.recovery.update(0.5, 0.0)
	check(car.recovery.attempts == 0 and car.recovery.state == &"junction_wait", "junction access waiting is not a stuck-vehicle failure")
	reset()
	car.set_physics_process(false)
	car.recovery.update(0.5, car.max_speed)
	car.global_position.z += 1.0
	car.recovery.update(0.5, car.max_speed)
	check(car.recovery.state == &"route_divergence", "world movement away from the target is not mistaken for route progress")
	car.global_position.z = -200.1
	check(not car.recovery.repair_target(), "target repair cannot reverse along the authored route")
	reset()
	car.set_physics_process(false)
	car.obstruction_reason = &"static"
	for i in 100: car.recovery.update(0.5, 0.0)
	check(car.recovery.attempts == 2, "permanent obstruction has bounded recovery attempts")
	check(is_instance_valid(car) and not car.is_queued_for_deletion(), "forced removal is disabled by default")
	car.obstruction_reason = &"player"
	car.allow_recovery_despawn = true
	for i in 100: car.recovery.update(0.5, 0.0)
	check(not car.is_queued_for_deletion() and car.recovery.state == &"vehicle_queue", "intentional player obstruction remains protected indefinitely")
	check(not car.recovery.safe_to_remove(), "player obstruction cannot be classified as safe for removal")
	car.obstruction_reason = &"static"
	check(not car.recovery.safe_to_remove(), "missing camera denies forced removal")
	var camera := Camera3D.new()
	level.add_child(camera)
	camera.position = Vector3(0,10,10)
	camera.look_at(car.global_position)
	await frames(2)
	check(not car.recovery.safe_to_remove(), "visible unrecoverable car cannot disappear")
	camera.position = Vector3(0,1000,0)
	camera.look_at(Vector3(0,2000,0), Vector3.FORWARD)
	await frames(2)
	var player := Node3D.new()
	player.add_to_group("Player")
	level.add_child(player)
	player.position = car.global_position
	check(not car.recovery.safe_to_remove(), "offscreen car within player interaction range is protected")
	player.position.x += 100
	check(car.recovery.safe_to_remove(), "offscreen remote unrecoverable car may be removed")
	car.recovery.inactivity = 200
	car.recovery.update(0.5, 0.0)
	await frames(2)
	check(manager.vehicles.is_empty() and manager.level_diagnostics.recovery == 1, "forced removal returns population slot and records recovery despawn")
	check(manager.level_diagnostics.natural == 0, "recovery deletion is not counted as route completion")
	level.free()
	check(manager.diagnostic_snapshot().level.recovery == 0, "level teardown resets level recovery diagnostics")
	reset()
	var controller = load("res://3D/Scenes/Environment/UnsignalizedJunction.tscn").instantiate()
	level.add_child(controller)
	controller.junction.holder = 999999
	controller.junction.repair_stale_state()
	check(controller.junction.holder == 0, "abandoned nonphysical reservation is repaired")
	var id := car.get_instance_id()
	car.global_position = Vector3(0,2.3,0)
	controller.junction.waiting[id] = {"vehicle": weakref(car), "committed": true}
	controller.junction.holder = id
	controller.junction.repair_stale_state()
	check(controller.junction.holder == id, "physically occupied committed reservation is never forcibly released")
	controller.junction._release(id)
	var item := {"vehicle": weakref(car), "committed": false, "plan": {}}
	controller.junction.waiting[id] = item
	controller.junction.repair_stale_state()
	check(not item.plan.is_empty(), "missing junction plan is rebuilt from the existing authored route")
	car.path_points = PackedVector3Array()
	item.plan = {}
	item.plan_retries = 0
	item.next_plan_retry = 0.0
	for i in 5:
		controller.junction._clock += controller.reservation_timeout
		controller.junction.repair_stale_state()
	check(item.plan_retries == 3 and controller.junction.holder == 0, "invalid junction plans have bounded retries and never bypass admission")
	item.committed = true
	item.line = car.global_position
	item.direction = Vector3.FORWARD
	item.stopped = 0.0
	controller.junction.holder = id
	controller.junction._physics_process(0.1)
	check(controller.junction.holder == id, "committed car with a lost exit plan fails closed without a dictionary error")
	car.global_position.z = -100
	controller.junction._clock += controller.reservation_timeout
	controller.junction.repair_stale_state()
	check(controller.junction.holder == id, "moving outside the junction is left to normal departure handling")
	controller.junction._clock += controller.reservation_timeout
	controller.junction.repair_stale_state()
	check(controller.junction.holder == 0, "nonprogressing abandoned grant outside physical occupancy is released after its grace period")
	controller.junction._release(id)
	level.free()
	print("RECOVERY CHECKS: %d; FAILURES: %d" % [checks,failures])
	quit(1 if failures else 0)

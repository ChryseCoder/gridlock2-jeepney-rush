extends SceneTree
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("PASS: ",message)
	else:
		failures += 1
		push_error(message)
func frames(n: int) -> void:
	for i in n: await physics_frame
func run() -> void:
	create_timer(90).timeout.connect(func(): push_error("Rival test timed out"); quit(1))
	Engine.time_scale = 3
	var level = load("res://3D/Scenes/Campaign/Chapter2.tscn").instantiate()
	level.spawning_enabled = false
	root.add_child(level)
	current_scene = level
	await frames(3)
	var rival = level.get_node("StoryEvents/RivalPlaceholder/RivalJeepney")
	var waiting = level.get_node("StoryEvents/DummyPassengersPlaceholder")
	var player = level.get_node("Player")
	player.set_physics_process(false)
	player.global_position = Vector3(-20,2.3,-235)
	var mission = level.get_node("MissionManager")
	var session = root.get_node("GameSession")
	check(mission.remaining_mission_passengers == 3, "only the three authored player fares count as mission objectives")
	check(waiting.get_child_count() == 4, "all four authored rival passengers are present")
	var markers_ok := true
	for passenger in waiting.get_children():
		passenger._on_area_3d_body_entered(player)
		passenger.walk_to_jeepney(player)
		markers_ok = markers_ok and not passenger.get_node("MarkerVisual").visible and passenger.shows_minimap_marker() and passenger.is_in_group("MinimapPassengers")
		check(not passenger.can_board and passenger.nearby_jeepney == null and not passenger.walking and not passenger.is_in_group("MissionPassengers"), "rival passenger rejects player boarding and mission participation")
	check(markers_ok, "green cylinders are hidden while minimap eligibility is retained")
	var minimap = level.get_node("HUD/Minimap")
	minimap._update_map_markers()
	var minimap_ok := true
	for passenger in waiting.get_children(): minimap_ok = minimap_ok and minimap._passenger_markers.has(passenger.get_instance_id())
	check(minimap_ok, "rival passenger markers actually appear in the minimap")
	check(rival.is_in_group("npc_vehicles") and not rival.is_in_group("Player") and not root.get_node("TrafficPopulation").vehicles.has(rival.get_instance_id()), "rival uses existing junction recognition but is not a player or spawned traffic entry")
	var initial: Vector3 = rival.global_position
	await frames(15)
	check(rival.global_position.distance_to(initial) > .2, "rival drives along the authored path")
	paused = true
	var pause_position: Vector3 = rival.global_position
	await process_frame
	await process_frame
	check(rival.global_position == pause_position, "pause suspends the encounter")
	paused = false
	var waited_for_access := false
	for i in 1000:
		if rival.intersection_waiting and rival.current_speed < .1: waited_for_access = true
		if rival.is_parked: break
		await frames(1)
	var endpoint: Vector3 = rival.path_node.to_global(rival.path_node.curve.get_point_position(rival.path_node.curve.point_count-1))
	check(rival.is_parked and rival.global_position.distance_to(endpoint) < .01, "rival reaches the exact authored endpoint and parks")
	check(waited_for_access and level.get_node("TrafficLights/IntersectionController13").junction.grants > 0, "rival waits at the red stop line and obtains existing junction access")
	check(rival._intersections.is_empty(), "rival releases junction state after clearing the crossing")
	for i in 400:
		if rival.passenger_count == 4: break
		await frames(1)
	check(rival.passenger_count == 4 and waiting.get_child_count() == 0, "all assigned passengers walk to the rival door and board")
	check(player.passenger_count == 0 and session.cash == 10000 and session.earnings == 0 and session.violation_points == 0 and mission.remaining_mission_passengers == 3, "rival boarding leaves player manifest, ledger and mission quota untouched")
	check(get_nodes_in_group("MinimapPassengers").size() == 3, "boarded rival markers disappear while normal passenger markers remain")
	var parked_position: Vector3 = rival.global_position
	await frames(120)
	check(rival.global_position == parked_position and rival.velocity == Vector3.ZERO, "rival stays parked without despawning or restarting its route")
	check(not rival.accept_passenger(level.get_node("Passengers/Passenger")), "ordinary mission passengers cannot board the rival")
	# Check future NPC footprints on ALL authored routes against the parked body.
	var footprint: Dictionary = root.get_node("TrafficPopulation")._footprint(load("res://3D/Scenes/NPC/npc_vehicle_1.tscn"))
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := BoxShape3D.new()
	shape.size = footprint.size + Vector3(.2, 0, .2)
	query.shape = shape
	var original_layer: int = rival.collision_layer
	rival.collision_layer = 1 << 19
	query.collision_mask = 1 << 19
	await frames(2)
	var obstructed := []
	for path in level.find_children("*","Path3D",true,false):
		if path == rival.path_node or path.curve == null: continue
		var points: PackedVector3Array = path.curve.get_baked_points()
		for i in range(points.size()-1):
			var a: Vector3 = path.to_global(points[i])
			var b: Vector3 = path.to_global(points[i+1])
			if Geometry3D.get_closest_point_to_segment(rival.global_position,a,b).distance_to(rival.global_position) > 4: continue
			var direction: Vector3 = (b-a).normalized()
			if direction.length_squared() < .1: continue
			var basis := Basis.looking_at(direction)
			query.transform = Transform3D(basis,a + basis*footprint.offset)
			query.motion = b-a
			for hit in rival.get_world_3d().direct_space_state.intersect_shape(query,32):
				if hit.collider == rival and not obstructed.has(str(path.get_path())): obstructed.append(str(path.get_path()))
			if rival.get_world_3d().direct_space_state.cast_motion(query)[0] < .9999 and not obstructed.has(str(path.get_path())): obstructed.append(str(path.get_path()))
	rival.collision_layer = original_layer
	check(obstructed.is_empty(), "parked rival does not overlap authored NPC vehicle route footprints: " + str(obstructed))
	var old_id: int = rival.get_instance_id()
	reload_current_scene()
	await scene_changed
	await frames(3)
	level = current_scene
	rival = level.get_node("StoryEvents/RivalPlaceholder/RivalJeepney")
	check(rival.get_instance_id() != old_id and not rival.is_parked and rival.passenger_count == 0 and level.get_node("StoryEvents/DummyPassengersPlaceholder").get_child_count() == 4, "restart resets the rival arrival and all assigned passengers")
	var stale := false
	for controller in get_nodes_in_group("intersection_controllers"):
		stale = stale or controller.junction.waiting.has(old_id) or controller.junction.holder == old_id
	check(not stale and level.get_node("MissionManager").remaining_mission_passengers == 3, "restart retains no rival junction state or extra mission objectives")
	level.free()
	current_scene = null
	await frames(3)
	check(get_nodes_in_group("MinimapPassengers").is_empty() and root.get_node("TrafficPopulation").vehicles.is_empty(), "scene teardown removes all encounter and marker state")
	# Isolated physical-blocker case: the player/world can stop the scripted arrival.
	var fixture := Node3D.new()
	root.add_child(fixture)
	current_scene = fixture
	var route := Path3D.new()
	route.curve = Curve3D.new()
	route.curve.add_point(Vector3(0,2.3,0))
	route.curve.add_point(Vector3(0,2.3,-10))
	fixture.add_child(route)
	var vehicle := CharacterBody3D.new()
	vehicle.set_script(load("res://3D/Scripts/Campaign/rival_jeepney.gd"))
	vehicle.path_node = route
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var body_shape := BoxShape3D.new()
	body_shape.size = Vector3(.85,.45,2.95)
	collision.shape = body_shape
	collision.position.y = .144
	vehicle.add_child(collision)
	var door := Marker3D.new()
	door.name = "BoardingPoint"
	vehicle.add_child(door)
	var wall := StaticBody3D.new()
	var wall_collision := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(4,.5,1)
	wall_collision.shape = wall_box
	wall.add_child(wall_collision)
	wall.position = Vector3(0,2.3,-4)
	fixture.add_child(wall)
	fixture.add_child(vehicle)
	await frames(100)
	check(not vehicle.is_parked and vehicle.current_speed < .01 and vehicle.global_position.z > -3, "physical obstruction stops the rival without advancing through it")
	wall.free()
	await frames(180)
	check(vehicle.is_parked and vehicle.global_position.distance_to(Vector3(0,2.3,-10)) < .01, "rival resumes and parks when a temporary blocker clears")
	fixture.free()
	current_scene = null
	await frames(2)
	print("RIVAL CHECKS: %d; FAILURES: %d" % [checks,failures])
	quit(1 if failures else 0)

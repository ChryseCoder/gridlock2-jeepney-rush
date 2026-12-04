extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func press_key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = InputEventKey.new()
	event.physical_keycode = code
	Input.parse_input_event(event)
	await process_frame

func run() -> void:
	var level = load("res://3D/Scenes/World/GameMap.tscn").instantiate()
	level.spawning_enabled = false
	root.add_child(level)
	current_scene = level
	var player = level.get_node("Player")
	player.set_physics_process(false)
	level.get_node("HUD/Hud").running = false
	var camera = level.get_node("Camera3D")
	var map = level.get_node("HUD/Minimap")
	camera.set_physics_process(false)
	map.set_process(false)
	await process_frame
	check(not camera.follow_player_heading and not map.follow_player_heading, "views default to their original fixed orientation")
	await press_key(KEY_N)
	check(camera.follow_player_heading and not map.follow_player_heading, "N toggles only the camera")
	await press_key(KEY_M)
	check(camera.follow_player_heading and map.follow_player_heading, "M independently toggles the minimap")
	paused = true
	await press_key(KEY_N)
	await press_key(KEY_M)
	check(camera.follow_player_heading and map.follow_player_heading, "paused input does not toggle views")
	paused = false
	player.global_rotation = Vector3(0, PI/2, 0)
	camera._physics_process(1.0/60)
	map._process(1.0/60)
	check(camera._heading>0 and camera._heading<PI/2 and map.map_content.rotation>0 and map.map_content.rotation<PI/2, "heading changes ease toward the target without snapping")
	camera._heading = deg_to_rad(179)
	map.map_content.rotation = deg_to_rad(179)
	player.global_rotation.y = deg_to_rad(-179)
	camera._physics_process(1.0/60)
	map._process(1.0/60)
	check(angle_difference(deg_to_rad(179), camera._heading)>0 and angle_difference(deg_to_rad(179), map.map_content.rotation)>0, "both views take the short turn across the angle seam")
	var stations: Array = get_nodes_in_group("RefuelingAreas")
	for angle in [0.0, PI/4, PI/2, PI, -PI/2]:
		player.global_rotation = Vector3(0, angle, 0)
		for step in 120:
			camera._physics_process(1.0/60)
			map._process(1.0/60)
		var forward := Vector3(-sin(angle), 0, -cos(angle))
		check(camera.global_basis.y.normalized().dot(forward) > .999, "camera screen-up follows player heading")
		for world_point in [Vector3.ZERO, Vector3(-440,2.3,-440), Vector3(440,2.3,440), Vector3(-440,2.3,440)]:
			player.global_position = world_point
			map._process(0.0)
			check(is_zero_approx(map.player_marker.rotation), "rotating player arrow remains upright")
			var north: Label = map.get_node("MapClip/NorthIndicator")
			var north_vector: Vector2 = north.position+north.size/2-map.map_clip.size/2
			check(north_vector.normalized().dot(Vector2.UP.rotated(map.map_content.rotation))>.999 and is_zero_approx(north.rotation), "north indicator tracks geographic north and keeps its letter upright")
			if world_point == Vector3.ZERO:
				var origin: Vector2 = map._position_in_control(map._world_to_map_position(world_point), map.map_clip)
				var ahead: Vector2 = map._position_in_control(map._world_to_map_position(world_point + forward*10), map.map_clip)
				check((ahead-origin).normalized().dot(Vector2.UP)>.999, "landmarks ahead rotate toward map screen-up")
			var inverse: Transform2D = map.map_texture.get_global_transform().affine_inverse() * map.map_clip.get_global_transform()
			for corner in [Vector2.ZERO, Vector2(220,0), Vector2(0,220), Vector2(220,220)]:
				var sample: Vector2 = inverse * corner
				check(sample.x >= -.01 and sample.y >= -.01 and sample.x <= map.map_texture.size.x+.01 and sample.y <= map.map_texture.size.y+.01, "rotating viewport stays inside map texture at borders")
			var icon_transform: Transform2D = map.map_clip.get_global_transform().affine_inverse() * map.player_marker.get_global_transform()
			for corner in [Vector2.ZERO, map.player_marker.size, Vector2(map.player_marker.size.x,0), Vector2(0,map.player_marker.size.y)]:
				var p: Vector2 = icon_transform * corner
				check(p.x>=7.99 and p.y>=7.99 and p.x<=212.01 and p.y<=212.01, "player arrow stays within padded clip")
			check(map._refuel_markers.size()==stations.size(), "every refueling area receives an orange marker")
			for station in stations:
				var marker = map._refuel_markers[station.get_instance_id()]
				check(marker.marker_color==map.refuel_marker_color and marker.visible and marker.is_destination, "refuel markers use destination behavior and orange color")
				check(marker.position.x>=10 and marker.position.x<=210 and marker.position.y>=10 and marker.position.y<=210, "station indicators stay inside minimap")
	# Check exact on-map positioning and dynamic removal too.
	player.global_position = stations[0].global_position
	map._process(0.0)
	var station_marker = map._refuel_markers[stations[0].get_instance_id()]
	var expected: Vector2 = map._position_in_control(map._world_to_map_position(stations[0].global_position), map._marker_layer)
	check(station_marker.edge_direction.is_zero_approx() and station_marker.position.distance_to(expected)<.01, "nearby station marker matches its true map position")
	stations[0].monitoring = false
	map._process(0.0)
	check(map._refuel_markers.size()==stations.size()-1, "inactive station markers are removed")
	await press_key(KEY_N)
	check(not camera.follow_player_heading and map.follow_player_heading, "N can restore fixed camera while minimap keeps rotating")
	await press_key(KEY_M)
	var previous_heading: float = map.map_content.rotation
	camera._physics_process(1.0/60)
	map._process(1.0/60)
	check(absf(map.map_content.rotation)>0 and absf(map.map_content.rotation)<absf(previous_heading), "returning to north-up eases rather than snaps")
	for step in 120:
		camera._physics_process(1.0/60)
		map._process(1.0/60)
	check(not camera.follow_player_heading and not map.follow_player_heading and camera.global_basis.is_equal_approx(camera._fixed_basis) and is_zero_approx(map.map_content.rotation), "second keypress restores both authored fixed orientations")
	check(is_equal_approx(map.player_marker.rotation, -player.global_rotation.y), "fixed map restores heading arrow rotation")
	level.free()
	await process_frame
	print("VIEW ROTATION / REFUEL: %d checks; %d failures" % [checks, failures])
	quit(1 if failures else 0)

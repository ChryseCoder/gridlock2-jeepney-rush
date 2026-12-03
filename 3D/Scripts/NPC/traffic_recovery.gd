extends RefCounted
## Observes route failures; never moves the body or releases a valid junction grant.
var vehicle: CharacterBody3D
var state: StringName = &"driving"
var inactivity := 0.0
var attempts := 0
var waiting_seconds := 0.0
var requested_speed := 0.0
var _sample := 0.0
var _cooldown := 0.0
var _position := Vector3.ZERO
var _index := 1
var _distance := INF

func initialize(car: CharacterBody3D) -> void:
	vehicle = car
	_position = car.global_position
	_index = car.current_point_index

func update(delta: float, requested: float) -> void:
	if vehicle.is_queued_for_deletion():
		return # Never relabel a natural departure or process a pending removal.
	requested_speed = requested
	_sample += delta
	_cooldown = maxf(0.0, _cooldown-delta)
	if _sample < vehicle.recovery_sample_interval:
		return
	var elapsed := _sample
	_sample = 0.0
	var invalid: bool = vehicle.current_point_index < 1 or vehicle.current_point_index >= vehicle.path_points.size()
	var target_distance: float = INF if invalid else vehicle.global_position.distance_to(vehicle.path_points[vehicle.current_point_index])
	var moved := vehicle.global_position.distance_to(_position)
	var progress: bool = not invalid and (vehicle.current_point_index > _index or target_distance < _distance - vehicle.recovery_progress_threshold)
	_position = vehicle.global_position
	if not invalid:
		_index = vehicle.current_point_index
	_distance = target_distance
	if vehicle.obstruction_reason == &"story_hold":
		state = &"story_wait"
	elif vehicle.traffic_light_stop:
		state = &"signal_wait"
	elif vehicle.intersection_waiting:
		state = &"junction_wait"
	elif vehicle.obstruction_reason in [&"player", &"vehicle"]:
		state = &"following" if vehicle.current_speed > 0.1 else &"vehicle_queue"
	elif vehicle.obstruction_reason == &"static" and vehicle.current_speed < 0.1:
		state = &"static_obstruction"
	elif invalid:
		state = &"invalid_target"
	elif requested > 0.1 and not progress:
		state = &"no_route_progress" if moved < vehicle.recovery_progress_threshold else &"route_divergence"
	else:
		state = &"driving"
	if state in [&"story_wait", &"signal_wait", &"junction_wait", &"vehicle_queue", &"following"]:
		waiting_seconds += elapsed if vehicle.current_speed < 0.1 else 0.0
		inactivity = 0.0
		return
	if state == &"driving":
		if moved > vehicle.recovery_progress_threshold and progress:
			inactivity = 0.0
			attempts = 0
		return
	inactivity += elapsed
	if not vehicle.recovery_enabled or inactivity < vehicle.stuck_after:
		return
	if _cooldown <= 0 and attempts < vehicle.max_recovery_attempts:
		attempts += 1
		_cooldown = vehicle.recovery_cooldown
		vehicle.traffic_population.record_recovery(&"attempts")
		if repair_target():
			vehicle.traffic_population.record_recovery(&"target_repairs")
			inactivity = 0.0
			_distance = INF
	if attempts >= vehicle.max_recovery_attempts and inactivity >= vehicle.unrecoverable_after:
		state = &"unrecoverable"
		if vehicle.allow_recovery_despawn and safe_to_remove():
			vehicle.despawn_reason = &"recovery"
			vehicle.queue_free()

func repair_target() -> bool:
	# Limit repairs to the last sampled local route window. A cast validates the
	# proposed segment. Only the target changes: no teleport or path mutation.
	var restored := false
	var points: PackedVector3Array = vehicle.path_points
	if points.size() < 2 and is_instance_valid(vehicle.path_node):
		points = vehicle.traffic_population.route_points(vehicle.path_node)
		vehicle.path_points = points
		restored = points.size() >= 2
	if points.size() < 2 or not vehicle._intersections.is_empty():
		return false
	var anchor := clampi(_index, 1, points.size()-1)
	var best := -1
	var best_distance: float = vehicle.recovery_radius
	for i in range(maxi(0, anchor-2), mini(points.size()-1, anchor+vehicle.recovery_search_points)):
		if (points[i+1] - vehicle.global_position).dot(points[i+1] - points[i]) <= 0:
			continue # Never repair by driving backward along an authored segment.
		var projected := Geometry3D.get_closest_point_to_segment(vehicle.global_position, points[i], points[i+1])
		var distance := projected.distance_to(vehicle.global_position)
		if distance < best_distance:
			best_distance = distance
			best = i+1
	if best < 1:
		return false
	if best == vehicle.current_point_index:
		return restored
	var query := PhysicsShapeQueryParameters3D.new()
	var collision: CollisionShape3D = vehicle.get_node("CollisionShape3D")
	query.shape = collision.shape
	query.transform = collision.global_transform
	query.motion = points[best] - vehicle.global_position
	var excluded: Array[RID] = [vehicle.get_rid()]
	query.collision_mask = vehicle.collision_mask
	for body in vehicle.get_tree().get_nodes_in_group("NPCIgnoredBarriers"):
		if body is PhysicsBody3D: excluded.append(body.get_rid())
	query.exclude = excluded
	var space := vehicle.get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return false
	var result := space.cast_motion(query)
	if result[0] < 0.999:
		return false
	vehicle.current_point_index = best
	return true

func safe_to_remove() -> bool:
	if not vehicle._intersections.is_empty() or (vehicle.traffic_light_stop or vehicle.intersection_waiting) or vehicle.obstruction_reason in [&"player", &"vehicle"]:
		return false
	for group in [&"Player", &"player"]:
		for player in vehicle.get_tree().get_nodes_in_group(group):
			if player.global_position.distance_to(vehicle.global_position) < vehicle.recovery_player_distance:
				return false
	var camera := vehicle.get_viewport().get_camera_3d()
	if camera == null:
		return false # Absence of visibility information is not permission.
	var collision: CollisionShape3D = vehicle.get_node("CollisionShape3D")
	var bounds: AABB = collision.global_transform * AABB(-collision.shape.size/2, collision.shape.size)
	for visual in vehicle.find_children("*", "VisualInstance3D", true, false):
		if visual.has_method("get_aabb"):
			bounds = bounds.merge(visual.global_transform * visual.get_aabb())
	for plane in camera.get_frustum():
		var outside := true
		for i in 8:
			if plane.distance_to(bounds.get_endpoint(i)) <= 0:
				outside = false
				break
		if outside:
			return true
	return false

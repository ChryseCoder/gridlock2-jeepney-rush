extends Node
## Exclusive junction access. Player movement is observed, never controlled.
var controller: Node3D
var waiting: Dictionary = {}
var holder: int = 0
var _clock := 0.0
var grants := 0
var departures := 0
var _debug_left := 0.0
var stale_repairs := 0
var _maintenance := 0.0

func snapshot() -> Dictionary:
	var reasons := {}
	for id in waiting:
		reasons[id] = waiting[id].reason
	return {"stale_repairs": stale_repairs, "occupants": _observed_occupants(), "phase": controller.current_phase, "waiting": waiting.size(), "reservation": holder, "grants": grants, "departures": departures, "denied": reasons}

func _observed_occupants() -> Array:
	var rect := core()
	var height := controller.global_position.y + 2.3
	for zone in [controller.north_stop_zone, controller.south_stop_zone, controller.east_stop_zone, controller.west_stop_zone]:
		if is_instance_valid(zone):
			height = zone.global_position.y
			break
	var shape := BoxShape3D.new()
	shape.size = Vector3(rect.size.x, 4.0, rect.size.y)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = Vector3(rect.get_center().x, height, rect.get_center().y)
	var ids := []
	for hit in controller.get_world_3d().direct_space_state.intersect_shape(query, 128):
		var body: Node = hit.collider
		if body.is_in_group("npc_vehicles") or body.is_in_group("Player") or body.is_in_group("player"):
			if not ids.has(body.get_instance_id()):
				ids.append(body.get_instance_id())
	return ids

func approach(vehicle: Node3D, zone: Area3D, side: StringName) -> void:
	if not vehicle.has_method("add_intersection") or controller.approach_rule(side) == 0:
		return
	var geometry: Dictionary = controller.stop_geometry(zone, side)
	if geometry.is_empty():
		return
	var direction: Vector3 = vehicle.path_points[mini(vehicle.current_point_index, vehicle.path_points.size()-1)] - vehicle.global_position
	if direction.normalized().dot(geometry.direction) < 0.25:
		return # An outgoing vehicle can overlap an approach zone.
	var id := vehicle.get_instance_id()
	if waiting.has(id):
		return
	var plan := _plan(vehicle)
	if plan.is_empty():
		push_warning("Route does not cross the configured conflict rectangle: %s" % controller.name)
	waiting[id] = {"vehicle": weakref(vehicle), "zone": weakref(zone), "side": side, "line": geometry.line, "direction": geometry.direction, "plan": plan, "arrived": _clock, "stopped": 0.0, "committed": false, "lease": 0.0, "last_state": -1, "yellow_go": false, "reason": &"approaching"}
	vehicle.add_intersection(self)
	vehicle.tree_exiting.connect(_release.bind(id), CONNECT_ONE_SHOT)

func leave_approach(vehicle: Node3D) -> void:
	var id := vehicle.get_instance_id()
	if waiting.has(id) and not waiting[id].committed and holder != id:
		_release(id)

func core() -> Rect2:
	return controller.conflict_rect()

func _plan(vehicle: Node3D) -> Dictionary:
	var rect := core()
	var entered := false
	for i in range(maxi(0, vehicle.current_point_index - 1), vehicle.path_points.size()):
		var p: Vector3 = vehicle.path_points[i]
		if rect.has_point(Vector2(p.x, p.z)):
			entered = true
		elif entered:
			var direction: Vector3 = (p - vehicle.path_points[maxi(0, i-1)]).normalized()
			return {"exit": p, "direction": direction, "index": i}
	return {}

func _distance(item: Dictionary, vehicle: Node3D) -> float:
	return (item.line - vehicle.global_position).dot(item.direction) - vehicle.front_offset

func _signal(item: Dictionary, vehicle: Node3D) -> bool:
	if not controller.signalized:
		return controller.approach_rule(item.side) != 3 or item.stopped >= controller.stop_hold_time
	var state: int = controller.north_south_state if item.side in [&"north", &"south"] else controller.east_west_state
	if state == 1 and item.last_state != 1:
		item.yellow_go = _distance(item, vehicle) <= vehicle.current_speed * vehicle.current_speed / (2.0 * vehicle.braking_force) + 0.1
	item.last_state = state
	return state == 2 or state == 1 and item.yellow_go

func _vehicles_in(box: Vector3, pose: Transform3D, vehicle: Node3D, vehicles_only: bool) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := BoxShape3D.new()
	shape.size = box
	query.shape = shape
	query.transform = pose
	var excluded: Array[RID] = [vehicle.get_rid()]
	for barrier in get_tree().get_nodes_in_group("NPCIgnoredBarriers"):
		if barrier is PhysicsBody3D:
			excluded.append(barrier.get_rid())
	query.exclude = excluded
	for hit in vehicle.get_world_3d().direct_space_state.intersect_shape(query, 128):
		var body: Node = hit.collider
		if not vehicles_only or body.is_in_group("npc_vehicles") or body.is_in_group("Player") or body.is_in_group("player"):
			return true
	return false

func _occupied(vehicle: Node3D) -> bool:
	var rect := core()
	return _vehicles_in(Vector3(rect.size.x, 1.0, rect.size.y), Transform3D(Basis.IDENTITY, Vector3(rect.get_center().x, vehicle.global_position.y + 0.4, rect.get_center().y)), vehicle, true)

func _exit_clear(item: Dictionary, vehicle: Node3D) -> bool:
	if item.plan.is_empty():
		item.reason = &"route_has_no_exit"
		return false
	var length: float = 2.0 * vehicle.front_offset + controller.exit_clearance
	var point: Vector3 = item.plan.exit + item.plan.direction * length / 2.0
	point.y = vehicle.global_position.y + 0.144
	return not _vehicles_in(Vector3(maxf(vehicle.sensor_width, 0.85), 0.35, length), Transform3D(Basis.looking_at(item.plan.direction, Vector3.UP), point), vehicle, false)

func _winner() -> int:
	var best := 0
	var score := INF
	for id in waiting:
		var item: Dictionary = waiting[id]
		var car = item.vehicle.get_ref()
		if not is_instance_valid(car) or not _signal(item, car):
			continue
		if _distance(item, car) > maxf(3.0, car.current_speed * car.current_speed / (2.0 * car.braking_force) + 1.0):
			continue
		if not _exit_clear(item, car):
			item.reason = &"route_has_no_exit" if item.plan.is_empty() else &"exit_blocked"
			continue
		var priority: float = 0.0 if controller.signalized or controller.approach_rule(item.side) == 1 else controller.fairness_wait
		# Waiting minor roads age into priority; tie order remains arrival order.
		var rank: float = item.arrived + priority
		if _clock - item.arrived >= controller.fairness_wait:
			rank = item.arrived
		if rank < score:
			score = rank
			best = id
	return best

func speed_limit(vehicle: Node3D) -> float:
	var id := vehicle.get_instance_id()
	if not waiting.has(id):
		return vehicle.max_speed
	var item: Dictionary = waiting[id]
	item.reason = &"waiting"
	var distance := _distance(item, vehicle)
	if holder == id and (item.committed or distance <= 0.05):
		item.committed = true
		item.reason = &"clearing"
		return vehicle.max_speed
	var permitted := _signal(item, vehicle)
	if holder == id and not permitted:
		holder = 0
	if permitted and holder == 0 and not _occupied(vehicle) and _winner() == id:
		holder = id
		item.lease = _clock
		grants += 1
	if holder == id:
		item.reason = &"reserved"
		return vehicle.max_speed
	if item.reason not in [&"exit_blocked", &"route_has_no_exit"]:
		item.reason = &"signal_or_stop" if not permitted else &"conflict_or_priority"
	vehicle.intersection_waiting = true
	vehicle.intersection_stop_distance = minf(vehicle.intersection_stop_distance, maxf(0.0, distance))
	return sqrt(2.0 * vehicle.braking_force * maxf(0.0, distance))

func _physics_process(delta: float) -> void:
	_clock += delta
	_maintenance -= delta
	if _maintenance <= 0:
		_maintenance = 1.0
		repair_stale_state()
	for id in waiting.keys():
		var item: Dictionary = waiting[id]
		var car = item.vehicle.get_ref()
		if not is_instance_valid(car) or not car.is_inside_tree():
			_release(id)
			continue
		if car.current_speed < 0.1 and _distance(item, car) <= 0.5:
			item.stopped += delta
		else:
			item.stopped = 0.0
		if holder == id:
			if _distance(item, car) <= 0.05:
				item.committed = true
			var rect := core().grow(car.front_offset)
			if item.committed and not item.plan.is_empty() and car.current_point_index >= item.plan.index and not rect.has_point(Vector2(car.global_position.x, car.global_position.z)) and not _observed_occupants().has(id):
				departures += 1
				_release(id)
			elif not item.committed and _clock - item.lease > controller.reservation_timeout:
				holder = 0
				item.arrived = _clock # A stalled approach yields its turn, not its vehicle.
	if controller.debug_intersections:
		_debug_left -= delta
		if _debug_left <= 0:
			_debug_left = 10.0
			print(controller.name, ": ", snapshot())

func _release(id: int) -> void:
	if waiting.has(id):
		var vehicle = waiting[id].vehicle.get_ref()
		if is_instance_valid(vehicle):
			vehicle.remove_intersection(self)
		waiting.erase(id)
	if holder == id:
		holder = 0

func _exit_tree() -> void:
	for id in waiting.keys():
		_release(id)

func repair_stale_state() -> void:
	# Missing owners are safe to forget. Real occupancy still gates every grant.
	if holder != 0 and not waiting.has(holder):
		holder = 0
		stale_repairs += 1
	for id in waiting.keys():
		var item: Dictionary = waiting[id]
		var car = item.vehicle.get_ref()
		if not is_instance_valid(car) or not car.is_inside_tree():
			_release(id)
			stale_repairs += 1
			continue
		if item.get("plan", {}).is_empty() and item.get("plan_retries", 0) < 3 and _clock >= item.get("next_plan_retry", 0.0):
			item.plan = _plan(car)
			item.plan_retries = item.get("plan_retries", 0) + 1
			item.next_plan_retry = _clock + controller.reservation_timeout
			if not item.plan.is_empty(): stale_repairs += 1
		if holder == id and item.committed:
			var previous: Vector3 = item.get("progress_position", car.global_position)
			if not item.has("progress_clock") or previous.distance_to(car.global_position) > 0.05 or item.get("progress_index", car.current_point_index) != car.current_point_index:
				item.progress_clock = _clock
			item.progress_position = car.global_position
			item.progress_index = car.current_point_index
			var point := Vector2(car.global_position.x, car.global_position.z)
			if _clock - item.progress_clock >= controller.reservation_timeout and not core().grow(car.front_offset + 0.25).has_point(point) and not _observed_occupants().has(id):
				# A removed/displaced car outside the area cannot own it forever.
				# Never do this while its physical body still overlaps the core.
				_release(id)
				stale_repairs += 1

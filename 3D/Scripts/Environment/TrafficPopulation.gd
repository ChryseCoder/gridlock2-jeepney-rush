extends Node
## Population/route services only; TrafficManager retains signal and violation policy.
@export_range(1, 500, 1) var max_vehicles: int = 20
@export_range(0.1, 10.0, 0.1) var spawn_interval_multiplier: float = 1.0
@export var spawning_enabled: bool = true
@export var debug_enabled: bool = false
@export_range(1.0, 60.0, 1.0) var debug_interval: float = 10.0

var vehicles: Dictionary = {}
var level_diagnostics := {"natural": 0, "recovery": 0, "external": 0, "attempts": 0, "target_repairs": 0}

func record_recovery(event: StringName) -> void:
	level_diagnostics[event] = level_diagnostics.get(event, 0) + 1

func diagnostic_snapshot() -> Dictionary:
	var result := snapshot()
	var states := {}
	var waiting_seconds := 0.0
	var suspects := []
	for ref in vehicles.values():
		var car = ref.get_ref()
		if is_instance_valid(car) and car.recovery != null:
			var state: StringName = car.recovery.state
			states[state] = states.get(state, 0) + 1
			waiting_seconds += car.recovery.waiting_seconds
			if car.recovery.inactivity >= car.stuck_after:
				suspects.append({"vehicle": car.get_instance_id(), "route": str(car.path_node.get_path()) if is_instance_valid(car.path_node) else "missing", "state": state, "inactivity_seconds": car.recovery.inactivity, "attempts": car.recovery.attempts, "requested_speed": car.recovery.requested_speed, "actual_speed": car.current_speed, "target_index": car.current_point_index})
	result["states"] = states
	result["potentially_stuck"] = suspects
	result["waiting_seconds_live"] = waiting_seconds
	result["level"] = level_diagnostics.duplicate()
	result["junctions"] = []
	for controller in get_tree().get_nodes_in_group("intersection_controllers"):
		if controller.junction != null:
			result.junctions.append(controller.junction.snapshot())
	return result

func _reset_level_diagnostics_if_empty() -> void:
	if vehicles.is_empty() and _watched.is_empty():
		for key in level_diagnostics: level_diagnostics[key] = 0

var _routes: Dictionary = {}
var _watched: Dictionary = {}
var _reservations: Dictionary = {}
var _footprints: Dictionary = {}
var _serial := 0
var _debug_time := 0.0
var stats := {"granted": 0, "spawned": 0, "despawned": 0, "cache_hits": 0, "cache_builds": 0, "rejected": {}}

func _process(delta: float) -> void:
	if debug_enabled:
		_debug_time += delta
		if _debug_time >= debug_interval:
			_debug_time = 0.0
			print("Traffic population: ", diagnostic_snapshot())

func snapshot() -> Dictionary:
	var result := stats.duplicate(true)
	result["active"] = vehicles.size()
	result["maximum"] = max_vehicles
	result["routes"] = _routes.size()
	result["reservations"] = _reservations.size()
	return result

func _reject(reason: StringName) -> Dictionary:
	stats.rejected[reason] = stats.rejected.get(reason, 0) + 1
	return {}

func route_points(path: Path3D) -> PackedVector3Array:
	if not is_instance_valid(path) or not path.is_inside_tree() or path.curve == null or path.curve.point_count < 2:
		return PackedVector3Array()
	var id := path.get_instance_id()
	var transform := path.global_transform
	if _routes.has(id):
		var cached: Dictionary = _routes[id]
		if cached.curve == path.curve and cached.transform == transform:
			stats.cache_hits += 1
			return cached.points
		_invalidate_route(id)
	var points := path.curve.get_baked_points()
	if points.size() < 2 or path.curve.get_baked_length() < 0.001:
		return PackedVector3Array()
	for i in points.size():
		points[i] = transform * points[i]
	_routes[id] = {"curve": path.curve, "transform": transform, "points": points}
	var invalidate := _invalidate_route.bind(id)
	if _watched.has(id):
		var old_curve = _watched[id].get_ref()
		if is_instance_valid(old_curve) and old_curve != path.curve and old_curve.changed.is_connected(invalidate):
			old_curve.changed.disconnect(invalidate)
	_watched[id] = weakref(path.curve)
	if not path.curve.changed.is_connected(invalidate):
		path.curve.changed.connect(invalidate)
	var exiting := _route_exiting.bind(id)
	if not path.tree_exiting.is_connected(exiting):
		path.tree_exiting.connect(exiting)
	stats.cache_builds += 1
	return points

func _invalidate_route(id: int) -> void:
	_routes.erase(id)
	for token in _reservations.keys():
		if _reservations[token].path_id == id and not _reservations[token].has("vehicle"):
			_reservations.erase(token)

func _route_exiting(id: int) -> void:
	_invalidate_route(id)
	if _watched.has(id):
		var curve = _watched[id].get_ref()
		var callback := _invalidate_route.bind(id)
		if is_instance_valid(curve) and curve.changed.is_connected(callback):
			curve.changed.disconnect(callback)
		_watched.erase(id)
	for token in _reservations.keys():
		if _reservations[token].path_id == id:
			_reservations.erase(token)
	if _watched.is_empty():
		_footprints.clear()
	_reset_level_diagnostics_if_empty()

func _footprint(scene: PackedScene) -> Dictionary:
	if _footprints.has(scene):
		return _footprints[scene]
	var state := scene.get_state()
	var root_transform := Transform3D.IDENTITY
	var shape_transform := Transform3D.IDENTITY
	var shape: BoxShape3D
	for node in state.get_node_count():
		for property in state.get_node_property_count(node):
			var name := state.get_node_property_name(node, property)
			var value = state.get_node_property_value(node, property)
			if node == 0 and name == &"transform":
				root_transform = value
			if str(state.get_node_path(node)).get_file() == "CollisionShape3D":
				if name == &"shape" and value is BoxShape3D:
					shape = value
				elif name == &"transform":
					shape_transform = value
	if shape == null:
		return {}
	var basis := Basis.from_scale(root_transform.basis.get_scale())
	var result := {"size": shape.size * (basis * shape_transform.basis).get_scale(), "offset": basis * shape_transform.origin}
	_footprints[scene] = result
	return result

func _prune_reservations() -> void:
	for id in _reservations.keys():
		var item: Dictionary = _reservations[id]
		if item.has("vehicle"):
			var vehicle = item.vehicle.get_ref()
			if not is_instance_valid(vehicle) or not vehicle.is_inside_tree() or not item.bounds.intersects(_vehicle_bounds(vehicle, item.size, item.offset)):
				_reservations.erase(id)
		elif Engine.get_physics_frames() > item.frame + 2:
			_reservations.erase(id)

func _vehicle_bounds(vehicle: Node3D, size: Vector3, offset: Vector3) -> AABB:
	var heading := vehicle.global_basis.orthonormalized()
	return Transform3D(heading, vehicle.global_position + heading * offset) * AABB(-size / 2.0, size)

func request_spawn(path: Path3D, camera: Camera3D, scene: PackedScene, clearance: float = 2.0) -> Dictionary:
	_prune_reservations()
	if not spawning_enabled:
		return _reject(&"disabled")
	var pending := 0
	for item in _reservations.values():
		if not item.has("vehicle"):
			pending += 1
	if vehicles.size() + pending >= max_vehicles:
		return _reject(&"capacity")
	if not is_instance_valid(camera) or not camera.is_inside_tree() or scene == null:
		return _reject(&"configuration")
	var points := route_points(path)
	if points.is_empty():
		return _reject(&"route")
	if camera.is_position_in_frustum(points[0]):
		return _reject(&"visible")
	var footprint := _footprint(scene)
	if footprint.is_empty():
		return _reject(&"footprint")
	var direction := points[1] - points[0]
	if direction.length_squared() < 0.000001:
		return _reject(&"route")
	var heading := Basis.looking_at(direction, Vector3.UP)
	var size: Vector3 = footprint.size + Vector3(clearance * 0.2, 0, clearance * 0.2)
	var pose := Transform3D(heading, points[0] + heading * footprint.offset)
	var bounds := pose * AABB(-size / 2.0, size)
	for item in _reservations.values():
		if bounds.intersects(item.bounds):
			return _reject(&"reserved")
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = size
	query.shape = box
	query.transform = pose
	query.margin = 0.01
	var excluded: Array[RID] = []
	for barrier in get_tree().get_nodes_in_group("NPCIgnoredBarriers"):
		if barrier is PhysicsBody3D:
			excluded.append(barrier.get_rid())
	query.exclude = excluded
	if not path.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		return _reject(&"occupied")
	_serial += 1
	_reservations[_serial] = {"bounds": bounds, "size": size, "offset": footprint.offset, "frame": Engine.get_physics_frames(), "path_id": path.get_instance_id()}
	stats.granted += 1
	return {"token": _serial}

func cancel_spawn(token: int) -> void:
	_reservations.erase(token)

func register_vehicle(vehicle: Node3D, token: int = 0) -> bool:
	var id := vehicle.get_instance_id()
	if vehicles.has(id):
		return true
	if token != 0 and (not _reservations.has(token) or _reservations[token].has("vehicle")):
		return false
	if vehicles.size() >= max_vehicles:
		cancel_spawn(token)
		return false
	if token == 0:
		var pending := 0
		for item in _reservations.values():
			if not item.has("vehicle"):
				pending += 1
		if vehicles.size() + pending >= max_vehicles:
			return false
	vehicles[id] = weakref(vehicle)
	if token != 0:
		_reservations[token]["vehicle"] = weakref(vehicle)
		_reservations[token]["vehicle_id"] = id
	vehicle.tree_exiting.connect(_unregister.bind(id), CONNECT_ONE_SHOT)
	stats.spawned += 1
	return true

func _unregister(id: int) -> void:
	if vehicles.has(id):
		var car = vehicles[id].get_ref()
		var reason: StringName = car.despawn_reason if is_instance_valid(car) else &"external"
		level_diagnostics[reason] = level_diagnostics.get(reason, 0) + 1
	for token in _reservations.keys():
		if _reservations[token].get("vehicle_id", 0) == id:
			_reservations.erase(token)
	if vehicles.erase(id):
		stats.despawned += 1
	_prune_reservations()
	# Last departure must not retain PackedScenes and their collision resources.
	if vehicles.is_empty():
		_footprints.clear()

	_reset_level_diagnostics_if_empty()

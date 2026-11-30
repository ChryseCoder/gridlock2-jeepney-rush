extends Node3D
class_name IntersectionController


const JunctionCoordinator = preload("res://3D/Scripts/Environment/junction_coordinator.gd")
@export_group("Junction Access")
@export var signalized: bool = true
@export var conflict_area: Area3D
@export_range(0.0, 120.0, 0.5) var initial_phase_offset: float = 0.0
@export_range(0.0, 10.0, 0.1) var exit_clearance: float = 2.0
@export_range(0.0, 5.0, 0.1) var stop_hold_time: float = 1.0
@export_range(1.0, 60.0, 1.0) var fairness_wait: float = 8.0
@export_range(1.0, 30.0, 0.5) var reservation_timeout: float = 5.0
@export_enum("Disabled", "Priority", "Yield", "Stop") var north_rule: int = 1
@export_enum("Disabled", "Priority", "Yield", "Stop") var south_rule: int = 1
@export_enum("Disabled", "Priority", "Yield", "Stop") var east_rule: int = 1
@export_enum("Disabled", "Priority", "Yield", "Stop") var west_rule: int = 1
@export var debug_intersections: bool = false
var junction: Node

# =========================================================
# TRAFFIC LIGHT STATES
# =========================================================


enum Phase {
	NORTH_SOUTH_GREEN,
	NORTH_SOUTH_YELLOW,
	ALL_RED_TO_EAST_WEST,
	EAST_WEST_GREEN,
	EAST_WEST_YELLOW,
	ALL_RED_TO_NORTH_SOUTH
}


# =========================================================
# TIMINGS
# =========================================================

@export_group("Traffic Light Timing")

@export var green_time: float = 8.0
@export var yellow_time: float = 2.0
@export var all_red_time: float = 1.0


# =========================================================
# TRAFFIC LIGHTS
# =========================================================

@export_group("Traffic Lights")

@export var north_light: Node
@export var south_light: Node
@export var east_light: Node
@export var west_light: Node


# =========================================================
# STOP ZONES
# =========================================================

@export_group("Stop Zones")

@export var north_stop_zone: Area3D
@export var south_stop_zone: Area3D
@export var east_stop_zone: Area3D
@export var west_stop_zone: Area3D


# =========================================================
# CURRENT STATE
# =========================================================

var current_phase: Phase = Phase.NORTH_SOUTH_GREEN

var north_south_state: TrafficManager.LightState = TrafficManager.LightState.RED
var east_west_state: TrafficManager.LightState = TrafficManager.LightState.RED


# Vehicles currently inside each pair of stop zones.
var north_south_vehicles: Array[Node] = []
var east_west_vehicles: Array[Node] = []


var phase_timer: Timer

var _player_crossings: Dictionary = {}


# =========================================================
# READY
# =========================================================

func _ready() -> void:
	add_to_group("intersection_controllers")

	TrafficManager.register_intersection(self)

	_create_phase_timer()
	junction = JunctionCoordinator.new()
	junction.controller = self
	add_child(junction)
	_connect_stop_zones()

	# Start traffic cycle.
	_start_cycle()


func _exit_tree() -> void:
	TrafficManager.unregister_intersection(self)


# =========================================================
# TIMER SETUP
# =========================================================

func _create_phase_timer() -> void:
	phase_timer = Timer.new()

	phase_timer.one_shot = true

	add_child(phase_timer)

	phase_timer.timeout.connect(_on_phase_timer_timeout)


# =========================================================
# STOP ZONE SIGNALS
# =========================================================

func _connect_stop_zones() -> void:
	_connect_zone(north_stop_zone, &"north_south", &"north")
	_connect_zone(south_stop_zone, &"north_south", &"south")
	_connect_zone(east_stop_zone, &"east_west", &"east")
	_connect_zone(west_stop_zone, &"east_west", &"west")


func _connect_zone(
	zone: Area3D,
	axis: StringName,
	approach: StringName
) -> void:
	if zone == null:
		return

	zone.body_entered.connect(
		_on_vehicle_entered_zone.bind(axis, zone, approach)
	)
	zone.body_exited.connect(
		_on_vehicle_exited_zone.bind(axis, zone, approach)
	)


# =========================================================
# VEHICLE ENTERED STOP ZONE
# =========================================================

func _on_vehicle_entered_zone(
	body: Node,
	axis: StringName,
	zone: Area3D,
	approach: StringName
) -> void:
	if body.is_in_group("Player") or body.is_in_group("player"):
		_track_player_crossing(body, zone, axis, approach)
		return

	if not body.is_in_group("npc_vehicles"):
		return
	if approach_rule(approach) == 0:
		body.set_traffic_light_stop(true)
		return
	junction.approach(body, zone, approach)

	if axis == &"north_south":
		if body not in north_south_vehicles:
			north_south_vehicles.append(body)

		_update_vehicle_for_axis(body, north_south_state)

	elif axis == &"east_west":
		if body not in east_west_vehicles:
			east_west_vehicles.append(body)

		_update_vehicle_for_axis(body, east_west_state)



# =========================================================
# VEHICLE EXITED STOP ZONE
# =========================================================

func _on_vehicle_exited_zone(
	body: Node,
	axis: StringName,
	zone: Area3D,
	_approach: StringName
) -> void:
	var key := _crossing_key(body, zone)

	if _player_crossings.has(key):
		_check_player_crossing(_player_crossings[key])
		_player_crossings.erase(key)

	if axis == &"north_south":
		north_south_vehicles.erase(body)
	elif axis == &"east_west":
		east_west_vehicles.erase(body)

	if body.is_in_group("npc_vehicles"):
		junction.leave_approach(body)

	# Clear a stale stop flag after an NPC leaves the zone.
	if body.is_in_group("npc_vehicles"):
		var state := TrafficManager.LightState.GREEN

		if body in north_south_vehicles:
			state = north_south_state
		elif body in east_west_vehicles:
			state = east_west_state

		_update_vehicle_for_axis(body, state)


# =========================================================
# TRAFFIC PHASES
# =========================================================

func _set_phase(new_phase: Phase) -> void:

	current_phase = new_phase


	match current_phase:

		# -------------------------------------------------
		# NORTH / SOUTH GREEN
		# -------------------------------------------------

		Phase.NORTH_SOUTH_GREEN:

			north_south_state = TrafficManager.LightState.GREEN
			east_west_state = TrafficManager.LightState.RED

			_update_all_lights()
			_update_waiting_vehicles()

			phase_timer.start(green_time)


		# -------------------------------------------------
		# NORTH / SOUTH YELLOW
		# -------------------------------------------------

		Phase.NORTH_SOUTH_YELLOW:

			north_south_state = TrafficManager.LightState.YELLOW
			east_west_state = TrafficManager.LightState.RED

			_update_all_lights()
			_update_waiting_vehicles()

			phase_timer.start(yellow_time)


		# -------------------------------------------------
		# ALL RED
		# -------------------------------------------------

		Phase.ALL_RED_TO_EAST_WEST:

			north_south_state = TrafficManager.LightState.RED
			east_west_state = TrafficManager.LightState.RED

			_update_all_lights()
			_update_waiting_vehicles()

			phase_timer.start(all_red_time)


		# -------------------------------------------------
		# EAST / WEST GREEN
		# -------------------------------------------------

		Phase.EAST_WEST_GREEN:

			north_south_state = TrafficManager.LightState.RED
			east_west_state = TrafficManager.LightState.GREEN

			_update_all_lights()
			_update_waiting_vehicles()

			phase_timer.start(green_time)


		# -------------------------------------------------
		# EAST / WEST YELLOW
		# -------------------------------------------------

		Phase.EAST_WEST_YELLOW:

			north_south_state = TrafficManager.LightState.RED
			east_west_state = TrafficManager.LightState.YELLOW

			_update_all_lights()
			_update_waiting_vehicles()

			phase_timer.start(yellow_time)


		# -------------------------------------------------
		# ALL RED
		# -------------------------------------------------

		Phase.ALL_RED_TO_NORTH_SOUTH:

			north_south_state = TrafficManager.LightState.RED
			east_west_state = TrafficManager.LightState.RED

			_update_all_lights()
			_update_waiting_vehicles()

			phase_timer.start(all_red_time)


# =========================================================
# NEXT PHASE
# =========================================================

func _on_phase_timer_timeout() -> void:

	match current_phase:

		Phase.NORTH_SOUTH_GREEN:
			_set_phase(
				Phase.NORTH_SOUTH_YELLOW
			)

		Phase.NORTH_SOUTH_YELLOW:
			_set_phase(
				Phase.ALL_RED_TO_EAST_WEST
			)

		Phase.ALL_RED_TO_EAST_WEST:
			_set_phase(
				Phase.EAST_WEST_GREEN
			)

		Phase.EAST_WEST_GREEN:
			_set_phase(
				Phase.EAST_WEST_YELLOW
			)

		Phase.EAST_WEST_YELLOW:
			_set_phase(
				Phase.ALL_RED_TO_NORTH_SOUTH
			)

		Phase.ALL_RED_TO_NORTH_SOUTH:
			_set_phase(
				Phase.NORTH_SOUTH_GREEN
			)


# =========================================================
# TRAFFIC LIGHT VISUALS
# =========================================================

func _update_all_lights() -> void:

	_set_light_state(
		north_light,
		north_south_state
	)

	_set_light_state(
		south_light,
		north_south_state
	)

	_set_light_state(
		east_light,
		east_west_state
	)

	_set_light_state(
		west_light,
		east_west_state
	)


func _set_light_state(
	light: Node,
	state: TrafficManager.LightState
) -> void:

	if light == null:
		return

	if light.has_method("set_state"):
		light.set_state(state)


# =========================================================
# NPC CONTROL
# =========================================================

func _update_waiting_vehicles() -> void:

	for vehicle in north_south_vehicles:

		if is_instance_valid(vehicle):
			_update_vehicle_for_axis(
				vehicle,
				north_south_state
			)


	for vehicle in east_west_vehicles:

		if is_instance_valid(vehicle):
			_update_vehicle_for_axis(
				vehicle,
				east_west_state
			)


func _update_vehicle_for_axis(
	vehicle: Node,
	state: TrafficManager.LightState
) -> void:

	if not is_instance_valid(vehicle):
		return

	if not vehicle.has_method(
		"set_traffic_light_stop"
	):
		return


	if junction != null and junction.waiting.has(vehicle.get_instance_id()):
		return # Coordinator owns this vehicle until its rear clears the junction.
	# Legacy/direct callers retain the stop command API.
	var should_stop: bool = (
		state == TrafficManager.LightState.RED
	)

	vehicle.set_traffic_light_stop(
		should_stop
	)


# =========================================================
# OPTIONAL PUBLIC FUNCTIONS
# =========================================================

func get_north_south_state() -> TrafficManager.LightState:
	return north_south_state


func get_east_west_state() -> TrafficManager.LightState:
	return east_west_state


# =========================================================
# TRAFFIC LIGHT DETECTION
# =========================================================


func approach_rule(side: StringName) -> int:
	return {&"north": north_rule, &"south": south_rule, &"east": east_rule, &"west": west_rule}.get(side, 0)

func stop_geometry(zone: Area3D, side: StringName) -> Dictionary:
	var shape := zone.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape == null or not shape.shape is BoxShape3D:
		return {}
	var direction: Vector3 = {&"north": Vector3.BACK, &"south": Vector3.FORWARD, &"east": Vector3.LEFT, &"west": Vector3.RIGHT}[side]
	direction = (global_basis * direction).normalized()
	var half: Vector3 = shape.shape.size / 2.0
	var basis_world := shape.global_basis
	var extent := absf(direction.dot(basis_world.x))*half.x + absf(direction.dot(basis_world.y))*half.y + absf(direction.dot(basis_world.z))*half.z
	return {"direction": direction, "line": shape.global_position + direction * extent}

func conflict_rect() -> Rect2:
	if conflict_area != null:
		var shape := conflict_area.get_node("CollisionShape3D") as CollisionShape3D
		var bounds: AABB = shape.global_transform * AABB(-shape.shape.size/2.0, shape.shape.size)
		return Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))
	var lines := {}
	for side in [&"north", &"south", &"east", &"west"]:
		var zone: Area3D = {&"north": north_stop_zone, &"south": south_stop_zone, &"east": east_stop_zone, &"west": west_stop_zone}[side]
		if zone != null and approach_rule(side) != 0:
			var geometry := stop_geometry(zone, side)
			if not geometry.is_empty():
				lines[side] = geometry.line
	if lines.is_empty():
		return Rect2(Vector2(global_position.x, global_position.z)-Vector2(2,2), Vector2(4,4))
	var points: Array = lines.values()
	var minimum := Vector2(points[0].x, points[0].z)
	var maximum := minimum
	for p in points:
		minimum = minimum.min(Vector2(p.x,p.z))
		maximum = maximum.max(Vector2(p.x,p.z))
	# Each approach defines only its own stop plane. Taking the union of
	# lateral lane centers can incorrectly count waiting bumpers as occupancy.
	var left: float = lines[&"west"].x if lines.has(&"west") else minimum.x - 3.0
	var right: float = lines[&"east"].x if lines.has(&"east") else maximum.x + 3.0
	var top: float = lines[&"north"].z if lines.has(&"north") else minimum.y - 3.0
	var bottom: float = lines[&"south"].z if lines.has(&"south") else maximum.y + 3.0
	return Rect2(Vector2(minf(left,right),minf(top,bottom)), Vector2(maxf(0.5,absf(right-left)),maxf(0.5,absf(bottom-top))))

func _start_cycle() -> void:
	if not signalized:
		north_south_state = TrafficManager.LightState.GREEN
		east_west_state = TrafficManager.LightState.GREEN
		_update_all_lights()
		return
	var ns := north_stop_zone != null and north_rule != 0 or south_stop_zone != null and south_rule != 0
	var ew := east_stop_zone != null and east_rule != 0 or west_stop_zone != null and west_rule != 0
	if not ns or not ew:
		_set_phase(Phase.NORTH_SOUTH_GREEN if ns else Phase.EAST_WEST_GREEN)
		phase_timer.stop() # No phantom phase for a nonexistent road axis.
		return
	var durations := [green_time, yellow_time, all_red_time, green_time, yellow_time, all_red_time]
	var cycle := 2.0 * (green_time + yellow_time + all_red_time)
	var offset := fposmod(initial_phase_offset, maxf(cycle, 0.001))
	for phase in range(6):
		if offset < durations[phase]:
			_set_phase(phase as Phase)
			phase_timer.start(maxf(0.001, durations[phase] - offset))
			return
		offset -= durations[phase]


func _crossing_key(body: Node, zone: Area3D) -> String:
	return "%s:%s" % [
		zone.get_instance_id(),
		body.get_instance_id()
	]


func _track_player_crossing(
	body: Node3D,
	zone: Area3D,
	axis: StringName,
	approach: StringName
) -> void:
	var shape_node := zone.get_node_or_null(
		"CollisionShape3D"
	) as CollisionShape3D

	if shape_node == null or not shape_node.shape is BoxShape3D:
		push_warning(
			"Player traffic checks require a BoxShape3D in %s"
			% zone.name
		)
		return

	var direction: Vector3

	match approach:
		&"north":
			direction = Vector3.BACK
		&"south":
			direction = Vector3.FORWARD
		&"east":
			direction = Vector3.LEFT
		&"west":
			direction = Vector3.RIGHT

	direction = (global_basis * direction).normalized()

	# Include the collision box's actual offset, rotation, and scale.
	var half_size: Vector3 = shape_node.shape.size / 2.0
	var shape_basis := shape_node.global_basis

	var extent := (
		absf(direction.dot(shape_basis.x)) * half_size.x
		+ absf(direction.dot(shape_basis.y)) * half_size.y
		+ absf(direction.dot(shape_basis.z)) * half_size.z
	)

	_player_crossings[_crossing_key(body, zone)] = {
		"body": body,
		"axis": axis,
		"approach": approach,
		"direction": direction,
		"line": shape_node.global_position + direction * extent,
		"previous_position": body.global_position
	}


func _physics_process(_delta: float) -> void:
	for key in _player_crossings.keys():
		var entry: Dictionary = _player_crossings[key]

		if not is_instance_valid(entry["body"]):
			_player_crossings.erase(key)
			continue

		_check_player_crossing(entry)


func _check_player_crossing(entry: Dictionary) -> void:
	var body: Node3D = entry["body"]
	var direction: Vector3 = entry["direction"]
	var line: Vector3 = entry["line"]
	var previous: Vector3 = entry["previous_position"]
	var position_now := body.global_position

	entry["previous_position"] = position_now

	# Only detect movement from the approach side into the intersection.
	if (
		(previous - line).dot(direction) > 0.0
		or (position_now - line).dot(direction) <= 0.0
	):
		return

	var state := (
		north_south_state
		if entry["axis"] == &"north_south"
		else east_west_state
	)

	if TrafficManager.traffic_enabled and state == TrafficManager.LightState.RED:
		TrafficManager.report_red_light_violation(
			body,
			self,
			entry["approach"]
		)

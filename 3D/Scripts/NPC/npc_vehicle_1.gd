extends CharacterBody3D
const VehicleAudio = preload("res://3D/Scripts/Audio/vehicle_audio.gd")
@export_group("Audio")
@export var engine_sound: AudioStream
@export var horn_sound: AudioStream
@export_range(-60, 6, 1) var engine_volume_db := -26.0
@export_range(-60, 6, 1) var horn_volume_db := -18.0
@export_range(10, 150, 1) var audio_range := 60.0
@export_range(2, 120, 1) var honk_interval_min := 12.0
@export_range(2, 120, 1) var honk_interval_max := 30.0
@export var honk_only_when_blocked := true
const Recovery = preload("res://3D/Scripts/NPC/traffic_recovery.gd")
@export_group("Recovery")
@export var recovery_enabled: bool = true
@export_range(0.1, 5, 0.1) var recovery_sample_interval: float = 0.5
@export_range(0.01, 1, 0.01) var recovery_progress_threshold: float = 0.05
@export_range(1, 120, 1) var stuck_after: float = 8.0
@export_range(1, 120, 1) var recovery_cooldown: float = 10.0
@export_range(1, 10, 1) var max_recovery_attempts: int = 3
@export_range(0.1, 3, 0.1) var recovery_radius: float = 1.0
@export_range(2, 100, 1) var recovery_search_points: int = 32
@export_range(10, 600, 1) var unrecoverable_after: float = 120.0
@export var allow_recovery_despawn: bool = false
@export_range(10, 100, 1) var recovery_player_distance: float = 40.0
var recovery: RefCounted
var obstruction_reason: StringName = &"clear"
var despawn_reason: StringName = &"external"

@export_group("")
@export var path_node: Path3D
var spawn_reservation: int = 0
## Local chapter routes may finish near the camera. Wait for a safe hidden exit.
var require_hidden_exit := false
@onready var traffic_population: Node = get_node("/root/TrafficPopulation")
@onready var shape_cast: ShapeCast3D = $ShapeCast3D

# All driving values use world units, independently of the model's scale.
@export_group("Vehicle Stats")
@export_range(0.1, 30.0, 0.1) var max_speed: float = 6.4
@export_range(0.1, 50.0, 0.1) var acceleration: float = 6.4
@export_range(0.1, 100.0, 0.1) var braking_force: float = 16.0
@export_range(0.1, 10.0, 0.1) var steering_speed: float = 2.0

@export_group("Following")
@export_range(0.2, 10.0, 0.1) var following_distance: float = 1.5
@export_range(0.0, 3.0, 0.1) var time_headway: float = 0.6
@export_range(2.0, 30.0, 0.5) var detection_distance: float = 8.0
@export_range(0.1, 5.0, 0.1) var gap_response: float = 1.5
@export_range(0.1, 3.0, 0.05) var sensor_width: float = 0.65
@export_range(0.1, 5.0, 0.05) var front_offset: float = 0.9

var path_points: PackedVector3Array
var current_point_index: int = 0
var current_speed: float = 0.0
var _intersections: Dictionary = {}
var intersection_stop_distance: float = INF
var intersection_waiting: bool = false
var traffic_light_stop: bool = false
var traffic_queue_stop: bool = false
var locked_y: float
const POINT_EPSILON := 0.001

func _ready() -> void:
	if path_node == null or path_node.curve == null or path_node.curve.point_count < 2:
		push_warning("NPC vehicle needs a nonempty route with at least two points.")
		set_physics_process(false)
		return
	# Packed arrays share their buffer until written; never mutate cached points.
	path_points = traffic_population.route_points(path_node)
	if path_points.size() < 2:
		set_physics_process(false)
		return
	# Planarity is enforced below; a native Y lock can retain the spawn height.
	axis_lock_linear_y = false
	var start: int = 0 if spawn_reservation == 0 else traffic_population.reserved_start_index(spawn_reservation, path_node)
	if start < 0 or start >= path_points.size()-1:
		traffic_population.cancel_spawn(spawn_reservation)
		set_physics_process(false)
		queue_free()
		return
	global_position = path_points[start]
	locked_y = global_position.y
	current_point_index = start+1
	var direction := path_points[current_point_index] - global_position
	if direction.length_squared() > POINT_EPSILON:
		look_at(global_position + direction, Vector3.UP)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
	# Per-instance shape: one vehicle's Inspector settings must not affect others.
	var sensor := BoxShape3D.new()
	sensor.size = Vector3(sensor_width, 0.35, 0.1)
	shape_cast.shape = sensor
	shape_cast.add_exception(self)
	# Static map boundaries constrain the player, not through-traffic.
	# Physics exceptions and ShapeCast exceptions are separate filters.
	for barrier in get_tree().get_nodes_in_group("NPCIgnoredBarriers"):
		if barrier is PhysicsBody3D:
			add_collision_exception_with(barrier)
			shape_cast.add_exception(barrier)

	recovery = Recovery.new()
	recovery.initialize(self)
	if engine_sound != null or horn_sound != null:
		var audio := VehicleAudio.new()
		audio.name = "VehicleAudio"
		audio.engine_sound = engine_sound
		audio.horn_sound = horn_sound
		audio.engine_volume_db = engine_volume_db
		audio.horn_volume_db = horn_volume_db
		audio.audible_distance = audio_range
		audio.honk_interval_min = honk_interval_min
		audio.honk_interval_max = honk_interval_max
		audio.honk_only_when_blocked = honk_only_when_blocked
		add_child(audio)
	if not traffic_population.register_vehicle(self, spawn_reservation):
		set_physics_process(false)
		queue_free()

func _physics_process(delta: float) -> void:
	if delta <= 0.0:
		return
	if path_points.is_empty():
		velocity = Vector3.ZERO
		current_speed = 0.0
		if recovery != null:
			recovery.update(delta, max_speed)
		return
	if current_point_index < 1 or (current_point_index >= path_points.size() and global_position.distance_to(path_points[-1]) > POINT_EPSILON):
		current_speed = 0.0
		velocity = Vector3.ZERO
		recovery.update(delta, max_speed)
		return
	while current_point_index < path_points.size() and global_position.distance_to(path_points[current_point_index]) <= POINT_EPSILON:
		current_point_index += 1
	if current_point_index >= path_points.size():
		_finish_route()
		return
	var direction := (path_points[current_point_index] - global_position).normalized()
	var desired_speed := _following_speed(direction)
	intersection_stop_distance = INF
	intersection_waiting = false
	for id in _intersections.keys():
		var coordinator = _intersections[id].get_ref()
		if is_instance_valid(coordinator):
			desired_speed = minf(desired_speed, coordinator.speed_limit(self))
		else:
			_intersections.erase(id)
	if traffic_light_stop:
		desired_speed = 0.0
	var rate := acceleration if desired_speed > current_speed else braking_force
	current_speed = move_toward(current_speed, desired_speed, rate * delta)
	var yaw := (-global_basis.z).normalized().signed_angle_to(direction, Vector3.UP)
	global_rotate(Vector3.UP, clampf(yaw, -steering_speed * delta, steering_speed * delta))
	_move_along_route(delta)
	recovery.update(delta, desired_speed)

func _following_speed(direction: Vector3) -> float:
	traffic_queue_stop = false
	obstruction_reason = &"clear"
	var reach := maxf(detection_distance, following_distance + current_speed * time_headway + current_speed * current_speed / (2.0 * braking_force))
	# Explicit world transform keeps sensing independent of root/visual scale.
	var heading := Basis.looking_at(direction, Vector3.UP)
	shape_cast.global_transform = Transform3D(heading, global_position + Vector3.UP * 0.144 + direction * front_offset)
	shape_cast.target_position = Vector3(0, 0, -reach)
	shape_cast.force_shapecast_update()
	if not shape_cast.is_colliding():
		return max_speed
	var gap := shape_cast.get_closest_collision_safe_fraction() * reach
	obstruction_reason = &"static"
	var leader_speed := max_speed
	for i in range(shape_cast.get_collision_count()):
		var body = shape_cast.get_collider(i)
		var speed := 0.0
		if body is CharacterBody3D:
			if body.is_in_group("Player") or body.is_in_group("player"):
				obstruction_reason = &"player"
			elif obstruction_reason != &"player":
				obstruction_reason = &"vehicle"
			speed = maxf(0.0, body.velocity.dot(direction))
			if body.is_in_group("npc_vehicles"):
				speed = minf(speed, body.current_speed)
		leader_speed = minf(leader_speed, speed)
	traffic_queue_stop = leader_speed < 0.1 and gap <= following_distance + 0.1
	var free_gap := maxf(0.0, gap - following_distance)
	if free_gap <= 0.05:
		return 0.0
	var gap_speed := maxf(0.0, leader_speed + (free_gap - current_speed * time_headway) * gap_response)
	return minf(max_speed, minf(gap_speed, sqrt(2.0 * braking_force * free_gap)))

func _move_along_route(delta: float) -> void:
	var budget := minf(current_speed * delta, intersection_stop_distance)
	var travelled := 0.0
	# Consume short baked segments without skipping turns or advancing through walls.
	while budget > POINT_EPSILON and current_point_index < path_points.size():
		var offset := path_points[current_point_index] - global_position
		var distance := offset.length()
		if distance <= POINT_EPSILON:
			current_point_index += 1
			continue
		var direction := offset / distance
		var step := minf(budget, distance)
		var before := global_position
		velocity = direction * step / delta
		move_and_slide()
		for collision_index in get_slide_collision_count():
			var body = get_slide_collision(collision_index).get_collider()
			if body is CharacterBody3D:
				obstruction_reason = &"player" if body.is_in_group("Player") or body.is_in_group("player") else &"vehicle"
			elif obstruction_reason == &"clear":
				obstruction_reason = &"static"
		global_position.y = locked_y
		var actual := maxf(0.0, (global_position - before).dot(direction))
		travelled += actual
		budget -= step
		if global_position.distance_to(path_points[current_point_index]) <= POINT_EPSILON:
			current_point_index += 1
		if actual < step - POINT_EPSILON or get_slide_collision_count() > 0:
			break
	current_speed = travelled / delta
	# Expose measured speed to other vehicles even when the last substep was short.
	velocity = (-global_basis.z).normalized() * current_speed
	if current_point_index >= path_points.size():
		_finish_route()

func set_traffic_light_stop(should_stop: bool) -> void:
	traffic_light_stop = should_stop

func is_waiting_for_traffic() -> bool:
	return traffic_light_stop or traffic_queue_stop or intersection_waiting

func add_intersection(coordinator: Node) -> void:
	_intersections[coordinator.get_instance_id()] = weakref(coordinator)

func remove_intersection(coordinator: Node) -> void:
	_intersections.erase(coordinator.get_instance_id())

func _finish_route() -> void:
	current_speed = 0.0
	velocity = Vector3.ZERO
	if require_hidden_exit:
		# Endpoint waiters no longer run the normal following update. Refresh
		# it so a departed leader cannot leave a stale queue flag forever.
		if path_points.size() > 1:
			_following_speed((path_points[-1]-path_points[-2]).normalized())
		if recovery == null or not recovery.safe_to_remove():
			if recovery != null: recovery.state = &"exit_wait"
			return
	despawn_reason = &"natural"
	queue_free()

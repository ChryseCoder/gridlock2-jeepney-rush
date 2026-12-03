extends CharacterBody3D
## Chapter-only route motor; uses existing junction interfaces, not traffic spawning.
signal parked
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
@export_group("")
@export var path_node: Path3D
@export_node_path("Node3D") var passengers_path := NodePath("../../DummyPassengersPlaceholder")
@export_range(0.5, 12.0, 0.5) var driving_speed := 4.0
@export_range(0.5, 20.0, 0.5) var acceleration := 4.0
@export_range(0.5, 30.0, 0.5) var braking := 8.0
@export_range(0.0, 3.0, 0.1) var boarding_delay := 0.5
@export_range(0.5, 3.0, 0.05) var front_offset := 1.5
@export_range(0.2, 3.0, 0.05) var sensor_width := 0.85
var max_speed: float:
	get: return driving_speed
var braking_force: float:
	get: return braking
var path_points: PackedVector3Array:
	get: return _points
var current_point_index: int:
	get: return _index
var traffic_light_stop := false
var intersection_waiting := false
var intersection_stop_distance := INF
var _intersections := {}
@onready var boarding_point: Marker3D = $BoardingPoint
var is_parked := false
var passenger_count := 0
var current_speed := 0.0
var _points := PackedVector3Array()
var _index := 1
var _started := false
var _remaining := 0.0
var _delay := 0.0
var _announced := false
var _boarded := {}

func _ready() -> void:
	add_to_group("npc_vehicles") # Existing stop zones/occupancy must recognize this body.
	if path_node == null or path_node.curve == null or path_node.curve.point_count < 2:
		push_warning("Rival jeepney needs its authored Path3D.")
		return
	_points = path_node.curve.get_baked_points()
	for i in _points.size(): _points[i] = path_node.to_global(_points[i])
	global_position = _points[0]
	for i in range(1, _points.size()): _remaining += _points[i-1].distance_to(_points[i])
	if _points.size() > 1:
		var direction := _points[1] - _points[0]
		rotation.y = atan2(-direction.x, -direction.z)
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
	call_deferred("_start_encounter")

func _start_encounter() -> void:
	var waiting := get_node_or_null(passengers_path)
	if waiting != null:
		for passenger in waiting.get_children():
			if passenger.has_method("set_rival"): passenger.set_rival(self)
	_started = true

func _physics_process(delta: float) -> void:
	if not _started or delta <= 0.0: return
	if is_parked:
		velocity = Vector3.ZERO
		_delay = maxf(0.0, _delay-delta)
		if not _announced and _delay <= 0.0:
			_announced = true
			parked.emit()
		return
	var target_speed := minf(driving_speed, sqrt(2.0 * braking * maxf(0.0, _remaining)))
	intersection_waiting = false
	intersection_stop_distance = INF
	for id in _intersections.keys():
		var coordinator = _intersections[id].get_ref()
		if is_instance_valid(coordinator): target_speed = minf(target_speed, coordinator.speed_limit(self))
		else: _intersections.erase(id)
	if traffic_light_stop: target_speed = 0.0
	current_speed = move_toward(current_speed, target_speed, (acceleration if current_speed < target_speed else braking) * delta)
	var budget := minf(current_speed * delta, intersection_stop_distance)
	var travelled := 0.0
	while budget > 0.0001 and _index < _points.size():
		var offset := _points[_index] - global_position
		var distance := offset.length()
		if distance <= 0.001:
			_index += 1
			continue
		var direction := offset / distance
		rotation.y = rotate_toward(rotation.y, atan2(-direction.x, -direction.z), 6.0 * delta)
		var step := minf(distance, budget)
		var before := global_position
		var collision := move_and_collide(direction * step)
		var actual := maxf(0.0, (global_position-before).dot(direction))
		travelled += actual
		_remaining = maxf(0.0, _remaining-actual)
		budget -= step
		if global_position.distance_to(_points[_index]) <= 0.001: _index += 1
		if collision != null: break # Wait; never slide past a target or through a blocker.
	current_speed = travelled / delta
	velocity = Vector3.ZERO if travelled <= 0.0001 else -global_basis.z * current_speed
	if _index >= _points.size():
		is_parked = true
		current_speed = 0.0
		velocity = Vector3.ZERO
		_delay = boarding_delay

func accept_passenger(passenger: Node) -> bool:
	if not is_parked or not passenger.has_method("set_rival"): return false
	if passenger.rival_vehicle != self or _boarded.has(passenger.get_instance_id()): return false
	_boarded[passenger.get_instance_id()] = true
	passenger_count += 1
	return true

func add_intersection(coordinator: Node) -> void:
	_intersections[coordinator.get_instance_id()] = weakref(coordinator)

func remove_intersection(coordinator: Node) -> void:
	_intersections.erase(coordinator.get_instance_id())

func set_traffic_light_stop(should_stop: bool) -> void:
	traffic_light_stop = should_stop

func is_waiting_for_traffic() -> bool:
	return traffic_light_stop or intersection_waiting

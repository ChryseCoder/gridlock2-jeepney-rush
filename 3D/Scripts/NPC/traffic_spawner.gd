extends Node3D

@export var npc_car_scene: PackedScene
@export var traffic_path: Path3D
@export var spawn_interval: float = 4.0
@export var camera: Camera3D
@export_range(0.5, 10.0, 0.1) var minimum_spawn_distance: float = 2.0
@export var enabled := true
@export var require_hidden_exit := false
var spawn_timer: Timer

func _ready() -> void:
	spawn_timer = Timer.new()
	spawn_timer.one_shot = true
	spawn_timer.timeout.connect(_on_timer_timeout)
	add_child(spawn_timer)
	if enabled: _schedule(true)

func _schedule(first: bool = false) -> void:
	var interval := maxf(0.1, spawn_interval * TrafficPopulation.spawn_interval_multiplier)
	# Dephase entrances without polling, while retaining each authored base rate.
	spawn_timer.start(interval * randf_range(0.8, 1.2) if first else interval * randf_range(0.95, 1.05))

func set_enabled(value: bool) -> void:
	enabled = value
	if spawn_timer == null: return
	if enabled: _schedule(true)
	else: spawn_timer.stop()

func _on_timer_timeout() -> void:
	if not enabled: return
	_schedule()
	var request: Dictionary
	if TrafficPopulation.localized_spawning_enabled:
		request = TrafficPopulation.request_local_spawn(traffic_path, camera, npc_car_scene, minimum_spawn_distance)
	else:
		request = TrafficPopulation.request_spawn(traffic_path, camera, npc_car_scene, minimum_spawn_distance, 0, 0.0, require_hidden_exit)
	if request.is_empty():
		return
	var vehicle = npc_car_scene.instantiate()
	if not vehicle is CharacterBody3D or not "spawn_reservation" in vehicle:
		vehicle.free()
		TrafficPopulation.cancel_spawn(request.token)
		return
	vehicle.path_node = traffic_path
	vehicle.spawn_reservation = request.token
	vehicle.require_hidden_exit = require_hidden_exit or TrafficPopulation.localized_spawning_enabled
	add_child(vehicle)
	if not TrafficPopulation.vehicles.has(vehicle.get_instance_id()):
		TrafficPopulation.cancel_spawn(request.token)
		vehicle.queue_free()

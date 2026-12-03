extends Node3D
## Authored queue setup, followed by ordinary traffic. No forced deletion or grants.
@export var source_route_path: NodePath
## Allow this authored setup to occupy a junction; ambient spawning stays excluded.
@export var allow_junction_staging := false
@export var queue_distances := PackedFloat32Array([100.0, 96.0, 92.0])
@export_range(5, 80, 1) var trigger_radius := 35.0
@export_range(0, 60, 1) var hold_seconds := 10.0
@export var vehicle_scene: PackedScene = preload("res://3D/Scenes/Campaign/StagedTrafficVehicle.tscn")
var triggered := false
var released := false
var remaining := 0.0
var _setup_done := false
var staged_vehicles: Array[CharacterBody3D] = []

func _ready() -> void:
	call_deferred("_stage_queue")

func _stage_queue() -> void:
	if _setup_done: return
	_setup_done = true
	var level := get_tree().current_scene
	if level == null: return
	var path := level.get_node_or_null(source_route_path) as Path3D
	var camera := get_viewport().get_camera_3d()
	if path == null or camera == null:
		push_warning("TemporaryTrafficJam needs a valid source route and camera.")
		return
	var points: PackedVector3Array = TrafficPopulation.route_points(path)
	for distance in queue_distances:
		var along := 0.0
		var index := 0
		while index+1 < points.size() and along < distance:
			along += points[index].distance_to(points[index+1])
			index += 1
		var request: Dictionary
		if allow_junction_staging:
			request = TrafficPopulation.request_staged_spawn(path, camera, vehicle_scene, index)
		else:
			request = TrafficPopulation.request_spawn(path, camera, vehicle_scene, 2.0, index)
		if request.is_empty():
			push_warning("Staged queue slot unavailable; no vehicle was forced into place.")
			continue
		var car = vehicle_scene.instantiate()
		car.path_node = path
		car.spawn_reservation = request.token
		car.require_hidden_exit = true
		add_child(car)
		if TrafficPopulation.vehicles.has(car.get_instance_id()): staged_vehicles.append(car)
		else: TrafficPopulation.cancel_spawn(request.token)

func _physics_process(delta: float) -> void:
	if released: return
	if not triggered:
		var player := get_tree().get_first_node_in_group("Player") as Node3D
		if player == null or player.global_position.distance_to(global_position) > trigger_radius: return
		triggered = true
		remaining = hold_seconds
	remaining = maxf(0.0, remaining-delta)
	if remaining <= 0:
		released = true
		for car in staged_vehicles:
			if is_instance_valid(car): car.holding = false

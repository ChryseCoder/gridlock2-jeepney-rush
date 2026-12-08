extends Node3D
## Shared GameMap root. Inherited chapter scenes contain only settings/content links.
@export_range(0, 5) var chapter_number := 0
@export var chapter_title := "Map test"
@export_multiline var opening_dialogue: Array[String] = []
@export_multiline var closing_dialogue: Array[String] = []
@export_range(30, 1800, 10) var countdown_duration := 120.0
@export_range(1, 60) var maximum_npc_vehicles := 40
@export_range(0.1, 10, 0.1) var spawn_interval_multiplier := 1.0
@export var spawning_enabled := true
@export_file("*.tscn") var next_chapter_scene := ""
@export var objectives_scene: PackedScene = preload("res://3D/Scenes/Campaign/Chapter1Objectives.tscn")

@export_group("Chapter Traffic")
## Route names under Traffic&Paths; these full-route entrances stop for this chapter.
@export var disabled_traffic_routes: PackedStringArray = []
## Approved open portions of existing routes: start/end distance in world units.
## A negative end distance means the original endpoint. Authored paths are untouched.
@export var local_traffic_windows: Dictionary = {}
@export_range(2, 60, 1) var local_traffic_interval := 10.0
## Prototype remains off in shipped chapter scenes.
@export var localized_traffic_enabled := false

@export_group("Audio")
@export var background_music: AudioStream
@export_range(-40.0, 6.0, 1.0) var music_volume_db := -12.0
const FeatureSound = preload("res://3D/Scripts/Audio/feature_audio.gd")

func _enter_tree() -> void:
	# Root enters before actor ready/group registration, mission counting and spawners.
	TrafficPopulation.max_vehicles = clampi(maximum_npc_vehicles, 1, 20)
	TrafficPopulation.spawn_interval_multiplier = spawn_interval_multiplier
	TrafficPopulation.spawning_enabled = spawning_enabled
	TrafficPopulation.localized_spawning_enabled = localized_traffic_enabled
	get_node("HUD/Hud").start_time = countdown_duration
	var mission = get_node("MissionManager")
	mission.chapter_number = chapter_number
	mission.chapter_title = chapter_title
	mission.opening_dialogue.assign(opening_dialogue if chapter_number > 0 else [])
	mission.closing_dialogue.assign(closing_dialogue if chapter_number > 0 else [])
	mission.next_level_scene = next_chapter_scene
	if objectives_scene != null:
		var content := objectives_scene.instantiate()
		for section in ["Passengers", "Destinations", "StoryEvents"]:
			var source := content.get_node_or_null(section)
			if source == null: continue
			var target := get_node(section)
			for child in source.get_children():
				child.owner = null
				source.remove_child(child)
				target.add_child(child)
		content.free()

func _ready() -> void:
	_configure_chapter_traffic()
	var music = FeatureSound.create_for(self, background_music, &"Music", true)
	if music != null:
		music.volume_db = music_volume_db
		music.play_feature()
	var ids := {}
	for destination in get_tree().get_nodes_in_group("PassengerDestination"):
		if ids.has(destination.destination_id): push_error("Duplicate destination ID in chapter: %s" % destination.destination_id)
		ids[destination.destination_id] = true
	for passenger in get_tree().get_nodes_in_group("MissionPassengers"):
		if not ids.has(passenger.destination_id): push_error("Missing destination for mission passenger: %s" % passenger.destination_id)

func _configure_chapter_traffic() -> void:
	var traffic := get_node("Traffic&Paths")
	var sources := {}
	for spawner in traffic.find_children("*", "Node3D", true, false):
		if not "traffic_path" in spawner or spawner.traffic_path == null: continue
		var route_name := str(spawner.traffic_path.name)
		sources[route_name] = spawner
		if route_name in disabled_traffic_routes: spawner.set_enabled(false)
	if local_traffic_windows.is_empty(): return
	var locals := Node3D.new()
	locals.name = "ChapterTraffic"
	add_child(locals)
	for route_name in local_traffic_windows:
		if not sources.has(route_name) or not local_traffic_windows[route_name] is Vector2:
			push_warning("Invalid chapter traffic window: %s" % route_name)
			continue
		var source: Node3D = sources[route_name]
		var window: Vector2 = local_traffic_windows[route_name]
		var points: PackedVector3Array = TrafficPopulation.route_points(source.traffic_path)
		var curve := Curve3D.new()
		var distance := 0.0
		for i in points.size():
			if i > 0: distance += points[i].distance_to(points[i-1])
			if distance >= maxf(0.0, window.x) and (window.y < 0 or distance <= window.y):
				curve.add_point(locals.to_local(points[i]))
		if curve.point_count < 2:
			push_warning("Empty chapter traffic window: %s" % route_name)
			continue
		var path := Path3D.new()
		path.name = str(route_name) + "Local"
		path.curve = curve
		locals.add_child(path)
		var entrance = load("res://3D/Scenes/NPC/TrafficSpawner.tscn").instantiate()
		entrance.name = str(route_name) + "Entrance"
		entrance.npc_car_scene = source.npc_car_scene
		entrance.vehicle_scenes.assign(source.vehicle_scenes)
		entrance.vehicle_weights = source.vehicle_weights.duplicate()
		entrance.variety_seed = source.variety_seed
		entrance.traffic_path = path
		entrance.camera = source.camera
		entrance.spawn_interval = local_traffic_interval
		entrance.require_hidden_exit = true
		locals.add_child(entrance)


func prepare_for_reveal() -> void:
	# Initialize the first visible frame without advancing gameplay or the clock.
	var camera := get_node("Camera3D")
	var player := get_node("Player")
	camera.global_position = Vector3(player.global_position.x, camera.height, player.global_position.z)
	camera.reset_physics_interpolation()
	get_node("HUD/Minimap")._process(0.0)
	get_node("HUD/Hud")._process(0.0)
	get_node("HUD/EconomyHUD")._process(0.0)

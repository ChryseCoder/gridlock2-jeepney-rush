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

@export_group("Audio")
@export var background_music: AudioStream
@export_range(-40.0, 6.0, 1.0) var music_volume_db := -12.0
const FeatureSound = preload("res://3D/Scripts/Audio/feature_audio.gd")

func _enter_tree() -> void:
	# Root enters before actor ready/group registration, mission counting and spawners.
	TrafficPopulation.max_vehicles = clampi(maximum_npc_vehicles, 1, 20)
	TrafficPopulation.spawn_interval_multiplier = spawn_interval_multiplier
	TrafficPopulation.spawning_enabled = spawning_enabled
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

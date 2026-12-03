extends Node

const FeatureSound = preload("res://3D/Scripts/Audio/feature_audio.gd")
@export_group("Audio")
@export var completion_sound: AudioStream
@export var failure_sound: AudioStream
@export_group("")
var _completion_audio: AudioStreamPlayer
var _failure_audio: AudioStreamPlayer
@export var mission_failed_window: Control
@export var results_window: Control
@export_group("Economy")
## Optional next level. Leave empty for the single-level prototype.
@export_file("*.tscn") var next_level_scene: String

var chapter_number := 0
var chapter_title := ""
var opening_dialogue: Array[String] = []
var closing_dialogue: Array[String] = []
var _closing_started := false

var mission_failed: bool = false
var mission_completed: bool = false
var remaining_mission_passengers: int = 0
var _initialized := false
# Exits stop the clock; arrivals still control walking/dialogue completion.
var _mission_passenger_total := 0
var _disembarked_mission_passengers := 0

func _ready() -> void:
	_completion_audio = FeatureSound.create_for(self, completion_sound)
	_failure_audio = FeatureSound.create_for(self, failure_sound)
	for sound in [_completion_audio, _failure_audio]:
		if sound != null: sound.process_mode = Node.PROCESS_MODE_ALWAYS
	DialogueManager.cancel_dialogue()
	GameSession.begin_level(chapter_number, chapter_title)
	call_deferred("_initialize_level")

func _initialize_level() -> void:
	var player = get_tree().get_first_node_in_group("Player")
	if player:
		player.fuel = player.max_fuel * GameSession.starting_fuel_multiplier()
	remaining_mission_passengers = get_tree().get_nodes_in_group("MissionPassengers").size()
	_mission_passenger_total = remaining_mission_passengers
	_disembarked_mission_passengers = 0
	_initialized = remaining_mission_passengers > 0
	if not opening_dialogue.is_empty(): DialogueManager.start_dialog(Vector2(24, 24), opening_dialogue)

func passenger_disembarked() -> void:
	if mission_failed or mission_completed or not _initialized:
		return
	_disembarked_mission_passengers += 1
	if _disembarked_mission_passengers >= _mission_passenger_total:
		_stop_mission_countdown()

func _stop_mission_countdown() -> void:
	var mission_timer = get_tree().get_first_node_in_group("MissionTimer")
	if mission_timer:
		mission_timer.stop_countdown()

func passenger_arrived() -> void:
	if mission_failed or mission_completed or not _initialized:
		return
	remaining_mission_passengers = maxi(0, remaining_mission_passengers - 1)
	# Also support arrival notifications from existing scripted objectives.
	if remaining_mission_passengers == 0:
		_stop_mission_countdown()

func _process(_delta: float) -> void:
	if get_tree().paused or not _initialized or mission_failed or mission_completed:
		return
	# Let the final passenger finish walking and any ticket/pursuit resolve.
	if remaining_mission_passengers == 0 and not GameSession.has_active_encounters() and not DialogueManager.is_dialog_active:
		if not _closing_started and not closing_dialogue.is_empty():
			_closing_started = true
			DialogueManager.start_dialog(Vector2(24, 24), closing_dialogue)
			return
		complete_mission()

func complete_mission() -> void:
	if mission_failed or mission_completed or GameSession.has_active_encounters():
		return
	mission_completed = true
	if _completion_audio != null: _completion_audio.play_feature()
	DialogueManager.cancel_dialogue()
	var results := GameSession.finish_level()
	if results_window:
		results_window.show_results(results, next_level_scene)
	get_tree().paused = true

func fail_mission() -> void:
	if mission_failed or mission_completed:
		return
	mission_failed = true
	if _failure_audio != null: _failure_audio.play_feature()
	DialogueManager.cancel_dialogue()
	if mission_failed_window:
		mission_failed_window.show()
	get_tree().paused = true

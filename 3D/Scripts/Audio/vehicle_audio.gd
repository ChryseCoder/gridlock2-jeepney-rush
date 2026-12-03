extends Node3D
## Optional positional audio for NPCs; never changes driving or global random state.
const FeatureSound = preload("res://3D/Scripts/Audio/feature_audio.gd")
@export var engine_sound: AudioStream
@export var horn_sound: AudioStream
@export_range(-60, 6, 1) var engine_volume_db := -26.0
@export_range(-60, 20, 1) var horn_volume_db := 15.0
@export_range(10, 150, 1) var audible_distance := 60.0
@export_range(2, 120, 1) var honk_interval_min := 12.0
@export_range(2, 120, 1) var honk_interval_max := 30.0
@export var honk_only_when_blocked := true
var engine: AudioStreamPlayer3D
var horn: AudioStreamPlayer3D
var _rng := RandomNumberGenerator.new()
var _horn_wait := 0.0
var _sample := 0.0
var _vehicle: CharacterBody3D
func _ready() -> void:
	_vehicle = get_parent() as CharacterBody3D
	_rng.randomize()
	engine = _sound(engine_sound, true, engine_volume_db)
	horn = _sound(horn_sound, false, horn_volume_db)
	_schedule_horn()

func _sound(clip: AudioStream, looping: bool, gain: float) -> AudioStreamPlayer3D:
	if clip == null: return null
	var sound := AudioStreamPlayer3D.new()
	sound.stream = FeatureSound.prepare_stream(clip, looping)
	sound.bus = &"SFX"
	sound.volume_db = gain
	sound.unit_size = 15.0
	sound.max_distance = audible_distance
	add_child(sound)
	return sound

func _schedule_horn() -> void:
	_horn_wait = _rng.randf_range(maxf(2.0, honk_interval_min), maxf(maxf(2.0, honk_interval_min), honk_interval_max))

func _process(delta: float) -> void:
	_horn_wait -= delta
	_sample += delta
	if _sample < 0.25: return
	_sample = 0.0
	var player := get_tree().get_first_node_in_group("Player") as Node3D
	var nearby := player != null and player.global_position.distance_to(global_position) <= audible_distance
	if engine != null:
		if nearby:
			if not engine.playing: engine.play()
			if _vehicle != null:
				engine.pitch_scale = lerpf(0.8, 1.3, clampf(_vehicle.current_speed / maxf(_vehicle.max_speed, 0.1), 0.0, 1.0))
		elif engine.playing: engine.stop()
	if _horn_wait <= 0:
		var blocked: bool = _vehicle != null and _vehicle.is_waiting_for_traffic()
		if nearby and (not honk_only_when_blocked or blocked) and horn != null and not horn.playing:
			horn.play()
		_schedule_horn()

extends AudioStreamPlayer
## Reuses AudioServer buses and native pause/mute behavior. Never sets bus volume.
@export var loop_audio := false
@export var play_on_ready := false
@export_range(0.0, 10.0, 0.05) var trigger_cooldown := 0.0
@export var restart_on_trigger := false
@export_group("Optional Signal Binding")
@export var trigger_node: Node
@export var trigger_signal: StringName
@export var stop_signal: StringName
var _cooldown_left := 0.0
var _source: AudioStream
var _prepared_stream: AudioStream
var _prepared_loop := false

static func create_for(parent: Node, clip: AudioStream, target_bus: StringName = &"SFX", looping: bool = false) -> AudioStreamPlayer:
	if clip == null: return null
	var sound = load("res://3D/Scripts/Audio/feature_audio.gd").new()
	sound.stream = clip
	sound.bus = target_bus
	sound.loop_audio = looping
	parent.add_child(sound)
	return sound

func _ready() -> void:
	var should_play := play_on_ready or autoplay
	autoplay = false
	stop()
	_source = stream
	_prepare()
	if AudioServer.get_bus_index(bus) < 0: bus = &"Master"
	_bind(trigger_signal, play_feature)
	_bind(stop_signal, stop_feature)
	finished.connect(_finished)
	if should_play: play_feature()

func _bind(signal_name: StringName, callback: Callable) -> void:
	if trigger_node == null or signal_name.is_empty(): return
	if not trigger_node.has_signal(signal_name):
		push_warning("FeatureAudio: %s has no signal %s" % [trigger_node.name, signal_name])
		return
	for info in trigger_node.get_signal_list():
		if info.name == signal_name:
			trigger_node.connect(signal_name, callback.unbind(info.args.size()))
			return

func _prepare() -> void:
	_prepared_stream = _playback_stream(_source)
	_prepared_loop = loop_audio
	stream = _prepared_stream

func _playback_stream(clip: AudioStream) -> AudioStream:
	return prepare_stream(clip, loop_audio)

static func prepare_stream(clip: AudioStream, looping: bool) -> AudioStream:
	if clip == null: return null
	# Loop settings belong to this player, never the shared imported audio resource.
	var copy := clip.duplicate()
	if copy is AudioStreamWAV:
		copy.loop_mode = AudioStreamWAV.LOOP_FORWARD if looping else AudioStreamWAV.LOOP_DISABLED
		if looping:
			copy.loop_begin = 0
			copy.loop_end = int(copy.get_length() * copy.mix_rate)
	elif copy is AudioStreamOggVorbis or copy is AudioStreamMP3:
		copy.loop = looping
	return copy

func _process(delta: float) -> void:
	_cooldown_left = maxf(0.0, _cooldown_left - delta)

func play_feature() -> bool:
	if not is_inside_tree() or not can_process() or _cooldown_left > 0.0: return false
	if playing and not restart_on_trigger: return false
	# Support replacing the stream in the Remote Inspector too.
	if stream != _prepared_stream:
		_source = stream
		_prepare()
	elif _prepared_loop != loop_audio:
		_prepare()
	if stream == null: return false
	_cooldown_left = trigger_cooldown
	play()
	return true

func stop_feature() -> void:
	stop()

func _finished() -> void:
	# Fallback for composite/custom streams without a native loop property.
	if loop_audio and can_process(): play()

func _exit_tree() -> void:
	stop()

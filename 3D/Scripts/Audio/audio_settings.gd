extends Node
## AudioServer remains authoritative. UI playback survives scene changes and pause.
const FeatureSound = preload("res://3D/Scripts/Audio/feature_audio.gd")
const SETTINGS_PATH := "user://audio_settings.cfg"
const BUSES := [&"Master", &"Music", &"SFX"]
var _click: AudioStreamPlayer
var _click_source: AudioStream
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		for bus in BUSES:
			var value = config.get_value("volume", bus, null)
			if (value is float or value is int) and is_finite(float(value)):
				_set_bus(bus, float(value))
	get_tree().node_added.connect(_node_added)
	# The initial scene can enter before node_added notifications reach us.
	# Scan once after startup; later buttons continue to use node_added.
	call_deferred("_bind_existing_buttons")

func volume(bus: StringName) -> float:
	var index := AudioServer.get_bus_index(bus)
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(index)), 0.0, 1.0) if index >= 0 else 1.0

func _set_bus(bus: StringName, value: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index >= 0: AudioServer.set_bus_volume_db(index, linear_to_db(clampf(value, 0.0, 1.0)))

func set_volume(bus: StringName, value: float) -> void:
	if bus not in BUSES or not is_finite(value): return
	_set_bus(bus, value)
	var config := ConfigFile.new()
	for name in BUSES: config.set_value("volume", name, volume(name))
	var error := config.save(SETTINGS_PATH)
	if error != OK: push_warning("Could not save audio settings: %s" % error_string(error))

func configure_click(clip: AudioStream) -> void:
	if clip == null or clip == _click_source: return
	_click_source = clip
	if _click == null:
		_click = FeatureSound.create_for(self, clip)
		_click.restart_on_trigger = true
	else:
		_click.stream = clip

func play_click() -> void:
	if _click != null: _click.play_feature()

func _bind_existing_buttons() -> void:
	for button in get_tree().root.find_children("*", "BaseButton", true, false):
		_node_added(button)

func _node_added(node: Node) -> void:
	# button_down precedes scene-changing pressed handlers, including keyboard use.
	if node is BaseButton and not node.button_down.is_connected(play_click):
		node.button_down.connect(play_click)

extends "res://3D/Scripts/Menu/main_menu.gd"
## Run as a startup scene, not a SceneTree script: initial node_added timing differs.
## godot --headless --path . res://tests/test_menu_audio_startup.tscn
var _checks := 0
var _failures := 0

func _ready() -> void:
	super()
	call_deferred("_run_checks")

func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)

func _run_checks() -> void:
	for path in ["VBoxContainer/PlayButton", "VBoxContainer/SettingsButton", "VBoxContainer/ExitButton", "SettingsPanel/VBoxContainer/CloseSetting"]:
		var button := get_node(path) as BaseButton
		_check(button.button_down.is_connected(AudioSettings.play_click), "cold-start click connection: " + path)
		AudioSettings._click.stop_feature()
		button.button_down.emit()
		_check(AudioSettings._click.playing and AudioSettings._click.bus == &"SFX", "cold-start sound playback: " + path)
	$VBoxContainer/SettingsButton.pressed.emit()
	_check(settings_panel.visible, "Settings opens before Play has ever been pressed")
	$SettingsPanel/VBoxContainer/CloseSetting.pressed.emit()
	await get_tree().create_timer(0.24).timeout
	_check(not settings_panel.visible, "Settings closes normally")
	AudioSettings._bind_existing_buttons()
	AudioSettings._bind_existing_buttons()
	_check($VBoxContainer/PlayButton.button_down.get_connections().size() == 1, "startup scanning never duplicates click connections")
	var tutorial := VIDEO_TUTORIAL.instantiate()
	tutorial.video_stream = tutorial_video
	add_child(tutorial)
	AudioSettings._click.stop_feature()
	tutorial.get_node("Skip").button_down.emit()
	_check(AudioSettings._click.playing, "tutorial Skip still receives its click connection")
	tutorial.free()
	var menu: Control = load("res://3D/Scenes/Menu/main_menu.tscn").instantiate()
	add_child(menu)
	AudioSettings._click.stop_feature()
	menu.get_node("VBoxContainer/SettingsButton").button_down.emit()
	_check(AudioSettings._click.playing, "recreated main menu still plays clicks")
	get_tree().paused = true
	AudioSettings._click.stop_feature()
	menu.get_node("VBoxContainer/SettingsButton").button_down.emit()
	_check(AudioSettings._click.playing, "UI click playback still works while paused")
	get_tree().paused = false
	menu.free()
	AudioSettings._click.stop_feature()
	print("MENU AUDIO STARTUP: %d checks; %d failures" % [_checks, _failures])
	# Allow pending audio voices to retire before shutdown.
	await get_tree().create_timer(0.2).timeout
	get_tree().quit(1 if _failures else 0)

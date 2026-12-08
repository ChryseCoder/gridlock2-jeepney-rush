extends Control

@export_file("*.tscn") var game_scene: String
## Assign an Ogg Theora (.ogv) video in the Inspector. Empty skips the intro.
@export var tutorial_video: VideoStream
const Motion = preload("res://3D/Scripts/UI/popup_motion.gd")
var _settings_closing := false
const VIDEO_TUTORIAL := preload("res://3D/Scenes/Menu/VideoTutorial.tscn")
var _starting_game := false
var _tutorial_screen: Control
var _menu_visibility: Dictionary = {}

@export_group("Audio")
@export var menu_music: AudioStream
@export var button_click_sound: AudioStream
@export_range(-40.0, 6.0, 1.0) var music_volume_db := -12.0
const FeatureSound = preload("res://3D/Scripts/Audio/feature_audio.gd")
var _menu_music: AudioStreamPlayer

@onready var settings_panel = $SettingsPanel


func _ready():
	SceneTransitions.transition_failed.connect(_on_transition_failed)
	settings_panel.visibility_changed.connect(_sync_settings_backdrop)
	settings_panel.hide()
	_sync_settings_backdrop()
	_sync_volume_sliders()
	AudioSettings.configure_click(button_click_sound)
	_menu_music = FeatureSound.create_for(self, menu_music, &"Music", true)
	if _menu_music != null:
		_menu_music.volume_db = music_volume_db
		_menu_music.play_feature()


func _sync_settings_backdrop() -> void:
	$SettingsBackdrop.visible = settings_panel.visible
	if settings_panel.visible:
		Motion.reveal($SettingsBackdrop)
	$HelpButton.disabled = settings_panel.visible
	for button in $VBoxContainer.get_children():
		if button is BaseButton:
			button.disabled = settings_panel.visible


func _on_play_button_pressed():
	if _starting_game or $HelpWindow.visible or SceneTransitions.busy:
		return
	_starting_game = true
	DialogueManager.cancel_dialogue()
	GameSession.reset_campaign()
	if _menu_music != null: _menu_music.stop_feature()
	if tutorial_video != null and not GameSession.tutorial_video_seen:
		# Mark on entry so skipping or interrupting cannot cause a replay.
		GameSession.tutorial_video_seen = true
		SceneTransitions.present(_show_tutorial)
	else:
		_enter_game()


func _show_tutorial() -> void:
	for child in get_children():
		if child is CanvasItem:
			_menu_visibility[child] = child.visible
			child.hide()
	_tutorial_screen = VIDEO_TUTORIAL.instantiate()
	_tutorial_screen.video_stream = tutorial_video
	_tutorial_screen.completed.connect(_enter_game)
	add_child(_tutorial_screen)


func _enter_game() -> void:
	if SceneTransitions.busy:
		await SceneTransitions.transition_finished
	var error := SceneTransitions.change_scene(game_scene)
	if error != OK:
		push_error("Could not open game scene: %s" % game_scene)
		_restore_start_menu()


func _on_transition_failed(path: String, _error: int) -> void:
	if path == game_scene or path.is_empty():
		_restore_start_menu()

func _restore_start_menu() -> void:
	if is_instance_valid(_tutorial_screen): _tutorial_screen.queue_free()
	for child in _menu_visibility:
		if is_instance_valid(child): child.visible = _menu_visibility[child]
	_menu_visibility.clear()
	_starting_game = false
	if _menu_music != null: _menu_music.play_feature()

func _on_settings_button_pressed():
	if $HelpWindow.visible or _settings_closing:
		return
	_sync_volume_sliders()
	settings_panel.show()
	Motion.reveal(settings_panel)
	settings_panel.get_node("VBoxContainer/MasterVolume").grab_focus()


func _on_close_setting_pressed():
	if _settings_closing: return
	_settings_closing = true
	$SettingsPanel/VBoxContainer/CloseSetting.disabled = true
	Motion.dismiss($SettingsBackdrop)
	await Motion.dismiss(settings_panel)
	settings_panel.hide()
	_settings_closing = false
	$SettingsPanel/VBoxContainer/CloseSetting.disabled = false
	$VBoxContainer/SettingsButton.grab_focus()


func _on_exit_button_pressed():
	SceneTransitions.quit_game()


func _sync_volume_sliders() -> void:
	for bus in ["Master", "Music", "SFX"]:
		var slider := settings_panel.get_node("VBoxContainer/" + bus + "Volume") as Range
		slider.set_value_no_signal(AudioSettings.volume(bus))

func _on_master_volume_value_changed(value):
	AudioSettings.set_volume(&"Master", value)

func _on_music_volume_value_changed(value):
	AudioSettings.set_volume(&"Music", value)

func _on_sfx_volume_value_changed(value):
	AudioSettings.set_volume(&"SFX", value)


func _on_help_button_pressed() -> void:
	if _starting_game or settings_panel.visible:
		return
	$HelpWindow.open_help($HelpButton, [$HelpButton, $VBoxContainer/PlayButton, $VBoxContainer/SettingsButton, $VBoxContainer/ExitButton])

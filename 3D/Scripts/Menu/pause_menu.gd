extends Control

@export_file("*.tscn") var main_menu_scene: String

@export var mission_failed_window: Control
@export var results_window: Control

func _ready():
	visibility_changed.connect(_sync_pause_layer)
	hide()
	_sync_pause_layer()

func _sync_pause_layer() -> void:
	$PauseLayer.visible = is_visible_in_tree()
	if not is_visible_in_tree():
		$HelpWindow.close_help()


func _process(_delta: float) -> void:
	# End-of-level windows take priority without accidentally unpausing them.
	if is_visible_in_tree() and ((results_window != null and results_window.visible) or (mission_failed_window != null and mission_failed_window.visible)):
		hide()


func pause_game():
	show()
	get_tree().paused = true
	$PauseLayer/PanelContainer/VBoxContainer/ResumeButton.grab_focus()


func resume_game():
	get_tree().paused = false
	hide()


func _on_resume_button_pressed():
	resume_game()


func _on_main_menu_button_pressed():
	DialogueManager.cancel_dialogue()
	get_tree().paused = false
	get_tree().change_scene_to_file(main_menu_scene)

func _unhandled_input(event):
	if event.is_echo() or $HelpWindow.visible:
		return
	if results_window != null and results_window.visible:
		return
	if mission_failed_window != null and mission_failed_window.visible:
		return

	if event.is_action_pressed("pause_game"):
		if get_tree().paused:
			resume_game()
		else:
			pause_game()

func _on_retry_button_pressed():
	DialogueManager.cancel_dialogue()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_help_button_pressed() -> void:
	if not is_visible_in_tree() or (results_window != null and results_window.visible) or (mission_failed_window != null and mission_failed_window.visible):
		return
	$HelpWindow.open_help($PauseLayer/HelpButton, [$PauseLayer/HelpButton, $PauseLayer/PanelContainer/VBoxContainer/ResumeButton, $PauseLayer/PanelContainer/VBoxContainer/RetryButton, $PauseLayer/PanelContainer/VBoxContainer/MainMenuButton])

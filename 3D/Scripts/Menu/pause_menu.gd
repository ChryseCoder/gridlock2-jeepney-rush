extends Control

const Motion = preload("res://3D/Scripts/UI/popup_motion.gd")
var _closing := false

@export_file("*.tscn") var main_menu_scene: String

@export var mission_failed_window: Control
@export var results_window: Control

func _ready():
	visibility_changed.connect(_sync_pause_layer)
	hide()
	_sync_pause_layer()

func _sync_pause_layer() -> void:
	$PauseLayer.visible = is_visible_in_tree()
	if is_visible_in_tree():
		Motion.reveal($PauseLayer/PanelContainer)
		Motion.reveal($PauseLayer/Overlay)
		Motion.reveal($PauseLayer/HelpButton)
	if not is_visible_in_tree():
		$HelpWindow.close_help()


func _process(_delta: float) -> void:
	# End-of-level windows take priority without accidentally unpausing them.
	if is_visible_in_tree() and ((results_window != null and results_window.visible) or (mission_failed_window != null and mission_failed_window.visible)):
		hide()


func pause_game():
	if _closing or SceneTransitions.busy: return
	show()
	get_tree().paused = true
	$PauseLayer/PanelContainer/VBoxContainer/ResumeButton.grab_focus()


func resume_game():
	if _closing: return
	_closing = true
	Motion.dismiss($PauseLayer/Overlay)
	Motion.dismiss($PauseLayer/HelpButton)
	await Motion.dismiss($PauseLayer/PanelContainer)
	hide()
	_closing = false
	if not SceneTransitions.busy and not ((results_window != null and results_window.visible) or (mission_failed_window != null and mission_failed_window.visible)):
		get_tree().paused = false


func _on_resume_button_pressed():
	resume_game()


func _on_main_menu_button_pressed():
	DialogueManager.cancel_dialogue()
	SceneTransitions.change_scene(main_menu_scene, false)

func _unhandled_input(event):
	if event.is_echo() or $HelpWindow.visible or _closing or SceneTransitions.busy:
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
	SceneTransitions.reload_scene()


func _on_help_button_pressed() -> void:
	if _closing or not is_visible_in_tree() or (results_window != null and results_window.visible) or (mission_failed_window != null and mission_failed_window.visible):
		return
	$HelpWindow.open_help($PauseLayer/HelpButton, [$PauseLayer/HelpButton, $PauseLayer/PanelContainer/VBoxContainer/ResumeButton, $PauseLayer/PanelContainer/VBoxContainer/RetryButton, $PauseLayer/PanelContainer/VBoxContainer/MainMenuButton])

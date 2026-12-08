extends Control
const Motion = preload("res://3D/Scripts/UI/popup_motion.gd")

@export_file("*.tscn") var main_menu_scene: String

func _ready() -> void:
	visibility_changed.connect(_animate_open)
	_animate_open()

func _animate_open() -> void:
	if is_visible_in_tree():
		Motion.reveal($Panel)
		Motion.reveal($Backdrop)
		$VBoxContainer.modulate.a = 0
		Motion.reveal($VBoxContainer)


func _on_main_menu_button_pressed():
	DialogueManager.cancel_dialogue()
	SceneTransitions.change_scene(main_menu_scene, false)

func _on_retry_button_pressed():
	DialogueManager.cancel_dialogue()
	SceneTransitions.reload_scene()

extends Control

@export_file("*.tscn") var main_menu_scene: String

func _on_main_menu_button_pressed():
	DialogueManager.cancel_dialogue()
	SceneTransitions.change_scene(main_menu_scene, false)

func _on_retry_button_pressed():
	DialogueManager.cancel_dialogue()
	SceneTransitions.reload_scene()

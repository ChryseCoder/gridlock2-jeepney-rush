extends Area3D
## Nonblocking and local to this level attempt; never changes roads or traffic.
@export var enabled := true
@export_multiline var dialogue_lines: Array[String] = []
var triggered := false
func _ready() -> void:
	body_entered.connect(_on_body_entered)
func _on_body_entered(body: Node) -> void:
	if not enabled or triggered or get_tree().paused or not body.is_in_group("Player") or dialogue_lines.is_empty(): return
	triggered = true
	DialogueManager.start_dialog(Vector2(24, 24), dialogue_lines)

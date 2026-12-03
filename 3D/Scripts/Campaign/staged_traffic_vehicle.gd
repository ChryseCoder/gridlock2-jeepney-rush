extends "res://3D/Scripts/NPC/npc_vehicle_1.gd"
## A staged queue uses normal NPC following/signals after its story hold ends.
var holding := true

func _physics_process(delta: float) -> void:
	if holding:
		current_speed = 0.0
		velocity = Vector3.ZERO
		obstruction_reason = &"story_hold"
		if recovery != null: recovery.update(delta, 0.0)
		return
	super._physics_process(delta)

func is_waiting_for_traffic() -> bool:
	return holding or super.is_waiting_for_traffic()

func _finish_route() -> void:
	super._finish_route()
	# Story exits must not inflate the ambient natural-completion metric.
	if is_queued_for_deletion(): despawn_reason = &"story"

extends "res://3D/Scripts/NPC/passenger.gd"
## Decorative story fare: never boards the player, earns money or changes missions.
var rival_vehicle: CharacterBody3D
func _ready() -> void:
	is_mission_passenger = false
	can_board = false
	legal_pickup = true
	collision_layer = 0 # Neither player nor normal traffic interacts with these bodies.
	super._ready()
	$Area3D.monitoring = false
	$Area3D.monitorable = false
	marker_visual.hide()

func shows_minimap_marker() -> bool:
	return not is_queued_for_deletion()

func set_rival(vehicle: CharacterBody3D) -> void:
	rival_vehicle = vehicle
	vehicle.parked.connect(_start_boarding, CONNECT_ONE_SHOT)

func _start_boarding() -> void:
	walk_to_jeepney(rival_vehicle)

func walk_to_jeepney(target_jeepney: CharacterBody3D) -> void:
	if target_jeepney != rival_vehicle or not is_instance_valid(rival_vehicle) or not rival_vehicle.is_parked: return
	super.walk_to_jeepney(target_jeepney)
	marker_visual.hide()

func board_jeepney() -> void:
	if not walking or not is_instance_valid(rival_vehicle): return
	if rival_vehicle.accept_passenger(self):
		walking = false
		velocity = Vector3.ZERO
		queue_free()

func _on_area_3d_body_entered(_body: Node) -> void:
	pass
func _on_area_3d_body_exited(_body: Node) -> void:
	pass

extends Camera3D

@export var target: Node3D
@export var height: float = 10.0
@export var follow_speed: float = 5.0

# Controlled together with the minimap by its M toggle.
var follow_player_heading := false
var _fixed_basis: Basis

func _ready() -> void:
	_fixed_basis = global_basis

func _physics_process(delta: float) -> void:
	if not target:
		return

	var desired_position = Vector3(
		target.global_position.x,
		height,
		target.global_position.z
	)

	global_position = global_position.lerp(
		desired_position,
		follow_speed * delta
	)

	# Rotate the authored top-down view around world up, keeping its pitch.
	global_basis = Basis(Vector3.UP, target.global_rotation.y) * _fixed_basis if follow_player_heading else _fixed_basis

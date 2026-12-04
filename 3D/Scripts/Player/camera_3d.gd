extends Camera3D

@export var target: Node3D
@export var height: float = 10.0
@export var follow_speed: float = 5.0

@export_group("Rotation")
@export var follow_player_heading := false
## Approximate time to complete 95% of a heading change. Smoothing is always active.
@export_range(0.1, 2.0, 0.05) var rotation_response_seconds := 0.4
var _heading := 0.0
var _fixed_basis: Basis

func _ready() -> void:
	_fixed_basis = global_basis

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_camera_rotation") and not event.is_echo():
		follow_player_heading = not follow_player_heading
		get_viewport().set_input_as_handled()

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
	var wanted_heading := target.global_rotation.y if follow_player_heading else 0.0
	_heading = wrapf(lerp_angle(_heading, wanted_heading, 1.0 - exp(-3.0 * delta / rotation_response_seconds)), -PI, PI)
	if absf(angle_difference(_heading, wanted_heading)) < 0.0001:
		_heading = wanted_heading
	global_basis = Basis(Vector3.UP, _heading) * _fixed_basis

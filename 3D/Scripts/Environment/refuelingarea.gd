extends Area3D

@export_range(0.0, 100.0, 1.0)
var refuel_rate: float = 10.0

## Centavos per fuel unit: 200 = ₱2 per unit (₱20/sec at the default rate).
@export_range(1, 10000, 1) var price_per_fuel_unit: int = 200


@export_group("Audio")
@export var refueling_sound: AudioStream
@export_range(-40.0, 6.0, 1.0) var refueling_volume_db := -10.0
const FeatureSound = preload("res://3D/Scripts/Audio/feature_audio.gd")
var _audio: AudioStreamPlayer
var _last_purchase_frame := -10

func _ready() -> void:
	_audio = FeatureSound.create_for(self, refueling_sound, &"SFX", true)
	if _audio != null: _audio.volume_db = refueling_volume_db
	add_to_group("RefuelingAreas")


func try_refuel(vehicle: CharacterBody3D, delta: float) -> bool:
	if get_tree().paused or not monitoring or delta <= 0.0:
		return false

	if not (
		vehicle.is_in_group("Player")
		or vehicle.is_in_group("player")
	):
		return false

	if not overlaps_body(vehicle) or not vehicle.has_method("refuel"):
		return false

	var purchased := GameSession.buy_fuel(vehicle, refuel_rate * delta, price_per_fuel_unit) > 0.0
	if purchased:
		_last_purchase_frame = Engine.get_physics_frames()
		if _audio != null: _audio.play_feature()
	return purchased

func _physics_process(_delta: float) -> void:
	if _audio != null and Engine.get_physics_frames() - _last_purchase_frame > 1:
		_audio.stop_feature()

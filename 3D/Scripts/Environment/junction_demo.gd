extends Node3D
## Run TrafficJunctionTest.tscn directly: north/south priority, east/west yield.
func _ready() -> void:
	var car_scene := load("res://3D/Scenes/NPC/npc_vehicle_1.tscn") as PackedScene
	var routes := [
		[Vector3(-1, 2.3, -20), Vector3(-1, 2.3, 20)],
		[Vector3(-20, 2.3, 1), Vector3(20, 2.3, 1)]
	]
	for points in routes:
		var path := Path3D.new()
		path.curve = Curve3D.new()
		for point in points:
			path.curve.add_point(point)
		add_child(path)
		var car = car_scene.instantiate()
		car.path_node = path
		add_child(car)

extends SceneTree

var failures := 0
var checks := 0
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var map = load("res://3D/Scenes/HUD/minimap.tscn").instantiate()
	map.map_clip = map.get_node("MapClip")
	map.map_content = map.get_node("MapClip/MapContent")
	map.map_texture = map.get_node("MapClip/MapContent/MapTexture")
	map.player_marker = map.get_node("PlayerMarker")
	root.add_child(map)
	map.set_process(false)
	var marker: Control = map.player_marker
	marker.pivot_offset = marker.size / 2.0
	for transformed in [false, true]:
		if transformed:
			map.position = Vector2(35, 70)
			map.scale = Vector2(1.25, 0.9)
			map.map_clip.position = Vector2(15, 8)
			marker.scale = Vector2(1.2, 0.8)
		for zoom in [1.0, 2.0, 3.5, 4.0, 5.0]:
			map.map_content.scale = Vector2.ONE * zoom
			for angle in [0.0, PI / 4, PI / 2, PI, -PI / 2]:
				marker.rotation = angle
				for point in [Vector2.ZERO, Vector2(635, 0), Vector2(0, 635), Vector2(635, 635), Vector2(-50, 300), Vector2(700, 300)]:
					map._position_player_marker(point)
					var relative: Transform2D = map.map_clip.get_global_transform().affine_inverse() * marker.get_global_transform()
					for corner in [Vector2.ZERO, Vector2(marker.size.x, 0), marker.size, Vector2(0, marker.size.y)]:
						checks += 1
						var p: Vector2 = relative * corner
						if p.x < 7.99 or p.y < 7.99 or p.x > 212.01 or p.y > 212.01:
							failures += 1
		# Interior mapping must not gain a heading-dependent offset.
		map.map_content.scale = Vector2.ONE
		map.map_content.position = Vector2.ZERO
		map.map_texture.position = Vector2.ZERO
		for angle in [0.0, PI/2, PI, -PI/2]:
			marker.rotation = angle
			map._position_player_marker(Vector2(110, 110))
			var relative: Transform2D = map.map_clip.get_global_transform().affine_inverse() * marker.get_global_transform()
			checks += 1
			if (relative * (marker.size / 2.0)).distance_to(Vector2(110, 110)) > 0.001:
				failures += 1
	map.free()
	print("MINIMAP BOUNDS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

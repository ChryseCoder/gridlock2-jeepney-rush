extends SceneTree

var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)
	else:
		print("PASS: ", message)

func _initialize() -> void:
	call_deferred("run")

func wall(parent: Node3D, z: float, ignored: bool) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position.z = z
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10, 10, 0.3)
	collision.shape = box
	body.add_child(collision)
	if ignored:
		body.add_to_group("NPCIgnoredBarriers")
	parent.add_child(body)
	return body

func run() -> void:
	Engine.time_scale = 3.0
	var level := Node3D.new()
	root.add_child(level)
	current_scene = level
	var boundary := wall(level, -8, true)
	wall(level, -40, false)
	var path := Path3D.new()
	path.curve = Curve3D.new()
	path.curve.add_point(Vector3.ZERO)
	path.curve.add_point(Vector3(0, 0, -100))
	level.add_child(path)
	var npc = load("res://3D/Scenes/NPC/npc_vehicle_1.tscn").instantiate()
	npc.path_node = path
	level.add_child(npc)
	for i in 250:
		await physics_frame
	check(npc.get_collision_exceptions().has(boundary), "NPC physical body excludes the marked boundary")
	check(npc.global_position.z < -10, "NPC sensor and body allow passage through the invisible barrier")
	check(npc.global_position.z > -39 and npc.current_speed < 0.1, "ordinary obstacles still stop the NPC")
	var player = load("res://3D/Scenes/Player/Player.tscn").instantiate()
	level.add_child(player)
	player.set_physics_process(false)
	var hit_boundary := false
	for i in 100:
		await physics_frame
		player.velocity = Vector3(0, 0, -5)
		player.move_and_slide()
		for k in player.get_slide_collision_count():
			if player.get_slide_collision(k).get_collider() == boundary:
				hit_boundary = true
	check(hit_boundary and player.global_position.z > -8, "the same invisible barrier still blocks the player")
	level.free()
	print("BOUNDARY CHECKS: 4; FAILURES: ", failures)
	quit(1 if failures else 0)

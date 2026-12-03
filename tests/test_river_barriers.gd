extends SceneTree
## Actual jeepney shape sweeps and NPC traversal against the authored river barriers.
var checks := 0
var failures := 0
var player: CharacterBody3D
var barriers: Node3D

func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("PASS: ", message)
	else:
		failures += 1
		push_error(message)

func blocked(a: Vector3, b: Vector3, heading := 0.0) -> bool:
	var pose := player.global_transform
	pose.basis = Basis(Vector3.UP, heading) * pose.basis
	pose.origin = a
	# Sweep the actual jeepney shape. Unlike body_test_motion, cast_motion
	# still checks the bank when the starting pose overlaps a nearby bridge rail.
	var collision: CollisionShape3D = player.get_node("CollisionShape3D")
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collision.shape
	query.transform = pose * collision.transform
	query.motion = b-a
	query.collision_mask = player.collision_mask
	query.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.cast_motion(query)[0] < 0.999

func run() -> void:
	create_timer(30).timeout.connect(func(): push_error("River barrier test timed out"); quit(1))
	Engine.time_scale = 3
	var level := Node3D.new()
	root.add_child(level)
	current_scene = level
	barriers = load("res://3D/Scenes/Environment/RiverBarriers.tscn").instantiate()
	level.add_child(barriers)
	player = load("res://3D/Scenes/Player/Player.tscn").instantiate()
	level.add_child(player)
	player.set_physics_process(false)
	await physics_frame
	await physics_frame
	check(barriers.get_node("NorthBank").get_child_count() > 0 and barriers.get_node("SouthBank").get_child_count() > 0, "both banks have invisible collision shapes")
	check(barriers.find_children("*", "MeshInstance3D", true, false).is_empty(), "barriers have no visible geometry")
	var tagged := true
	for body in barriers.find_children("*", "StaticBody3D", true, false):
		tagged = tagged and body.is_in_group("NPCIgnoredBarriers")
	check(tagged, "all bank and bridge barriers reuse the NPC exception group")
	# Check the entire authored chain, including joins, from both sides.
	for bank_name in ["NorthBank", "SouthBank"]:
		var bank := barriers.get_node(bank_name)
		var all_segments_block := true
		for shape: CollisionShape3D in bank.get_children():
			var center := shape.global_position
			center.y = 2.3
			var normal := shape.global_basis.z.normalized()
			var forward := blocked(center + normal*5, center-normal*5)
			var backward := blocked(center - normal*5, center+normal*5)
			if not forward or not backward:
				print("Unblocked sweep: ", shape.get_path(), " center=", center, " forward=", forward, " backward=", backward)
			all_segments_block = all_segments_block and forward and backward
		check(all_segments_block, "%s stops the real jeepney across every segment" % bank_name)
	# Independent map samples, away from bridge openings (x, north z, south z).
	for sample in [Vector3(-410,-315.16,-301.49), Vector3(-300,-296.25,-282.14), Vector3(-260,-275.69,-261.18), Vector3(-190,-190.73,-176.59), Vector3(-120,-171.67,-157.68), Vector3(0,-153.36,-139.49), Vector3(140,-133.75,-119.83), Vector3(220,-130.29,-116.41), Vector3(340,-122.50,-109.12), Vector3(430,-115.34,-101.46)]:
		check(blocked(Vector3(sample.x,2.3,sample.y-5), Vector3(sample.x,2.3,sample.y+5)) and blocked(Vector3(sample.x,2.3,sample.z+5),Vector3(sample.x,2.3,sample.z-5)), "both riverbanks stop cross-bank driving at x=%d" % sample.x)
	# Centerlines and both lanes of every actual road crossing remain open.
	for bridge in [Vector3(-347,-322,-291),Vector3(-71,-174,-140),Vector3(81,-150,-120),Vector3(263,-139,-105),Vector3(391,-125,-94)]:
		var clear := true
		for lane_offset in [-1.5, 0.0, 1.5]:
			var a := Vector3(bridge.x + lane_offset,2.3,bridge.y)
			var b := Vector3(bridge.x + lane_offset,2.3,bridge.z)
			clear = clear and not blocked(a,b) and not blocked(b,a)
		check(clear, "bridge road remains open in both directions at x=%d" % bridge.x)
	var tabuco_a := Vector3(-254,2.3,-225)
	var tabuco_b := Vector3(-208,2.3,-225)
	var tabuco_clear := true
	for lane_offset in [-2.0, 0.0, 2.0]:
		var offset := Vector3(0,0,lane_offset)
		tabuco_clear = tabuco_clear and not blocked(tabuco_a+offset, tabuco_b+offset, PI/2) and not blocked(tabuco_b+offset,tabuco_a+offset, PI/2)
	check(tabuco_clear, "Tabuco bridge remains open in both directions and lanes")
	for bridge in barriers.get_node("BridgeRails").get_children():
		var protected := true
		for rail: CollisionShape3D in bridge.get_children():
			var center := rail.global_position
			center.y = 2.3
			var normal := rail.global_basis.z.normalized()
			protected = protected and blocked(center+normal*4,center-normal*4)
		check(protected, "%s side rails prevent driving off the bridge" % bridge.name)
	# Also exercise real CharacterBody movement, not just physics shape queries.
	for bank_z in [-133.75, -119.83]:
		player.global_position = Vector3(140, 2.3, bank_z-5)
		await physics_frame
		var hit_bank := false
		for i in 50:
			var hit := player.move_and_collide(Vector3(0, 0, 0.2))
			if hit:
				hit_bank = hit.get_collider().is_in_group("NPCIgnoredBarriers")
				break
		check(hit_bank and player.global_position.z < bank_z, "actual jeepney movement collides with the bank at z=%.2f" % bank_z)
	player.global_position = Vector3.ZERO
	# NPCs must still traverse an otherwise blocked bank, physically and in sensors.
	var path := Path3D.new()
	path.curve = Curve3D.new()
	path.curve.add_point(Vector3(0,2.3,-175))
	path.curve.add_point(Vector3(0,2.3,-110))
	level.add_child(path)
	var npc = load("res://3D/Scenes/NPC/npc_vehicle_1.tscn").instantiate()
	npc.path_node = path
	level.add_child(npc)
	check(npc.get_collision_exceptions().has(barriers.get_node("NorthBank")) and npc.get_collision_exceptions().has(barriers.get_node("SouthBank")), "NPC body excludes the added riverbanks")
	for i in 280:
		if not is_instance_valid(npc) or npc.global_position.z > -135: break
		await physics_frame
	check(not is_instance_valid(npc) or npc.global_position.z > -135, "NPC sensing and movement ignore the riverbank barrier")
	level.free()
	print("RIVER BARRIER CHECKS: %d; FAILURES: %d" % [checks, failures])
	quit(1 if failures else 0)

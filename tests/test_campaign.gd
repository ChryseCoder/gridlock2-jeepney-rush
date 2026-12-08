extends SceneTree
var checks := 0
var failures := 0
var session: Node
var dialogue: Node
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("PASS: ", message)
	else:
		failures += 1
		push_error(message)
func frames(n: int) -> void:
	for i in n: await physics_frame
func run() -> void:
	create_timer(90).timeout.connect(func(): push_error("Campaign test timed out"); quit(1))
	session = root.get_node("GameSession")
	dialogue = root.get_node("DialogueManager")
	Engine.time_scale = 3
	session.reset_campaign()
	session.tutorial_video_seen = true
	change_scene_to_file("res://3D/Scenes/Campaign/Chapter1.tscn")
	await scene_changed
	while root.get_node("SceneTransitions").busy: await process_frame
	await frames(3)
	var chapter = current_scene
	check(chapter.chapter_number == 1 and root.get_node("TrafficPopulation").max_vehicles == clampi(chapter.maximum_npc_vehicles, 1, 20), "Chapter 1 config applies before simulation")
	check(chapter.get_node("MissionManager").remaining_mission_passengers == 2, "only the chapter's two passengers are counted")
	check(dialogue.is_dialog_active and dialogue.dialog_lines[0] == chapter.opening_dialogue[0], "opening dialogue survives mission initialization")
	var original_cash: int = session.cash
	session.award_fare()
	session.fines = 30000
	session.violation_points = 2
	reload_current_scene()
	await scene_changed
	while root.get_node("SceneTransitions").busy: await process_frame
	await frames(3)
	check(session.cash == original_cash and session.violation_points == 0 and session.fines == 0 and session.campaign_history.is_empty(), "failed retry restores opening ledger and cannot add history")
	var total_delivered := 0
	for number in range(1,6):
		chapter = current_scene
		chapter.get_node("Player").set_physics_process(false)
		var mission = chapter.get_node("MissionManager")
		check(chapter.chapter_number == number and session.chapter_number == number, "chapter order and session metadata: %d" % number)
		check(root.get_node("TrafficPopulation").max_vehicles == clampi(chapter.maximum_npc_vehicles, 1, 20), "configured traffic cap: %d" % number)
		root.get_node("TrafficPopulation").spawning_enabled = false
		var ids := {}
		for dest in get_nodes_in_group("PassengerDestination"): ids[dest.destination_id] = ids.get(dest.destination_id,0)+1
		check(ids.values().all(func(v): return v == 1), "destination IDs are unique: %d" % number)
		var required := get_nodes_in_group("MissionPassengers").size()
		check(required > 0 and mission.remaining_mission_passengers == required, "other chapter passengers are absent: %d" % number)
		if number == 4:
			check(get_nodes_in_group("MinimapPassengers").size() == 2 and get_nodes_in_group("PassengerDestination").any(func(d): return d.legal_dropoff), "illegal request is optional and a mandatory legal trip remains")
		if number == 5:
			check(session.cash == 0 and chapter.get_node("Player").fuel == 75, "final chapter starts with the existing penalty and zero cash")
			var player = chapter.get_node("Player")
			var destination = get_nodes_in_group("PassengerDestination")[0]
			check(player.global_position.distance_to(destination.global_position) < 40 and destination.legal_dropoff, "final trip is short and needs neither fuel purchase nor illegal stop")
		# Exercise arrival-based completion, not a direct complete_mission shortcut.
		dialogue.cancel_dialogue()
		for i in required:
			session.award_fare()
			mission.passenger_arrived()
			total_delivered += 1
		mission._process(0)
		check(not mission.mission_completed and dialogue.is_dialog_active, "closing dialogue gates completion: %d" % number)
		mission._process(0)
		check(not mission.mission_completed, "closing dialogue is not cancelled by progression: %d" % number)
		dialogue.cancel_dialogue()
		if number == 4:
			session.fines = 30000
			session.tickets = 1
			session.violation_points = 1
		mission._process(0)
		check(mission.mission_completed and paused and session.campaign_history.size() == number, "successful settlement adds one history entry: %d" % number)
		session.finish_level()
		mission.complete_mission()
		check(session.campaign_history.size() == number, "duplicate settlement is harmless: %d" % number)
		var results = chapter.get_node("HUD/LevelResults")
		if number < 5:
			var cash: int = session.cash
			results._on_next_pressed()
			await scene_changed
			while root.get_node("SceneTransitions").busy: await process_frame
			await frames(3)
			check(session.cash == cash and session.tutorial_video_seen, "next chapter carries wallet and tutorial memory: %d" % number)
		else:
			check(results._campaign_final and results.next_button.text == "Main menu", "Chapter 5 shows campaign summary instead of Drive again")
			var summary: Dictionary = session.campaign_summary()
			check(summary.delivered == total_delivered and summary.chapters == 5 and summary.violation_points == 1 and summary.paid_fines > 0 and summary.unpaid_fines > 0, "ending aggregates fares, deliveries, fines and penalty shortfalls")
			results._on_next_pressed()
			await scene_changed
			while root.get_node("SceneTransitions").busy: await process_frame
			check(current_scene.name == "MainMenu" and not paused, "ending returns to the main menu")
	# The trigger ignores NPCs and fires once per attempt.
	var trigger = load("res://3D/Scenes/Campaign/StoryTrigger.tscn").instantiate()
	current_scene.add_child(trigger)
	trigger.dialogue_lines.assign(["A roadside story."])
	var npc := Node3D.new()
	current_scene.add_child(npc)
	trigger._on_body_entered(npc)
	check(not trigger.triggered, "story triggers filter out NPCs")
	npc.add_to_group("Player")
	trigger._on_body_entered(npc)
	trigger._on_body_entered(npc)
	check(trigger.triggered and dialogue.is_dialog_active and dialogue.dialogue_queue.is_empty(), "story trigger queues exactly once for the player")
	var fresh = load("res://3D/Scenes/Campaign/StoryTrigger.tscn").instantiate()
	check(not fresh.triggered, "fresh level attempt resets story triggers")
	fresh.free()
	session.reset_campaign()
	check(session.campaign_history.is_empty() and session.cash == 10000 and session.violation_points == 0 and session.tutorial_video_seen, "new campaign clears history while retaining tutorial session memory")
	change_scene_to_file("res://3D/Scenes/World/GameMap.tscn")
	await scene_changed
	while root.get_node("SceneTransitions").busy: await process_frame
	await frames(3)
	check(current_scene.chapter_number == 0 and current_scene.get_node("MissionManager").remaining_mission_passengers == 2 and root.get_node("TrafficPopulation").max_vehicles == 20, "direct GameMap testing retains ordinary objectives with safe default cap")
	check(not dialogue.is_dialog_active, "direct map testing does not start campaign dialogue")
	# Real Chapter 5 manifest -> fare -> spawned walker -> entry-point notification.
	session.reset_campaign()
	session.cash = 0
	session.pending_fuel_penalty = true
	change_scene_to_file("res://3D/Scenes/Campaign/Chapter5.tscn")
	await scene_changed
	while root.get_node("SceneTransitions").busy: await process_frame
	await frames(3)
	chapter = current_scene
	var mission = chapter.get_node("MissionManager")
	mission.set_process(false)
	var player = chapter.get_node("Player")
	player.set_physics_process(false)
	root.get_node("TrafficPopulation").spawning_enabled = false
	dialogue.cancel_dialogue()
	var passenger = get_nodes_in_group("MissionPassengers")[0]
	passenger.jeepney = player
	passenger.walking = true
	passenger.board_jeepney()
	await frames(1)
	check(player.passenger_count == 1 and player.passengers[0].arrival_dialogue.size() == 1, "boarding preserves configured arrival dialogue in the manifest")
	var destination = get_nodes_in_group("PassengerDestination")[0]
	var exit_target: Vector3 = destination.entry_point.global_position + Vector3(1, 0, 0)
	exit_target.y = player.global_position.y
	player.global_position += exit_target - player.get_node("PassengerExitPoint").global_position
	player.release_passengers(destination)
	for i in 120:
		if mission.remaining_mission_passengers == 0: break
		await frames(1)
	check(player.passenger_count == 0 and session.delivered == 1 and session.cash == 1500 and mission.remaining_mission_passengers == 0, "zero-cash final fare pays once and actually walks to the entry point")
	check(dialogue.is_dialog_active, "boarding/arrival story dialogue uses the existing queue")
	print("CAMPAIGN CHECKS: %d; FAILURES: %d" % [checks,failures])
	quit(1 if failures else 0)

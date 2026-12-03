extends SceneTree
## Real manifests, passenger exits, HUD and mission lifecycle in an isolated level.
var checks := 0
var failures := 0
var level: Node3D
var player: CharacterBody3D
var hud: Control
var mission: Node
var waiting: Array[Node] = []

func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("PASS: ", message)
	else:
		failures += 1
		push_error(message)

func frames(count: int) -> void:
	for i in count: await physics_frame

func setup(required: int) -> void:
	level = Node3D.new()
	root.add_child(level)
	current_scene = level
	player = load("res://3D/Scenes/Player/Player.tscn").instantiate()
	player.passenger_scene = load("res://3D/Scenes/NPC/Passenger.tscn")
	level.add_child(player)
	player.set_physics_process(false)
	waiting.clear()
	for i in required:
		var passenger = load("res://3D/Scenes/NPC/Passenger.tscn").instantiate()
		passenger.position = Vector3(100 + i * 10, 0, 100)
		level.add_child(passenger)
		passenger.set_physics_process(false)
		waiting.append(passenger)
	hud = load("res://3D/Scenes/HUD/HUD.tscn").instantiate()
	level.add_child(hud)
	hud.set_process(false)
	hud.start_countdown(100)
	mission = load("res://3D/Scripts/Mission/mission_manager.gd").new()
	mission.add_to_group("MissionManager")
	mission.closing_dialogue.assign(["The run is finished. Take your time reading this."])
	level.add_child(mission)
	mission.set_process(false)
	await frames(3)

func destination(id: StringName) -> Area3D:
	var area = load("res://3D/Scenes/NPC/PassengerDestination.tscn").instantiate()
	area.destination_id = id
	area.position = Vector3(30, 0, 30)
	level.add_child(area)
	area.set_physics_process(false)
	return area

func board(index: int, id: StringName) -> void:
	var passenger = waiting[index]
	passenger.destination_id = id
	passenger.jeepney = player
	passenger.walking = true
	passenger.board_jeepney()

func run() -> void:
	create_timer(30).timeout.connect(func(): push_error("Drop-off test timed out"); quit(1))
	Engine.time_scale = 4
	var session = root.get_node("GameSession")
	var dialogue = root.get_node("DialogueManager")
	session.reset_campaign()
	await setup(3)
	var first := destination(&"A")
	var last := destination(&"B")
	board(0, &"A")
	board(1, &"A")
	await player.release_passengers(first)
	check(is_equal_approx(hud.time_left, 130), "two passengers at one stop earn one +30s bonus")
	check(session.delivered == 2 and session.earnings == 3000, "each passenger still earns the full fare")
	check(hud.running and player.passenger_count == 0, "an empty jeepney does not freeze the clock with a required passenger still waiting")
	await player.release_passengers(first)
	check(is_equal_approx(hud.time_left, 130), "empty or repeated drop-off calls award no bonus")
	# An additional trip to the same destination is a separate unloading stop.
	player.add_passenger(&"A", {}, false)
	await player.release_passengers(first)
	check(is_equal_approx(hud.time_left, 160), "a later trip to the same destination earns its own bonus")
	check(hud.running, "optional passengers do not exhaust the mission quota")
	board(2, &"B")
	player.release_passengers(last)
	check(player.passenger_count == 0 and not hud.running, "the final required exit freezes the clock immediately")
	check(is_equal_approx(hud.time_left, 190) and hud.delta_label.text == "+30s", "final drop-off bonus is included and displayed before freezing")
	check(mission.remaining_mission_passengers > 0 and not mission.mission_completed, "final walkers and dialogue still gate mission completion")
	hud._process(600)
	check(is_equal_approx(hud.time_left, 190) and not mission.mission_failed, "walking and closing dialogue cannot drain the frozen countdown")
	check(not hud.apply_penalty(&"collision") and hud.add_time(30) == 0, "a finished run cannot change the clock or overwrite its final bonus")
	await create_timer(0.7).timeout
	dialogue.cancel_dialogue()
	for actor in get_nodes_in_group("MinimapPassengers"):
		if actor.walking_to_destination: actor.reach_destination()
	mission._process(0)
	check(dialogue.is_dialog_active and not mission.mission_completed and not hud.running, "closing dialogue opens while the countdown remains stopped")
	dialogue.cancel_dialogue()
	mission._process(0)
	check(mission.mission_completed and paused, "results still appear after closing dialogue finishes")
	paused = false
	level.free()
	await frames(1)
	await setup(2)
	var shared := destination(&"Shared final stop")
	board(0, &"Shared final stop")
	board(1, &"Shared final stop")
	player.release_passengers(shared)
	check(hud.running and player.passenger_count == 1 and is_equal_approx(hud.time_left, 130), "a shared final stop keeps timing until its last passenger steps out")
	player.release_passengers(shared)
	check(is_equal_approx(hud.time_left, 130), "reentrant unloading calls cannot duplicate the stop bonus")
	await create_timer(1.3).timeout
	check(not hud.running and player.passenger_count == 0 and is_equal_approx(hud.time_left, 130), "the shared final stop freezes with exactly one bonus")
	level.free()
	await frames(1)
	await setup(1)
	check(hud.running and is_equal_approx(hud.time_left, 100), "a new level attempt restarts the countdown")
	check(mission._disembarked_mission_passengers == 0 and mission._mission_passenger_total == 1, "new attempts reset the mission exit count")
	# Legacy/scripted arrival notifications also stop the countdown.
	mission.passenger_arrived()
	check(not hud.running, "arrival-only objectives also freeze the completed run")
	level.free()
	print("DROPOFF BALANCE CHECKS: %d; FAILURES: %d" % [checks, failures])
	quit(1 if failures else 0)

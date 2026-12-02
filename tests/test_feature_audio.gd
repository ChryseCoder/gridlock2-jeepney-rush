extends SceneTree
class Emitter extends Node:
	signal event_with_arguments(value: int, message: String)
	signal stop_event(value: int)
var checks := 0
var failures := 0
const AUDIO = preload("res://3D/Scripts/Audio/feature_audio.gd")
const CLIP = preload("res://3D/Assets/Audio/enforcer_whistle.wav")
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("PASS: ", message)
	else:
		failures += 1
		push_error(message)
func frames(n: int) -> void:
	for i in n: await process_frame
func run() -> void:
	create_timer(30).timeout.connect(func(): push_error("Audio test timed out"); quit(1))
	var fixture := Node.new()
	root.add_child(fixture)
	current_scene = fixture
	var master := AudioServer.get_bus_index("Master")
	var sfx := AudioServer.get_bus_index("SFX")
	var music := AudioServer.get_bus_index("Music")
	check(master >= 0 and sfx >= 0 and music >= 0, "existing Master/Music/SFX bus layout is reused")
	check(AUDIO.create_for(fixture,null) == null, "empty slots allocate no sound players")
	var source_loop: int = CLIP.loop_mode
	var sound = AUDIO.create_for(fixture,CLIP,&"SFX",true)
	check(sound.stream != CLIP and sound.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and CLIP.loop_mode == source_loop, "loop configuration is instance-local and leaves imported audio unchanged")
	check(sound.play_feature() and sound.playing and sound.bus == &"SFX", "assigned feature stream plays on the SFX bus")
	check(not sound.play_feature(), "repeated requests do not restart an already-playing engine/refuel loop")
	sound.stop_feature()
	check(not sound.playing, "stop immediately ends playback")
	sound.trigger_cooldown = 0.5
	check(sound.play_feature(), "first trigger starts the cooldown")
	sound.stop_feature()
	check(not sound.play_feature(), "cooldown prevents repeated one-shot spam")
	sound._process(.6)
	check(sound.play_feature(), "sound becomes available after cooldown")
	var original_volume := AudioServer.get_bus_volume_db(sfx)
	AudioServer.set_bus_volume_db(sfx,-20)
	AudioServer.set_bus_mute(sfx,true)
	var second = AUDIO.create_for(fixture,CLIP)
	check(AudioServer.get_bus_volume_db(sfx) == -20 and AudioServer.is_bus_mute(sfx) and second.bus == &"SFX", "creating sounds respects current mixer volume and mute")
	AudioServer.set_bus_volume_db(sfx,original_volume)
	AudioServer.set_bus_mute(sfx,false)
	var bound = AUDIO.new()
	bound.stream = CLIP
	var emitter := Emitter.new()
	fixture.add_child(emitter)
	bound.trigger_node = emitter
	bound.trigger_signal = &"event_with_arguments"
	bound.stop_signal = &"stop_event"
	fixture.add_child(bound)
	emitter.event_with_arguments.emit(42,"ignored payload")
	check(bound.playing,"Inspector signal binding safely handles signal arguments")
	emitter.stop_event.emit(42)
	check(not bound.playing,"Inspector stop signal ends playback")
	paused = true
	await frames(2)
	check(not second.play_feature(), "world sounds cannot be triggered while the world is paused")
	var ui = AUDIO.create_for(fixture,CLIP)
	ui.process_mode = Node.PROCESS_MODE_ALWAYS
	check(ui.play_feature(), "results/menu sounds can play when configured to process while paused")
	paused = false
	var count := fixture.get_child_count()
	for i in 100: sound.play_feature()
	check(fixture.get_child_count() == count, "repeated triggers reuse players rather than growing the scene tree")
	fixture.free()
	current_scene = null
	await frames(2)
	check(not is_instance_valid(sound) and not is_instance_valid(bound), "scene exit cleans up feature players and signal listeners")
	# Exercise actual feature Inspector hooks without any gameplay changes.
	var level = load("res://3D/Scenes/Campaign/Chapter1.tscn").instantiate()
	level.background_music = CLIP
	var player = level.get_node("Player")
	player.engine_sound = CLIP
	player.gear_shift_sound = CLIP
	player.passenger_board_sound = CLIP
	player.passenger_dropoff_sound = CLIP
	level.get_node("MissionManager").completion_sound = CLIP
	root.add_child(level)
	current_scene = level
	await frames(3)
	player.set_physics_process(false)
	check(player._engine_audio.playing and player._engine_audio.bus == &"SFX", "Inspector engine slot creates an SFX loop without changing mixer volume")
	var gear_sound = player._gear_audio
	var event := InputEventAction.new()
	event.action = &"gear_up"
	event.pressed = true
	player._unhandled_input(event)
	check(gear_sound.playing and player.current_gear == 2, "real gear change triggers the configured feature sound")
	var board_sound = player._board_audio
	player.add_passenger(&"Novela St.",{},false)
	check(board_sound.playing and player.passenger_count == 1,"boarding sound follows the actual manifest event")
	var music_found := false
	for child in level.get_children():
		if child is AudioStreamPlayer and child.bus == &"Music" and child.playing: music_found = true
	check(music_found, "Inspector chapter music slot starts on the existing Music bus")
	var station = get_first_node_in_group("RefuelingAreas")
	var pump = AUDIO.create_for(station,CLIP,&"SFX",true)
	station._audio = pump
	player.speed = 0
	player.velocity = Vector3.ZERO
	player.fuel = 50
	player.global_position = station.global_position
	PhysicsServer3D.body_set_state(player.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, player.global_transform)
	for i in 3: await physics_frame
	player._try_refuel(.2)
	check(pump.playing and player.fuel > 50, "refueling loop starts only with actual paid fuel")
	for i in 3: await physics_frame
	check(not pump.playing, "refueling loop stops when purchases cease")
	var destination = get_nodes_in_group("PassengerDestination")[0]
	player.release_passengers(destination)
	check(player._dropoff_audio.playing and player.passenger_count == 0, "actual disembarkation triggers the configured dropoff sound")
	var mission = level.get_node("MissionManager")
	var result_sound = mission._completion_audio
	mission.complete_mission()
	check(result_sound.playing and paused, "mission completion sound survives the results pause")
	paused = false
	level.free()
	current_scene = null
	await frames(2)
	# Let the audio mixer release stopped playback voices before engine shutdown.
	await create_timer(.2).timeout
	print("AUDIO CHECKS: %d; FAILURES: %d" % [checks,failures])
	quit(1 if failures else 0)

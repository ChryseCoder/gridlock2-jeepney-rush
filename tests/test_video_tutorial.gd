extends SceneTree
## Supply -- --video=/absolute/path/to/a/short.ogv for real playback coverage.
const MENU := "res://3D/Scenes/Menu/main_menu.tscn"
const NEXT := "user://video_tutorial_test_next.tscn"
var checks := 0
var failures := 0
var transitions := 0
var session: Node
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("PASS: ", message)
	else:
		failures += 1
		push_error(message)
func frames(n: int) -> void:
	for i in n: await process_frame
func menu(stream: VideoStream = null) -> Node:
	change_scene_to_file(MENU)
	await scene_changed
	while root.get_node("SceneTransitions").busy: await process_frame
	current_scene.game_scene = NEXT
	current_scene.tutorial_video = stream
	return current_scene
func run() -> void:
	create_timer(30).timeout.connect(func(): push_error("Video test timed out"); quit(1))
	session = root.get_node("GameSession")
	check(not session.tutorial_video_seen, "fresh process starts with video unseen")
	var fixture := FileAccess.open(NEXT, FileAccess.WRITE)
	fixture.store_string('[gd_scene format=3]\n\n[node name="StartedGame" type="Node"]\n')
	fixture.close()
	var main = await menu()
	main._on_play_button_pressed()
	await scene_changed
	while root.get_node("SceneTransitions").busy: await process_frame
	check(current_scene.name == "StartedGame" and not session.tutorial_video_seen, "unassigned video opens game without consuming seen state")
	var path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--video="): path = arg.trim_prefix("--video=")
	if path.is_empty():
		print("SKIPPED: actual video playback; supply --video=<short.ogv>")
	else:
		var stream := VideoStreamTheora.new()
		stream.file = path
		main = await menu(stream)
		main._on_play_button_pressed()
		main._on_play_button_pressed()
		while root.get_node("SceneTransitions").busy: await process_frame
		await frames(3)
		var screen = main.get_node("VideoTutorial")
		check(screen.player.is_playing(), "assigned Theora video actually decodes and plays")
		check(session.tutorial_video_seen and current_scene == main, "video is claimed once before any gameplay scene is loaded")
		check(not main.get_node("VBoxContainer").visible and screen.skip.has_focus(), "menu controls are hidden and skip supports keyboard focus")
		check(screen.aspect.ratio > 1.7 and screen.aspect.ratio < 1.9, "video keeps its source aspect ratio")
		await scene_changed
		while root.get_node("SceneTransitions").busy: await process_frame
		check(current_scene.name == "StartedGame", "natural video completion starts the configured game")
		reload_current_scene()
		await scene_changed
		while root.get_node("SceneTransitions").busy: await process_frame
		check(session.tutorial_video_seen and current_scene.name == "StartedGame", "restart retains seen state and does not replay video")
		session.reset_campaign()
		check(session.tutorial_video_seen, "new-run ledger reset retains application-lifetime video state")
		main = await menu(stream)
		main._on_play_button_pressed()
		await scene_changed
		while root.get_node("SceneTransitions").busy: await process_frame
		check(current_scene.name == "StartedGame", "returning to menu and pressing Play bypasses the video")
		session.tutorial_video_seen = false # Emulate a newly launched application's memory.
		main = await menu(stream)
		main._on_play_button_pressed()
		while root.get_node("SceneTransitions").busy: await process_frame
		await frames(2)
		screen = main.get_node("VideoTutorial")
		check(screen.player.is_playing(), "fresh application memory allows the video again")
		scene_changed.connect(func(): transitions += 1)
		screen.skip.pressed.emit()
		screen.player.finished.emit()
		await scene_changed
		while root.get_node("SceneTransitions").busy: await process_frame
		check(current_scene.name == "StartedGame" and transitions == 1, "skip and simultaneous finish enter gameplay exactly once")
		main = await menu(stream)
		main._on_play_button_pressed()
		await scene_changed
		while root.get_node("SceneTransitions").busy: await process_frame
		check(current_scene.name == "StartedGame", "skipping also prevents later replays")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(NEXT))
	print("VIDEO CHECKS: %d; FAILURES: %d" % [checks, failures])
	quit(1 if failures else 0)

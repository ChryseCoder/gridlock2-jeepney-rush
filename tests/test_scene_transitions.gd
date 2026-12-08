extends SceneTree
var checks := 0
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func wait_transition(service):
	while service.busy: await process_frame
func run():
	create_timer(90).timeout.connect(func(): push_error("Transition test timed out"); quit(1))
	var popup := Control.new();root.add_child(popup)
	var motion=load("res://3D/Scripts/UI/popup_motion.gd")
	motion.reveal(popup)
	check(is_zero_approx(popup.modulate.a),"popup reveal starts transparent")
	await create_timer(.06).timeout
	check(popup.modulate.a>0 and popup.modulate.a<1,"popup fade has intermediate opacity")
	paused=true
	await motion.dismiss(popup)
	check(is_zero_approx(popup.modulate.a) and paused,"dismiss animates while paused without resuming gameplay")
	paused=false;popup.free()
	var service=root.get_node("SceneTransitions")
	service.fade_seconds=.04;service.minimum_loading_seconds=.02
	var origin:=Node.new();root.add_child(origin);current_scene=origin
	check(service.change_scene("res://missing-scene.tscn")==ERR_FILE_NOT_FOUND and not service.busy and not paused,"missing paths leave the source scene usable")
	paused=true
	check(service.change_scene("res://tests/fixtures/TransitionTarget.tscn")==OK,"navigation starts while source is paused")
	check(service.busy and paused and service._screen.visible,"cover freezes source and blocks input immediately")
	check(service.change_scene("res://tests/fixtures/TransitionTarget.tscn")==ERR_BUSY,"duplicate scene requests are rejected")
	await wait_transition(service)
	check(current_scene.name=="TransitionTarget" and not paused and not service._screen.visible,"loaded scene is revealed and resumed")
	check(service._screen.get_node("Center/Panel/Column/Progress").value==100,"loading progress reaches ready state")
	var old=current_scene.get_instance_id()
	check(service.reload_scene()==OK,"restart uses the same loading flow")
	await wait_transition(service)
	check(current_scene.get_instance_id()!=old and not paused,"restart replaces the scene without leaking pause")
	paused=true
	var errors: Array=[]
	service.transition_failed.connect(func(path,error):errors.append([path,error]))
	var before=current_scene.get_instance_id()
	var error:int=service.change_scene("res://3D/Resources/UI/kenney_menu_theme.tres")
	if error==OK:
		await wait_transition(service)
		check(errors.size()==1,"non-scene resources report asynchronous failure")
	check(current_scene.get_instance_id()==before and paused and not service.busy,"load failure restores the previous scene and pause state")
	paused=false
	check(service.change_scene("res://3D/Scenes/Menu/main_menu.tscn",false)==OK,"return to menu uses fade without loading card")
	await wait_transition(service)
	var menu=current_scene
	check(menu._menu_music!=null and menu._menu_music.playing,"menu music starts correctly despite the transition cover")
	menu.tutorial_video=null
	menu._on_play_button_pressed()
	await wait_transition(service)
	check(current_scene.chapter_number==1 and not paused,"Play opens Chapter 1 through the loader")
	check(is_equal_approx(current_scene.get_node("Camera3D").global_position.y,current_scene.get_node("Camera3D").height),"camera is above the road before the first visible frame")
	check(current_scene.get_node("HUD/Hud").time_left>179.5,"new chapter countdown is protected during reveal")
	var chapter_music:=false
	for child in current_scene.get_children():
		if child is AudioStreamPlayer and child.bus==&"Music" and child.playing:chapter_music=true
	check(chapter_music,"chapter BGM starts during scene initialization")
	root.get_node("GameSession").finish_level()
	check(service.change_scene("res://3D/Scenes/Campaign/Chapter2.tscn")==OK,"next chapter starts a second loading operation")
	await wait_transition(service)
	check(current_scene.chapter_number==2 and not paused,"chapter-to-chapter loading finishes normally")
	current_scene.get_node("Player").set_physics_process(false)
	current_scene.get_node("HUD/Hud").running=false
	root.get_node("TrafficPopulation").spawning_enabled=false
	current_scene.free()
	await create_timer(.25).timeout
	print("SCENE TRANSITIONS: %d checks; %d failures"%[checks,failures])
	quit(1 if failures else 0)

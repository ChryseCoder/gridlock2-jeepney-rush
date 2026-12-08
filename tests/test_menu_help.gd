extends SceneTree
class TestMap extends Node:
	var destination_marker_color := Color.RED
	var passenger_marker_color := Color.GREEN
	var refuel_marker_color := Color.ORANGE
var checks := 0
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func frames():
	await create_timer(0.24).timeout
func escape(echo := false):
	var event := InputEventKey.new(); event.physical_keycode=KEY_ESCAPE; event.pressed=true; event.echo=echo
	Input.parse_input_event(event); await frames()
	event=InputEventKey.new(); event.physical_keycode=KEY_ESCAPE
	Input.parse_input_event(event); await frames()
func run():
	create_timer(30).timeout.connect(func():push_error("Help test timed out");quit(1))
	var menu=load("res://3D/Scenes/Menu/main_menu.tscn").instantiate(); root.add_child(menu); current_scene=menu
	var guide=menu.get_node("HelpWindow")
	check(not guide.visible and not guide.get_node("HelpLayer").visible,"help starts hidden")
	menu.get_node("HelpButton").pressed.emit(); await frames()
	check(guide.visible and not paused,"main menu opens help without pausing")
	check(guide.keys.get_child_count()==20 and guide.legend.get_child_count()==5,"guide lists all ten input actions and five marker types")
	check(menu.get_node("VBoxContainer/PlayButton").disabled and menu.get_node("HelpButton").disabled,"help blocks underlying menu buttons")
	check(guide.close_button.has_focus(),"help receives keyboard focus")
	for size in [Vector2i(1152,648),Vector2i(1920,1080),Vector2i(1280,960)]:
		root.size=size;root.content_scale_size=size;await frames()
		var rect:Rect2=guide.get_node("HelpLayer/Center/Panel").get_global_rect()
		check(rect.position.x>=0 and rect.position.y>=0 and rect.end.x<=size.x+1 and rect.end.y<=size.y+1,"help fits target viewport")
	await escape()
	check(not guide.visible and not paused and not menu.get_node("VBoxContainer/PlayButton").disabled,"Escape closes main-menu help and restores buttons")
	check(menu.get_node("HelpButton").has_focus(),"closing returns focus to question mark")
	menu._on_settings_button_pressed();menu._on_help_button_pressed()
	check(not guide.visible and menu.get_node("HelpButton").disabled,"settings cannot overlap help")
	await menu._on_close_setting_pressed()
	menu._on_help_button_pressed();guide.close_button.pressed.emit();await frames()
	check(not guide.visible,"Done closes main-menu help")
	menu._starting_game=true;menu._on_help_button_pressed()
	check(not guide.visible,"tutorial transition cannot open help")
	menu.free();await frames()
	var fixture:=Node3D.new();root.add_child(fixture);current_scene=fixture
	var hud:=Node.new();hud.name="HUD";fixture.add_child(hud)
	var map:=TestMap.new();map.name="Minimap";hud.add_child(map)
	var pause_ui=load("res://3D/Scenes/Menu/pause_menu.tscn").instantiate();fixture.add_child(pause_ui)
	guide=pause_ui.get_node("HelpWindow")
	pause_ui.pause_game();pause_ui.get_node("PauseLayer/HelpButton").pressed.emit();await frames()
	check(guide.visible and paused and pause_ui.visible,"pause-menu help retains paused gameplay")
	check(guide.get_node("HelpLayer").layer>pause_ui.get_node("PauseLayer").layer,"help renders above pause")
	check(guide.legend.get_child(3).get_child(0).get_child(0).marker_color==map.refuel_marker_color,"legend reflects the current minimap colors")
	check(pause_ui.get_node("PauseLayer/PanelContainer/VBoxContainer/ResumeButton").disabled,"resume is disabled behind help")
	await escape()
	check(not guide.visible and paused and pause_ui.visible,"first Escape only closes help")
	await escape(true)
	check(paused,"held Escape does not accidentally resume")
	pause_ui._on_help_button_pressed();await frames()
	guide.close_button.button_down.emit()
	check(root.get_node("AudioSettings")._click.playing,"Done uses the existing click sound while paused")
	guide.close_button.pressed.emit();await frames()
	check(paused and not guide.visible,"Done also preserves pause")
	pause_ui._on_help_button_pressed();pause_ui._on_help_button_pressed()
	check(guide.keys.get_child_count()==20 and guide.legend.get_child_count()==5,"reopening does not duplicate help content")
	await guide.close_help();await escape()
	check(not paused and not pause_ui.visible,"a subsequent Escape resumes normally")
	pause_ui.pause_game();pause_ui._on_help_button_pressed();await pause_ui.resume_game();await frames()
	check(not guide.visible and not guide.get_node("HelpLayer").visible,"hiding pause clears its help layer")
	var results:=Control.new();fixture.add_child(results);pause_ui.results_window=results
	pause_ui.pause_game();pause_ui._on_help_button_pressed()
	check(not guide.visible,"results screen cannot gain a pause-help overlay")
	results.hide();pause_ui.pause_game();pause_ui._on_help_button_pressed();results.show();await frames()
	check(not guide.visible and not pause_ui.visible and paused,"a newly shown results window dismisses pause/help without unpausing")
	await pause_ui.resume_game();fixture.free();await frames()
	print("MENU HELP: %d checks; %d failures"%[checks,failures]);quit(1 if failures else 0)

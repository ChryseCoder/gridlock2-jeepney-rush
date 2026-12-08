extends SceneTree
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
func run():
	var theme = load("res://3D/Resources/UI/kenney_menu_theme.tres")
	var menu = load("res://3D/Scenes/Menu/main_menu.tscn").instantiate()
	root.add_child(menu); current_scene = menu
	var pause_ui = load("res://3D/Scenes/Menu/pause_menu.tscn").instantiate()
	root.add_child(pause_ui)
	var failure_ui = load("res://3D/Scenes/Menu/mission_failed.tscn").instantiate()
	root.add_child(failure_ui); failure_ui.hide()
	var results = load("res://3D/Scenes/Menu/LevelResults.tscn").instantiate()
	root.add_child(results)
	var session = root.get_node("GameSession")
	session.reset_campaign(); session.begin_level(1, "Just Another Day")
	var result: Dictionary = session.finish_level()
	for size in [Vector2i(1152,648), Vector2i(1280,720), Vector2i(1920,1080), Vector2i(1280,960)]:
		root.size = size; root.content_scale_size = size; await frames()
		check(menu.theme==theme and failure_ui.theme==theme and results.theme==theme, "menus share the Kenney theme")
		menu._on_settings_button_pressed(); await frames()
		check(menu.settings_panel.visible and menu.get_node("SettingsBackdrop").visible and menu.get_node("VBoxContainer/PlayButton").disabled, "settings has a blocking backdrop")
		for ui in [menu.settings_panel, menu.get_node("MenuPanel")]:
			var rect: Rect2 = ui.get_global_rect()
			check(rect.position.x>=0 and rect.position.y>=0 and rect.end.x<=size.x+1 and rect.end.y<=size.y+1, "main menu/settings panel fits viewport")
		var slider: HSlider = menu.get_node("SettingsPanel/VBoxContainer/MusicVolume")
		check(slider.get_theme_stylebox("slider").get_minimum_size().y>=8, "slider track has visible height")
		await menu._on_close_setting_pressed()
		check(not menu.settings_panel.visible and not menu.get_node("SettingsBackdrop").visible and not menu.get_node("VBoxContainer/PlayButton").disabled, "closing settings removes backdrop")
		pause_ui.pause_game(); await frames()
		var panel: Control = pause_ui.get_node("PauseLayer/PanelContainer")
		check(paused and pause_ui.get_node("PauseLayer").visible and panel.theme==theme, "pause overlay and themed panel remain operational")
		check(panel.get_global_rect().get_center().distance_to(Vector2(size)/2)<1, "pause panel is centered: %s requested %s actual viewport %s" % [panel.get_global_rect(),size,root.get_visible_rect()])
		await pause_ui.resume_game()
		failure_ui.show(); await frames()
		check(failure_ui.get_node("Panel").get_global_rect().get_center().distance_to(Vector2(size)/2)<1, "failure panel is centered: %s viewport %s" % [failure_ui.get_node("Panel").get_global_rect(),root.get_visible_rect()])
		failure_ui.hide()
		results.show_results(result,"res://3D/Scenes/Campaign/Chapter2.tscn"); await frames()
		check(results.menu_button.visible and results.next_button.text=="Next level", "ordinary results retain both actions")
		var rect: Rect2 = results.get_node("Center/Panel").get_global_rect()
		check(rect.position.x>=0 and rect.position.y>=0 and rect.end.x<=size.x+1 and rect.end.y<=size.y+1, "results panel fits viewport")
		session.begin_level(5,"The Last Trip Home")
		results.show_results(session.finish_level(),""); await frames()
		var actions: Control = results.next_button.get_parent()
		check(not results.menu_button.visible and results.next_button.text=="Main menu" and absf(results.next_button.get_global_rect().get_center().x-actions.get_global_rect().get_center().x)<1, "Chapter 5 retains a single centered Main menu action")
		results.hide()
	pause_ui.free(); failure_ui.free(); results.free(); menu.free()
	await frames()
	print("KENNEY MENU LAYOUT: %d checks; %d failures" % [checks,failures])
	quit(1 if failures else 0)

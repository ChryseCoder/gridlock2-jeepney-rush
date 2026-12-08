extends SceneTree

class TestPlayer extends Node3D:
	var passengers: Array = [{"destination_id": &"test"}]
class TestPassenger extends Node3D:
	func shows_minimap_marker() -> bool: return true
class TestDestination extends Marker3D:
	var destination_id := &"test"
var checks := 0
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func effective_z(item: CanvasItem) -> int:
	var value := item.z_index
	while item.z_as_relative and item.get_parent() is CanvasItem:
		item = item.get_parent()
		value += item.z_index
	return value
func frames():
	for i in 3: await process_frame
func run():
	var fixture := Node3D.new(); root.add_child(fixture); current_scene = fixture
	var hud := CanvasLayer.new(); fixture.add_child(hud)
	var player := TestPlayer.new(); fixture.add_child(player)
	var top := Marker3D.new(); fixture.add_child(top); top.position=Vector3(-440,0,-440)
	var bottom := Marker3D.new(); fixture.add_child(bottom); bottom.position=Vector3(440,0,440)
	var destination := TestDestination.new(); destination.add_to_group("PassengerDestination"); fixture.add_child(destination); destination.position=Vector3(0,0,-10)
	var passenger := TestPassenger.new(); passenger.add_to_group("MinimapPassengers"); fixture.add_child(passenger); passenger.position=Vector3(10,0,0)
	var station := Area3D.new(); station.add_to_group("RefuelingAreas"); fixture.add_child(station); station.position=Vector3(-10,0,0)
	var map = load("res://3D/Scenes/HUD/minimap.tscn").instantiate()
	map.player=player; map.map_top_left=top; map.map_bottom_right=bottom
	map.map_clip=map.get_node("MapClip"); map.map_content=map.get_node("MapClip/MapContent"); map.map_texture=map.get_node("MapClip/MapContent/MapTexture"); map.player_marker=map.get_node("PlayerMarker")
	hud.add_child(map); map.set_process(false); map._process(0)
	var economy = load("res://3D/Scenes/HUD/EconomyHUD.tscn").instantiate(); hud.add_child(economy)
	var results = load("res://3D/Scenes/Menu/LevelResults.tscn").instantiate(); hud.add_child(results)
	var failed = load("res://3D/Scenes/Menu/mission_failed.tscn").instantiate(); hud.add_child(failed); failed.hide()
	var pause_ui = load("res://3D/Scenes/Menu/pause_menu.tscn").instantiate(); hud.add_child(pause_ui)
	var elements: Array = [map.player_marker, map.get_node("MapClip/NorthIndicator"), map.get_node("AreaNameLabel"), map._destination_markers.values()[0],map._passenger_markers.values()[0],map._refuel_markers.values()[0]]
	for element in elements:
		for overlay in [results, failed]:
			check(element.get_canvas_layer_node()==overlay.get_canvas_layer_node() and effective_z(element)<effective_z(overlay.get_node("Backdrop")), "all minimap labels and markers render beneath results/failure backdrops")
		check(element.get_canvas_layer_node().layer < pause_ui.get_node("PauseLayer").layer, "minimap elements render beneath pause CanvasLayer")
	check(map.get_node("AreaNameLabel").label_settings.font.resource_path.ends_with("Kenney Future.ttf"), "area names use menu heading font")
	check(economy.theme==load("res://3D/Resources/UI/kenney_menu_theme.tres") and economy.get_theme_stylebox("panel") is StyleBoxTexture, "economy uses Kenney fonts and texture panel")
	for size in [Vector2i(1152,648),Vector2i(1920,1080),Vector2i(1280,960)]:
		root.size=size; root.content_scale_size=size; await frames()
		var rect: Rect2 = economy.get_global_rect()
		check(absf(rect.get_center().x-size.x/2.0)<1 and rect.position.y==8 and rect.size.x<=362 and rect.size.y<110, "economy remains compact at the top center")
		economy._show_notice("Ticket: ₱300 due at completion · +1 violation point")
		await frames()
		check(economy.size.x<=362 and economy.size.y<160 and economy.notice.get_line_count()<=3, "enforcement notice stays inside the compact HUD")
		economy.notice.hide(); await frames()
	var session = root.get_node("GameSession")
	session.cash=99999999; session.fines=99999999; session.violation_points=99999
	economy._refresh(); await frames()
	check(economy.size.x<=362 and economy.size.y<110, "large ledger values wrap without widening the HUD")
	fixture.free(); await frames()
	print("HUD THEME/LAYERS: %d checks; %d failures" % [checks,failures])
	quit(1 if failures else 0)

extends Control
## A menu-only modal. Never changes SceneTree.paused or owns gameplay state.
const Motion = preload("res://3D/Scripts/UI/popup_motion.gd")
var _closing := false
const Marker = preload("res://3D/Scripts/HUD/minimap.gd").MapMarker
const CONTROLS := [
	[&"accelerate", "Accelerate"], [&"brake", "Brake / reverse"],
	[&"steer_left", "Steer left"], [&"steer_right", "Steer right"],
	[&"gear_down", "Shift down"], [&"gear_up", "Shift up"],
	[&"horn", "Horn"], [&"toggle_camera_rotation", "Camera: fixed / follow"],
	[&"toggle_minimap_rotation", "Minimap: fixed / follow"], [&"pause_game", "Pause / resume"]
]
var _blocked: Dictionary = {}
var _launcher: WeakRef
@onready var keys: GridContainer = $HelpLayer/Center/Panel/Column/Scroll/Columns/Controls/Keys
@onready var legend: VBoxContainer = $HelpLayer/Center/Panel/Column/Scroll/Columns/Legend/Items
@onready var close_button: Button = $HelpLayer/Center/Panel/Column/Close

func _ready() -> void:
	visibility_changed.connect(_sync_layer)
	close_button.pressed.connect(close_help)
	hide()
	_sync_layer()

func _sync_layer() -> void:
	$HelpLayer.visible = is_visible_in_tree()

func open_help(launcher: BaseButton, buttons: Array) -> void:
	if visible:
		return
	_launcher = weakref(launcher)
	for button in buttons:
		_blocked[button] = button.disabled
		button.disabled = true
	_fill_controls()
	_fill_legend()
	$HelpLayer/Center/Panel/Column/Scroll.scroll_vertical = 0
	show()
	Motion.reveal($HelpLayer/Center/Panel)
	Motion.reveal($HelpLayer/Backdrop)
	close_button.grab_focus()

func close_help() -> void:
	if not visible or _closing:
		return
	_closing = true
	close_button.disabled = true
	Motion.dismiss($HelpLayer/Backdrop)
	await Motion.dismiss($HelpLayer/Center/Panel)
	hide()
	_closing = false
	close_button.disabled = false
	for button in _blocked:
		if is_instance_valid(button):
			button.disabled = _blocked[button]
	_blocked.clear()
	var launcher = _launcher.get_ref() if _launcher != null else null
	if is_instance_valid(launcher) and launcher.is_visible_in_tree() and not launcher.disabled:
		launcher.grab_focus()
	_launcher = null

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	# Consume Escape before pause_menu._unhandled_input can resume gameplay.
	if event.is_action_pressed("pause_game", true) or event.is_action_pressed("ui_cancel", true):
		if not event.is_echo():
			close_help()
		get_viewport().set_input_as_handled()

func _clear_children(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _label(text: String, color := Color(0.1, 0.16, 0.23)) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", color)
	return label

func _key_text(action: StringName) -> String:
	var names: PackedStringArray = []
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
			var title := OS.get_keycode_string(key)
			if not title.is_empty() and title not in names:
				names.append(title)
	return " / ".join(names) if not names.is_empty() else "Unbound"

func _fill_controls() -> void:
	_clear_children(keys)
	for control in CONTROLS:
		keys.add_child(_label(_key_text(control[0]), Color(0.04, 0.36, 0.51)))
		keys.add_child(_label(control[1]))

func _fill_legend() -> void:
	_clear_children(legend)
	var map = get_tree().current_scene.get_node_or_null("HUD/Minimap") if get_tree().current_scene != null else null
	var destination: Color = map.destination_marker_color if map != null else Color("fb4140ff")
	var passenger: Color = map.passenger_marker_color if map != null else Color("7bf45aff")
	var refuel: Color = map.refuel_marker_color if map != null else Color("ff991fff")
	for entry in [["player", "White arrow: your jeepney", Color.WHITE], ["passenger", "Green dot: nearby passenger", passenger], ["destination", "Red diamond: onboard destination", destination], ["refuel", "Orange diamond: refueling station", refuel], ["north", "N: geographic north", Color.WHITE]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(28, 28)
		row.add_child(holder)
		if entry[0] == "player":
			var icon := TextureRect.new()
			icon.texture = preload("res://3D/Assets/HUD/playerarrow.png")
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.size = Vector2(22, 24)
			icon.position = Vector2(3, 2)
			holder.add_child(icon)
		elif entry[0] == "north":
			var north := _label("N", Color(0.04, 0.36, 0.51))
			north.position = Vector2(6, 3)
			holder.add_child(north)
		else:
			var icon := Marker.new()
			icon.marker_color = entry[2]
			icon.is_destination = entry[0] != "passenger"
			icon.position = Vector2(14, 14)
			holder.add_child(icon)
		var caption := _label(entry[1])
		caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(caption)
		legend.add_child(row)

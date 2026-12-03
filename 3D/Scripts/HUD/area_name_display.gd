extends Node3D
## One announcement channel for all named zones; never queues labels or tweens.
signal area_announced(area_name: String)
@export_node_path("Label") var label_path := NodePath("../HUD/Minimap/AreaNameLabel")
## Total lifetime includes both fades: 0.5 in + 4 held + 0.5 out.
@export_range(1, 15, 0.5) var display_seconds := 5.0
@export_range(0.05, 2, 0.05) var fade_seconds := 0.5
## A candidate must remain selected this long before it becomes the current area.
@export_range(0.1, 2, 0.1) var border_settle_seconds := 0.5
@export_range(0, 60, 1) var repeat_cooldown_seconds := 10.0
var current_area: Area3D
var _candidate: Area3D
var _candidate_age := 0.0
var _dirty := true
var _clock := 0.0
var _last_shown := {}
var _zones: Array[Area3D] = []
var _label: Label
var _tween: Tween
var _shown_name := ""

func _ready() -> void:
	_label = get_node_or_null(label_path) as Label
	if _label == null:
		push_warning("AreaNames needs an announcement Label.")
		set_physics_process(false)
		return
	_clear_label()
	for node in find_children("*", "Area3D", true, false):
		var zone := node as Area3D
		_zones.append(zone)
		zone.body_entered.connect(_body_changed)
		zone.body_exited.connect(_body_changed)
		zone.tree_exiting.connect(_zone_removed)

func _is_player(body: Node) -> bool:
	return body.is_in_group("Player") or body.is_in_group("player")

func _body_changed(body: Node3D) -> void:
	if _is_player(body): _dirty = true

func _zone_removed() -> void:
	_dirty = true

func _priority(zone: Area3D) -> int:
	return zone.display_priority if "display_priority" in zone else 0

func _title(zone: Area3D) -> String:
	if "display_name" in zone and not zone.display_name.strip_edges().is_empty():
		return zone.display_name.strip_edges()
	return str(zone.name)

func _select_area() -> Area3D:
	var active: Array[Area3D] = []
	for zone in _zones:
		if is_instance_valid(zone) and zone.is_inside_tree() and zone.monitoring and not zone.is_queued_for_deletion() and zone.get_overlapping_bodies().any(_is_player):
			active.append(zone)
	if active.is_empty(): return null
	active.sort_custom(func(a, b):
		if _priority(a) != _priority(b): return _priority(a) > _priority(b)
		return str(a.get_path()) < str(b.get_path()))
	# Keep the current area in an equal-priority overlap. A specific higher
	# priority zone may supersede it; callback order never decides the winner.
	if is_instance_valid(current_area) and current_area in active and _priority(current_area) >= _priority(active[0]):
		return current_area
	return active[0]

func _physics_process(delta: float) -> void:
	_clock += delta
	if _dirty:
		_dirty = false
		var selected := _select_area()
		if selected != _candidate:
			_candidate = selected
			_candidate_age = 0.0
	_candidate_age += delta
	if _candidate_age < border_settle_seconds or _candidate == current_area: return
	current_area = _candidate
	if not is_instance_valid(current_area): return
	var title := _title(current_area)
	# Multiple shapes/zones with the same title do not restart the five seconds.
	if title == _shown_name: return
	_clear_label()
	if _clock - float(_last_shown.get(title, -INF)) < repeat_cooldown_seconds: return
	_last_shown[title] = _clock
	_shown_name = title
	_label.text = title
	_label.modulate.a = 0.0
	_label.show()
	var fade := minf(fade_seconds, display_seconds / 2.0)
	_tween = create_tween()
	_tween.tween_property(_label, "modulate:a", 1.0, fade)
	_tween.tween_interval(maxf(0.0, display_seconds - fade * 2.0))
	_tween.tween_property(_label, "modulate:a", 0.0, fade)
	_tween.tween_callback(_clear_label)
	area_announced.emit(title)

func _clear_label() -> void:
	if _tween != null and _tween.is_valid(): _tween.kill()
	_tween = null
	_shown_name = ""
	if is_instance_valid(_label):
		_label.hide()
		_label.text = ""
		_label.modulate.a = 0.0

func _exit_tree() -> void:
	_clear_label()

extends CanvasLayer
## Persistent cover: threaded resource loading + guarded swaps + pause-safe fades.
signal transition_finished
signal transition_failed(path: String, error: int)
const SCREEN := preload("res://3D/Scenes/Menu/LoadingScreen.tscn")
@export var fade_seconds := 0.22
@export var minimum_loading_seconds := 0.35
var busy := false
var _screen: Control
var _previous_pause := false
var _previous_focus: WeakRef

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 1000
	_screen = SCREEN.instantiate()
	add_child(_screen)
	_screen.hide()

func _input(_event: InputEvent) -> void:
	if busy: get_viewport().set_input_as_handled()

func change_scene(path: String, show_loading := true) -> Error:
	if busy: return ERR_BUSY
	if path.is_empty() or not ResourceLoader.exists(path, "PackedScene"):
		return ERR_FILE_NOT_FOUND
	_begin(show_loading)
	_load_and_swap.call_deferred(path, show_loading)
	return OK

func reload_scene() -> Error:
	if get_tree().current_scene == null: return ERR_DOES_NOT_EXIST
	return change_scene(get_tree().current_scene.scene_file_path)

func present(callback: Callable) -> Error:
	if busy: return ERR_BUSY
	_begin(false)
	_present.call_deferred(callback)
	return OK

func quit_game() -> void:
	if busy: return
	_begin(false)
	_quit.call_deferred()

func _begin(show_loading: bool) -> void:
	busy = true
	_previous_pause = get_tree().paused
	_previous_focus = weakref(get_viewport().gui_get_focus_owner())
	get_tree().paused = true
	_screen.get_node("Center").visible = show_loading
	_screen.get_node("Center/Panel/Column/Progress").value = 0
	_screen.get_node("Center/Panel/Column/Status").text = "Loading map and passengers..."
	_screen.modulate.a = 0
	_screen.show()
	_screen.grab_focus()

func _fade(alpha: float) -> void:
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(_screen, "modulate:a", alpha, fade_seconds)
	await tween.finished

func _load_and_swap(path: String, show_loading: bool) -> void:
	await _fade(1.0)
	# Paint the loading card before starting expensive resource work.
	await get_tree().process_frame
	var started := Time.get_ticks_msec()
	var error := ResourceLoader.load_threaded_request(path, "PackedScene", false)
	if error != OK:
		await _fail(path, error)
		return
	var progress: Array = []
	while true:
		var status := ResourceLoader.load_threaded_get_status(path, progress)
		if status == ResourceLoader.THREAD_LOAD_LOADED: break
		if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			await _fail(path, ERR_CANT_OPEN)
			return
		if not progress.is_empty():
			_screen.get_node("Center/Panel/Column/Progress").value = float(progress[0]) * 90.0
		await get_tree().process_frame
	_screen.get_node("Center/Panel/Column/Progress").value = 90
	if show_loading:
		while Time.get_ticks_msec() - started < minimum_loading_seconds * 1000:
			await get_tree().process_frame
	var scene := ResourceLoader.load_threaded_get(path) as PackedScene
	if scene == null:
		await _fail(path, ERR_INVALID_DATA)
		return
	_screen.get_node("Center/Panel/Column/Progress").value = 90
	_screen.get_node("Center/Panel/Column/Status").text = "Getting your jeepney ready..."
	await get_tree().process_frame
	DialogueManager.cancel_dialogue()
	# Old scene is removed synchronously. New _ready audio must start unpaused.
	get_tree().paused = false
	error = get_tree().change_scene_to_packed(scene)
	if error != OK:
		await _fail(path, error)
		return
	await get_tree().scene_changed
	get_tree().paused = true
	_screen.get_node("Center/Panel/Column/Progress").value = 100
	await get_tree().process_frame
	if get_tree().current_scene.has_method("prepare_for_reveal"):
		get_tree().current_scene.prepare_for_reveal()
	await _fade(0.0)
	_finish(false)

func _present(callback: Callable) -> void:
	await _fade(1.0)
	if not callback.is_valid():
		await _fail("", ERR_INVALID_PARAMETER)
		return
	get_tree().paused = false
	callback.call()
	get_tree().paused = true
	await _fade(0.0)
	_finish(_previous_pause)

func _quit() -> void:
	await _fade(1.0)
	get_tree().quit()

func _fail(path: String, error: Error) -> void:
	await _fade(0.0)
	_finish(_previous_pause, false)
	var owner = _previous_focus.get_ref() if _previous_focus != null else null
	if is_instance_valid(owner) and owner.is_visible_in_tree(): owner.grab_focus()
	transition_failed.emit(path, error)
	transition_finished.emit()

func _finish(paused: bool, emit_finished := true) -> void:
	_screen.hide()
	_screen.release_focus()
	get_tree().paused = paused
	busy = false
	if emit_finished: transition_finished.emit()

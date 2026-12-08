extends RefCounted
## Shared, pause-safe fades. Callers retain ownership of visibility/input state.
const DURATION := 0.18
static func _fade(item: CanvasItem, alpha: float) -> Tween:
	var previous = item.get_meta(&"popup_tween") if item.has_meta(&"popup_tween") else null
	if previous is Tween and previous.is_valid(): previous.kill()
	var tween := item.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	item.set_meta(&"popup_tween", tween)
	tween.finished.connect(item.remove_meta.bind(&"popup_tween"), CONNECT_ONE_SHOT)
	tween.tween_property(item, "modulate:a", alpha, DURATION).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return tween
static func reveal(item: CanvasItem) -> void:
	item.modulate.a = 0.0
	_fade(item, 1.0)
static func dismiss(item: CanvasItem) -> Signal:
	return _fade(item, 0.0).finished

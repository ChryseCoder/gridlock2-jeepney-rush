extends Control
## Disposable pre-game screen; GameSession owns the once-per-process flag.
signal completed
@export var video_stream: VideoStream
@onready var player: VideoStreamPlayer = $Margin/Aspect/Video
@onready var aspect: AspectRatioContainer = $Margin/Aspect
@onready var skip: Button = $Skip
@onready var status: Label = $Status
var _finished := false

func _ready() -> void:
	player.bus = &"Music"
	player.finished.connect(_complete)
	skip.pressed.connect(_complete)
	skip.grab_focus()
	if video_stream == null:
		call_deferred("_complete")
		return
	player.stream = video_stream
	player.play()
	if not player.is_playing():
		status.text = "Video unavailable. Continue to start driving."
		skip.text = "Continue"

func _process(_delta: float) -> void:
	var texture := player.get_video_texture()
	if texture != null and texture.get_height() > 0:
		aspect.ratio = float(texture.get_width()) / texture.get_height()

func _complete() -> void:
	if _finished:
		return
	_finished = true
	player.stop()
	completed.emit()

func _exit_tree() -> void:
	if is_instance_valid(player): player.stop()

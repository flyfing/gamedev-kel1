class_name AreaAudioPlayer
extends AudioStreamPlayer

@export var loop_audio: bool = true
@export var fade_out_duration: float = 0.3

var _tween: Tween = null
var _is_stopped: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_enable_stream_loop()
	if not finished.is_connected(_on_finished):
		finished.connect(_on_finished)
	_connect_signals()
	if stream != null and not playing:
		play()

func _exit_tree() -> void:
	var sm := get_node_or_null("/root/SceneManager")
	if sm and sm.has_signal("transition_started") and sm.is_connected("transition_started", _on_transition_started):
		sm.disconnect("transition_started", _on_transition_started)
	if _tween and _tween.is_valid():
		_tween.kill()
	stop()

func _enable_stream_loop() -> void:
	if not loop_audio or stream == null:
		return
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true

func _connect_signals() -> void:
	var sm := get_node_or_null("/root/SceneManager")
	if sm and sm.has_signal("transition_started") and not sm.is_connected("transition_started", _on_transition_started):
		sm.connect("transition_started", _on_transition_started)

	var target_player: Node = null
	var parent := get_parent()
	if parent:
		target_player = parent.find_child("Player", true, false)
	if not target_player and get_tree():
		target_player = get_tree().get_first_node_in_group("player")
	if target_player and target_player.has_signal("died") and not target_player.is_connected("died", _on_player_died):
		target_player.connect("died", _on_player_died)

func _on_finished() -> void:
	if loop_audio and not _is_stopped and is_inside_tree() and stream != null:
		play()

func _on_player_died() -> void:
	_is_stopped = true
	if _tween and _tween.is_valid():
		_tween.kill()
	if playing:
		stop()

func _on_transition_started(_target_scene: String) -> void:
	if _is_stopped:
		return
	_is_stopped = true
	if not playing:
		return
	if _tween and _tween.is_valid():
		_tween.kill()
	if fade_out_duration > 0.0 and is_inside_tree():
		_tween = create_tween()
		_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_tween.tween_property(self, "volume_db", -40.0, fade_out_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tween.tween_callback(func() -> void:
			if is_instance_valid(self):
				stop()
		)
	else:
		stop()

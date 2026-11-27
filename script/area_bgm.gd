class_name AreaBgmPlayer
extends Node

@export_file("*.mp3", "*.wav", "*.ogg") var bgm_path: String = ""
@export var bgm_volume_db: float = -6.0
@export var fade_in_duration: float = 0.6
@export var fade_out_duration: float = 0.3

var _player: AudioStreamPlayer = null
var _tween: Tween = null
var _is_stopped: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_connect_signals()
	_start_bgm()

func _exit_tree() -> void:
	var sm := get_node_or_null("/root/SceneManager")
	if sm and sm.has_signal("transition_started") and sm.is_connected("transition_started", _on_transition_started):
		sm.disconnect("transition_started", _on_transition_started)
	if _tween and _tween.is_valid():
		_tween.kill()
	if _player and is_instance_valid(_player):
		_player.stop()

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

func _start_bgm() -> void:
	var clean_path := bgm_path.strip_edges()
	if clean_path.is_empty():
		return
	var stream := _load_audio_stream(clean_path)
	if stream == null:
		return
	
	_player = get_node_or_null("BgmStreamPlayer") as AudioStreamPlayer
	if not _player:
		_player = AudioStreamPlayer.new()
		_player.name = "BgmStreamPlayer"
		add_child(_player)
	_player.process_mode = Node.PROCESS_MODE_ALWAYS
	
	_player.stream = stream
	if not _player.finished.is_connected(_on_bgm_finished):
		_player.finished.connect(_on_bgm_finished)
	
	if fade_in_duration > 0.0:
		_player.volume_db = -28.0
		_player.play()
		if _tween and _tween.is_valid():
			_tween.kill()
		_tween = create_tween()
		_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_tween.tween_property(_player, "volume_db", bgm_volume_db, fade_in_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		_player.volume_db = bgm_volume_db
		_player.play()

func _load_audio_stream(path: String) -> AudioStream:
	if ResourceLoader.exists(path):
		var loaded := load(path) as AudioStream
		if loaded:
			if loaded is AudioStreamMP3:
				(loaded as AudioStreamMP3).loop = true
			return loaded
	if FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if bytes.size() > 0:
			var mp3 := AudioStreamMP3.new()
			mp3.data = bytes
			mp3.loop = true
			return mp3
	return null

func _on_bgm_finished() -> void:
	if not _is_stopped and is_inside_tree() and _player and is_instance_valid(_player):
		_player.play()

func _on_player_died() -> void:
	_is_stopped = true
	if _tween and _tween.is_valid():
		_tween.kill()
	if _player and is_instance_valid(_player) and _player.playing:
		_player.stop()

func _on_transition_started(_target_scene: String) -> void:
	if _is_stopped:
		return
	_is_stopped = true
	if not _player or not is_instance_valid(_player) or not _player.playing:
		return
	if _tween and _tween.is_valid():
		_tween.kill()
	if fade_out_duration > 0.0 and is_inside_tree():
		_tween = create_tween()
		_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_tween.tween_property(_player, "volume_db", -40.0, fade_out_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tween.tween_callback(func() -> void:
			if is_instance_valid(_player):
				_player.stop()
		)
	else:
		_player.stop()

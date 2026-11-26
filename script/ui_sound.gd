extends Node

const SFX_BUTTON_HOVER_PATH := "res://assets/sounds/button_hover.mp3"
const SFX_PLAY_BUTTON_PATH := "res://assets/sounds/play_button.mp3"
const MIN_HOVER_INTERVAL_MS := 30

var _hover_player: AudioStreamPlayer = null
var _play_btn_player: AudioStreamPlayer = null
var _last_hover_ms: int = -1000

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_audio_players()
	var tree := get_tree()
	if tree:
		if not tree.node_added.is_connected(_on_node_added):
			tree.node_added.connect(_on_node_added)
		if tree.root:
			_scan_tree(tree.root)

func _setup_audio_players() -> void:
	_hover_player = _ensure_player("ButtonHoverSfx", SFX_BUTTON_HOVER_PATH, 4)
	_play_btn_player = _ensure_player("PlayButtonSfx", SFX_PLAY_BUTTON_PATH, 2)

func _ensure_player(node_name: String, sound_path: String, polyphony: int = 1) -> AudioStreamPlayer:
	var player := get_node_or_null(node_name) as AudioStreamPlayer
	if not player:
		player = AudioStreamPlayer.new()
		player.name = node_name
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		player.max_polyphony = polyphony
		add_child(player)
	if player.stream == null:
		player.stream = _load_mp3_stream(sound_path)
	return player

func _load_mp3_stream(sound_path: String) -> AudioStream:
	if ResourceLoader.exists(sound_path):
		var loaded := load(sound_path) as AudioStream
		if loaded:
			if loaded is AudioStreamMP3:
				(loaded as AudioStreamMP3).loop = false
			return loaded
	if FileAccess.file_exists(sound_path):
		var bytes := FileAccess.get_file_as_bytes(sound_path)
		if bytes.size() > 0:
			var mp3 := AudioStreamMP3.new()
			mp3.data = bytes
			mp3.loop = false
			return mp3
	return null

func _scan_tree(node: Node) -> void:
	if node is BaseButton:
		_attach_button(node as BaseButton)
	for child in node.get_children():
		_scan_tree(child)

func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		_attach_button(node as BaseButton)

func _attach_button(btn: BaseButton) -> void:
	if not is_instance_valid(btn):
		return
	if btn.has_meta("_ui_hover_sfx_bound"):
		return
	btn.set_meta("_ui_hover_sfx_bound", true)
	btn.mouse_entered.connect(_on_button_mouse_entered.bind(btn))

func _on_button_mouse_entered(btn: BaseButton) -> void:
	if not is_instance_valid(btn) or btn.disabled or not btn.is_visible_in_tree():
		return
	play_hover()

func play_hover() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_hover_ms < MIN_HOVER_INTERVAL_MS:
		return
	_last_hover_ms = now
	if not _hover_player:
		_hover_player = _ensure_player("ButtonHoverSfx", SFX_BUTTON_HOVER_PATH, 4)
	if _hover_player:
		if _hover_player.stream == null:
			_hover_player.stream = _load_mp3_stream(SFX_BUTTON_HOVER_PATH)
		if _hover_player.stream != null:
			_hover_player.play()

func play_play_button() -> void:
	if not _play_btn_player:
		_play_btn_player = _ensure_player("PlayButtonSfx", SFX_PLAY_BUTTON_PATH, 2)
	if _play_btn_player:
		if _play_btn_player.stream == null:
			_play_btn_player.stream = _load_mp3_stream(SFX_PLAY_BUTTON_PATH)
		if _play_btn_player.stream != null:
			_play_btn_player.play()

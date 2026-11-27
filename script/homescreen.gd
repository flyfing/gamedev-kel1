class_name Homescreen
extends Control

signal play_pressed
signal settings_pressed
signal quit_pressed
signal credits_pressed

@export_group("Appearance")
## Aktifkan animasi melayang halus pada papan judul
@export var animate_title_float: bool = true

@export_group("Navigation")
## Scene tujuan ketika tombol PLAY ditekan
@export_file("*.tscn") var play_target_scene: String = "res://scenes/bossa_fight.tscn"

@export_group("Audio")
## Musik background untuk Main Menu (otomatis loop)
@export_file("*.mp3", "*.wav", "*.ogg") var bgm_path: String = "res://assets/sounds/main_menu_bgm.mp3"
## Volume musik background Main Menu (dB)
@export var bgm_volume_db: float = -6.0

@onready var sign_board: PanelContainer = $CenterContainer/MainVBox/TitleAnchor/SignBoard
@onready var run_from_label: Label = $CenterContainer/MainVBox/TitleAnchor/SignBoard/MarginContainer/TitleVBox/RunFromLabel
@onready var karhutla_label: Label = $CenterContainer/MainVBox/TitleAnchor/SignBoard/MarginContainer/TitleVBox/KarhutlaLabel

@onready var play_button: Button = $CenterContainer/MainVBox/ButtonsVBox/PlayButton
@onready var play_icon: TextureRect = $CenterContainer/MainVBox/ButtonsVBox/PlayButton/HBoxContainer/PlayIcon
@onready var play_label: Label = $CenterContainer/MainVBox/ButtonsVBox/PlayButton/HBoxContainer/PlayLabel

@onready var settings_button: Button = $CenterContainer/MainVBox/ButtonsVBox/SettingsButton
@onready var gear_icon: TextureRect = $CenterContainer/MainVBox/ButtonsVBox/SettingsButton/HBoxContainer/GearIcon
@onready var settings_label: Label = $CenterContainer/MainVBox/ButtonsVBox/SettingsButton/HBoxContainer/SettingsLabel
@onready var settings_menu: SettingsMenu = get_node_or_null("SettingsMenu") as SettingsMenu

@onready var quit_button: Button = $CenterContainer/MainVBox/ButtonsVBox/QuitButton
@onready var quit_icon: TextureRect = $CenterContainer/MainVBox/ButtonsVBox/QuitButton/HBoxContainer/QuitIcon
@onready var quit_label: Label = $CenterContainer/MainVBox/ButtonsVBox/QuitButton/HBoxContainer/QuitLabel

@onready var credits_button: Button = $CreditsButton
@onready var credits_label: Label = $CreditsButton/CreditsLabel
@onready var credits_menu: CreditsMenu = get_node_or_null("CreditsMenu") as CreditsMenu

var _button_tweens: Dictionary = {}
var _float_time: float = 0.0
var _sign_base_y: float = 0.0
var _sign_base_captured: bool = false
var _bgm_player: AudioStreamPlayer = null
var _bgm_tween: Tween = null
var _is_starting_game: bool = false

func _ready() -> void:
	_setup_fonts()
	_start_main_menu_bgm()
	
	call_deferred("_sync_pivots")
	resized.connect(_sync_pivots)
	
	_setup_button_hover(play_button, play_icon, false)
	_setup_button_hover(settings_button, gear_icon, true)
	_setup_button_hover(quit_button, quit_icon, false)
	_setup_button_hover(credits_button, null, false)
	
	if play_button:
		play_button.pressed.connect(_on_play_pressed)
	if settings_button:
		settings_button.pressed.connect(_on_settings_pressed)
	if quit_button:
		quit_button.pressed.connect(_on_quit_pressed)
	if credits_button:
		credits_button.pressed.connect(_on_credits_pressed)

func _process(delta: float) -> void:
	if animate_title_float and sign_board and _sign_base_captured:
		_float_time += delta
		sign_board.position.y = _sign_base_y + sin(_float_time * 1.8) * 3.5

func _setup_fonts() -> void:
	var bold_font := SystemFont.new()
	bold_font.font_names = PackedStringArray([
		"Fredoka",
		"Nunito",
		"Arial Rounded MT Bold",
		"Segoe UI Black",
		"Arial Black",
		"Trebuchet MS",
		"Sans-Serif"
	])
	bold_font.font_weight = 900
	bold_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY

	for lbl in [run_from_label, karhutla_label, play_label, settings_label, quit_label, credits_label]:
		if lbl:
			lbl.add_theme_font_override("font", bold_font)

func _sync_pivots() -> void:
	if sign_board:
		sign_board.pivot_offset = sign_board.size * 0.5
		if not _sign_base_captured:
			_sign_base_y = sign_board.position.y
			_sign_base_captured = true
	for btn in [play_button, settings_button, quit_button, credits_button]:
		if btn:
			btn.pivot_offset = btn.size * 0.5
	for icon in [play_icon, gear_icon, quit_icon]:
		if icon:
			icon.pivot_offset = icon.size * 0.5

func _setup_button_hover(btn: Button, icon: TextureRect, rotate_icon_on_hover: bool) -> void:
	if not btn:
		return
	
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	
	btn.mouse_entered.connect(func() -> void:
		_animate_button(btn, Vector2(1.05, 1.05), Color(1.08, 1.08, 1.08, 1.0), 0.16)
		_animate_icon(icon, true, rotate_icon_on_hover)
	)
	
	btn.mouse_exited.connect(func() -> void:
		_animate_button(btn, Vector2.ONE, Color.WHITE, 0.18)
		_animate_icon(icon, false, rotate_icon_on_hover)
	)
	
	btn.button_down.connect(func() -> void:
		_animate_button(btn, Vector2(0.96, 0.96), Color(0.92, 0.92, 0.92, 1.0), 0.08)
	)
	
	btn.button_up.connect(func() -> void:
		var is_hovered := btn.is_hovered()
		var target_scale := Vector2(1.05, 1.05) if is_hovered else Vector2.ONE
		var target_mod := Color(1.08, 1.08, 1.08, 1.0) if is_hovered else Color.WHITE
		_animate_button(btn, target_scale, target_mod, 0.12)
	)

func _animate_button(btn: Button, target_scale: Vector2, target_modulate: Color, duration: float) -> void:
	btn.pivot_offset = btn.size * 0.5
	if _button_tweens.has(btn) and is_instance_valid(_button_tweens[btn]):
		_button_tweens[btn].kill()
	
	var tween := create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(btn, "scale", target_scale, duration)
	tween.tween_property(btn, "modulate", target_modulate, duration)
	_button_tweens[btn] = tween

func _animate_icon(icon: TextureRect, hovered: bool, rotate_on_hover: bool) -> void:
	if not icon:
		return
	icon.pivot_offset = icon.size * 0.5
	var tween := create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if hovered:
		tween.tween_property(icon, "scale", Vector2(1.15, 1.15), 0.18)
		if rotate_on_hover:
			tween.tween_property(icon, "rotation", deg_to_rad(45.0), 0.25)
	else:
		tween.tween_property(icon, "scale", Vector2.ONE, 0.18)
		if rotate_on_hover:
			tween.tween_property(icon, "rotation", 0.0, 0.25)

func _exit_tree() -> void:
	if _bgm_tween and _bgm_tween.is_valid():
		_bgm_tween.kill()
	if _bgm_player and is_instance_valid(_bgm_player):
		_bgm_player.stop()

func _start_main_menu_bgm() -> void:
	if bgm_path.strip_edges().is_empty():
		return
	var stream := _load_bgm_stream(bgm_path)
	if stream == null:
		return
	_bgm_player = get_node_or_null("MainMenuBgmPlayer") as AudioStreamPlayer
	if not _bgm_player:
		_bgm_player = AudioStreamPlayer.new()
		_bgm_player.name = "MainMenuBgmPlayer"
		add_child(_bgm_player)
	_bgm_player.stream = stream
	_bgm_player.volume_db = -24.0
	if not _bgm_player.finished.is_connected(_on_bgm_finished):
		_bgm_player.finished.connect(_on_bgm_finished)
	_bgm_player.play()
	if _bgm_tween and _bgm_tween.is_valid():
		_bgm_tween.kill()
	_bgm_tween = create_tween()
	_bgm_tween.tween_property(_bgm_player, "volume_db", bgm_volume_db, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _load_bgm_stream(path: String) -> AudioStream:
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
	if not _is_starting_game and is_inside_tree() and _bgm_player and is_instance_valid(_bgm_player):
		_bgm_player.play()

func _fade_out_bgm(duration: float = 0.32) -> void:
	if not _bgm_player or not is_instance_valid(_bgm_player) or not _bgm_player.playing:
		return
	if _bgm_tween and _bgm_tween.is_valid():
		_bgm_tween.kill()
	_bgm_tween = create_tween()
	_bgm_tween.tween_property(_bgm_player, "volume_db", -40.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_bgm_tween.tween_callback(func() -> void:
		if is_instance_valid(_bgm_player):
			_bgm_player.stop()
	)

func _on_play_pressed() -> void:
	if _is_starting_game:
		return
	_is_starting_game = true
	_fade_out_bgm(0.32)
	var ui_sound := get_node_or_null("/root/UISound")
	if ui_sound and ui_sound.has_method("play_play_button"):
		ui_sound.call("play_play_button")
	play_pressed.emit()
	if play_button:
		play_button.disabled = true
	if settings_button:
		settings_button.disabled = true
	if quit_button:
		quit_button.disabled = true
	if credits_button:
		credits_button.disabled = true
	
	var scene_manager := get_node_or_null("/root/SceneManager")
	if scene_manager and scene_manager.has_method("change_scene"):
		scene_manager.change_scene(play_target_scene, Vector2.ZERO, "", true, 0.35, true)
	elif is_inside_tree() and get_tree():
		var map_mgr := get_node_or_null("/root/MapStateManager")
		if map_mgr and map_mgr.has_method("reset_all_states"):
			map_mgr.reset_all_states()
		var score_mgr := get_node_or_null("/root/ScoreManager")
		if score_mgr and score_mgr.has_method("reset_score"):
			score_mgr.reset_score()
		get_tree().paused = false
		get_tree().change_scene_to_file(play_target_scene)

func _on_settings_pressed() -> void:
	settings_pressed.emit()
	if settings_menu:
		settings_menu.open_menu()

func _on_quit_pressed() -> void:
	quit_pressed.emit()
	if is_inside_tree() and get_tree():
		get_tree().quit()

func _on_credits_pressed() -> void:
	credits_pressed.emit()
	if credits_menu:
		credits_menu.open_menu()

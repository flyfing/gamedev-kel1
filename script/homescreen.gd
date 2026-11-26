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
@export_file("*.tscn") var play_target_scene: String = "res://scenes/boss_fight.tscn"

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

func _ready() -> void:
	_setup_fonts()
	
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

func _on_play_pressed() -> void:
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
		scene_manager.change_scene(play_target_scene, Vector2.ZERO, "", true, 0.35)
	elif is_inside_tree() and get_tree():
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

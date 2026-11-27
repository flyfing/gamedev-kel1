class_name SettingsMenu
extends Control

signal closed

@onready var dim_overlay: ColorRect = $DimOverlay
@onready var settings_panel: PanelContainer = $CenterContainer/SettingsPanel
@onready var title_label: Label = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/HeaderHBox/TitleLabel

@onready var volume_down_button: Button = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/VolumeRow/VolumeControls/VolumeDownButton
@onready var volume_slider: HSlider = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/VolumeRow/VolumeControls/VolumeSlider
@onready var volume_up_button: Button = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/VolumeRow/VolumeControls/VolumeUpButton
@onready var volume_value_label: Label = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/VolumeRow/VolumeControls/VolumeValueLabel

@onready var auto_heal_toggle: Button = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/AutoHealRow/AutoHealToggle
@onready var hp_text_toggle: Button = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/HPTextRow/HPTextToggle
@onready var zoom_slider: HSlider = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/ZoomRow/ZoomControls/ZoomSlider
@onready var zoom_value_label: Label = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/ZoomRow/ZoomControls/ZoomValueLabel
@onready var fullscreen_toggle: Button = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/FullscreenRow/FullscreenToggle

@onready var reset_button: Button = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/ButtonsRow/ResetButton
@onready var reset_label: Label = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/ButtonsRow/ResetButton/ResetLabel
@onready var close_button: Button = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/ButtonsRow/CloseButton
@onready var close_label: Label = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/ButtonsRow/CloseButton/CloseLabel

var _tweens: Dictionary = {}
var _is_closing: bool = false

func _ready() -> void:
	_setup_fonts()
	_setup_toggle_button(auto_heal_toggle)
	_setup_toggle_button(hp_text_toggle)
	_setup_toggle_button(fullscreen_toggle)
	_setup_action_hover(reset_button)
	_setup_action_hover(close_button)
	_setup_action_hover(volume_down_button)
	_setup_action_hover(volume_up_button)
	
	if volume_slider:
		volume_slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		volume_slider.value_changed.connect(_on_volume_changed)
	if volume_down_button:
		volume_down_button.pressed.connect(_on_volume_step.bind(-5.0))
	if volume_up_button:
		volume_up_button.pressed.connect(_on_volume_step.bind(5.0))
	
	if zoom_slider:
		zoom_slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		zoom_slider.value_changed.connect(_on_zoom_changed)
	
	if reset_button:
		reset_button.pressed.connect(_on_reset_pressed)
	if close_button:
		close_button.pressed.connect(_on_close_pressed)
	
	_load_from_settings()
	call_deferred("_sync_pivots")
	resized.connect(_sync_pivots)

func _unhandled_input(event: InputEvent) -> void:
	if visible and not _is_closing and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_close_pressed()

func open_menu() -> void:
	_is_closing = false
	_load_from_settings()
	visible = true
	
	if settings_panel:
		settings_panel.pivot_offset = settings_panel.size * 0.5
		settings_panel.scale = Vector2(0.88, 0.88)
		settings_panel.modulate.a = 0.0
	if dim_overlay:
		dim_overlay.modulate.a = 0.0
	
	var tween := create_tween().set_parallel(true)
	if dim_overlay:
		tween.tween_property(dim_overlay, "modulate:a", 1.0, 0.18)
	if settings_panel:
		tween.tween_property(settings_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(settings_panel, "modulate:a", 1.0, 0.18)

func close_menu() -> void:
	if _is_closing:
		return
	_is_closing = true
	
	var tween := create_tween().set_parallel(true)
	if dim_overlay:
		tween.tween_property(dim_overlay, "modulate:a", 0.0, 0.15)
	if settings_panel:
		settings_panel.pivot_offset = settings_panel.size * 0.5
		tween.tween_property(settings_panel, "scale", Vector2(0.90, 0.90), 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(settings_panel, "modulate:a", 0.0, 0.15)
	await tween.finished
	visible = false
	_is_closing = false
	closed.emit()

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
	
	for lbl in [title_label, volume_value_label, zoom_value_label, reset_label, close_label]:
		if lbl:
			lbl.add_theme_font_override("font", bold_font)
	for btn in [volume_down_button, volume_up_button, auto_heal_toggle, hp_text_toggle, fullscreen_toggle]:
		if btn:
			btn.add_theme_font_override("font", bold_font)

func _sync_pivots() -> void:
	if settings_panel:
		settings_panel.pivot_offset = settings_panel.size * 0.5
	for btn in [volume_down_button, volume_up_button, auto_heal_toggle, hp_text_toggle, fullscreen_toggle, reset_button, close_button]:
		if btn:
			btn.pivot_offset = btn.size * 0.5

func _load_from_settings() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	var vol_pct := roundf((float(gs.master_volume) if gs else 1.0) * 100.0)
	var auto_heal := bool(gs.auto_heal_enabled) if gs else true
	var show_hp := bool(gs.show_hp_text) if gs else true
	var zoom_val := float(gs.camera_zoom) if gs else 1.5
	var fullscr := bool(gs.fullscreen) if gs else false
	
	if volume_slider:
		volume_slider.set_value_no_signal(vol_pct)
		_update_volume_label(vol_pct)
	if auto_heal_toggle:
		auto_heal_toggle.set_pressed_no_signal(auto_heal)
		_refresh_toggle_visual(auto_heal_toggle)
	if hp_text_toggle:
		hp_text_toggle.set_pressed_no_signal(show_hp)
		_refresh_toggle_visual(hp_text_toggle)
	if zoom_slider:
		zoom_slider.set_value_no_signal(zoom_val)
		_update_zoom_label(zoom_val)
	if fullscreen_toggle:
		fullscreen_toggle.set_pressed_no_signal(fullscr)
		_refresh_toggle_visual(fullscreen_toggle)

func _apply_to_settings() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if not gs:
		return
	if volume_slider:
		gs.master_volume = clampf(volume_slider.value / 100.0, 0.0, 1.0)
	if auto_heal_toggle:
		gs.auto_heal_enabled = auto_heal_toggle.button_pressed
	if hp_text_toggle:
		gs.show_hp_text = hp_text_toggle.button_pressed
	if zoom_slider:
		gs.camera_zoom = zoom_slider.value
	if fullscreen_toggle:
		gs.fullscreen = fullscreen_toggle.button_pressed
	gs.save_settings()

func _setup_toggle_button(btn: Button) -> void:
	if not btn:
		return
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.toggled.connect(func(_pressed: bool) -> void:
		_refresh_toggle_visual(btn)
		_apply_to_settings()
	)
	_setup_action_hover(btn)
	_refresh_toggle_visual(btn)

func _refresh_toggle_visual(btn: Button) -> void:
	if not btn:
		return
	btn.text = "AKTIF" if btn.button_pressed else "MATI"

func _on_volume_changed(val: float) -> void:
	_update_volume_label(val)
	_apply_to_settings()

func _on_volume_step(delta_pct: float) -> void:
	if not volume_slider:
		return
	volume_slider.value = clampf(volume_slider.value + delta_pct, 0.0, 100.0)

func _update_volume_label(val: float) -> void:
	if volume_value_label:
		volume_value_label.text = "%d%%" % roundi(val)

func _on_zoom_changed(val: float) -> void:
	_update_zoom_label(val)
	_apply_to_settings()

func _update_zoom_label(val: float) -> void:
	if zoom_value_label:
		zoom_value_label.text = "%.1fx" % val

func _on_reset_pressed() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs:
		gs.reset_to_defaults(true)
	_load_from_settings()

func _on_close_pressed() -> void:
	_apply_to_settings()
	close_menu()

func _setup_action_hover(btn: Button) -> void:
	if not btn:
		return
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.mouse_entered.connect(func() -> void:
		_tween_button(btn, Vector2(1.05, 1.05), Color(1.08, 1.08, 1.08, 1.0), 0.14)
	)
	btn.mouse_exited.connect(func() -> void:
		_tween_button(btn, Vector2.ONE, Color.WHITE, 0.16)
	)
	btn.button_down.connect(func() -> void:
		_tween_button(btn, Vector2(0.96, 0.96), Color(0.92, 0.92, 0.92, 1.0), 0.08)
	)
	btn.button_up.connect(func() -> void:
		var hov := btn.is_hovered()
		_tween_button(btn, Vector2(1.05, 1.05) if hov else Vector2.ONE, Color(1.08, 1.08, 1.08, 1.0) if hov else Color.WHITE, 0.12)
	)

func _tween_button(btn: Button, target_scale: Vector2, target_mod: Color, duration: float) -> void:
	btn.pivot_offset = btn.size * 0.5
	if _tweens.has(btn) and is_instance_valid(_tweens[btn]):
		_tweens[btn].kill()
	var tween := create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(btn, "scale", target_scale, duration)
	tween.tween_property(btn, "modulate", target_mod, duration)
	_tweens[btn] = tween

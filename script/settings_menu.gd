class_name SettingsMenu
extends Control

signal closed

@onready var dim_overlay: ColorRect = $DimOverlay
@onready var settings_panel: PanelContainer = $CenterContainer/SettingsPanel
@onready var gear_icon: TextureRect = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/HeaderHBox/GearIcon
@onready var title_label: Label = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/HeaderHBox/TitleLabel
@onready var rows_vbox: VBoxContainer = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox

@onready var volume_down_button: Button = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/VolumeRow/VolumeControls/VolumeDownButton
@onready var volume_slider: HSlider = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/VolumeRow/VolumeControls/VolumeSlider
@onready var volume_up_button: Button = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/VolumeRow/VolumeControls/VolumeUpButton
@onready var volume_value_label: Label = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/VolumeRow/VolumeControls/VolumeValueLabel

@onready var zoom_slider: HSlider = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/ZoomRow/ZoomControls/ZoomSlider
@onready var zoom_value_label: Label = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/ZoomRow/ZoomControls/ZoomValueLabel
@onready var fullscreen_toggle: Button = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/InnerCard/RowsVBox/FullscreenRow/FullscreenToggle

@onready var reset_button: Button = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/ButtonsRow/ResetButton
@onready var reset_label: Label = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/ButtonsRow/ResetButton/ResetLabel
@onready var close_button: Button = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/ButtonsRow/CloseButton
@onready var close_label: Label = $CenterContainer/SettingsPanel/MarginContainer/MainVBox/ButtonsRow/CloseButton/CloseLabel

var _tweens: Dictionary = {}
var _is_closing: bool = false
var _gear_click_times: Array[int] = []
var _cheat_sep: HSeparator = null
var _cheat_row: HBoxContainer = null
var _cheat_toggle: Button = null
var _cheat_unlocked_ui: bool = false

func _ready() -> void:
	_setup_cheat_row()
	_setup_gear_secret_trigger()
	_setup_fonts()
	_setup_toggle_button(fullscreen_toggle)
	_setup_toggle_button(_cheat_toggle)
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
	for btn in [volume_down_button, volume_up_button, fullscreen_toggle, _cheat_toggle]:
		if btn:
			btn.add_theme_font_override("font", bold_font)

func _sync_pivots() -> void:
	if settings_panel:
		settings_panel.pivot_offset = settings_panel.size * 0.5
	if gear_icon:
		gear_icon.pivot_offset = gear_icon.size * 0.5
	for btn in [volume_down_button, volume_up_button, fullscreen_toggle, _cheat_toggle, reset_button, close_button]:
		if btn:
			btn.pivot_offset = btn.size * 0.5

func _setup_gear_secret_trigger() -> void:
	if not gear_icon:
		return
	gear_icon.mouse_filter = Control.MOUSE_FILTER_STOP
	gear_icon.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	gear_icon.pivot_offset = gear_icon.size * 0.5
	gear_icon.gui_input.connect(_on_gear_icon_gui_input)

func _on_gear_icon_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var now := Time.get_ticks_msec()
	var recent: Array[int] = []
	for t in _gear_click_times:
		if now - t <= 750:
			recent.append(t)
	recent.append(now)
	_gear_click_times = recent

	if gear_icon:
		gear_icon.pivot_offset = gear_icon.size * 0.5
		var tw := create_tween()
		tw.tween_property(gear_icon, "rotation", gear_icon.rotation + deg_to_rad(45.0), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if _gear_click_times.size() >= 3:
		_gear_click_times.clear()
		_on_gear_triple_clicked()

func _on_gear_triple_clicked() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	var new_state := true
	if gs:
		new_state = not bool(gs.cheat_enabled)
		gs.set_cheat_enabled(new_state)
	_cheat_unlocked_ui = true
	if _cheat_sep:
		_cheat_sep.visible = true
	if _cheat_row:
		_cheat_row.visible = true
	if _cheat_toggle:
		_cheat_toggle.set_pressed_no_signal(new_state)
		_refresh_toggle_visual(_cheat_toggle)
	if gear_icon:
		gear_icon.pivot_offset = gear_icon.size * 0.5
		var tw := create_tween().set_parallel(true)
		tw.tween_property(gear_icon, "rotation", gear_icon.rotation + TAU, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(gear_icon, "modulate", Color(1.3, 1.15, 0.5, 1.0) if new_state else Color.WHITE, 0.2)

func _setup_cheat_row() -> void:
	if not rows_vbox or _cheat_row != null:
		return
	_cheat_sep = HSeparator.new()
	_cheat_sep.name = "SepCheat"
	var sep_style := StyleBoxFlat.new()
	sep_style.bg_color = Color(1, 0.878431, 0.705882, 0.14)
	sep_style.content_margin_top = 1.0
	sep_style.content_margin_bottom = 1.0
	_cheat_sep.add_theme_stylebox_override("separator", sep_style)
	_cheat_sep.visible = false

	_cheat_row = HBoxContainer.new()
	_cheat_row.name = "CheatRow"
	_cheat_row.add_theme_constant_override("separation", 16)
	_cheat_row.visible = false

	var lbl_vbox := VBoxContainer.new()
	lbl_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_vbox.add_theme_constant_override("separation", 2)

	var t_lbl := Label.new()
	t_lbl.text = "Cheat Code"
	t_lbl.add_theme_color_override("font_color", Color(1, 0.960784, 0.878431, 1))
	t_lbl.add_theme_font_size_override("font_size", 16)
	lbl_vbox.add_child(t_lbl)

	var d_lbl := Label.new()
	d_lbl.text = "Aktifkan tombol command (`) untuk menggunakan cheat"
	d_lbl.add_theme_color_override("font_color", Color(0.796078, 0.709804, 0.596078, 1))
	d_lbl.add_theme_font_size_override("font_size", 12)
	lbl_vbox.add_child(d_lbl)

	_cheat_row.add_child(lbl_vbox)

	_cheat_toggle = Button.new()
	_cheat_toggle.name = "CheatToggle"
	_cheat_toggle.custom_minimum_size = Vector2(96, 40)
	_cheat_toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cheat_toggle.toggle_mode = true
	_cheat_toggle.text = "MATI"
	_cheat_toggle.add_theme_color_override("font_color", Color.WHITE)
	_cheat_toggle.add_theme_color_override("font_outline_color", Color(0.117647, 0.0666667, 0.0352941, 1))
	_cheat_toggle.add_theme_constant_override("outline_size", 5)
	_cheat_toggle.add_theme_font_size_override("font_size", 15)

	if fullscreen_toggle:
		for st_name in ["normal", "pressed", "hover", "hover_pressed", "focus"]:
			var st := fullscreen_toggle.get_theme_stylebox(st_name)
			if st:
				_cheat_toggle.add_theme_stylebox_override(st_name, st)

	_cheat_row.add_child(_cheat_toggle)

	var controls_box := rows_vbox.get_node_or_null("ControlsBox")
	if controls_box:
		var idx := controls_box.get_index()
		rows_vbox.add_child(_cheat_sep)
		rows_vbox.move_child(_cheat_sep, idx)
		rows_vbox.add_child(_cheat_row)
		rows_vbox.move_child(_cheat_row, idx + 1)
	else:
		rows_vbox.add_child(_cheat_sep)
		rows_vbox.add_child(_cheat_row)

func _load_from_settings() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	var vol_pct := roundf((float(gs.master_volume) if gs else 1.0) * 100.0)
	var zoom_val := float(gs.camera_zoom) if gs else 1.5
	var fullscr := bool(gs.fullscreen) if gs else false
	var cheat_on := bool(gs.cheat_enabled) if gs else false
	
	if volume_slider:
		volume_slider.set_value_no_signal(vol_pct)
		_update_volume_label(vol_pct)
	if zoom_slider:
		zoom_slider.set_value_no_signal(zoom_val)
		_update_zoom_label(zoom_val)
	if fullscreen_toggle:
		fullscreen_toggle.set_pressed_no_signal(fullscr)
		_refresh_toggle_visual(fullscreen_toggle)
	if _cheat_toggle:
		_cheat_toggle.set_pressed_no_signal(cheat_on)
		_refresh_toggle_visual(_cheat_toggle)
	var show_cheat_row := _cheat_unlocked_ui or cheat_on
	if _cheat_sep:
		_cheat_sep.visible = show_cheat_row
	if _cheat_row:
		_cheat_row.visible = show_cheat_row

func _apply_to_settings() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if not gs:
		return
	if volume_slider:
		gs.master_volume = clampf(volume_slider.value / 100.0, 0.0, 1.0)
	if zoom_slider:
		gs.camera_zoom = zoom_slider.value
	if fullscreen_toggle:
		gs.fullscreen = fullscreen_toggle.button_pressed
	if _cheat_toggle and (_cheat_unlocked_ui or _cheat_row.visible):
		gs.set_cheat_enabled(_cheat_toggle.button_pressed)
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
	_cheat_unlocked_ui = false
	if gear_icon:
		gear_icon.modulate = Color.WHITE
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

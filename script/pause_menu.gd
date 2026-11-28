class_name PauseMenu
extends CanvasLayer

const OUTLINE_DARK := Color(0.117647, 0.0666667, 0.0352941, 1.0)
const CREAM_LIGHT := Color(1.0, 0.960784, 0.878431, 1.0)
const GOLD_ACCENT := Color(1.0, 0.827451, 0.360784, 1.0)

@export_file("*.tscn") var restart_scene: String = "res://scenes/area1.tscn"
@export_file("*.tscn") var main_menu_scene: String = "res://scenes/homescreen.tscn"

@onready var hud_layer: Control = $HudLayer
@onready var hud_menu_button: Button = $HudLayer/HudMenuButton
@onready var hud_menu_bars_icon: Control = $HudLayer/HudMenuButton/HBoxContainer/MenuBarsIcon
@onready var hud_menu_label: Label = $HudLayer/HudMenuButton/HBoxContainer/MenuButtonLabel

@onready var menu_container: Control = $MenuContainer
@onready var dim_overlay: ColorRect = $MenuContainer/DimOverlay
@onready var pause_panel: PanelContainer = $MenuContainer/CenterContainer/PausePanel
@onready var pause_badge_icon: Control = $MenuContainer/CenterContainer/PausePanel/MarginContainer/MainVBox/HeaderVBox/HeaderRow/PauseBadgeIcon
@onready var title_label: Label = $MenuContainer/CenterContainer/PausePanel/MarginContainer/MainVBox/HeaderVBox/HeaderRow/TitleLabel

@onready var resume_button: Button = $MenuContainer/CenterContainer/PausePanel/MarginContainer/MainVBox/InnerCard/ButtonsVBox/ResumeButton
@onready var resume_label: Label = $MenuContainer/CenterContainer/PausePanel/MarginContainer/MainVBox/InnerCard/ButtonsVBox/ResumeButton/HBoxContainer/ResumeLabel
@onready var restart_button: Button = $MenuContainer/CenterContainer/PausePanel/MarginContainer/MainVBox/InnerCard/ButtonsVBox/RestartButton
@onready var restart_icon: Control = $MenuContainer/CenterContainer/PausePanel/MarginContainer/MainVBox/InnerCard/ButtonsVBox/RestartButton/HBoxContainer/RestartIcon
@onready var restart_label: Label = $MenuContainer/CenterContainer/PausePanel/MarginContainer/MainVBox/InnerCard/ButtonsVBox/RestartButton/HBoxContainer/RestartLabel
@onready var menu_button: Button = $MenuContainer/CenterContainer/PausePanel/MarginContainer/MainVBox/InnerCard/ButtonsVBox/MenuButton
@onready var menu_label: Label = $MenuContainer/CenterContainer/PausePanel/MarginContainer/MainVBox/InnerCard/ButtonsVBox/MenuButton/HBoxContainer/MenuLabel

@onready var volume_icon: Control = $MenuContainer/CenterContainer/PausePanel/MarginContainer/MainVBox/InnerCard/ButtonsVBox/VolumeSection/VolumeHeaderRow/VolumeIcon
@onready var volume_title_label: Label = $MenuContainer/CenterContainer/PausePanel/MarginContainer/MainVBox/InnerCard/ButtonsVBox/VolumeSection/VolumeHeaderRow/VolumeTitleLabel
@onready var volume_value_label: Label = $MenuContainer/CenterContainer/PausePanel/MarginContainer/MainVBox/InnerCard/ButtonsVBox/VolumeSection/VolumeHeaderRow/VolumeValueLabel
@onready var volume_down_button: Button = $MenuContainer/CenterContainer/PausePanel/MarginContainer/MainVBox/InnerCard/ButtonsVBox/VolumeSection/VolumeControlsRow/VolumeDownButton
@onready var volume_slider: HSlider = $MenuContainer/CenterContainer/PausePanel/MarginContainer/MainVBox/InnerCard/ButtonsVBox/VolumeSection/VolumeControlsRow/VolumeSlider
@onready var volume_up_button: Button = $MenuContainer/CenterContainer/PausePanel/MarginContainer/MainVBox/InnerCard/ButtonsVBox/VolumeSection/VolumeControlsRow/VolumeUpButton

var buttons: Array[Button] = []
var current_index: int = 0
var is_menu_open: bool = false

var _target_player: Node = null
var _is_blocked_by_death: bool = false
var _is_action_locked: bool = false
var _panel_tween: Tween = null
var _button_tweens: Dictionary = {}
var _current_volume_pct: float = 100.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	_ensure_nodes()
	_setup_fonts()
	_setup_custom_icons()
	_setup_hud_button()
	_setup_buttons()
	_setup_volume_controls()
	_bind_player()
	_sync_volume_from_settings()
	_refresh_labels()
	var gs := get_node_or_null("/root/GameSettings")
	if gs and gs.has_signal("settings_changed") and not gs.settings_changed.is_connected(_sync_volume_from_settings):
		gs.settings_changed.connect(_sync_volume_from_settings)
	close_pause_menu(false)
	call_deferred("_sync_pivots")

func _exit_tree() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs and gs.has_signal("settings_changed") and gs.settings_changed.is_connected(_sync_volume_from_settings):
		gs.settings_changed.disconnect(_sync_volume_from_settings)

func _ensure_nodes() -> void:
	if not menu_container:
		menu_container = get_node_or_null("MenuContainer")
	if not resume_button:
		resume_button = find_child("ResumeButton", true, false) as Button
	if not restart_button:
		restart_button = find_child("RestartButton", true, false) as Button
	if not menu_button:
		menu_button = find_child("MenuButton", true, false) as Button
	
	if buttons.is_empty():
		if resume_button:
			buttons.append(resume_button)
		if restart_button:
			buttons.append(restart_button)
		if menu_button:
			buttons.append(menu_button)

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
	
	for lbl in [hud_menu_label, title_label, resume_label, restart_label, menu_label, volume_title_label, volume_value_label]:
		if lbl:
			lbl.add_theme_font_override("font", bold_font)
	for btn in [volume_down_button, volume_up_button]:
		if btn:
			btn.add_theme_font_override("font", bold_font)

func _setup_custom_icons() -> void:
	if hud_menu_bars_icon and not hud_menu_bars_icon.draw.is_connected(_draw_menu_bars_icon):
		hud_menu_bars_icon.draw.connect(_draw_menu_bars_icon)
		hud_menu_bars_icon.queue_redraw()
	if pause_badge_icon and not pause_badge_icon.draw.is_connected(_draw_pause_badge_icon):
		pause_badge_icon.draw.connect(_draw_pause_badge_icon)
		pause_badge_icon.queue_redraw()
	if restart_icon and not restart_icon.draw.is_connected(_draw_restart_icon):
		restart_icon.draw.connect(_draw_restart_icon)
		restart_icon.queue_redraw()
	if volume_icon and not volume_icon.draw.is_connected(_draw_volume_icon):
		volume_icon.draw.connect(_draw_volume_icon)
		volume_icon.queue_redraw()

func _sync_pivots() -> void:
	if pause_panel:
		pause_panel.pivot_offset = pause_panel.size * 0.5
	if hud_menu_button:
		hud_menu_button.pivot_offset = hud_menu_button.size * 0.5
	for btn in buttons:
		if btn:
			btn.pivot_offset = btn.size * 0.5
	for btn in [volume_down_button, volume_up_button]:
		if btn:
			btn.pivot_offset = btn.size * 0.5

func _bind_player() -> void:
	var parent := get_parent()
	if parent and (parent is Player or parent.is_in_group("player")):
		_target_player = parent
	elif get_tree():
		var players := get_tree().get_nodes_in_group("player")
		if players.size() > 0:
			_target_player = players[0]
	
	if _target_player and _target_player.has_signal("died"):
		if not _target_player.is_connected("died", _on_player_died):
			_target_player.connect("died", _on_player_died)

func _on_player_died() -> void:
	_is_blocked_by_death = true
	if is_menu_open:
		close_pause_menu(false)
	_refresh_hud_button_visibility()

func _setup_hud_button() -> void:
	if not hud_menu_button:
		return
	hud_menu_button.focus_mode = Control.FOCUS_NONE
	hud_menu_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if not hud_menu_button.pressed.is_connected(_on_hud_menu_pressed):
		hud_menu_button.pressed.connect(_on_hud_menu_pressed)
	hud_menu_button.mouse_entered.connect(func() -> void:
		_animate_button(hud_menu_button, Vector2(1.06, 1.06), Color(1.08, 1.08, 1.08, 1.0), 0.14)
	)
	hud_menu_button.mouse_exited.connect(func() -> void:
		_animate_button(hud_menu_button, Vector2.ONE, Color.WHITE, 0.16)
	)
	hud_menu_button.button_down.connect(func() -> void:
		_animate_button(hud_menu_button, Vector2(0.95, 0.95), Color(0.92, 0.92, 0.92, 1.0), 0.08)
	)
	hud_menu_button.button_up.connect(func() -> void:
		var hov := hud_menu_button.is_hovered()
		_animate_button(hud_menu_button, Vector2(1.06, 1.06) if hov else Vector2.ONE, Color(1.08, 1.08, 1.08, 1.0) if hov else Color.WHITE, 0.12)
	)

func _on_hud_menu_pressed() -> void:
	if not is_menu_open:
		open_pause_menu()

func _setup_buttons() -> void:
	_ensure_nodes()
	for i in range(buttons.size()):
		var btn := buttons[i]
		if not btn:
			continue
		btn.focus_mode = Control.FOCUS_ALL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var idx := i
		btn.mouse_entered.connect(func() -> void: _on_button_mouse_entered(idx))
		btn.pressed.connect(func() -> void: _on_button_pressed(idx))
		btn.button_down.connect(func() -> void:
			_animate_button(btn, Vector2(0.96, 0.96), Color(0.92, 0.92, 0.92, 1.0), 0.08)
		)
		btn.button_up.connect(func() -> void:
			_update_button_highlights()
		)

func _setup_volume_controls() -> void:
	if volume_slider:
		volume_slider.focus_mode = Control.FOCUS_NONE
		volume_slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if not volume_slider.value_changed.is_connected(_on_volume_slider_changed):
			volume_slider.value_changed.connect(_on_volume_slider_changed)
	_setup_volume_step_button(volume_down_button, -5.0)
	_setup_volume_step_button(volume_up_button, 5.0)

func _setup_volume_step_button(btn: Button, delta_pct: float) -> void:
	if not btn:
		return
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var cb := _adjust_volume.bind(delta_pct, false)
	if not btn.pressed.is_connected(cb):
		btn.pressed.connect(cb)
	btn.mouse_entered.connect(func() -> void:
		_animate_button(btn, Vector2(1.07, 1.07), Color(1.08, 1.08, 1.08, 1.0), 0.12)
	)
	btn.mouse_exited.connect(func() -> void:
		_animate_button(btn, Vector2.ONE, Color.WHITE, 0.14)
	)
	btn.button_down.connect(func() -> void:
		_animate_button(btn, Vector2(0.94, 0.94), Color(0.92, 0.92, 0.92, 1.0), 0.08)
	)
	btn.button_up.connect(func() -> void:
		var hov := btn.is_hovered()
		_animate_button(btn, Vector2(1.07, 1.07) if hov else Vector2.ONE, Color(1.08, 1.08, 1.08, 1.0) if hov else Color.WHITE, 0.1)
	)

func _sync_volume_from_settings() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	var vol_pct := roundf((float(gs.master_volume) if gs else 1.0) * 100.0)
	_current_volume_pct = clampf(vol_pct, 0.0, 100.0)
	if volume_slider:
		volume_slider.set_value_no_signal(_current_volume_pct)
	_update_volume_ui(_current_volume_pct)

func _on_volume_slider_changed(val: float) -> void:
	_current_volume_pct = clampf(val, 0.0, 100.0)
	_update_volume_ui(_current_volume_pct)
	var gs := get_node_or_null("/root/GameSettings")
	if gs and gs.has_method("set_master_volume"):
		gs.call("set_master_volume", _current_volume_pct / 100.0, true)
	elif gs:
		gs.master_volume = _current_volume_pct / 100.0
		gs.save_settings()

func _adjust_volume(delta_pct: float, play_feedback: bool = false) -> void:
	if _is_action_locked:
		return
	var next_val := clampf(_current_volume_pct + delta_pct, 0.0, 100.0)
	if volume_slider:
		volume_slider.value = next_val
	else:
		_on_volume_slider_changed(next_val)
	if play_feedback:
		var ui_sound := get_node_or_null("/root/UISound")
		if ui_sound and ui_sound.has_method("play_hover"):
			ui_sound.call("play_hover")

func _update_volume_ui(vol_pct: float) -> void:
	if volume_value_label:
		volume_value_label.text = "%d%%" % roundi(vol_pct)
	if volume_icon:
		volume_icon.queue_redraw()

func _can_open_pause() -> bool:
	if _is_blocked_by_death or _is_action_locked:
		return false
	var cheat := get_node_or_null("/root/CheatConsole")
	if cheat and cheat.get("is_open") == true:
		return false
	if is_instance_valid(_target_player) and "current_health" in _target_player:
		if int(_target_player.get("current_health")) <= 0:
			return false
	var sm := get_node_or_null("/root/SceneManager")
	if sm and sm.get("is_transitioning") == true:
		return false
	var parent := get_parent()
	if parent:
		var game_over := parent.get_node_or_null("GameOverMenu")
		if game_over and game_over.get("is_open") == true:
			return false
	return true

func _refresh_hud_button_visibility() -> void:
	if hud_layer:
		hud_layer.visible = (not is_menu_open) and (not _is_blocked_by_death)

func _input(event: InputEvent) -> void:
	if _is_action_locked:
		return
	var cheat := get_node_or_null("/root/CheatConsole")
	if cheat and cheat.get("is_open") == true:
		return
	if not (event is InputEventKey and event.is_pressed()):
		return
	
	var key_event := event as InputEventKey
	var is_echo := key_event.is_echo()
	
	# Tombol Escape: Membuka dan menutup Pause Menu
	if key_event.keycode == KEY_ESCAPE and not is_echo:
		if is_menu_open:
			resume_game()
			var vp := get_viewport()
			if vp:
				vp.set_input_as_handled()
		elif _can_open_pause():
			open_pause_menu()
			var vp := get_viewport()
			if vp:
				vp.set_input_as_handled()
		return
	
	# Jika Pause Menu sedang terbuka, tangani navigasi keyboard & volume
	if is_menu_open:
		var handled := false
		if (key_event.keycode == KEY_W or key_event.keycode == KEY_UP) and not is_echo:
			_move_selection(-1)
			handled = true
		elif (key_event.keycode == KEY_S or key_event.keycode == KEY_DOWN) and not is_echo:
			_move_selection(1)
			handled = true
		elif key_event.keycode == KEY_A or key_event.keycode == KEY_LEFT:
			_adjust_volume(-5.0, not is_echo)
			handled = true
		elif key_event.keycode == KEY_D or key_event.keycode == KEY_RIGHT:
			_adjust_volume(5.0, not is_echo)
			handled = true
		elif (key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER or key_event.keycode == KEY_SPACE) and not is_echo:
			_activate_current_selection()
			handled = true
		
		if handled:
			var vp := get_viewport()
			if vp:
				vp.set_input_as_handled()

func toggle_pause() -> void:
	if is_menu_open:
		resume_game()
	else:
		open_pause_menu()

func open_pause_menu() -> void:
	if not _can_open_pause():
		return
	
	_ensure_nodes()
	_refresh_labels()
	_sync_volume_from_settings()
	is_menu_open = true
	var tree := get_tree()
	if tree:
		tree.paused = true
	
	_refresh_hud_button_visibility()
	
	if menu_container:
		menu_container.visible = true
	else:
		visible = true
	
	current_index = 0
	if buttons.size() > 0 and buttons[0]:
		buttons[0].grab_focus()
	_sync_pivots()
	_update_button_highlights()
	_play_open_animation()

func _is_in_boss_fight() -> bool:
	var tree := get_tree()
	if not tree or not tree.current_scene:
		return false
	var scene_path := tree.current_scene.scene_file_path.to_lower()
	if "boss_fight" in scene_path or "boss" in tree.current_scene.name.to_lower():
		return true
	if tree.current_scene.find_child("BossFightManager", true, false) != null:
		return true
	return false

func _refresh_labels() -> void:
	_ensure_nodes()
	if restart_label:
		restart_label.text = "RESTART" if _is_in_boss_fight() else "NEW GAME"

func close_pause_menu(unpause: bool = true) -> void:
	_ensure_nodes()
	if _panel_tween and _panel_tween.is_valid():
		_panel_tween.kill()
	is_menu_open = false
	var tree := get_tree()
	if unpause and tree:
		tree.paused = false
	
	if menu_container:
		menu_container.visible = false
	else:
		visible = false
	if hud_menu_button:
		if _button_tweens.has(hud_menu_button) and is_instance_valid(_button_tweens[hud_menu_button]):
			_button_tweens[hud_menu_button].kill()
		hud_menu_button.scale = Vector2.ONE
		hud_menu_button.modulate = Color.WHITE
	_refresh_hud_button_visibility()

func resume_game() -> void:
	if _is_action_locked:
		return
	close_pause_menu(true)

func restart_game() -> void:
	if _is_action_locked or _is_scene_transitioning():
		return
	if _is_in_boss_fight():
		restart_boss_fight()
	else:
		start_new_game()

func restart_boss_fight() -> void:
	if _is_action_locked or _is_scene_transitioning():
		return
	_lock_actions()
	close_pause_menu(false)
	var sm := get_node_or_null("/root/SceneManager")
	if sm and sm.has_method("restart_boss_fight"):
		sm.call("restart_boss_fight", 0.3)
	else:
		var map_mgr := get_node_or_null("/root/MapStateManager")
		if map_mgr and map_mgr.has_method("reset_map_state"):
			map_mgr.call("reset_map_state", "res://scenes/boss_fight.tscn")
		if sm and sm.has_method("change_scene"):
			sm.change_scene("res://scenes/boss_fight.tscn", Vector2.ZERO, "", true, 0.3, false, "Boss Fight", true)
		elif is_inside_tree() and get_tree():
			get_tree().paused = false
			get_tree().change_scene_to_file("res://scenes/boss_fight.tscn")

func start_new_game() -> void:
	if _is_action_locked or _is_scene_transitioning():
		return
	_lock_actions()
	close_pause_menu(false)
	_transition_with_reset(restart_scene)

func quit_to_menu() -> void:
	if _is_action_locked or _is_scene_transitioning():
		return
	_lock_actions()
	if _is_run_completed():
		_transition_with_reset(main_menu_scene)
	else:
		_save_current_run_checkpoint()
		_transition_preserve_state(main_menu_scene)

func _is_run_completed() -> bool:
	var tree := get_tree()
	if not tree or not tree.current_scene:
		return false
	var boss_mgr := tree.current_scene.find_child("BossFightManager", true, false)
	if boss_mgr and boss_mgr.has_method("is_victory_completed"):
		return bool(boss_mgr.call("is_victory_completed"))
	return false

func _save_current_run_checkpoint() -> void:
	var tree := get_tree()
	if not tree or not tree.current_scene:
		return
	var map_mgr := get_node_or_null("/root/MapStateManager")
	if map_mgr and map_mgr.has_method("save_checkpoint"):
		map_mgr.call("save_checkpoint", tree.current_scene, _target_player)

func _is_scene_transitioning() -> bool:
	var sm := get_node_or_null("/root/SceneManager")
	return sm != null and sm.get("is_transitioning") == true

func _lock_actions() -> void:
	_is_action_locked = true
	for btn in buttons:
		if btn:
			btn.disabled = true
	if hud_menu_button:
		hud_menu_button.disabled = true
	if volume_down_button:
		volume_down_button.disabled = true
	if volume_up_button:
		volume_up_button.disabled = true
	if volume_slider:
		volume_slider.editable = false

func _transition_preserve_state(target_path: String) -> void:
	var scene_manager := get_node_or_null("/root/SceneManager")
	if scene_manager and scene_manager.has_method("change_scene"):
		scene_manager.change_scene(target_path, Vector2.ZERO, "", true, 0.3, false)
	elif is_inside_tree() and get_tree():
		var map_mgr := get_node_or_null("/root/MapStateManager")
		if map_mgr and map_mgr.has_method("save_map_state") and get_tree().current_scene:
			map_mgr.save_map_state(get_tree().current_scene)
		get_tree().paused = false
		get_tree().change_scene_to_file(target_path)

func _transition_with_reset(target_path: String) -> void:
	var scene_manager := get_node_or_null("/root/SceneManager")
	if scene_manager and scene_manager.has_method("change_scene"):
		scene_manager.change_scene(target_path, Vector2.ZERO, "", true, 0.3, true)
	elif is_inside_tree() and get_tree():
		var map_mgr := get_node_or_null("/root/MapStateManager")
		if map_mgr and map_mgr.has_method("reset_all_states"):
			map_mgr.reset_all_states()
		var score_mgr := get_node_or_null("/root/ScoreManager")
		if score_mgr and score_mgr.has_method("reset_score"):
			score_mgr.reset_score()
		get_tree().paused = false
		get_tree().change_scene_to_file(target_path)

func _play_open_animation() -> void:
	if not is_inside_tree():
		return
	if _panel_tween and _panel_tween.is_valid():
		_panel_tween.kill()
	if dim_overlay:
		dim_overlay.modulate.a = 0.0
	if pause_panel:
		pause_panel.pivot_offset = pause_panel.size * 0.5
		pause_panel.scale = Vector2(0.86, 0.86)
		pause_panel.modulate.a = 0.0
	
	_panel_tween = create_tween().set_parallel(true)
	_panel_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if dim_overlay:
		_panel_tween.tween_property(dim_overlay, "modulate:a", 1.0, 0.18)
	if pause_panel:
		_panel_tween.tween_property(pause_panel, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_panel_tween.tween_property(pause_panel, "modulate:a", 1.0, 0.18)

func _move_selection(delta_idx: int) -> void:
	_ensure_nodes()
	if buttons.is_empty():
		return
	current_index = posmod(current_index + delta_idx, buttons.size())
	if buttons[current_index]:
		buttons[current_index].grab_focus()
	var ui_sound := get_node_or_null("/root/UISound")
	if ui_sound and ui_sound.has_method("play_hover"):
		ui_sound.call("play_hover")
	_update_button_highlights()

func _on_button_mouse_entered(index: int) -> void:
	_ensure_nodes()
	current_index = index
	if buttons[current_index]:
		buttons[current_index].grab_focus()
	_update_button_highlights()

func _on_button_pressed(index: int) -> void:
	current_index = index
	_activate_current_selection()

func _activate_current_selection() -> void:
	match current_index:
		0:
			resume_game()
		1:
			restart_game()
		2:
			quit_to_menu()

func _update_button_highlights() -> void:
	_ensure_nodes()
	for i in range(buttons.size()):
		var btn := buttons[i]
		if not btn:
			continue
		var selected := (i == current_index)
		var ring := btn.get_node_or_null("FocusOutline") as Control
		if ring:
			ring.visible = selected
		if selected:
			_animate_button(btn, Vector2(1.04, 1.04), Color(1.07, 1.07, 1.07, 1.0), 0.14)
		else:
			_animate_button(btn, Vector2.ONE, Color.WHITE, 0.16)

func _animate_button(btn: Button, target_scale: Vector2, target_modulate: Color, duration: float) -> void:
	if not btn or not is_inside_tree():
		return
	btn.pivot_offset = btn.size * 0.5
	if _button_tweens.has(btn) and is_instance_valid(_button_tweens[btn]):
		_button_tweens[btn].kill()
	
	var tween := create_tween().set_parallel(true)
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(btn, "scale", target_scale, duration)
	tween.tween_property(btn, "modulate", target_modulate, duration)
	_button_tweens[btn] = tween

# ==============================================================================
# CUSTOM DRAWN ICONS (NO EXTRA IMPORT FILES NEEDED)
# ==============================================================================

func _draw_menu_bars_icon() -> void:
	if not hud_menu_bars_icon:
		return
	for y in [3.0, 9.0, 15.0]:
		hud_menu_bars_icon.draw_rect(Rect2(1.0, y - 1.0, 18.0, 5.0), OUTLINE_DARK)
		hud_menu_bars_icon.draw_rect(Rect2(2.0, y, 16.0, 3.0), CREAM_LIGHT)

func _draw_pause_badge_icon() -> void:
	if not pause_badge_icon:
		return
	for x in [4.0, 15.0]:
		pause_badge_icon.draw_rect(Rect2(x - 1.5, 2.5, 8.0, 21.0), OUTLINE_DARK)
		pause_badge_icon.draw_rect(Rect2(x, 4.0, 5.0, 18.0), GOLD_ACCENT)
		pause_badge_icon.draw_rect(Rect2(x, 4.0, 5.0, 4.0), CREAM_LIGHT)

func _draw_restart_icon() -> void:
	if not restart_icon:
		return
	var c := Vector2(12.0, 12.0)
	var r := 7.5
	var start_a := 0.25 * PI
	var end_a := 1.75 * PI
	# Garis tepi gelap + lengkungan putih
	restart_icon.draw_arc(c, r, start_a, end_a, 24, OUTLINE_DARK, 5.5, true)
	restart_icon.draw_arc(c, r, start_a, end_a, 24, Color.WHITE, 2.8, true)
	# Ujung panah searah jarum jam
	var p := c + Vector2(cos(end_a), sin(end_a)) * r
	var t := Vector2(-sin(end_a), cos(end_a))
	var n := Vector2(cos(end_a), sin(end_a))
	var outer_tri := PackedVector2Array([
		p + t * 6.0,
		p - t * 2.8 + n * 5.6,
		p - t * 2.8 - n * 5.6
	])
	var inner_tri := PackedVector2Array([
		p + t * 4.4,
		p - t * 1.9 + n * 3.9,
		p - t * 1.9 - n * 3.9
	])
	restart_icon.draw_colored_polygon(outer_tri, OUTLINE_DARK)
	restart_icon.draw_colored_polygon(inner_tri, Color.WHITE)

func _draw_volume_icon() -> void:
	if not volume_icon:
		return
	var body_outer := PackedVector2Array([
		Vector2(1.0, 6.0),
		Vector2(5.5, 6.0),
		Vector2(10.5, 1.8),
		Vector2(11.8, 1.8),
		Vector2(11.8, 18.2),
		Vector2(10.5, 18.2),
		Vector2(5.5, 14.0),
		Vector2(1.0, 14.0)
	])
	var body_inner := PackedVector2Array([
		Vector2(2.3, 7.3),
		Vector2(6.0, 7.3),
		Vector2(10.4, 3.6),
		Vector2(10.4, 16.4),
		Vector2(6.0, 12.7),
		Vector2(2.3, 12.7)
	])
	volume_icon.draw_colored_polygon(body_outer, OUTLINE_DARK)
	volume_icon.draw_colored_polygon(body_inner, CREAM_LIGHT)
	if _current_volume_pct <= 0.5:
		volume_icon.draw_line(Vector2(13.5, 7.0), Vector2(18.5, 13.0), OUTLINE_DARK, 3.4)
		volume_icon.draw_line(Vector2(18.5, 7.0), Vector2(13.5, 13.0), OUTLINE_DARK, 3.4)
		volume_icon.draw_line(Vector2(13.5, 7.0), Vector2(18.5, 13.0), Color(0.95, 0.35, 0.25, 1.0), 1.8)
		volume_icon.draw_line(Vector2(18.5, 7.0), Vector2(13.5, 13.0), Color(0.95, 0.35, 0.25, 1.0), 1.8)
	else:
		var origin := Vector2(11.2, 10.0)
		volume_icon.draw_arc(origin, 3.8, -0.65, 0.65, 12, OUTLINE_DARK, 3.6, true)
		volume_icon.draw_arc(origin, 3.8, -0.65, 0.65, 12, GOLD_ACCENT, 1.8, true)
		if _current_volume_pct >= 50.0:
			volume_icon.draw_arc(origin, 6.8, -0.72, 0.72, 14, OUTLINE_DARK, 3.6, true)
			volume_icon.draw_arc(origin, 6.8, -0.72, 0.72, 14, GOLD_ACCENT, 1.8, true)

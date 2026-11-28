class_name GameOverMenu
extends CanvasLayer

const OUTLINE_DARK := Color(0.101961, 0.0431373, 0.027451, 1.0)
const BONE_CREAM := Color(0.980392, 0.929412, 0.839216, 1.0)
const CRIMSON_BADGE := Color(0.560784, 0.129412, 0.129412, 1.0)
const EMBER_EYE := Color(1.0, 0.321569, 0.2, 1.0)

@export_file("*.tscn") var restart_scene: String = "res://scenes/area1.tscn"
@export_file("*.tscn") var main_menu_scene: String = "res://scenes/homescreen.tscn"

@onready var overlay_root: Control = $OverlayRoot
@onready var dim_overlay: ColorRect = $OverlayRoot/DimOverlay
@onready var game_over_panel: PanelContainer = $OverlayRoot/CenterContainer/GameOverPanel
@onready var skull_icon: Control = $OverlayRoot/CenterContainer/GameOverPanel/MarginContainer/MainVBox/HeaderVBox/EmblemCenter/SkullIcon
@onready var title_label: Label = $OverlayRoot/CenterContainer/GameOverPanel/MarginContainer/MainVBox/HeaderVBox/TitleLabel
@onready var score_heading: Label = $OverlayRoot/CenterContainer/GameOverPanel/MarginContainer/MainVBox/ScoreCard/ScoreVBox/ScoreHeading
@onready var trophy_icon: TextureRect = $OverlayRoot/CenterContainer/GameOverPanel/MarginContainer/MainVBox/ScoreCard/ScoreVBox/ScoreRow/TrophyIcon
@onready var score_value_label: Label = $OverlayRoot/CenterContainer/GameOverPanel/MarginContainer/MainVBox/ScoreCard/ScoreVBox/ScoreRow/ScoreValueLabel

@onready var restart_button: Button = $OverlayRoot/CenterContainer/GameOverPanel/MarginContainer/MainVBox/ButtonsRow/RestartButton
@onready var restart_icon: Control = $OverlayRoot/CenterContainer/GameOverPanel/MarginContainer/MainVBox/ButtonsRow/RestartButton/HBoxContainer/RestartIcon
@onready var restart_label: Label = $OverlayRoot/CenterContainer/GameOverPanel/MarginContainer/MainVBox/ButtonsRow/RestartButton/HBoxContainer/RestartLabel
@onready var menu_button: Button = $OverlayRoot/CenterContainer/GameOverPanel/MarginContainer/MainVBox/ButtonsRow/MenuButton
@onready var menu_label: Label = $OverlayRoot/CenterContainer/GameOverPanel/MarginContainer/MainVBox/ButtonsRow/MenuButton/HBoxContainer/MenuLabel

var buttons: Array[Button] = []
var current_index: int = 0
var is_open: bool = false

var _target_player: Node = null
var _is_action_locked: bool = false
var _panel_tween: Tween = null
var _score_tween: Tween = null
var _button_tweens: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 110
	_ensure_nodes()
	_setup_fonts()
	_setup_custom_icons()
	_setup_buttons()
	_bind_player()
	_refresh_labels()
	if overlay_root:
		overlay_root.visible = false
	call_deferred("_sync_pivots")

func _ensure_nodes() -> void:
	if not overlay_root:
		overlay_root = get_node_or_null("OverlayRoot")
	if not restart_button:
		restart_button = find_child("RestartButton", true, false) as Button
	if not menu_button:
		menu_button = find_child("MenuButton", true, false) as Button
	
	if buttons.is_empty():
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
	
	for lbl in [title_label, score_heading, score_value_label, restart_label, menu_label]:
		if lbl:
			lbl.add_theme_font_override("font", bold_font)

func _setup_custom_icons() -> void:
	if skull_icon and not skull_icon.draw.is_connected(_draw_skull_icon):
		skull_icon.draw.connect(_draw_skull_icon)
		skull_icon.queue_redraw()
	if restart_icon and not restart_icon.draw.is_connected(_draw_restart_icon):
		restart_icon.draw.connect(_draw_restart_icon)
		restart_icon.queue_redraw()

func _sync_pivots() -> void:
	if game_over_panel:
		game_over_panel.pivot_offset = game_over_panel.size * 0.5
	if trophy_icon:
		trophy_icon.pivot_offset = trophy_icon.size * 0.5
	for btn in buttons:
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

func _on_player_died() -> void:
	show_game_over()

func show_game_over(override_score: int = -1) -> void:
	if is_open:
		return
	_ensure_nodes()
	_refresh_labels()
	is_open = true
	
	var final_score := override_score
	if final_score < 0:
		var score_mgr := get_node_or_null("/root/ScoreManager")
		if score_mgr and score_mgr.has_method("get_score"):
			final_score = int(score_mgr.call("get_score"))
		elif score_mgr and "current_score" in score_mgr:
			final_score = int(score_mgr.get("current_score"))
		else:
			final_score = 0
	final_score = maxi(0, final_score)
	
	var tree := get_tree()
	if tree:
		tree.paused = true
	
	if overlay_root:
		overlay_root.visible = true
	
	current_index = 0
	if buttons.size() > 0 and buttons[0]:
		buttons[0].grab_focus()
	_sync_pivots()
	_update_button_highlights()
	_play_open_animation(final_score)

func _play_open_animation(final_score: int) -> void:
	if not is_inside_tree():
		if score_value_label:
			score_value_label.text = str(final_score)
		return
	
	if _panel_tween and _panel_tween.is_valid():
		_panel_tween.kill()
	if _score_tween and _score_tween.is_valid():
		_score_tween.kill()
	
	if dim_overlay:
		dim_overlay.modulate.a = 0.0
	if game_over_panel:
		game_over_panel.pivot_offset = game_over_panel.size * 0.5
		game_over_panel.scale = Vector2(0.82, 0.82)
		game_over_panel.modulate.a = 0.0
	if score_value_label:
		score_value_label.text = "0"
	
	_panel_tween = create_tween().set_parallel(true)
	_panel_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if dim_overlay:
		_panel_tween.tween_property(dim_overlay, "modulate:a", 1.0, 0.28)
	if game_over_panel:
		_panel_tween.tween_property(game_over_panel, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_panel_tween.tween_property(game_over_panel, "modulate:a", 1.0, 0.24)
	
	if final_score > 0 and score_value_label:
		_score_tween = create_tween()
		_score_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_score_tween.tween_interval(0.18)
		_score_tween.tween_method(_set_displayed_score, 0.0, float(final_score), 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if trophy_icon:
			_score_tween.tween_callback(_pop_trophy)
	elif score_value_label:
		score_value_label.text = "0"

func _set_displayed_score(val: float) -> void:
	if score_value_label:
		score_value_label.text = str(roundi(val))

func _pop_trophy() -> void:
	if not trophy_icon or not is_inside_tree():
		return
	trophy_icon.pivot_offset = trophy_icon.size * 0.5
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(trophy_icon, "scale", Vector2(1.24, 1.24), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(trophy_icon, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _input(event: InputEvent) -> void:
	if not is_open or _is_action_locked:
		return
	if not (event is InputEventKey and event.is_pressed() and not event.is_echo()):
		return
	
	var key_event := event as InputEventKey
	var handled := false
	
	if key_event.keycode == KEY_A or key_event.keycode == KEY_LEFT or key_event.keycode == KEY_W or key_event.keycode == KEY_UP:
		_move_selection(-1)
		handled = true
	elif key_event.keycode == KEY_D or key_event.keycode == KEY_RIGHT or key_event.keycode == KEY_S or key_event.keycode == KEY_DOWN:
		_move_selection(1)
		handled = true
	elif key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER or key_event.keycode == KEY_SPACE:
		_activate_current_selection()
		handled = true
	elif key_event.keycode == KEY_ESCAPE:
		handled = true
	
	if handled:
		var vp := get_viewport()
		if vp:
			vp.set_input_as_handled()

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
			restart_game()
		1:
			return_to_menu()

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
	var in_boss := _is_in_boss_fight()
	if restart_label:
		restart_label.text = "RESTART" if in_boss else "NEW GAME"
	var hint_lbl := find_child("HintLabel", true, false) as Label
	if hint_lbl:
		hint_lbl.text = "Mengulang dari awal Boss Fight" if in_boss else "Memulai permainan baru dari awal Area 1"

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
	_transition_with_reset(restart_scene)

func return_to_menu() -> void:
	if _is_action_locked or _is_scene_transitioning():
		return
	_lock_actions()
	_transition_with_reset(main_menu_scene)

func _is_scene_transitioning() -> bool:
	var sm := get_node_or_null("/root/SceneManager")
	return sm != null and sm.get("is_transitioning") == true

func _lock_actions() -> void:
	_is_action_locked = true
	for btn in buttons:
		if btn:
			btn.disabled = true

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
			_animate_button(btn, Vector2(1.05, 1.05), Color(1.08, 1.08, 1.08, 1.0), 0.14)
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

func _draw_skull_icon() -> void:
	if not skull_icon:
		return
	var center := Vector2(28.0, 28.0)
	# Medallion crimson berbingkai gelap
	skull_icon.draw_circle(center, 26.0, OUTLINE_DARK)
	skull_icon.draw_circle(center, 23.0, CRIMSON_BADGE)
	skull_icon.draw_arc(center, 20.5, 0.0, TAU, 32, Color(0.95, 0.42, 0.28, 0.55), 1.6, true)
	
	# Siluet tengkorak adventure
	skull_icon.draw_circle(Vector2(28.0, 24.0), 14.2, OUTLINE_DARK)
	skull_icon.draw_rect(Rect2(19.0, 31.0, 18.0, 11.5), OUTLINE_DARK)
	skull_icon.draw_circle(Vector2(28.0, 24.0), 12.0, BONE_CREAM)
	skull_icon.draw_rect(Rect2(21.0, 32.0, 14.0, 8.5), BONE_CREAM)
	
	# Mata + bara api kecil di tengah
	skull_icon.draw_circle(Vector2(23.0, 24.5), 3.4, OUTLINE_DARK)
	skull_icon.draw_circle(Vector2(33.0, 24.5), 3.4, OUTLINE_DARK)
	skull_icon.draw_circle(Vector2(23.0, 24.5), 1.3, EMBER_EYE)
	skull_icon.draw_circle(Vector2(33.0, 24.5), 1.3, EMBER_EYE)
	
	# Hidung segitiga kecil
	var nose := PackedVector2Array([
		Vector2(28.0, 27.5),
		Vector2(26.2, 31.0),
		Vector2(29.8, 31.0)
	])
	skull_icon.draw_colored_polygon(nose, OUTLINE_DARK)
	
	# Garis gigi rahang
	skull_icon.draw_rect(Rect2(24.8, 35.0, 1.8, 5.5), OUTLINE_DARK)
	skull_icon.draw_rect(Rect2(29.4, 35.0, 1.8, 5.5), OUTLINE_DARK)

func _draw_restart_icon() -> void:
	if not restart_icon:
		return
	var c := Vector2(12.0, 12.0)
	var r := 7.5
	var start_a := 0.25 * PI
	var end_a := 1.75 * PI
	restart_icon.draw_arc(c, r, start_a, end_a, 24, OUTLINE_DARK, 5.5, true)
	restart_icon.draw_arc(c, r, start_a, end_a, 24, Color.WHITE, 2.8, true)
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

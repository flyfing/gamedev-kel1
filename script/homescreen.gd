@tool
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
@export_file("*.tscn") var play_target_scene: String = "res://scenes/area1.tscn"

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
	_setup_signboard_and_button_decor()
	call_deferred("_sync_pivots")
	if not resized.is_connected(_sync_pivots):
		resized.connect(_sync_pivots)
	
	if Engine.is_editor_hint():
		return
	
	_start_main_menu_bgm()
	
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
	if _foliage_back == null or not is_instance_valid(_foliage_back):
		_setup_fonts()
		_setup_signboard_and_button_decor()
	if Engine.is_editor_hint():
		return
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

var _foliage_back: Control = null
var _wood_layer: Control = null
var _rivets_overlay: Control = null
var _notch_overlays: Array[Control] = []

func _setup_signboard_and_button_decor() -> void:
	if sign_board:
		_foliage_back = sign_board.get_node_or_null("FoliageBack") as Control
		if not _foliage_back:
			_foliage_back = Control.new()
			_foliage_back.name = "FoliageBack"
			_foliage_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sign_board.add_child(_foliage_back, false, Node.INTERNAL_MODE_FRONT)
		if not _foliage_back.draw.is_connected(_on_foliage_back_draw):
			_foliage_back.draw.connect(_on_foliage_back_draw)
		_foliage_back.queue_redraw()
		
		_wood_layer = sign_board.get_node_or_null("WoodPlanksLayer") as Control
		if not _wood_layer:
			_wood_layer = Control.new()
			_wood_layer.name = "WoodPlanksLayer"
			_wood_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sign_board.add_child(_wood_layer, false, Node.INTERNAL_MODE_FRONT)
		if not _wood_layer.draw.is_connected(_on_wood_layer_draw):
			_wood_layer.draw.connect(_on_wood_layer_draw)
		_wood_layer.queue_redraw()
		
		_rivets_overlay = sign_board.get_node_or_null("RivetsOverlay") as Control
		if _rivets_overlay:
			if not _rivets_overlay.draw.is_connected(_on_rivets_overlay_draw):
				_rivets_overlay.draw.connect(_on_rivets_overlay_draw)
			_rivets_overlay.queue_redraw()
		
		if not sign_board.resized.is_connected(_refresh_decor_draw):
			sign_board.resized.connect(_refresh_decor_draw)
	
	_notch_overlays.clear()
	for btn in [play_button, settings_button, quit_button, credits_button]:
		if btn:
			var notch_overlay := btn.get_node_or_null("CarvedNotchOverlay") as Control
			if not notch_overlay:
				notch_overlay = Control.new()
				notch_overlay.name = "CarvedNotchOverlay"
				notch_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
				notch_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
				btn.add_child(notch_overlay, false, Node.INTERNAL_MODE_BACK)
			_notch_overlays.append(notch_overlay)
			var idx := _notch_overlays.size() - 1
			if not notch_overlay.draw.is_connected(_on_notch_overlay_draw):
				notch_overlay.draw.connect(_on_notch_overlay_draw.bind(idx, btn == credits_button))
			notch_overlay.queue_redraw()

func _refresh_decor_draw() -> void:
	if _foliage_back:
		_foliage_back.queue_redraw()
	if _wood_layer:
		_wood_layer.queue_redraw()
	if _rivets_overlay:
		_rivets_overlay.queue_redraw()
	for n in _notch_overlays:
		if is_instance_valid(n):
			n.queue_redraw()

func _on_foliage_back_draw() -> void:
	if _foliage_back:
		_draw_signboard_foliage_back(_foliage_back)

func _on_wood_layer_draw() -> void:
	if _wood_layer:
		_draw_signboard_wood(_wood_layer)

func _on_rivets_overlay_draw() -> void:
	if _rivets_overlay:
		_draw_signboard_brackets_and_vines(_rivets_overlay)

func _on_notch_overlay_draw(idx: int, is_small: bool) -> void:
	if idx >= 0 and idx < _notch_overlays.size() and is_instance_valid(_notch_overlays[idx]):
		_draw_button_notches(_notch_overlays[idx], is_small)

func _draw_leaf(canvas: Control, origin: Vector2, angle_deg: float, length: float, width: float, fill_col: Color, light_col: Color) -> void:
	var rad := deg_to_rad(angle_deg)
	var dir := Vector2(cos(rad), sin(rad))
	var perp := Vector2(-dir.y, dir.x)
	var tip := origin + dir * length
	var mid1 := origin + dir * (length * 0.35)
	var mid2 := origin + dir * (length * 0.68)
	
	var pts := PackedVector2Array([
		origin,
		mid1 + perp * (width * 0.55),
		mid2 + perp * (width * 0.42),
		tip,
		mid2 - perp * (width * 0.42),
		mid1 - perp * (width * 0.55)
	])
	var outline_col := Color("#172e0e")
	canvas.draw_colored_polygon(pts, fill_col)
	var top_half := PackedVector2Array([
		origin,
		mid1 + perp * (width * 0.52),
		mid2 + perp * (width * 0.38),
		tip
	])
	canvas.draw_colored_polygon(top_half, light_col)
	for i in range(pts.size()):
		canvas.draw_line(pts[i], pts[(i + 1) % pts.size()], outline_col, 2.5)
	canvas.draw_line(origin + dir * 4.0, tip - dir * 4.0, Color("#244a16"), 1.6)

func _draw_signboard_foliage_back(canvas: Control) -> void:
	var sz := sign_board.size if sign_board else Vector2(476, 166)
	var dark_green := Color("#3a8828")
	var mid_green := Color("#52ab34")
	var bright_green := Color("#6ec844")
	
	# Top-Left leaf cluster
	_draw_leaf(canvas, Vector2(18, 22), -145.0, 46.0, 22.0, dark_green, mid_green)
	_draw_leaf(canvas, Vector2(28, 12), -115.0, 44.0, 20.0, mid_green, bright_green)
	_draw_leaf(canvas, Vector2(10, 36), -172.0, 42.0, 19.0, mid_green, bright_green)
	_draw_leaf(canvas, Vector2(54, 10), -135.0, 34.0, 16.0, dark_green, mid_green)
	
	# Top-Right leaf cluster
	_draw_leaf(canvas, Vector2(sz.x - 18, 22), -35.0, 46.0, 22.0, dark_green, mid_green)
	_draw_leaf(canvas, Vector2(sz.x - 28, 12), -65.0, 44.0, 20.0, mid_green, bright_green)
	_draw_leaf(canvas, Vector2(sz.x - 10, 36), -8.0, 42.0, 19.0, mid_green, bright_green)
	_draw_leaf(canvas, Vector2(sz.x - 54, 10), -45.0, 34.0, 16.0, dark_green, mid_green)
	
	# Bottom-Left leaf cluster
	_draw_leaf(canvas, Vector2(16, sz.y - 26), 155.0, 44.0, 20.0, dark_green, mid_green)
	_draw_leaf(canvas, Vector2(26, sz.y - 12), 125.0, 44.0, 20.0, mid_green, bright_green)
	_draw_leaf(canvas, Vector2(10, sz.y - 44), 178.0, 38.0, 17.0, mid_green, bright_green)
	
	# Bottom-Right leaf cluster
	_draw_leaf(canvas, Vector2(sz.x - 16, sz.y - 26), 25.0, 44.0, 20.0, dark_green, mid_green)
	_draw_leaf(canvas, Vector2(sz.x - 26, sz.y - 12), 55.0, 44.0, 20.0, mid_green, bright_green)
	_draw_leaf(canvas, Vector2(sz.x - 10, sz.y - 44), 2.0, 38.0, 17.0, mid_green, bright_green)

func _draw_signboard_wood(canvas: Control) -> void:
	var sz := sign_board.size if sign_board else Vector2(476, 166)
	var seam_col := Color("#261207")
	var highlight_col := Color(0.52, 0.32, 0.18, 0.45)
	var shadow_col := Color(0.20, 0.10, 0.04, 0.45)
	
	# 2 horizontal plank seams dividing the board into 3 wood planks
	var y1 := sz.y * 0.34
	var y2 := sz.y * 0.67
	for y in [y1, y2]:
		canvas.draw_line(Vector2(8, y), Vector2(sz.x - 8, y), seam_col, 3.0)
		canvas.draw_line(Vector2(10, y + 2.5), Vector2(sz.x - 10, y + 2.5), highlight_col, 2.0)
		canvas.draw_line(Vector2(10, y - 2.5), Vector2(sz.x - 10, y - 2.5), shadow_col, 2.0)
	
	# Subtle wood grain lines
	canvas.draw_line(Vector2(42, 24), Vector2(180, 24), highlight_col, 2.0)
	canvas.draw_line(Vector2(260, 40), Vector2(420, 40), shadow_col, 2.0)
	canvas.draw_line(Vector2(50, y1 + 18), Vector2(210, y1 + 18), highlight_col, 2.0)
	canvas.draw_line(Vector2(240, y2 + 22), Vector2(410, y2 + 22), highlight_col, 2.0)

func _draw_l_bracket(canvas: Control, corner: Vector2, dir_x: float, dir_y: float) -> void:
	var arm_len := 44.0
	var arm_thick := 18.0
	var outline := Color("#231107")
	var gold_fill := Color("#d89c3a")
	var gold_hi := Color("#f3ca74")
	var gold_sh := Color("#9e691e")
	
	var pts := PackedVector2Array([
		corner,
		corner + Vector2(dir_x * arm_len, 0),
		corner + Vector2(dir_x * arm_len, dir_y * arm_thick),
		corner + Vector2(dir_x * arm_thick, dir_y * arm_thick),
		corner + Vector2(dir_x * arm_thick, dir_y * arm_len),
		corner + Vector2(0, dir_y * arm_len)
	])
	canvas.draw_colored_polygon(pts, gold_fill)
	canvas.draw_line(pts[0] + Vector2(dir_x * 2, dir_y * 2), pts[1] + Vector2(-dir_x * 2, dir_y * 2), gold_hi, 2.5)
	canvas.draw_line(pts[2], pts[3], gold_sh, 2.0)
	for i in range(pts.size()):
		canvas.draw_line(pts[i], pts[(i + 1) % pts.size()], outline, 3.0)
	
	# 3 golden rivets on the L-bracket
	var rivet_positions := [
		corner + Vector2(dir_x * 9.0, dir_y * 9.0),
		corner + Vector2(dir_x * 33.0, dir_y * 9.0),
		corner + Vector2(dir_x * 9.0, dir_y * 33.0)
	]
	for rp in rivet_positions:
		canvas.draw_circle(rp, 4.2, outline)
		canvas.draw_circle(rp, 2.8, Color("#b87d28"))
		canvas.draw_circle(rp + Vector2(-0.7, -0.7), 1.6, gold_hi)

func _draw_signboard_brackets_and_vines(canvas: Control) -> void:
	var sz := sign_board.size if sign_board else Vector2(476, 166)
	var m := 2.0
	_draw_l_bracket(canvas, Vector2(m, m), 1.0, 1.0)
	_draw_l_bracket(canvas, Vector2(sz.x - m, m), -1.0, 1.0)
	_draw_l_bracket(canvas, Vector2(m, sz.y - m), 1.0, -1.0)
	_draw_l_bracket(canvas, Vector2(sz.x - m, sz.y - m), -1.0, -1.0)
	
	# Curved green vines wrapping over top-right and bottom-left corners
	var vine_outline := Color("#172e0e")
	var vine_green := Color("#4ca632")
	var tr_vine := PackedVector2Array([
		Vector2(sz.x - 108, 4),
		Vector2(sz.x - 86, 18),
		Vector2(sz.x - 56, 36),
		Vector2(sz.x - 24, 52),
		Vector2(sz.x - 4, 60)
	])
	canvas.draw_polyline(tr_vine, vine_outline, 6.0)
	canvas.draw_polyline(tr_vine, vine_green, 3.2)
	_draw_leaf(canvas, Vector2(sz.x - 82, 16), 35.0, 22.0, 11.0, Color("#4ea32f"), Color("#6ec844"))
	
	var bl_vine := PackedVector2Array([
		Vector2(4, sz.y - 62),
		Vector2(22, sz.y - 46),
		Vector2(54, sz.y - 24),
		Vector2(92, sz.y - 8),
		Vector2(124, sz.y - 4)
	])
	canvas.draw_polyline(bl_vine, vine_outline, 6.0)
	canvas.draw_polyline(bl_vine, vine_green, 3.2)
	_draw_leaf(canvas, Vector2(46, sz.y - 26), -35.0, 20.0, 10.0, Color("#4ea32f"), Color("#6ec844"))

func _draw_button_notches(canvas: Control, is_small: bool) -> void:
	var sz := canvas.size
	if sz.x <= 10.0 or sz.y <= 10.0:
		return
	var dark_col := Color("#1d0e06") if not is_small else Color("#162029")
	# Small carved V-notches along top and bottom borders matching the reference artwork
	var top_x := sz.x * 0.78
	var bot_x1 := sz.x * 0.14
	var bot_x2 := sz.x * 0.84
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(top_x - 4, 2), Vector2(top_x + 4, 2), Vector2(top_x, 8)
	]), dark_col)
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(bot_x1 - 4, sz.y - 7), Vector2(bot_x1 + 4, sz.y - 7), Vector2(bot_x1, sz.y - 13)
	]), dark_col)
	if not is_small:
		canvas.draw_colored_polygon(PackedVector2Array([
			Vector2(bot_x2 - 4, sz.y - 7), Vector2(bot_x2 + 4, sz.y - 7), Vector2(bot_x2, sz.y - 13)
		]), dark_col)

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
	
	var map_mgr := get_node_or_null("/root/MapStateManager")
	var has_checkpoint := map_mgr != null and map_mgr.has_method("has_saved_checkpoint") and bool(map_mgr.call("has_saved_checkpoint"))
	var target_scene_path := play_target_scene
	var target_pos := Vector2.ZERO
	var should_reset := true
	
	if has_checkpoint:
		target_scene_path = String(map_mgr.call("get_checkpoint_scene"))
		target_pos = map_mgr.call("get_checkpoint_position") as Vector2
		map_mgr.call("prepare_checkpoint_restore")
		should_reset = false
	
	var scene_manager := get_node_or_null("/root/SceneManager")
	if scene_manager and scene_manager.has_method("change_scene"):
		scene_manager.change_scene(target_scene_path, target_pos, "", true, 0.35, should_reset)
	elif is_inside_tree() and get_tree():
		if should_reset:
			if map_mgr and map_mgr.has_method("reset_all_states"):
				map_mgr.reset_all_states()
			var score_mgr := get_node_or_null("/root/ScoreManager")
			if score_mgr and score_mgr.has_method("reset_score"):
				score_mgr.reset_score()
		get_tree().paused = false
		get_tree().change_scene_to_file(target_scene_path)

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

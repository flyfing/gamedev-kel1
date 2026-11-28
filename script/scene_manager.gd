extends Node

signal transition_started(target_scene: String)
signal scene_loaded(new_scene: Node)
signal transition_finished(new_scene: Node)

var canvas_layer: CanvasLayer
var overlay: ColorRect
var title_container: Control
var title_label: Label
var is_transitioning: bool = false
var _title_tween: Tween = null

const AREA_TITLES := {
	"area1": "Area 1",
	"area1b": "",
	"area2": "Area 2",
	"area3": "Area 3",
	"area4": "Area 4",
	"area5": "Area 5",
	"boss_fight": "Boss Fight"
}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_overlay()

func _setup_overlay() -> void:
	if overlay != null:
		return
	canvas_layer = CanvasLayer.new()
	canvas_layer.layer = 128
	add_child(canvas_layer)
	
	overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas_layer.add_child(overlay)
	
	title_container = CenterContainer.new()
	title_container.name = "TransitionTitleContainer"
	title_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_container.visible = false
	canvas_layer.add_child(title_container)
	
	title_label = Label.new()
	title_label.name = "TransitionTitleLabel"
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	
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
	title_label.add_theme_font_override("font", bold_font)
	title_label.add_theme_font_size_override("font_size", 40)
	title_label.add_theme_color_override("font_color", Color(1.0, 0.960784, 0.878431, 1.0))
	title_label.add_theme_color_override("font_outline_color", Color(0.117647, 0.0666667, 0.0352941, 1.0))
	title_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	title_label.add_theme_constant_override("outline_size", 10)
	title_label.add_theme_constant_override("shadow_offset_y", 4)
	title_container.add_child(title_label)

func _resolve_area_title(resolved_path: String, custom_title: String = "") -> String:
	var clean_custom := custom_title.strip_edges()
	if not clean_custom.is_empty():
		return clean_custom
	var file_key := resolved_path.get_file().get_basename().to_lower()
	if file_key.is_empty() or file_key == "homescreen" or file_key == "main_menu":
		return ""
	if AREA_TITLES.has(file_key):
		return String(AREA_TITLES[file_key])
	if file_key.begins_with("area"):
		return "Area " + file_key.substr(4).to_upper()
	return file_key.capitalize()

func _show_transition_title_in(area_title: String, fade_time: float = 0.22) -> void:
	if not title_container or not title_label:
		return
	if _title_tween and _title_tween.is_valid():
		_title_tween.kill()
	if area_title.is_empty():
		title_container.visible = false
		return
	title_label.text = area_title
	title_container.visible = true
	title_container.modulate.a = 0.0
	title_label.pivot_offset = title_label.get_combined_minimum_size() * 0.5
	title_label.scale = Vector2(0.9, 0.9)
	
	_title_tween = create_tween().set_parallel(true)
	_title_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_title_tween.tween_property(title_container, "modulate:a", 1.0, maxf(0.12, fade_time)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_title_tween.tween_property(title_label, "scale", Vector2.ONE, maxf(0.16, fade_time)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _fade_out_transition_title(hold_duration: float = 0.9, fade_out_duration: float = 0.35) -> void:
	if not title_container or not title_container.visible:
		return
	if _title_tween and _title_tween.is_valid():
		_title_tween.kill()
	_title_tween = create_tween()
	_title_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if hold_duration > 0.0:
		_title_tween.tween_interval(hold_duration)
	_title_tween.tween_property(title_container, "modulate:a", 0.0, fade_out_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_title_tween.tween_callback(func() -> void:
		if title_container:
			title_container.visible = false
	)

func restart_boss_fight(fade_duration: float = 0.3) -> void:
	var map_mgr := get_node_or_null("/root/MapStateManager")
	if map_mgr and map_mgr.has_method("reset_map_state"):
		map_mgr.call("reset_map_state", "res://scenes/boss_fight.tscn")
	change_scene("res://scenes/boss_fight.tscn", Vector2.ZERO, "", true, fade_duration, false, "Boss Fight", true)

func change_scene(
	target_scene: String,
	target_spawn_pos: Vector2 = Vector2.ZERO,
	target_spawn_point: String = "",
	use_fade: bool = true,
	fade_duration: float = 0.3,
	reset_run_state: bool = false,
	custom_title: String = "",
	skip_save_state: bool = false
) -> void:
	if is_transitioning:
		return
	
	var clean_target = target_scene.strip_edges()
	if clean_target == "":
		push_error("SceneManager: Target scene kosong!")
		return
	
	# Konversi format UID (uid://...) ke path file (res://...) jika diperlukan
	var resolved_path = clean_target
	if clean_target.begins_with("uid://"):
		var uid_val = ResourceUID.text_to_id(clean_target)
		if ResourceUID.has_id(uid_val):
			resolved_path = ResourceUID.get_id_path(uid_val)
		else:
			push_error("SceneManager: UID tidak valid: " + clean_target)
			return

	if not ResourceLoader.exists(resolved_path) and not ResourceLoader.exists(clean_target):
		push_error("SceneManager: Target scene tidak ditemukan: " + clean_target)
		return
	
	is_transitioning = true
	transition_started.emit(resolved_path)
	_setup_overlay()
	var area_title := _resolve_area_title(resolved_path, custom_title)
	
	# Hentikan kontrol player saat ini
	var current_player = _find_player()
	if current_player:
		current_player.set_physics_process(false)
		if "velocity" in current_player:
			current_player.velocity = Vector2.ZERO
	
	# 1. Fade Out (layar menggelap ke hitam + munculkan teks nama area)
	_show_transition_title_in(area_title, fade_duration if use_fade else 0.15)
	if use_fade and fade_duration > 0.0:
		overlay.mouse_filter = Control.MOUSE_FILTER_STOP
		var tween = create_tween()
		tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tween.tween_property(overlay, "color:a", 1.0, fade_duration)
		await tween.finished
	else:
		overlay.color.a = 1.0
		overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	
	var previous_scene = get_tree().current_scene
	var map_mgr = get_node_or_null("/root/MapStateManager")
	var score_mgr = get_node_or_null("/root/ScoreManager")
	if reset_run_state:
		if map_mgr and map_mgr.has_method("reset_all_states"):
			map_mgr.reset_all_states()
		if score_mgr and score_mgr.has_method("reset_score"):
			score_mgr.reset_score()
	elif not skip_save_state and map_mgr and previous_scene:
		map_mgr.save_map_state(previous_scene)
	
	# Pastikan game tidak dalam kondisi pause saat memuat scene baru
	get_tree().paused = false
	
	# 2. Ganti Scene
	var err = get_tree().change_scene_to_file(resolved_path)
	if err != OK:
		push_error("SceneManager: Gagal memuat scene: " + resolved_path)
		overlay.color.a = 0.0
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if title_container:
			title_container.visible = false
		is_transitioning = false
		return
	
	# Tunggu sampai scene baru aktif (berbeda dari scene sebelumnya)
	while get_tree().current_scene == null or get_tree().current_scene == previous_scene:
		await get_tree().process_frame
	
	# Beri 1 frame agar semua child node selesai diproses
	await get_tree().process_frame
	
	var new_scene = get_tree().current_scene
	if map_mgr and new_scene:
		map_mgr.apply_map_state(new_scene)
	scene_loaded.emit(new_scene)
	
	# 3. Posisikan Player di Scene Baru
	var new_player = _find_player()
	if new_player:
		var restored_checkpoint := false
		if map_mgr and map_mgr.has_method("apply_pending_checkpoint_to_player"):
			restored_checkpoint = bool(map_mgr.call("apply_pending_checkpoint_to_player", new_player))
		
		if not restored_checkpoint:
			# Jika ada nama spawn point / Marker2D
			var clean_spawn_point = target_spawn_point.strip_edges()
			if clean_spawn_point != "":
				var spawn_node = new_scene.find_child(clean_spawn_point, true, false)
				if spawn_node and spawn_node is Node2D:
					new_player.global_position = spawn_node.global_position
				else:
					push_warning("SceneManager: Spawn point '" + clean_spawn_point + "' tidak ditemukan di " + new_scene.name)
			# Jika koordinat X, Y ditentukan
			elif target_spawn_pos != Vector2.ZERO:
				new_player.global_position = target_spawn_pos
		
		# Reset kecepatan player
		if "velocity" in new_player:
			new_player.velocity = Vector2.ZERO
		
		# Reset camera smoothing agar kamera tidak panning melintasi seluruh map
		var camera = new_player.get_node_or_null("Camera2D")
		if not camera and new_scene:
			camera = new_scene.find_child("Camera2D", true, false)
		if camera and camera.has_method("reset_smoothing"):
			camera.reset_smoothing()
		
		# Tunggu 1 frame fisika agar posisi player dan kamera terkunci sebelum layar dibuka
		await get_tree().physics_frame
		await get_tree().process_frame
		
		if not area_title.is_empty() and use_fade:
			await get_tree().create_timer(0.35, true).timeout
		
		new_player.set_physics_process(true)
	
	# 4. Fade In (layar kembali terang, teks area perlahan menghilang)
	_fade_out_transition_title(0.75, 0.35)
	if use_fade and fade_duration > 0.0:
		var tween_in = create_tween()
		tween_in.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tween_in.tween_property(overlay, "color:a", 0.0, fade_duration)
		await tween_in.finished
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		overlay.color.a = 0.0
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	# Jeda pengaman singkat (cooldown) untuk mencegah auto re-trigger jika spawn point dekat trigger
	await get_tree().create_timer(0.2).timeout
	is_transitioning = false
	transition_finished.emit(new_scene)

func _find_player() -> Node2D:
	var tree = get_tree()
	if not tree:
		return null
	if tree.current_scene:
		var player = tree.current_scene.find_child("Player", true, false) as Node2D
		if player:
			return player
	var p_group = tree.get_first_node_in_group("player") as Node2D
	if p_group:
		return p_group
	return null

class_name BossFightManager
extends Node

signal cutscene_started
signal boss_fight_started
signal white_light_spawned(item: Node2D)
signal boss_defeated

const WHITE_LIGHT_SCENE := preload("res://scenes/white_light.tscn")
const BOSS_BATTLE_THEME := preload("res://assets/sounds/boss_battle_theme.wav")
const HEAL_POTION_SCENE := preload("res://ItemCollectable/HealPotion.tscn")
const SPEED_BOOST_SCENE := preload("res://ItemCollectable/SpeedBoost.tscn")

@export var arena_bounds: Rect2 = Rect2(96.0, 96.0, 576.0, 384.0)
@export var kills_for_white_light: int = 5
@export var fade_in_duration: float = 3
@export var pre_emote_delay: float = 1.0
@export var music_start_delay: float = 3.0
@export var arena_item_spawn_interval: float = 15.0

@export_group("Scene References")
@export var player_path: NodePath = ^"../Player"
@export var boss_path: NodePath = ^"../orc_boss"
@export var activation_area_path: NodePath = ^"../BossActivationArea"
@export var entrance_area_path: NodePath = ^"../ArenaEntranceArea"
@export var return_gate_wall_path: NodePath = ^"../ArenaBoundaries/ReturnGateWall"
@export var entrance_gate_visual_path: NodePath = ^"../EntranceGateVisual"
@export var player_spawn_path: NodePath = ^"../PlayerSpawnPoint"
@export var boss_spawn_path: NodePath = ^"../BossSpawnPoint"
@export var enemy_spawn_points_path: NodePath = ^"../EnemySpawnPoints"
@export var boss_ui_path: NodePath = ^"../BossUI"

var player: Player = null
var boss: CharacterBody2D = null
var activation_area: Area2D = null
var entrance_area: Area2D = null
var return_gate_wall: CollisionShape2D = null
var entrance_gate_visual: CanvasItem = null
var boss_ui: CanvasLayer = null

var _boss_panel: Control = null
var _boss_hp_bar: ProgressBar = null
var _boss_hp_label: Label = null
var _white_light_label: Label = null
var _status_banner_label: Label = null
var _victory_panel: Control = null

var _intro_started: bool = false
var _fight_active: bool = false
var _boss_is_dead: bool = false
var _arena_entrance_locked: bool = false
var orc_kill_count: int = 0
var _counted_enemy_ids: Dictionary = {}
var _banner_tween: Tween = null
var _cutscene_tween: Tween = null
var _bgm_player: AudioStreamPlayer = null
var _music_delay_timer: SceneTreeTimer = null
var _item_spawn_timer: Timer = null
var _clue_layer: CanvasLayer = null
var _is_showing_clue: bool = false

func _ready() -> void:
	_resolve_nodes()
	_setup_initial_state()
	_connect_signals()

func _exit_tree() -> void:
	if _is_showing_clue and get_tree():
		get_tree().paused = false
		_is_showing_clue = false
	if _clue_layer and is_instance_valid(_clue_layer):
		_clue_layer.queue_free()
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	if _cutscene_tween and _cutscene_tween.is_valid():
		_cutscene_tween.kill()
	if _bgm_player and is_instance_valid(_bgm_player):
		_bgm_player.stop()
	if _item_spawn_timer and is_instance_valid(_item_spawn_timer):
		_item_spawn_timer.stop()
	if player and is_instance_valid(player) and player.has_method("clear_white_light"):
		player.clear_white_light()

func _resolve_nodes() -> void:
	player = get_node_or_null(player_path) as Player
	boss = get_node_or_null(boss_path) as CharacterBody2D
	activation_area = get_node_or_null(activation_area_path) as Area2D
	entrance_area = get_node_or_null(entrance_area_path) as Area2D
	return_gate_wall = get_node_or_null(return_gate_wall_path) as CollisionShape2D
	entrance_gate_visual = get_node_or_null(entrance_gate_visual_path) as CanvasItem
	boss_ui = get_node_or_null(boss_ui_path) as CanvasLayer

	if boss_ui:
		_boss_panel = boss_ui.get_node_or_null("BossHealthPanel") as Control
		_boss_hp_bar = boss_ui.get_node_or_null("BossHealthPanel/BossHealthBar") as ProgressBar
		_boss_hp_label = boss_ui.get_node_or_null("BossHealthPanel/BossHPLabel") as Label
		_white_light_label = boss_ui.get_node_or_null("HUDPanel/WhiteLightLabel") as Label
		_status_banner_label = boss_ui.get_node_or_null("StatusBannerLabel") as Label
		_victory_panel = boss_ui.get_node_or_null("VictoryPanel") as Control

func _setup_initial_state() -> void:
	var p_spawn := get_node_or_null(player_spawn_path) as Marker2D
	if player and p_spawn:
		player.global_position = p_spawn.global_position

	var b_spawn := get_node_or_null(boss_spawn_path) as Marker2D
	if boss and b_spawn:
		boss.global_position = b_spawn.global_position

	var spawn_pts: Array[Vector2] = []
	var sp_container := get_node_or_null(enemy_spawn_points_path)
	if sp_container:
		for child in sp_container.get_children():
			if child is Node2D:
				spawn_pts.append((child as Node2D).global_position)

	if boss:
		boss.configure_arena(arena_bounds, spawn_pts, get_parent())
		boss.prepare_for_intro()

	if _boss_panel:
		_boss_panel.visible = false
	if _victory_panel:
		_victory_panel.visible = false
	if _white_light_label:
		_white_light_label.visible = false
	if _status_banner_label:
		_status_banner_label.visible = false
	if boss:
		_update_boss_hp_ui(boss.current_health, boss.max_health)

func _connect_signals() -> void:
	if activation_area and not activation_area.body_entered.is_connected(_on_activation_area_body_entered):
		activation_area.body_entered.connect(_on_activation_area_body_entered)

	if boss:
		if not boss.health_changed.is_connected(_on_boss_health_changed):
			boss.health_changed.connect(_on_boss_health_changed)
		if not boss.died.is_connected(_on_boss_died):
			boss.died.connect(_on_boss_died)
		if not boss.summoned_enemies.is_connected(_on_boss_summoned_enemies):
			boss.summoned_enemies.connect(_on_boss_summoned_enemies)
		if not boss.immune_hit_blocked.is_connected(_on_boss_immune_hit_blocked):
			boss.immune_hit_blocked.connect(_on_boss_immune_hit_blocked)

	if player:
		if not player.white_light_activated.is_connected(_on_player_white_light_activated):
			player.white_light_activated.connect(_on_player_white_light_activated)
		if not player.white_light_ended.is_connected(_on_player_white_light_ended):
			player.white_light_ended.connect(_on_player_white_light_ended)
		if not player.died.is_connected(_on_player_died):
			player.died.connect(_on_player_died)

func _on_arena_entrance_entered(body: Node2D) -> void:
	if _arena_entrance_locked:
		return
	if not (body is Player or body.is_in_group("player")):
		return
	_lock_arena_entrance()

func _lock_arena_entrance() -> void:
	if _arena_entrance_locked:
		return
	_arena_entrance_locked = true
	if entrance_area:
		entrance_area.set_deferred("monitoring", false)
	if return_gate_wall:
		return_gate_wall.set_deferred("disabled", false)
	if player:
		var cam := player.get_node_or_null("Camera2D") as Camera2D
		if cam:
			cam.limit_bottom = 576

func _on_activation_area_body_entered(body: Node2D) -> void:
	if _intro_started or _fight_active or _boss_is_dead:
		return
	if not (body is Player or body.is_in_group("player")):
		return

	_lock_arena_entrance()
	_intro_started = true
	if activation_area:
		activation_area.set_deferred("monitoring", false)
	_run_intro_cutscene()

func _run_intro_cutscene() -> void:
	cutscene_started.emit()
	_play_boss_battle_theme()
	if player:
		player.set_cutscene_locked(true)
	if boss:
		boss.is_cutscene_locked = true
		boss.is_fight_active = false
		boss.modulate.a = 0.0

	var cam := player.get_node_or_null("Camera2D") as Camera2D if player else null
	if cam and boss and is_inside_tree():
		var target_offset: Vector2 = (boss.global_position - player.global_position) * 0.55
		_cutscene_tween = create_tween()
		_cutscene_tween.tween_property(cam, "offset", target_offset, 0.6).set_trans(Tween.TRANS_SINE)

	# Step 1: Boss Fade In (1-2 seconds)
	if boss and is_inside_tree():
		var fade_tween := create_tween()
		fade_tween.tween_property(boss, "modulate:a", 1.0, fade_in_duration)
		await fade_tween.finished

	if not is_inside_tree():
		return

	# Step 2: Wait 1 second, then Boss Attack Emote once
	await get_tree().create_timer(pre_emote_delay).timeout
	if not is_inside_tree():
		return

	if boss:
		boss.play_intro_emote()
		await get_tree().create_timer(0.95).timeout

	if not is_inside_tree():
		return

	# Pan camera back to player
	if cam:
		var back_tween := create_tween()
		back_tween.tween_property(cam, "offset", Vector2.ZERO, 0.4).set_trans(Tween.TRANS_SINE)
		await back_tween.finished

	if not is_inside_tree():
		return

	# Step 3: Tampilkan clue mekanik boss sambil layar redup & game dipause
	if _boss_panel:
		_boss_panel.visible = true
	if boss:
		_update_boss_hp_ui(boss.current_health, boss.max_health)
	await _show_boss_clue_sequence()

	if not is_inside_tree():
		return

	# Step 4: Start Boss Fight
	_fight_active = true
	if player:
		player.set_cutscene_locked(false)
	if boss:
		boss.start_boss_fight()

	_show_status_banner("ORC BOSS AWAKENS! Defeat 5 Orcs for White Light!", 3.0)
	_start_arena_item_spawner()
	boss_fight_started.emit()

func _show_boss_clue_sequence() -> void:
	if not is_inside_tree() or not get_tree():
		return

	_is_showing_clue = true
	var tree := get_tree()
	tree.paused = true

	var layer := CanvasLayer.new()
	layer.name = "BossClueOverlay"
	layer.layer = 50
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	_clue_layer = layer

	var dim_rect := ColorRect.new()
	dim_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	dim_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	dim_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim_rect)

	var center_box := CenterContainer.new()
	center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center_box)

	var clue_label := Label.new()
	clue_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clue_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	clue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	clue_label.custom_minimum_size = Vector2(720.0, 0.0)

	var bold_font := SystemFont.new()
	bold_font.font_names = PackedStringArray([
		"Fredoka",
		"Nunito",
		"Arial Rounded MT Bold",
		"Segoe UI Black",
		"Trebuchet MS",
		"Sans-Serif"
	])
	bold_font.font_weight = 800
	bold_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	clue_label.add_theme_font_override("font", bold_font)
	clue_label.add_theme_font_size_override("font_size", 28)
	clue_label.add_theme_color_override("font_color", Color.WHITE)
	clue_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	clue_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	clue_label.add_theme_constant_override("outline_size", 7)
	clue_label.add_theme_constant_override("shadow_offset_y", 3)
	clue_label.modulate.a = 0.0
	center_box.add_child(clue_label)

	# Fade in layar gelap
	var fade_in := create_tween()
	fade_in.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade_in.tween_property(dim_rect, "color:a", 0.58, 0.25)
	await fade_in.finished
	if not is_inside_tree():
		return

	# Pesan 1: tampil jelas selama 2 detik
	await _show_clue_text(clue_label, "The Boss is immune to your attacks!", 2.0)
	if not is_inside_tree():
		return

	# Pesan 2: tampil jelas selama 2.5 detik
	await _show_clue_text(clue_label, "Kill 5 Orcs to obtain the White Light,\nthen use it to strike the Boss!", 3.5)
	if not is_inside_tree():
		return

	# Fade out layar gelap & teks
	var fade_out := create_tween().set_parallel(true)
	fade_out.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade_out.tween_property(dim_rect, "color:a", 0.0, 0.25)
	fade_out.tween_property(clue_label, "modulate:a", 0.0, 0.2)
	await fade_out.finished

	if is_instance_valid(layer):
		layer.queue_free()
	_clue_layer = null
	_is_showing_clue = false
	if is_inside_tree() and get_tree():
		get_tree().paused = false

func _show_clue_text(label: Label, msg: String, duration: float) -> void:
	if not is_instance_valid(label) or not is_inside_tree():
		return
	label.text = msg
	label.modulate.a = 0.0
	var text_tween := create_tween()
	text_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	text_tween.tween_property(label, "modulate:a", 1.0, 0.2).set_trans(Tween.TRANS_SINE)
	text_tween.tween_interval(maxf(0.5, duration))
	text_tween.tween_property(label, "modulate:a", 0.0, 0.2).set_trans(Tween.TRANS_SINE)
	await text_tween.finished

func _on_boss_summoned_enemies(enemies: Array[Node2D]) -> void:
	for enemy in enemies:
		_register_orc_enemy(enemy)
	_show_status_banner("Orc Boss summoned %d Orcs!" % enemies.size(), 2.0)

func _register_orc_enemy(enemy: Node2D) -> void:
	if not is_instance_valid(enemy):
		return
	if enemy.has_signal("died"):
		var cb := Callable(self, "_on_orc_enemy_died").bind(enemy)
		if not enemy.is_connected("died", cb):
			enemy.connect("died", cb, CONNECT_ONE_SHOT)

func _on_orc_enemy_died(enemy: Node2D) -> void:
	if _boss_is_dead or not is_instance_valid(enemy):
		return
	var eid := enemy.get_instance_id()
	if _counted_enemy_ids.has(eid):
		return
	_counted_enemy_ids[eid] = true

	orc_kill_count += 1
	if orc_kill_count >= kills_for_white_light:
		orc_kill_count = 0
		_spawn_white_light_at(enemy.global_position)

func _spawn_white_light_at(death_pos: Vector2) -> void:
	if not is_inside_tree():
		return
	var parent_node := get_parent()
	if not parent_node:
		return

	var safe_pos := Vector2(
		clampf(death_pos.x, arena_bounds.position.x + 24.0, arena_bounds.end.x - 24.0),
		clampf(death_pos.y, arena_bounds.position.y + 24.0, arena_bounds.end.y - 24.0)
	)
	var item := WHITE_LIGHT_SCENE.instantiate() as Node2D
	if not item:
		return
	parent_node.add_child(item)
	item.global_position = safe_pos
	_show_status_banner("WHITE LIGHT DROPPED! Grab it to strike the Boss!", 3.0)
	white_light_spawned.emit(item)

func _on_boss_health_changed(current_hp: int, max_hp: int) -> void:
	_update_boss_hp_ui(current_hp, max_hp)

func _update_boss_hp_ui(current_hp: int, max_hp: int) -> void:
	if _boss_hp_bar:
		_boss_hp_bar.max_value = float(max_hp)
		_boss_hp_bar.value = float(current_hp)
	if _boss_hp_label:
		_boss_hp_label.text = "%d / %d" % [current_hp, max_hp]

func _on_boss_immune_hit_blocked() -> void:
	_show_status_banner("BOSS IMMUNE! Need White Light Power!", 1.8)

func _on_player_white_light_activated(_duration: float) -> void:
	if _white_light_label:
		_white_light_label.visible = true
		_white_light_label.text = "WHITE LIGHT ACTIVE! (1 Hit)"

func _on_player_white_light_ended() -> void:
	if _white_light_label:
		_white_light_label.visible = false

func _on_player_died() -> void:
	_fight_active = false
	_stop_boss_battle_theme()
	_stop_arena_item_spawner()

func _on_boss_died() -> void:
	_boss_is_dead = true
	_fight_active = false
	_stop_boss_battle_theme()
	_stop_arena_item_spawner()
	if boss:
		_update_boss_hp_ui(0, boss.max_health)
	if player and player.has_method("clear_white_light"):
		player.clear_white_light()
	if _victory_panel:
		_victory_panel.visible = true
	_show_status_banner("VICTORY! ORC BOSS DEFEATED!", 4.0)
	boss_defeated.emit()

func is_victory_completed() -> bool:
	return _boss_is_dead

func save_boss_state_to_flags(map_mgr: Node, map_key: String) -> void:
	if map_mgr == null or map_key.is_empty():
		return
	var was_engaged := (_intro_started or _fight_active) and (not _boss_is_dead)
	map_mgr.call("set_map_flag", map_key, "boss_fight_active", was_engaged)
	if was_engaged and boss and is_instance_valid(boss):
		map_mgr.call("set_map_flag", map_key, "boss_hp", maxi(1, int(boss.current_health)))
		map_mgr.call("set_map_flag", map_key, "orc_kill_count", orc_kill_count)

func restore_boss_state_from_flags(map_mgr: Node, map_key: String) -> void:
	if map_mgr == null or map_key.is_empty() or _boss_is_dead:
		return
	var was_engaged := bool(map_mgr.call("get_map_flag", map_key, "boss_fight_active", false))
	if not was_engaged:
		return
	_intro_started = true
	_fight_active = true
	_lock_arena_entrance()
	if activation_area:
		activation_area.set_deferred("monitoring", false)
	orc_kill_count = maxi(0, int(map_mgr.call("get_map_flag", map_key, "orc_kill_count", 0)))
	if player:
		player.set_cutscene_locked(false)
	if boss and is_instance_valid(boss):
		var saved_hp := int(map_mgr.call("get_map_flag", map_key, "boss_hp", boss.max_health))
		boss.current_health = clampi(saved_hp, 1, boss.max_health)
		boss.modulate.a = 1.0
		_update_boss_hp_ui(boss.current_health, boss.max_health)
		boss.start_boss_fight()
	if _boss_panel:
		_boss_panel.visible = true
	_start_arena_item_spawner()
	call_deferred("_play_boss_battle_theme_immediate")

func _play_boss_battle_theme_immediate() -> void:
	if not is_inside_tree() or _boss_is_dead:
		return
	if not _bgm_player:
		_bgm_player = get_node_or_null("BossBattleThemePlayer") as AudioStreamPlayer
	if not _bgm_player:
		_bgm_player = AudioStreamPlayer.new()
		_bgm_player.name = "BossBattleThemePlayer"
		_bgm_player.process_mode = Node.PROCESS_MODE_ALWAYS
		_bgm_player.stream = BOSS_BATTLE_THEME
		add_child(_bgm_player)
	if not _bgm_player.finished.is_connected(_on_bgm_finished):
		_bgm_player.finished.connect(_on_bgm_finished)
	if not _bgm_player.playing:
		_bgm_player.play()

func _show_status_banner(text: String, duration: float = 2.0) -> void:
	if not _status_banner_label or not is_inside_tree():
		return
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	_status_banner_label.text = text
	_status_banner_label.visible = true
	_status_banner_label.modulate.a = 1.0
	_banner_tween = create_tween()
	_banner_tween.tween_interval(duration)
	_banner_tween.tween_property(_status_banner_label, "modulate:a", 0.0, 0.35)
	_banner_tween.tween_callback(func():
		if is_instance_valid(_status_banner_label):
			_status_banner_label.visible = false
	)

func _play_boss_battle_theme() -> void:
	if not is_inside_tree():
		return
	if music_start_delay > 0.0:
		var my_intro := _intro_started
		await get_tree().create_timer(music_start_delay).timeout
		if not is_inside_tree() or _boss_is_dead or not my_intro:
			return

	if not _bgm_player:
		_bgm_player = get_node_or_null("BossBattleThemePlayer") as AudioStreamPlayer
	if not _bgm_player:
		_bgm_player = AudioStreamPlayer.new()
		_bgm_player.name = "BossBattleThemePlayer"
		_bgm_player.process_mode = Node.PROCESS_MODE_ALWAYS
		_bgm_player.stream = BOSS_BATTLE_THEME
		add_child(_bgm_player)
	_bgm_player.process_mode = Node.PROCESS_MODE_ALWAYS
	if not _bgm_player.finished.is_connected(_on_bgm_finished):
		_bgm_player.finished.connect(_on_bgm_finished)
	if not _bgm_player.playing and not _boss_is_dead:
		_bgm_player.play()

func _on_bgm_finished() -> void:
	if not _boss_is_dead and is_inside_tree() and _bgm_player and is_instance_valid(_bgm_player):
		_bgm_player.play()

func _stop_boss_battle_theme() -> void:
	if _bgm_player and is_instance_valid(_bgm_player) and _bgm_player.playing:
		_bgm_player.stop()

func _start_arena_item_spawner() -> void:
	if not is_inside_tree() or arena_item_spawn_interval <= 0.0:
		return
	if not _item_spawn_timer:
		_item_spawn_timer = get_node_or_null("ArenaItemSpawnTimer") as Timer
	if not _item_spawn_timer:
		_item_spawn_timer = Timer.new()
		_item_spawn_timer.name = "ArenaItemSpawnTimer"
		_item_spawn_timer.one_shot = false
		add_child(_item_spawn_timer)
	if not _item_spawn_timer.timeout.is_connected(_on_arena_item_spawn_timeout):
		_item_spawn_timer.timeout.connect(_on_arena_item_spawn_timeout)
	_item_spawn_timer.stop()
	_item_spawn_timer.wait_time = arena_item_spawn_interval
	_item_spawn_timer.start(arena_item_spawn_interval)

func _stop_arena_item_spawner() -> void:
	if _item_spawn_timer and is_instance_valid(_item_spawn_timer) and not _item_spawn_timer.is_stopped():
		_item_spawn_timer.stop()

func _on_arena_item_spawn_timeout() -> void:
	if not _fight_active or _boss_is_dead or not is_inside_tree():
		return
	var parent_node := get_parent()
	if not parent_node:
		return

	var is_heal := randi() % 2 == 0
	var item_scene: PackedScene = HEAL_POTION_SCENE if is_heal else SPEED_BOOST_SCENE
	var item := item_scene.instantiate() as Node2D
	if not item:
		return

	var margin := 44.0
	var min_x := arena_bounds.position.x + margin
	var max_x := arena_bounds.end.x - margin
	var min_y := arena_bounds.position.y + margin
	var max_y := arena_bounds.end.y - margin
	var spawn_pos := Vector2(randf_range(min_x, max_x), randf_range(min_y, max_y))

	parent_node.add_child(item)
	item.global_position = spawn_pos
	item.modulate.a = 0.0
	var fade_tw := item.create_tween()
	fade_tw.tween_property(item, "modulate:a", 1.0, 0.5).set_trans(Tween.TRANS_SINE)
	print("[BossFightManager] Arena item spawned: %s at %s" % [("HealPotion" if is_heal else "SpeedBoost"), spawn_pos])

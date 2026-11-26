class_name BossFightManager
extends Node

signal cutscene_started
signal boss_fight_started
signal white_light_spawned(item: Node2D)
signal boss_defeated

const WHITE_LIGHT_SCENE := preload("res://scenes/white_light.tscn")
const BOSS_BATTLE_THEME := preload("res://assets/sounds/boss_battle_theme.wav")

@export var arena_bounds: Rect2 = Rect2(96.0, 96.0, 576.0, 384.0)
@export var kills_for_white_light: int = 5
@export var fade_in_duration: float = 1.5
@export var pre_emote_delay: float = 1.0

@export_group("Scene References")
@export var player_path: NodePath = ^"../Player"
@export var boss_path: NodePath = ^"../orc_boss"
@export var activation_area_path: NodePath = ^"../BossActivationArea"
@export var player_spawn_path: NodePath = ^"../PlayerSpawnPoint"
@export var boss_spawn_path: NodePath = ^"../BossSpawnPoint"
@export var enemy_spawn_points_path: NodePath = ^"../EnemySpawnPoints"
@export var boss_ui_path: NodePath = ^"../BossUI"

var player: Player = null
var boss: CharacterBody2D = null
var activation_area: Area2D = null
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
var orc_kill_count: int = 0
var _counted_enemy_ids: Dictionary = {}
var _banner_tween: Tween = null
var _cutscene_tween: Tween = null
var _bgm_player: AudioStreamPlayer = null

func _ready() -> void:
	_resolve_nodes()
	_setup_initial_state()
	_connect_signals()

func _exit_tree() -> void:
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	if _cutscene_tween and _cutscene_tween.is_valid():
		_cutscene_tween.kill()
	if _bgm_player and is_instance_valid(_bgm_player):
		_bgm_player.stop()
	if player and is_instance_valid(player) and player.has_method("clear_white_light"):
		player.clear_white_light()

func _resolve_nodes() -> void:
	player = get_node_or_null(player_path) as Player
	boss = get_node_or_null(boss_path) as CharacterBody2D
	activation_area = get_node_or_null(activation_area_path) as Area2D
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

func _on_activation_area_body_entered(body: Node2D) -> void:
	if _intro_started or _fight_active or _boss_is_dead:
		return
	if not (body is Player or body.is_in_group("player")):
		return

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

	# Step 3: Start Boss Fight
	_fight_active = true
	if player:
		player.set_cutscene_locked(false)
	if _boss_panel:
		_boss_panel.visible = true
	if boss:
		_update_boss_hp_ui(boss.current_health, boss.max_health)
		boss.start_boss_fight()

	_show_status_banner("ORC BOSS AWAKENS! Defeat 5 Orcs for White Light!", 3.0)
	boss_fight_started.emit()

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

func _on_boss_died() -> void:
	_boss_is_dead = true
	_fight_active = false
	_stop_boss_battle_theme()
	if boss:
		_update_boss_hp_ui(0, boss.max_health)
	if player and player.has_method("clear_white_light"):
		player.clear_white_light()
	if _victory_panel:
		_victory_panel.visible = true
	_show_status_banner("VICTORY! ORC BOSS DEFEATED!", 4.0)
	boss_defeated.emit()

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
	if not _bgm_player:
		_bgm_player = get_node_or_null("BossBattleThemePlayer") as AudioStreamPlayer
	if not _bgm_player:
		_bgm_player = AudioStreamPlayer.new()
		_bgm_player.name = "BossBattleThemePlayer"
		_bgm_player.stream = BOSS_BATTLE_THEME
		add_child(_bgm_player)
	if not _bgm_player.finished.is_connected(_on_bgm_finished):
		_bgm_player.finished.connect(_on_bgm_finished)
	if not _bgm_player.playing:
		_bgm_player.play()

func _on_bgm_finished() -> void:
	if not _boss_is_dead and is_inside_tree() and _bgm_player and is_instance_valid(_bgm_player):
		_bgm_player.play()

func _stop_boss_battle_theme() -> void:
	if _bgm_player and is_instance_valid(_bgm_player) and _bgm_player.playing:
		_bgm_player.stop()

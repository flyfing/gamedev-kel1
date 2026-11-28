@tool
class_name Area3AmbushGate
extends Node2D

## Ambush Gate di dekat exit akhir Area 3 menuju Area 4:
## - Mendeteksi player saat mendekati exit
## - Memberi stun singkat ke player & musuh sekitar
## - Menutup arena dengan 3 dinding collision tak terlihat (kiri, atas, bawah) + penghalang exit (kanan)
## - Men-spawn 2 Guardian dengan efek asap masing-masing
## - Membuka semua penghalang setelah kedua Guardian dikalahkan

@export var guardian_scene: PackedScene = preload("res://scenes/guardian_enemy.tscn")
@export var stun_duration: float = 1.1
@export var nearby_enemy_stun_radius: float = 450.0
@export var exit_transition_path: NodePath = NodePath("../Transition2")

@export var guardian_offsets: Array[Vector2] = [
	Vector2(-130.0, -56.0),
	Vector2(-130.0, 56.0)
]

const FLAG_CLEARED := "area3_guardian_ambush_cleared"

var _triggered: bool = false
var _cleared: bool = false
var _enemies_alive: int = 0
var _time: float = 0.0
var _toast_timer: float = 0.0

@onready var exit_blocker: StaticBody2D = $ExitBlocker
@onready var exit_collision: CollisionShape2D = $ExitBlocker/CollisionShape2D
@onready var arena_wall_left: CollisionShape2D = $ArenaBounds/WallLeft
@onready var arena_wall_top: CollisionShape2D = $ArenaBounds/WallTop
@onready var arena_wall_bottom: CollisionShape2D = $ArenaBounds/WallBottom
@onready var trigger_area: Area2D = $TriggerArea
@onready var hud_panel: PanelContainer = $CanvasLayer/MessagePanel
@onready var hud_label: Label = $CanvasLayer/MessagePanel/MessageLabel

func _ready() -> void:
	if Engine.is_editor_hint():
		return

	if hud_panel:
		hud_panel.visible = false

	# 3 dinding tak terlihat baru aktif setelah ambush terpicu
	_set_arena_walls_enabled(false)

	# Jika sudah pernah diselesaikan di sesi ini, biarkan exit terbuka
	var map_mgr := get_node_or_null("/root/MapStateManager")
	if map_mgr and get_tree() and get_tree().current_scene:
		var map_key: String = map_mgr.get_map_key(get_tree().current_scene)
		if bool(map_mgr.get_map_flag(map_key, FLAG_CLEARED, false)):
			_cleared = true
			if exit_collision:
				exit_collision.set_deferred("disabled", true)
			_set_exit_transition_enabled(true)
			if trigger_area:
				trigger_area.set_deferred("monitoring", false)
			queue_redraw()
			return

	# Awalnya collision exit aktif agar player tidak bisa lolos sebelum trigger
	if exit_collision:
		exit_collision.disabled = false
	_set_exit_transition_enabled(false)

	if trigger_area:
		if not trigger_area.body_entered.is_connected(_on_trigger_area_body_entered):
			trigger_area.body_entered.connect(_on_trigger_area_body_entered)

func _process(delta: float) -> void:
	_time += delta
	if not Engine.is_editor_hint() and _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0 and hud_panel:
			hud_panel.visible = false
	queue_redraw()

func _on_trigger_area_body_entered(body: Node2D) -> void:
	if _triggered or _cleared or not _is_player(body):
		return

	_triggered = true
	if trigger_area:
		trigger_area.set_deferred("monitoring", false)

	_set_arena_walls_enabled(true)
	_stun_player(body)
	_stun_nearby_enemies(body.global_position)
	_spawn_ambush_enemies()
	_show_message("Ambush! Defeat the 2 Guardians to continue!", 3.2)

func _stun_player(player_node: Node2D) -> void:
	if not is_instance_valid(player_node):
		return

	if player_node is CharacterBody2D:
		(player_node as CharacterBody2D).velocity = Vector2.ZERO
	player_node.set_physics_process(false)

	var anim := player_node.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if anim and anim.sprite_frames and anim.sprite_frames.has_animation("idle_right"):
		anim.play("idle_right")

	var flash_tween := create_tween()
	var orig_mod := player_node.modulate
	flash_tween.tween_property(player_node, "modulate", Color(1.8, 1.8, 2.2, 1.0), 0.12)
	flash_tween.tween_property(player_node, "modulate", orig_mod, 0.2)

	var timer := get_tree().create_timer(stun_duration)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(player_node):
			player_node.set_physics_process(true)
	)

func _spawn_ambush_enemies() -> void:
	_enemies_alive = 0
	var parent_node := get_parent() if get_parent() else self
	var g_scene := guardian_scene if guardian_scene != null else load("res://scenes/guardian_enemy.tscn") as PackedScene

	if g_scene:
		for i in range(guardian_offsets.size()):
			_spawn_single_enemy(g_scene, parent_node, "AmbushGuardian_%d" % (i + 1), "ambush_guardian_%d" % (i + 1), guardian_offsets[i])

func _spawn_single_enemy(scene: PackedScene, parent_node: Node, node_name: String, eid: String, offset: Vector2) -> void:
	var enemy := scene.instantiate() as Node2D
	if not enemy:
		return
	var spawn_pos := global_position + offset
	enemy.name = node_name
	enemy.global_position = spawn_pos
	if "entity_id" in enemy:
		enemy.set("entity_id", eid)
	if enemy.has_signal("died"):
		enemy.connect("died", _on_ambush_enemy_died)
	_enemies_alive += 1

	# Efek muncul asap di posisi spawn
	var smoke := SmokePuff.new()
	smoke.global_position = spawn_pos
	parent_node.call_deferred("add_child", smoke)

	parent_node.call_deferred("add_child", enemy)
	call_deferred("_stun_single_enemy", enemy)

func _stun_nearby_enemies(center_pos: Vector2) -> void:
	if not is_inside_tree():
		return
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(enemy) or not (enemy is Node2D):
			continue
		if "is_dead" in enemy and bool(enemy.is_dead):
			continue
		if (enemy as Node2D).global_position.distance_to(center_pos) <= nearby_enemy_stun_radius:
			_stun_single_enemy(enemy as Node2D)

func _stun_single_enemy(enemy: Node2D) -> void:
	if not is_instance_valid(enemy) or not enemy.is_inside_tree():
		return
	if enemy is CharacterBody2D:
		(enemy as CharacterBody2D).velocity = Vector2.ZERO
	enemy.set_physics_process(false)
	var timer := get_tree().create_timer(stun_duration)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(enemy):
			if "is_dead" in enemy and bool(enemy.is_dead):
				return
			enemy.set_physics_process(true)
	)

func _set_arena_walls_enabled(enabled: bool) -> void:
	if arena_wall_left:
		arena_wall_left.set_deferred("disabled", not enabled)
	if arena_wall_top:
		arena_wall_top.set_deferred("disabled", not enabled)
	if arena_wall_bottom:
		arena_wall_bottom.set_deferred("disabled", not enabled)

func _set_exit_transition_enabled(enabled: bool) -> void:
	var trans := get_node_or_null(exit_transition_path) as Area2D
	if trans:
		trans.set_deferred("monitoring", enabled)

func _on_ambush_enemy_died() -> void:
	_enemies_alive = maxi(0, _enemies_alive - 1)
	if _enemies_alive <= 0 and not _cleared:
		_unlock_exit()

func _unlock_exit() -> void:
	_cleared = true
	_set_arena_walls_enabled(false)
	if exit_collision:
		exit_collision.set_deferred("disabled", true)
	_set_exit_transition_enabled(true)

	var map_mgr := get_node_or_null("/root/MapStateManager")
	if map_mgr and get_tree() and get_tree().current_scene:
		var map_key: String = map_mgr.get_map_key(get_tree().current_scene)
		map_mgr.set_map_flag(map_key, FLAG_CLEARED, true)

	_show_message("All enemies defeated! The exit is open.", 3.0)
	queue_redraw()

func _show_message(text: String, duration: float) -> void:
	if not hud_panel or not hud_label:
		return
	hud_label.text = text
	hud_panel.visible = true
	_toast_timer = duration

func _is_player(body: Node2D) -> bool:
	if not is_instance_valid(body):
		return false
	return body is Player or body.is_in_group("player") or body.name == "Player"

func _draw() -> void:
	if _cleared:
		return
	if _triggered or Engine.is_editor_hint():
		var pulse := 0.5 + 0.5 * sin(_time * 4.0)
		draw_rect(Rect2(-12.0, -280.0, 24.0, 560.0), Color(0.95, 0.2, 0.15, 0.28 + pulse * 0.14))
		draw_rect(Rect2(-12.0, -280.0, 24.0, 560.0), Color(1.0, 0.45, 0.2, 0.85), false, 2.0)

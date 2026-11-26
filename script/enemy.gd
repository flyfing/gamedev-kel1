class_name Enemy
extends CharacterBody2D

## Sinyal yang dipancarkan saat musuh berhasil menyerang
signal attacked(target: Node2D, damage: int)
signal health_changed(current_hp: int, max_hp: int)
signal died

@export_group("Stats")
## HP maksimum musuh
@export var max_health: int = 45
var current_health: int = 45
@export var is_dead: bool = false
## ID unik opsional dalam satu map; jika kosong otomatis memakai path relatif terhadap root map
@export var entity_id: String = ""
## Poin skor yang diberikan ke player saat enemy ini dikalahkan
@export var score_value: int = 20
var _score_awarded: bool = false

@export_group("Attack Settings")
## Jumlah damage yang diberikan ke player sekali serang
@export var attack_damage: int = 15
## Waktu tunggu (detik) antar serangan
@export var attack_cooldown: float = 5.0
## Jarak radius jangkauan serangan (dalam pixel)
@export var attack_radius: float = 20.0:
	set(value):
		attack_radius = value
		_update_attack_radius()

@export_group("Visuals")
## Tampilkan lingkaran batas jangkauan serangan di dalam game (untuk debugging/testing)
@export var show_debug_radius: bool = true
## Warna lingkaran jangkauan serangan
@export var debug_radius_color: Color = Color(1.0, 0.2, 0.2, 0.25)
## Tampilkan health bar di atas kepala musuh saat terkena damage
@export var show_health_bar: bool = true

@onready var attack_area: Area2D = $AttackArea
@onready var attack_collision: CollisionShape2D = $AttackArea/CollisionShape2D
@onready var cooldown_timer: Timer = $AttackCooldownTimer
@onready var sprite: Sprite2D = $Sprite2D

var target_player: Node2D = null
var can_attack: bool = true
var is_player_in_range: bool = false

func _ready() -> void:
	current_health = max_health
	add_to_group("enemy")
	_update_attack_radius()
	_setup_timer()
	
	if attack_area:
		if not attack_area.body_entered.is_connected(_on_attack_area_body_entered):
			attack_area.body_entered.connect(_on_attack_area_body_entered)
		if not attack_area.body_exited.is_connected(_on_attack_area_body_exited):
			attack_area.body_exited.connect(_on_attack_area_body_exited)

func _update_attack_radius() -> void:
	if not is_inside_tree():
		return
	if not attack_collision:
		attack_collision = get_node_or_null("AttackArea/CollisionShape2D")
	if attack_collision and attack_collision.shape is CircleShape2D:
		attack_collision.shape = attack_collision.shape.duplicate()
		(attack_collision.shape as CircleShape2D).radius = attack_radius
	queue_redraw()

func _setup_timer() -> void:
	if not cooldown_timer:
		cooldown_timer = get_node_or_null("AttackCooldownTimer")
	if cooldown_timer:
		cooldown_timer.wait_time = attack_cooldown
		cooldown_timer.one_shot = true
		if not cooldown_timer.timeout.is_connected(_on_cooldown_timeout):
			cooldown_timer.timeout.connect(_on_cooldown_timeout)

func _on_attack_area_body_entered(body: Node2D) -> void:
	if is_dead:
		return
	if _is_player(body):
		target_player = body
		is_player_in_range = true
		# Jika sedang tidak dalam masa cooldown, langsung serang
		if can_attack:
			perform_attack()

func _on_attack_area_body_exited(body: Node2D) -> void:
	if body == target_player:
		is_player_in_range = false
		target_player = null

func perform_attack() -> void:
	if is_dead or target_player == null or not is_instance_valid(target_player):
		return
	
	can_attack = false
	print("[Enemy] Menyerang Player! Damage: %d" % attack_damage)
	
	# Berikan damage ke player jika memiliki method take_damage
	if target_player.has_method("take_damage"):
		target_player.take_damage(attack_damage)
	
	attacked.emit(target_player, attack_damage)
	
	# Efek visual sederhana saat menyerang (animasi scale)
	_play_attack_effect()
	
	# Mulai timer cooldown (5 detik)
	if not cooldown_timer:
		cooldown_timer = get_node_or_null("AttackCooldownTimer")
	if cooldown_timer and cooldown_timer.is_inside_tree():
		cooldown_timer.start(attack_cooldown)

func _on_cooldown_timeout() -> void:
	if is_dead:
		return
	
	can_attack = true
	print("[Enemy] Cooldown selesai, siap menyerang kembali.")
	
	# Jika player masih berada di dalam area saat cooldown selesai, serang kembali
	if is_player_in_range and target_player != null and is_instance_valid(target_player):
		perform_attack()

func take_damage(amount: int) -> void:
	if is_dead:
		return
	
	current_health = max(0, current_health - amount)
	health_changed.emit(current_health, max_health)
	print("[Enemy] Menerima %d damage! Sisa HP: %d/%d" % [amount, current_health, max_health])
	queue_redraw()
	
	# Efek flash putih saat terkena pukulan
	if is_inside_tree() and sprite:
		var tween = create_tween()
		var orig_mod = sprite.modulate
		tween.tween_property(sprite, "modulate", Color(2.5, 2.5, 2.5, 1.0), 0.08)
		tween.tween_property(sprite, "modulate", orig_mod, 0.08)
	
	if current_health <= 0:
		die()

func die() -> void:
	if is_dead:
		return
	is_dead = true
	can_attack = false
	if not _score_awarded:
		_score_awarded = true
		var score_mgr := get_node_or_null("/root/ScoreManager")
		if score_mgr and score_mgr.has_method("award_enemy_kill"):
			score_mgr.award_enemy_kill(self, score_value)
	var map_mgr := get_node_or_null("/root/MapStateManager")
	if map_mgr:
		map_mgr.mark_enemy_defeated(self)
	print("[Enemy] Musuh dikalahkan!")
	died.emit()
	
	# Nonaktifkan tabrakan
	var col = get_node_or_null("CollisionShape2D")
	if col:
		col.set_deferred("disabled", true)
	if attack_area:
		attack_area.set_deferred("monitoring", false)
		attack_area.set_deferred("monitorable", false)
	
	# Animasi menghilang (fade out + mengecil)
	if is_inside_tree() and sprite:
		var tween = create_tween()
		tween.parallel().tween_property(sprite, "modulate:a", 0.0, 0.25)
		tween.parallel().tween_property(sprite, "scale", Vector2.ZERO, 0.25)
		await tween.finished
	queue_free()

func _play_attack_effect() -> void:
	if not is_inside_tree():
		return
	if not sprite:
		sprite = get_node_or_null("Sprite2D")
	if sprite:
		var tween = create_tween()
		if tween:
			var orig_scale = sprite.scale
			tween.tween_property(sprite, "scale", orig_scale * 1.3, 0.1)
			tween.tween_property(sprite, "scale", orig_scale, 0.1)

func _is_player(body: Node2D) -> bool:
	return body is Player or body.is_in_group("player") or body.name == "Player"

## Menggambar lingkaran radius dan bar darah saat game berjalan
func _draw() -> void:
	if show_debug_radius and not is_dead:
		draw_circle(Vector2.ZERO, attack_radius, debug_radius_color)
		draw_arc(Vector2.ZERO, attack_radius, 0, TAU, 32, Color(1.0, 0.2, 0.2, 0.7), 1.0)
	
	if show_health_bar and current_health < max_health and current_health > 0:
		var bar_width = 24.0
		var bar_height = 4.0
		var bar_pos = Vector2(-bar_width / 2.0, -18.0)
		var fill_width = bar_width * (float(current_health) / float(max_health))
		# Background merah
		draw_rect(Rect2(bar_pos, Vector2(bar_width, bar_height)), Color(0.6, 0.1, 0.1, 0.8))
		# Bar darah hijau
		draw_rect(Rect2(bar_pos, Vector2(fill_width, bar_height)), Color(0.2, 0.9, 0.2, 0.9))
		# Border hitam
		draw_rect(Rect2(bar_pos, Vector2(bar_width, bar_height)), Color(0, 0, 0, 0.9), false, 1.0)

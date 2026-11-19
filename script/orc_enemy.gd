class_name OrcEnemy
extends CharacterBody2D

## Sinyal untuk interaksi combat dan state
signal attacked(target: Node2D, damage: int)
signal health_changed(current_hp: int, max_hp: int)
signal died
signal state_changed(old_state: State, new_state: State)

enum State {
	IDLE,
	WANDER,
	CHASE,
	ATTACK,
	HURT,
	DEATH
}

const DIRECTIONS: Array[Vector2] = [
	Vector2.DOWN,
	Vector2.UP,
	Vector2.LEFT,
	Vector2.RIGHT
]

@export_group("Stats")
## HP maksimum Orc Enemy
@export var max_health: int = 60
var current_health: int = 60
var is_dead: bool = false

@export_group("Movement")
## Kecepatan jalan saat wander (idle movement)
@export var walk_speed: float = 40.0
## Kecepatan lari saat mengejar player (chase)
@export var run_speed: float = 85.0
## Durasi fase diam (Idle) dalam detik
@export var idle_duration: float = 2.0
## Durasi fase bergerak random (Wander) dalam detik
@export var wander_duration: float = 2.0

@export_group("Combat")
## Jumlah damage per tebasan pedang
@export var attack_damage: int = 15
## Waktu tunggu (cooldown) antar serangan dalam detik
@export var attack_cooldown: float = 2.0
## Radius jangkauan serangan (pixel)
@export var attack_radius: float = 28.0:
	set(value):
		attack_radius = value
		_update_radius_shapes()
## Radius jangkauan deteksi player (pixel)
@export var detection_radius: float = 130.0:
	set(value):
		detection_radius = value
		_update_radius_shapes()
## Frame animasi attack saat tebasan pedang mengenai player (frame 0-7)
@export var attack_hit_frame: int = 3

@export_group("Visuals")
## Tampilkan lingkaran radius deteksi dan serangan untuk testing / debug
@export var show_debug_radius: bool = false
@export var debug_attack_color: Color = Color(1.0, 0.2, 0.2, 0.25)
@export var debug_detection_color: Color = Color(0.2, 0.6, 1.0, 0.15)
## Tampilkan overhead mini health bar saat darah berkurang
@export var show_health_bar: bool = true

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var attack_area: Area2D = $AttackArea
@onready var attack_collision: CollisionShape2D = $AttackArea/CollisionShape2D
@onready var detection_area: Area2D = $DetectionArea
@onready var detection_collision: CollisionShape2D = $DetectionArea/CollisionShape2D
@onready var cooldown_timer: Timer = $AttackCooldownTimer

var current_state: State = State.IDLE
var current_direction: String = "down"
var target_player: Node2D = null

var can_attack: bool = true
var damage_applied_this_attack: bool = false

var wander_direction: Vector2 = Vector2.DOWN
var state_timer: float = 0.0

func _ready() -> void:
	current_health = max_health
	add_to_group("enemy")
	y_sort_enabled = true
	
	_update_radius_shapes()
	_setup_timers()
	_setup_signals()
	
	_change_state(State.IDLE)

func _update_radius_shapes() -> void:
	if not is_inside_tree():
		return
	
	if not attack_collision:
		attack_collision = get_node_or_null("AttackArea/CollisionShape2D")
	if attack_collision and attack_collision.shape is CircleShape2D:
		attack_collision.shape = attack_collision.shape.duplicate()
		(attack_collision.shape as CircleShape2D).radius = attack_radius
		
	if not detection_collision:
		detection_collision = get_node_or_null("DetectionArea/CollisionShape2D")
	if detection_collision and detection_collision.shape is CircleShape2D:
		detection_collision.shape = detection_collision.shape.duplicate()
		(detection_collision.shape as CircleShape2D).radius = detection_radius
		
	queue_redraw()

func _setup_timers() -> void:
	if not cooldown_timer:
		cooldown_timer = get_node_or_null("AttackCooldownTimer")
	if cooldown_timer:
		cooldown_timer.wait_time = attack_cooldown
		cooldown_timer.one_shot = true
		if not cooldown_timer.timeout.is_connected(_on_cooldown_timeout):
			cooldown_timer.timeout.connect(_on_cooldown_timeout)

func _setup_signals() -> void:
	if detection_area:
		if not detection_area.body_entered.is_connected(_on_detection_area_body_entered):
			detection_area.body_entered.connect(_on_detection_area_body_entered)
		if not detection_area.body_exited.is_connected(_on_detection_area_body_exited):
			detection_area.body_exited.connect(_on_detection_area_body_exited)
			
	if attack_area:
		if not attack_area.body_entered.is_connected(_on_attack_area_body_entered):
			attack_area.body_entered.connect(_on_attack_area_body_entered)
		if not attack_area.body_exited.is_connected(_on_attack_area_body_exited):
			attack_area.body_exited.connect(_on_attack_area_body_exited)
			
	if animated_sprite:
		if not animated_sprite.frame_changed.is_connected(_on_sprite_frame_changed):
			animated_sprite.frame_changed.connect(_on_sprite_frame_changed)
		if not animated_sprite.animation_finished.is_connected(_on_sprite_animation_finished):
			animated_sprite.animation_finished.connect(_on_sprite_animation_finished)

# ==============================================================================
# STATE MACHINE & PHYSICS
# ==============================================================================

func _physics_process(delta: float) -> void:
	if is_dead or current_state == State.DEATH:
		return
		
	# Periksa target player jika belum ada atau sudah invalid
	if not _is_target_valid(target_player):
		target_player = _find_player()
		
	match current_state:
		State.IDLE:
			_process_idle_state(delta)
		State.WANDER:
			_process_wander_state(delta)
		State.CHASE:
			_process_chase_state(delta)
		State.ATTACK:
			_process_attack_state(delta)
		State.HURT:
			_process_hurt_state(delta)

func _change_state(new_state: State) -> void:
	if current_state == State.DEATH:
		return # Death adalah prioritas tertinggi, tidak bisa berubah lagi
		
	var old_state = current_state
	current_state = new_state
	state_timer = 0.0
	state_changed.emit(old_state, new_state)
	
	match new_state:
		State.IDLE:
			velocity = Vector2.ZERO
			play_animation("idle")
		State.WANDER:
			_start_wander()
		State.CHASE:
			if _is_target_valid(target_player):
				var dir = (target_player.global_position - global_position).normalized()
				_update_direction(dir)
			play_animation("run")
		State.ATTACK:
			velocity = Vector2.ZERO
			can_attack = false
			damage_applied_this_attack = false
			if _is_target_valid(target_player):
				var dir = (target_player.global_position - global_position).normalized()
				_update_direction(dir)
			_play_action_animation("attack")
		State.HURT:
			velocity = Vector2.ZERO
			_play_action_animation("hurt")
		State.DEATH:
			velocity = Vector2.ZERO
			can_attack = false
			_play_action_animation("death")

func _process_idle_state(delta: float) -> void:
	velocity = Vector2.ZERO
	
	# Cek apakah player berada di detection range
	if _is_target_valid(target_player) and _is_in_detection_range(target_player):
		_change_state(State.CHASE)
		return
		
	play_animation("idle")
	state_timer += delta
	if state_timer >= idle_duration:
		_change_state(State.WANDER)

func _process_wander_state(delta: float) -> void:
	# Cek apakah player masuk detection range saat sedang wander
	if _is_target_valid(target_player) and _is_in_detection_range(target_player):
		_change_state(State.CHASE)
		return
		
	velocity = wander_direction * walk_speed
	_update_direction(wander_direction)
	play_animation("walk")
	move_and_slide()
	
	state_timer += delta
	if state_timer >= wander_duration:
		_change_state(State.IDLE)

func _start_wander() -> void:
	wander_direction = DIRECTIONS[randi() % DIRECTIONS.size()]
	_update_direction(wander_direction)
	velocity = wander_direction * walk_speed
	play_animation("walk")

func _process_chase_state(_delta: float) -> void:
	if not _is_target_valid(target_player):
		target_player = _find_player()
		if not _is_target_valid(target_player):
			_change_state(State.IDLE)
			return
			
	var dist = global_position.distance_to(target_player.global_position)
	
	# Jika player keluar dari detection range, hentikan pengejaran dan kembali ke siklus idle
	if dist > detection_radius:
		target_player = null
		_change_state(State.IDLE)
		return
		
	# Jika player berada dalam attack range
	if dist <= attack_radius:
		var dir_to_p = (target_player.global_position - global_position).normalized()
		_update_direction(dir_to_p)
		
		if can_attack:
			_change_state(State.ATTACK)
			return
		else:
			# Player masih dalam jangkauan tapi cooldown belum selesai: tetap diam menghadap player
			velocity = Vector2.ZERO
			play_animation("idle")
			move_and_slide()
			return
			
	# Di luar attack range namun masih dalam detection range: lari mengejar
	var chase_dir = (target_player.global_position - global_position).normalized()
	_update_direction(chase_dir)
	velocity = chase_dir * run_speed
	play_animation("run")
	move_and_slide()

func _process_attack_state(_delta: float) -> void:
	velocity = Vector2.ZERO
	# Movement tidak aktif saat sedang menyerang, menunggu animasi selesai

func _process_hurt_state(_delta: float) -> void:
	velocity = Vector2.ZERO
	# Orc dalam kondisi kaku/hurt, menunggu animasi selesai

# ==============================================================================
# ANIMATION & DIRECTION SYSTEM
# ==============================================================================

func _update_direction(dir: Vector2) -> void:
	if dir == Vector2.ZERO:
		return
	if abs(dir.x) >= abs(dir.y):
		current_direction = "left" if dir.x < 0.0 else "right"
	else:
		current_direction = "up" if dir.y < 0.0 else "down"

func play_animation(anim_prefix: String) -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	var full_anim_name = anim_prefix + "_" + current_direction
	if animated_sprite.sprite_frames.has_animation(full_anim_name):
		if animated_sprite.animation != full_anim_name or not animated_sprite.is_playing():
			animated_sprite.play(full_anim_name)

func _play_action_animation(anim_prefix: String) -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	var full_anim_name = anim_prefix + "_" + current_direction
	if animated_sprite.sprite_frames.has_animation(full_anim_name):
		animated_sprite.stop()
		animated_sprite.frame = 0
		animated_sprite.play(full_anim_name)

func _on_sprite_frame_changed() -> void:
	if is_dead:
		return
		
	# Berikan damage ke player pada timing frame serangan yang tepat
	if current_state == State.ATTACK and not damage_applied_this_attack:
		if animated_sprite and animated_sprite.frame >= attack_hit_frame:
			_check_and_apply_attack_damage()

func _check_and_apply_attack_damage() -> void:
	damage_applied_this_attack = true
	
	if not _is_target_valid(target_player):
		target_player = _find_player()
		
	if _is_target_valid(target_player):
		# Beri toleransi jarak untuk timing swing
		var dist = global_position.distance_to(target_player.global_position)
		if dist <= attack_radius * 1.35:
			if target_player.has_method("take_damage"):
				target_player.take_damage(attack_damage)
			attacked.emit(target_player, attack_damage)
			print("[OrcEnemy] Tebasan pedang mengenai Player! Damage: %d" % attack_damage)

func _on_sprite_animation_finished() -> void:
	if is_dead or current_state == State.DEATH:
		# Tetap pada frame terakhir animasi kematian
		if animated_sprite:
			animated_sprite.stop()
			animated_sprite.frame = 7
		_schedule_cleanup()
		return
		
	match current_state:
		State.ATTACK:
			# Mulai cooldown timer
			if cooldown_timer:
				cooldown_timer.start(attack_cooldown)
				
			# Tentukan aksi setelah attack selesai
			if _is_target_valid(target_player):
				var dist = global_position.distance_to(target_player.global_position)
				if dist <= attack_radius:
					# Masih dalam jangkauan serang namun cooldown: putar idle menghadap player
					var dir = (target_player.global_position - global_position).normalized()
					_update_direction(dir)
					play_animation("idle")
				elif dist <= detection_radius:
					_change_state(State.CHASE)
				else:
					target_player = null
					_change_state(State.IDLE)
			else:
				_change_state(State.IDLE)
				
		State.HURT:
			# Setelah hurt selesai, tentukan kembali state sesuai posisi player
			if _is_target_valid(target_player):
				var dist = global_position.distance_to(target_player.global_position)
				if dist <= attack_radius and can_attack:
					_change_state(State.ATTACK)
				elif dist <= detection_radius:
					_change_state(State.CHASE)
				else:
					target_player = null
					_change_state(State.IDLE)
			else:
				_change_state(State.IDLE)

func _on_cooldown_timeout() -> void:
	if is_dead:
		return
	can_attack = true
	print("[OrcEnemy] Cooldown pedang selesai, siap menyerang kembali.")
	
	# Jika player masih dalam attack range, segera serang
	if _is_target_valid(target_player) and current_state != State.HURT and current_state != State.DEATH:
		var dist = global_position.distance_to(target_player.global_position)
		if dist <= attack_radius:
			_change_state(State.ATTACK)

# ==============================================================================
# COMBAT, DAMAGE & DEATH
# ==============================================================================

func take_damage(amount: int) -> void:
	if is_dead or current_state == State.DEATH:
		return
		
	current_health = max(0, current_health - amount)
	health_changed.emit(current_health, max_health)
	print("[OrcEnemy] Terkena serangan! Damage: %d | Sisa HP: %d/%d" % [amount, current_health, max_health])
	queue_redraw()
	
	_play_hurt_flash()
	
	if current_health <= 0:
		die()
	else:
		# Hadap ke arah penyerang jika ada
		if not _is_target_valid(target_player):
			target_player = _find_player()
		if _is_target_valid(target_player):
			var dir = (target_player.global_position - global_position).normalized()
			_update_direction(dir)
		_change_state(State.HURT)

func die() -> void:
	if is_dead:
		return
	is_dead = true
	can_attack = false
	_change_state(State.DEATH)
	print("[OrcEnemy] Orc telah dikalahkan!")
	died.emit()
	
	# Nonaktifkan physics collision dan area detector
	if collision_shape:
		collision_shape.set_deferred("disabled", true)
	if attack_area:
		attack_area.set_deferred("monitoring", false)
		attack_area.set_deferred("monitorable", false)
	if detection_area:
		detection_area.set_deferred("monitoring", false)
		detection_area.set_deferred("monitorable", false)
		
	queue_redraw()

func _schedule_cleanup() -> void:
	# Tunggu 3 detik tubuh Orc tergeletak di tanah, lalu fade out halus
	var tween = create_tween()
	tween.tween_interval(3.0)
	tween.tween_property(self, "modulate:a", 0.0, 1.0)
	tween.tween_callback(queue_free)

func _play_hurt_flash() -> void:
	if not animated_sprite or not is_inside_tree():
		return
	var tween = create_tween()
	var orig_mod = animated_sprite.modulate
	tween.tween_property(animated_sprite, "modulate", Color(2.5, 2.5, 2.5, 1.0), 0.08)
	tween.tween_property(animated_sprite, "modulate", orig_mod, 0.08)

# ==============================================================================
# DETECTION & AREA CALLBACKS
# ==============================================================================

func _on_detection_area_body_entered(body: Node2D) -> void:
	if is_dead:
		return
	if _is_player(body):
		target_player = body
		if current_state == State.IDLE or current_state == State.WANDER:
			_change_state(State.CHASE)

func _on_detection_area_body_exited(body: Node2D) -> void:
	if body == target_player:
		# Player keluar dari detection area
		if current_state == State.CHASE:
			target_player = null
			_change_state(State.IDLE)

func _on_attack_area_body_entered(body: Node2D) -> void:
	if is_dead:
		return
	if _is_player(body):
		target_player = body
		if current_state == State.CHASE and can_attack:
			_change_state(State.ATTACK)

func _on_attack_area_body_exited(body: Node2D) -> void:
	if body == target_player and current_state != State.ATTACK and current_state != State.HURT and not is_dead:
		if _is_in_detection_range(target_player):
			_change_state(State.CHASE)

func _is_in_detection_range(node: Node2D) -> bool:
	return is_instance_valid(node) and global_position.distance_to(node.global_position) <= detection_radius

func _is_player(body: Node2D) -> bool:
	if not is_instance_valid(body):
		return false
	return body is Player or body.is_in_group("player") or body.name == "Player"

func _is_target_valid(target: Node2D) -> bool:
	if not is_instance_valid(target) or not target.is_inside_tree():
		return false
	if "current_health" in target and target.current_health <= 0:
		return false
	return true

func _find_player() -> Node2D:
	if not is_inside_tree():
		return null
	var players = get_tree().get_nodes_in_group("player")
	for p in players:
		if _is_target_valid(p):
			return p
	return null

# ==============================================================================
# DEBUG & OVERHEAD UI
# ==============================================================================

func _draw() -> void:
	if show_debug_radius and not is_dead:
		# Lingkaran jangkauan deteksi
		draw_circle(Vector2.ZERO, detection_radius, debug_detection_color)
		draw_arc(Vector2.ZERO, detection_radius, 0, TAU, 48, Color(0.2, 0.6, 1.0, 0.6), 1.0)
		# Lingkaran jangkauan serangan
		draw_circle(Vector2.ZERO, attack_radius, debug_attack_color)
		draw_arc(Vector2.ZERO, attack_radius, 0, TAU, 32, Color(1.0, 0.2, 0.2, 0.8), 1.0)
		
	# Overhead Health Bar saat darah Orc berkurang
	if show_health_bar and current_health < max_health and current_health > 0 and not is_dead:
		var bar_width = 26.0
		var bar_height = 4.0
		var bar_pos = Vector2(-bar_width / 2.0, -22.0)
		var fill_width = bar_width * (float(current_health) / float(max_health))
		# Background merah
		draw_rect(Rect2(bar_pos, Vector2(bar_width, bar_height)), Color(0.6, 0.1, 0.1, 0.85))
		# Bar darah hijau
		draw_rect(Rect2(bar_pos, Vector2(fill_width, bar_height)), Color(0.2, 0.9, 0.2, 0.95))
		# Border hitam
		draw_rect(Rect2(bar_pos, Vector2(bar_width, bar_height)), Color(0, 0, 0, 0.9), false, 1.0)

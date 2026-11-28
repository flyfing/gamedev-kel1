@tool
class_name SlimeEnemy
extends CharacterBody2D

## Sinyal untuk interaksi combat dan state
signal attacked(target: Node2D, damage: int)
signal health_changed(current_hp: int, max_hp: int)
signal died
signal state_changed(old_state: State, new_state: State)

enum SlimeColor {
	GREEN,
	YELLOW,
	BLACK,
	PURPLE,
	BLUE,
	RED
}

enum State {
	IDLE,
	WANDER,
	CHASE,
	ATTACK,
	HURT,
	DEATH
}

const SLIME_TEXTURES: Dictionary = {
	SlimeColor.GREEN: "res://assets/images/slimes/Slime green.png",
	SlimeColor.YELLOW: "res://assets/images/slimes/Slime yellow.png",
	SlimeColor.BLACK: "res://assets/images/slimes/Slime black.png",
	SlimeColor.PURPLE: "res://assets/images/slimes/Slime purple.png",
	SlimeColor.BLUE: "res://assets/images/slimes/Slime blue.png",
	SlimeColor.RED: "res://assets/images/slimes/Slime red.png",
}

const FRAME_SIZE: Vector2i = Vector2i(48, 48)
const DIRECTIONS: Array[Vector2] = [
	Vector2.DOWN,
	Vector2.UP,
	Vector2.LEFT,
	Vector2.RIGHT
]

@export_group("Variant")
## Warna varian slime (Green, Yellow, Black, Purple, Blue, Red)
@export var slime_color: SlimeColor = SlimeColor.GREEN:
	set(value):
		slime_color = value
		_build_sprite_frames()

@export_group("Stats")
## HP maksimum Slime Enemy
@export var max_health: int = 45
var current_health: int = 45
var is_dead: bool = false
## ID unik opsional dalam satu map; jika kosong otomatis memakai path relatif terhadap root map
@export var entity_id: String = ""
## Poin skor yang diberikan ke player saat slime ini dikalahkan
@export var score_value: int = 15
var _score_awarded: bool = false

@export_group("Movement")
## Kecepatan jalan saat wander (idle movement)
@export var walk_speed: float = 40.0
## Kecepatan saat mengejar player (chase)
@export var chase_speed: float = 85.0
## Durasi fase diam (Idle) dalam detik
@export var idle_duration: float = 2.0
## Durasi fase bergerak random (Wander) dalam detik
@export var wander_duration: float = 2.0
## Jarak minimal antar-enemy saat mengejar player (pixel)
@export var separation_radius: float = 26.0
## Kekuatan dorongan pemisah antar-enemy saat mengejar
@export var separation_strength: float = 0.85

@export_group("Combat Ranges")
## Radius deteksi player (pixel): Slime mulai mengejar saat player berada di jarak ini
@export var detection_radius: float = 140.0:
	set(value):
		detection_radius = value
		_update_radius_shapes()
## Jangkauan serang (pixel): Slime memunculkan duri saat player berada di jarak ini
@export var attack_range: float = 30.0:
	set(value):
		attack_range = value
		_update_radius_shapes()
## Jarak berhenti (pixel): Slime berhenti mendekat agar tidak menempel / mendorong tubuh player
@export var stopping_distance: float = 22.0:
	set(value):
		stopping_distance = value
		queue_redraw()

@export_group("Combat Stats")
## Jumlah damage per serangan duri
@export var attack_damage: int = 12
## Waktu cooldown antar serangan dalam detik
@export var attack_cooldown: float = 0.7
## Frame animasi attack saat duri mengenai player (frame 0-6, puncak duri di frame 3)
@export var attack_hit_frame: int = 3

@export_group("Visuals & Debug")
## Aktifkan log debugging transisi state di Output console
@export var debug_state_logs: bool = false
## Tampilkan lingkaran radius deteksi, serangan, dan stopping distance untuk testing
@export var show_debug_radius: bool = false:
	set(value):
		show_debug_radius = value
		queue_redraw()
@export var debug_detection_color: Color = Color(0.2, 0.6, 1.0, 0.15)
@export var debug_attack_color: Color = Color(1.0, 0.2, 0.2, 0.25)
@export var debug_stopping_color: Color = Color(1.0, 0.8, 0.2, 0.6)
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
var attack_cooldown_left: float = 0.0
var damage_applied_this_attack: bool = false

var wander_direction: Vector2 = Vector2.DOWN
var state_timer: float = 0.0
var attack_anim_duration: float = 0.39
var hurt_anim_duration: float = 0.35

func _ready() -> void:
	_build_sprite_frames()
	_update_radius_shapes()

	if Engine.is_editor_hint():
		if animated_sprite and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("idle_down"):
			animated_sprite.play("idle_down")
		return

	current_health = max_health
	add_to_group("enemy")
	y_sort_enabled = true
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING

	_setup_timers()
	_setup_signals()

	_update_state(State.IDLE, "Initial ready state", true)

# ==============================================================================
# SPRITE FRAMES BUILDER (Hanya memakai frame yang dibutuhkan, tanpa tembak/heart/split)
# ==============================================================================

func _build_sprite_frames() -> void:
	if not is_inside_tree():
		return
	if not animated_sprite:
		animated_sprite = get_node_or_null("AnimatedSprite2D")
	if not animated_sprite:
		return

	var tex_path: String = SLIME_TEXTURES.get(slime_color, SLIME_TEXTURES[SlimeColor.GREEN])
	var atlas: Texture2D = load(tex_path)
	if not atlas:
		push_warning("[SlimeEnemy] Gagal memuat tekstur slime: %s" % tex_path)
		return

	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")

	# Idle / Walk / Chase (Row 0 = down, Row 1 = right/left(flip_h), Row 2 = up)
	# Kolom 6..9 (animasi mau tembak) sengaja tidak dipakai.
	var dir_rows := {
		"down": 0,
		"right": 1,
		"left": 1,
		"up": 2
	}
	var hurt_rows := {
		"down": 3,
		"right": 4,
		"left": 4,
		"up": 5
	}

	for dir_name in dir_rows.keys():
		var row: int = dir_rows[dir_name]
		_add_grid_animation(sf, "idle_" + dir_name, atlas, [
			Vector2i(0, row), Vector2i(1, row), Vector2i(2, row), Vector2i(1, row)
		], 5.0, true)

		_add_grid_animation(sf, "walk_" + dir_name, atlas, [
			Vector2i(0, row), Vector2i(1, row), Vector2i(2, row),
			Vector2i(3, row), Vector2i(4, row), Vector2i(5, row)
		], 7.0, true)

		_add_grid_animation(sf, "run_" + dir_name, atlas, [
			Vector2i(0, row), Vector2i(1, row), Vector2i(2, row),
			Vector2i(3, row), Vector2i(4, row), Vector2i(5, row)
		], 10.0, true)

		# Attack: hanya bagian memunculkan duri (Row 4 col 0..2 + Row 5 col 0, lalu tarik kembali)
		_add_grid_animation(sf, "attack_" + dir_name, atlas, [
			Vector2i(0, 4), Vector2i(1, 4), Vector2i(2, 4),
			Vector2i(0, 5),
			Vector2i(2, 4), Vector2i(1, 4), Vector2i(0, 4)
		], 18.0, false)

		# Hurt: Row 3/4/5 kolom 3..4
		var h_row: int = hurt_rows[dir_name]
		_add_grid_animation(sf, "hurt_" + dir_name, atlas, [
			Vector2i(3, h_row), Vector2i(4, h_row)
		], 6.0, false)

		# Death: Row 3/4/5 kolom 3..9
		_add_grid_animation(sf, "death_" + dir_name, atlas, [
			Vector2i(3, h_row), Vector2i(4, h_row), Vector2i(5, h_row),
			Vector2i(6, h_row), Vector2i(7, h_row), Vector2i(8, h_row), Vector2i(9, h_row)
		], 10.0, false)

	animated_sprite.sprite_frames = sf
	animated_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if Engine.is_editor_hint():
		animated_sprite.play("idle_down")

func _add_grid_animation(sf: SpriteFrames, anim_name: String, atlas: Texture2D, cells: Array, fps: float, loop: bool) -> void:
	sf.add_animation(anim_name)
	sf.set_animation_speed(anim_name, fps)
	sf.set_animation_loop(anim_name, loop)
	for cell in cells:
		var c: Vector2i = cell
		var frame_tex := AtlasTexture.new()
		frame_tex.atlas = atlas
		frame_tex.region = Rect2(c.x * FRAME_SIZE.x, c.y * FRAME_SIZE.y, FRAME_SIZE.x, FRAME_SIZE.y)
		sf.add_frame(anim_name, frame_tex)

func _get_effective_attack_range() -> float:
	return maxf(attack_range, stopping_distance + 2.0)

func _update_radius_shapes() -> void:
	if not is_inside_tree():
		return

	if not attack_collision:
		attack_collision = get_node_or_null("AttackArea/CollisionShape2D")
	if attack_collision and attack_collision.shape is CircleShape2D:
		attack_collision.shape = attack_collision.shape.duplicate()
		(attack_collision.shape as CircleShape2D).radius = _get_effective_attack_range()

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

	if animated_sprite:
		if not animated_sprite.frame_changed.is_connected(_on_sprite_frame_changed):
			animated_sprite.frame_changed.connect(_on_sprite_frame_changed)
		if not animated_sprite.animation_finished.is_connected(_on_sprite_animation_finished):
			animated_sprite.animation_finished.connect(_on_sprite_animation_finished)

# ==============================================================================
# STATE MACHINE & PHYSICS
# ==============================================================================

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	if is_dead or current_state == State.DEATH:
		velocity = Vector2.ZERO
		return

	if not can_attack and current_state != State.ATTACK:
		if attack_cooldown_left > 0.0:
			attack_cooldown_left = maxf(0.0, attack_cooldown_left - delta)
			if attack_cooldown_left <= 0.0:
				_on_cooldown_ready()
		else:
			_on_cooldown_ready()

	if not _is_target_valid(target_player):
		target_player = _find_player()

	_physics_process_state(delta)
	move_and_slide()

func _physics_process_state(delta: float) -> void:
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
		State.DEATH:
			velocity = Vector2.ZERO

func _update_state(new_state: State, reason: String = "", force: bool = false) -> void:
	if current_state == State.DEATH:
		return

	if current_state == new_state and not force:
		return

	var old_state = current_state
	_exit_state(old_state)

	current_state = new_state
	state_timer = 0.0
	_enter_state(new_state)

	_log_state_debug(old_state, new_state, reason)
	state_changed.emit(old_state, new_state)

func _exit_state(old_state: State) -> void:
	match old_state:
		State.ATTACK:
			_start_attack_cooldown()

func _enter_state(new_state: State) -> void:
	match new_state:
		State.IDLE:
			velocity = Vector2.ZERO
			play_animation("idle")
		State.WANDER:
			_start_wander()
		State.CHASE:
			if _is_target_valid(target_player):
				var to_p = target_player.global_position - global_position
				var dist = to_p.length()
				if dist > 0.001:
					_update_direction(to_p.normalized())
				if dist <= stopping_distance:
					velocity = Vector2.ZERO
					play_animation("idle")
				else:
					velocity = to_p.normalized() * chase_speed
					play_animation("run")
			else:
				velocity = Vector2.ZERO
				play_animation("idle")
		State.ATTACK:
			velocity = Vector2.ZERO
			can_attack = false
			damage_applied_this_attack = false
			attack_anim_duration = _get_animation_duration("attack", 0.39)
			if _is_target_valid(target_player):
				var dir = (target_player.global_position - global_position).normalized()
				_update_direction(dir, true)
			_play_action_animation("attack")
		State.HURT:
			velocity = Vector2.ZERO
			hurt_anim_duration = _get_animation_duration("hurt", 0.35)
			_play_action_animation("hurt")
		State.DEATH:
			velocity = Vector2.ZERO
			can_attack = false
			_play_action_animation("death")

func _process_idle_state(delta: float) -> void:
	velocity = Vector2.ZERO

	if _is_target_valid(target_player) and _is_in_detection_range(target_player):
		_update_state(State.CHASE, "Player detected during IDLE")
		return

	play_animation("idle")
	state_timer += delta
	if state_timer >= idle_duration:
		_update_state(State.WANDER, "IDLE timer completed")

func _process_wander_state(delta: float) -> void:
	if _is_target_valid(target_player) and _is_in_detection_range(target_player):
		_update_state(State.CHASE, "Player detected during WANDER")
		return

	if get_slide_collision_count() > 0:
		for i in range(get_slide_collision_count()):
			var col = get_slide_collision(i)
			if col and wander_direction.dot(col.get_normal()) < -0.5:
				_pick_new_wander_direction(col.get_normal())
				break

	velocity = wander_direction * walk_speed
	_update_direction(wander_direction, true)
	play_animation("walk")

	state_timer += delta
	if state_timer >= wander_duration:
		_update_state(State.IDLE, "WANDER timer completed")

func _start_wander() -> void:
	wander_direction = DIRECTIONS[randi() % DIRECTIONS.size()]
	_update_direction(wander_direction, true)
	velocity = wander_direction * walk_speed
	play_animation("walk")

func _pick_new_wander_direction(hit_normal: Vector2) -> void:
	var candidates: Array[Vector2] = []
	for d in DIRECTIONS:
		if d.dot(hit_normal) >= 0.0 and d != wander_direction:
			candidates.append(d)
	if candidates.size() > 0:
		wander_direction = candidates[randi() % candidates.size()]
		_update_direction(wander_direction, true)

func _process_chase_state(_delta: float) -> void:
	if not _is_target_valid(target_player):
		target_player = _find_player()
		if not _is_target_valid(target_player):
			_update_state(State.IDLE, "Lost valid player during CHASE")
			return

	var to_player = target_player.global_position - global_position
	var dist = to_player.length()

	if dist > detection_radius * 1.1:
		target_player = null
		_update_state(State.IDLE, "Player left detection radius")
		return

	var eff_attack_range = _get_effective_attack_range()

	if dist <= eff_attack_range and can_attack:
		_update_state(State.ATTACK, "Player within attack range")
		return

	if dist <= stopping_distance:
		velocity = Vector2.ZERO
		if dist > 0.001:
			_update_direction(to_player.normalized())
		play_animation("idle")
		return

	var chase_dir = to_player.normalized()
	chase_dir = _apply_enemy_separation(chase_dir)
	chase_dir = _apply_obstacle_avoidance(chase_dir)
	_update_direction(chase_dir)
	velocity = chase_dir * chase_speed
	play_animation("run")

func _apply_enemy_separation(desired_dir: Vector2) -> Vector2:
	if separation_radius <= 0.0 or not is_inside_tree():
		return desired_dir
	var push := Vector2.ZERO
	for other in get_tree().get_nodes_in_group("enemy"):
		if other == self or not is_instance_valid(other) or not (other is Node2D):
			continue
		if "is_dead" in other and bool(other.is_dead):
			continue
		var diff: Vector2 = global_position - (other as Node2D).global_position
		var dist := diff.length()
		if dist > 0.001 and dist < separation_radius:
			var weight := (separation_radius - dist) / separation_radius
			push += diff.normalized() * weight
	if push.length_squared() <= 0.0001:
		return desired_dir
	var blended := (desired_dir + push * separation_strength).normalized()
	return blended if blended.length_squared() > 0.001 else desired_dir

func _apply_obstacle_avoidance(desired_dir: Vector2) -> Vector2:
	if get_slide_collision_count() == 0:
		return desired_dir

	for i in range(get_slide_collision_count()):
		var col = get_slide_collision(i)
		if not col:
			continue
		var collider = col.get_collider()
		if collider is Node2D and _is_player(collider):
			continue

		var normal = col.get_normal()
		var dot = desired_dir.dot(normal)
		if dot < -0.25:
			var tangent1 = Vector2(-normal.y, normal.x)
			var tangent2 = Vector2(normal.y, -normal.x)
			var chosen_tangent = tangent1 if tangent1.dot(desired_dir) >= tangent2.dot(desired_dir) else tangent2
			var slide_dir = (desired_dir.slide(normal) + chosen_tangent * 0.75).normalized()
			if slide_dir.length_squared() > 0.001:
				return slide_dir

	return desired_dir

func _process_attack_state(delta: float) -> void:
	velocity = Vector2.ZERO
	state_timer += delta

	if not damage_applied_this_attack:
		var hit_time = attack_anim_duration * (float(attack_hit_frame) / 7.0)
		if (animated_sprite and animated_sprite.frame >= attack_hit_frame) or state_timer >= hit_time:
			_check_and_apply_attack_damage()

	var anim_done := false
	if not animated_sprite or not animated_sprite.is_playing():
		if state_timer >= 0.1:
			anim_done = true
	if state_timer >= attack_anim_duration + 0.05:
		anim_done = true

	if anim_done:
		_finish_attack_state("Attack duration completed")

func _process_hurt_state(delta: float) -> void:
	velocity = Vector2.ZERO
	state_timer += delta

	var anim_done := false
	if not animated_sprite or not animated_sprite.is_playing():
		if state_timer >= 0.1:
			anim_done = true
	if state_timer >= hurt_anim_duration + 0.05:
		anim_done = true

	if anim_done:
		_finish_hurt_state("Hurt duration completed")

# ==============================================================================
# ANIMATION & DIRECTION SYSTEM
# ==============================================================================

func _update_direction(dir: Vector2, force: bool = false) -> void:
	if dir.length_squared() < 0.001:
		return
	var threshold: float = 0.0 if force else 0.12
	var new_dir: String = current_direction
	if abs(dir.x) >= abs(dir.y) + threshold:
		new_dir = "left" if dir.x < 0.0 else "right"
	elif abs(dir.y) > abs(dir.x) + threshold:
		new_dir = "up" if dir.y < 0.0 else "down"
	current_direction = new_dir
	if animated_sprite:
		animated_sprite.flip_h = (current_direction == "left")

func _get_animation_duration(anim_prefix: String, default_duration: float) -> float:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return default_duration
	var full_name = anim_prefix + "_" + current_direction
	var sf = animated_sprite.sprite_frames
	if not sf.has_animation(full_name):
		return default_duration
	var fps = sf.get_animation_speed(full_name)
	var frame_count = sf.get_frame_count(full_name)
	if fps <= 0.0 or frame_count <= 0:
		return default_duration
	return float(frame_count) / fps

func play_animation(anim_prefix: String) -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	animated_sprite.flip_h = (current_direction == "left")
	var full_anim_name = anim_prefix + "_" + current_direction
	if animated_sprite.sprite_frames.has_animation(full_anim_name):
		if animated_sprite.animation != full_anim_name or not animated_sprite.is_playing():
			animated_sprite.play(full_anim_name)

func _play_action_animation(anim_prefix: String) -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	animated_sprite.flip_h = (current_direction == "left")
	var full_anim_name = anim_prefix + "_" + current_direction
	if animated_sprite.sprite_frames.has_animation(full_anim_name):
		animated_sprite.stop()
		animated_sprite.play(full_anim_name)
		animated_sprite.frame = 0

func _on_sprite_frame_changed() -> void:
	if is_dead:
		return

	if current_state == State.ATTACK and not damage_applied_this_attack:
		if animated_sprite and animated_sprite.frame >= attack_hit_frame:
			_check_and_apply_attack_damage()

func _check_and_apply_attack_damage() -> void:
	if damage_applied_this_attack:
		return
	damage_applied_this_attack = true

	if not _is_target_valid(target_player):
		target_player = _find_player()

	if _is_target_valid(target_player):
		var dist = global_position.distance_to(target_player.global_position)
		var is_overlapping = false
		if attack_area:
			is_overlapping = attack_area.overlaps_body(target_player)

		var hit_reach = _get_effective_attack_range() + 12.0
		if is_overlapping or dist <= hit_reach:
			if target_player.has_method("take_damage"):
				target_player.take_damage(attack_damage)
			attacked.emit(target_player, attack_damage)

func _on_sprite_animation_finished() -> void:
	if is_dead or current_state == State.DEATH:
		if animated_sprite and animated_sprite.sprite_frames:
			animated_sprite.stop()
			var last_idx := animated_sprite.sprite_frames.get_frame_count(animated_sprite.animation) - 1
			if last_idx >= 0:
				animated_sprite.frame = last_idx
		_schedule_cleanup()
		return

	match current_state:
		State.ATTACK:
			_finish_attack_state("Attack animation_finished")
		State.HURT:
			_finish_hurt_state("Hurt animation_finished")

func _finish_attack_state(reason: String = "Attack finished") -> void:
	if current_state != State.ATTACK or is_dead:
		return

	if not damage_applied_this_attack:
		_check_and_apply_attack_damage()

	if not _is_target_valid(target_player):
		target_player = _find_player()

	if _is_target_valid(target_player):
		var dist = global_position.distance_to(target_player.global_position)
		if dist <= detection_radius:
			_update_state(State.CHASE, reason + " -> chase")
		else:
			target_player = null
			_update_state(State.IDLE, reason + " -> idle")
	else:
		_update_state(State.IDLE, reason + " -> no valid player")

func _finish_hurt_state(reason: String = "Hurt finished") -> void:
	if current_state != State.HURT or is_dead:
		return

	if not _is_target_valid(target_player):
		target_player = _find_player()

	if _is_target_valid(target_player):
		var dist = global_position.distance_to(target_player.global_position)
		var eff_range = _get_effective_attack_range()
		if dist <= eff_range and can_attack:
			_update_state(State.ATTACK, reason + " -> attack")
		elif dist <= detection_radius:
			_update_state(State.CHASE, reason + " -> chase")
		else:
			target_player = null
			_update_state(State.IDLE, reason + " -> idle")
	else:
		_update_state(State.IDLE, reason + " -> no valid player")

func _start_attack_cooldown() -> void:
	can_attack = false
	attack_cooldown_left = attack_cooldown
	if cooldown_timer and cooldown_timer.is_inside_tree():
		cooldown_timer.start(attack_cooldown)

func _on_cooldown_timeout() -> void:
	if is_dead:
		return
	_on_cooldown_ready()

func _on_cooldown_ready() -> void:
	if is_dead or can_attack:
		return
	can_attack = true
	attack_cooldown_left = 0.0
	if cooldown_timer and not cooldown_timer.is_stopped():
		cooldown_timer.stop()

# ==============================================================================
# COMBAT, DAMAGE & DEATH
# ==============================================================================

func take_damage(amount: int) -> void:
	if is_dead or current_state == State.DEATH:
		return

	current_health = max(0, current_health - amount)
	health_changed.emit(current_health, max_health)
	queue_redraw()

	_play_hurt_flash()

	if current_health <= 0:
		die()
	else:
		if not _is_target_valid(target_player):
			target_player = _find_player()
		if _is_target_valid(target_player):
			var dir = (target_player.global_position - global_position).normalized()
			_update_direction(dir, true)
		_update_state(State.HURT, "Took %d damage" % amount, true)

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
	attack_cooldown_left = 0.0
	if cooldown_timer and not cooldown_timer.is_stopped():
		cooldown_timer.stop()
	_update_state(State.DEATH, "HP reached 0", true)
	died.emit()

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
	var tween = create_tween()
	tween.tween_interval(2.0)
	tween.tween_property(self, "modulate:a", 0.0, 0.8)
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
			_update_state(State.CHASE, "Player entered DetectionArea")

func _on_detection_area_body_exited(body: Node2D) -> void:
	if body == target_player and not is_dead:
		var dist = global_position.distance_to(body.global_position)
		if current_state == State.CHASE and dist > detection_radius:
			target_player = null
			_update_state(State.IDLE, "Player exited DetectionArea")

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
# DEBUGGING & OVERHEAD UI
# ==============================================================================

func _state_to_string(s: State) -> String:
	match s:
		State.IDLE: return "IDLE"
		State.WANDER: return "WANDER"
		State.CHASE: return "CHASE"
		State.ATTACK: return "ATTACK"
		State.HURT: return "HURT"
		State.DEATH: return "DEATH"
	return "UNKNOWN"

func _log_state_debug(old_state: State, new_state: State, reason: String) -> void:
	if not debug_state_logs:
		return
	var dist_str := "N/A"
	if _is_target_valid(target_player):
		dist_str = "%.1f px" % global_position.distance_to(target_player.global_position)
	print("[SlimeEnemy][STATE] %s -> %s | Dist: %s | Reason: %s" % [
		_state_to_string(old_state),
		_state_to_string(new_state),
		dist_str,
		reason
	])

func _draw() -> void:
	if show_debug_radius and not is_dead:
		draw_circle(Vector2.ZERO, detection_radius, debug_detection_color)
		draw_arc(Vector2.ZERO, detection_radius, 0, TAU, 48, Color(0.2, 0.6, 1.0, 0.6), 1.0)
		draw_circle(Vector2.ZERO, attack_range, debug_attack_color)
		draw_arc(Vector2.ZERO, attack_range, 0, TAU, 32, Color(1.0, 0.2, 0.2, 0.8), 1.0)
		draw_arc(Vector2.ZERO, stopping_distance, 0, TAU, 32, debug_stopping_color, 1.2)

	if not Engine.is_editor_hint() and show_health_bar and current_health < max_health and current_health > 0 and not is_dead:
		var bar_width = 24.0
		var bar_height = 4.0
		var bar_pos = Vector2(-bar_width / 2.0, -18.0)
		var fill_width = bar_width * (float(current_health) / float(max_health))
		draw_rect(Rect2(bar_pos, Vector2(bar_width, bar_height)), Color(0.6, 0.1, 0.1, 0.85))
		draw_rect(Rect2(bar_pos, Vector2(fill_width, bar_height)), Color(0.2, 0.9, 0.2, 0.95))
		draw_rect(Rect2(bar_pos, Vector2(bar_width, bar_height)), Color(0, 0, 0, 0.9), false, 1.0)

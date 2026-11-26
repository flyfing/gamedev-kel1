class_name OrcBoss
extends CharacterBody2D

signal attacked(target: Node2D, damage: int)
signal health_changed(current_hp: int, max_hp: int)
signal died
signal state_changed(old_state: State, new_state: State)
signal summoned_enemies(enemies: Array[Node2D])
signal immune_hit_blocked
signal phase_2_started

enum State {
	IDLE,
	WALK,
	RUN,
	ATTACK,
	SUMMON,
	HURT,
	DEATH
}

const ORC_ENEMY_SCENE := preload("res://scenes/orc_enemy.tscn")
const GUARDIAN_ENEMY_SCENE := preload("res://scenes/guardian_enemy.tscn")
const DIRECTIONS: Array[Vector2] = [
	Vector2.DOWN,
	Vector2.UP,
	Vector2.LEFT,
	Vector2.RIGHT
]

@export_group("Stats")
@export var max_health: int = 150
var current_health: int = 150
var is_dead: bool = false
@export var score_value: int = 200

@export_group("Movement & Arena")
@export var walk_speed: float = 55.0
@export var run_speed: float = 105.0
@export var idle_duration: float = 1.2
@export var walk_duration: float = 2.5
@export var arena_bounds: Rect2 = Rect2(64.0, 64.0, 640.0, 448.0)

@export_group("Combat")
@export var detection_radius: float = 600.0
@export var attack_range: float = 48.0
@export var stopping_distance: float = 36.0
@export var attack_damage: int = 25
@export var attack_cooldown: float = 1.4
@export var attack_hit_frame: int = 3

@export_group("Summon")
@export var summon_interval: float = 10.0
@export var summon_count: int = 3
@export var max_active_minions_to_summon: int = 6
@export var summon_telegraph_duration: float = 0.85
@export var summon_radius: float = 72.0

@export_group("Phase 2")
@export var phase_2_max_health: int = 1000
@export var phase_2_summon_interval: float = 15.0
@export var phase_2_summon_count: int = 2

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var attack_area: Area2D = $AttackArea
@onready var attack_collision: CollisionShape2D = $AttackArea/CollisionShape2D
@onready var detection_area: Area2D = $DetectionArea
@onready var detection_collision: CollisionShape2D = $DetectionArea/CollisionShape2D
@onready var cooldown_timer: Timer = $AttackCooldownTimer
@onready var summon_timer: Timer = $SummonTimer

var current_state: State = State.IDLE
var current_direction: String = "down"
var target_player: Node2D = null

var is_fight_active: bool = false
var is_cutscene_locked: bool = true
var current_phase: int = 1

var can_attack: bool = true
var attack_cooldown_left: float = 0.0
var damage_applied_this_attack: bool = false

var pending_summon: bool = false
var _summon_executed_in_state: bool = false
var _enemy_spawn_points: Array[Vector2] = []
var _summon_container: Node = null

var walk_target: Vector2 = Vector2.ZERO
var walk_direction: Vector2 = Vector2.DOWN
var state_timer: float = 0.0
var attack_anim_duration: float = 0.8
var hurt_anim_duration: float = 0.6

func _ready() -> void:
	current_health = max_health
	add_to_group("enemy")
	add_to_group("orc_boss")
	y_sort_enabled = true
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING

	_configure_animations()
	_update_radius_shapes()
	_setup_timers()
	_setup_signals()

	_update_state(State.IDLE, "Initial ready state", true)

func _exit_tree() -> void:
	_stop_all_timers()

func _configure_animations() -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	var sf := animated_sprite.sprite_frames
	for dir_name in ["down", "up", "left", "right"]:
		if sf.has_animation("idle_" + dir_name):
			sf.set_animation_loop("idle_" + dir_name, true)
		if sf.has_animation("walk_" + dir_name):
			sf.set_animation_loop("walk_" + dir_name, true)
		if sf.has_animation("run_" + dir_name):
			sf.set_animation_loop("run_" + dir_name, true)
		if sf.has_animation("attack_" + dir_name):
			sf.set_animation_loop("attack_" + dir_name, false)
		if sf.has_animation("hurt_" + dir_name):
			sf.set_animation_loop("hurt_" + dir_name, false)
		if sf.has_animation("death_" + dir_name):
			sf.set_animation_loop("death_" + dir_name, false)

func _get_effective_attack_range() -> float:
	return maxf(attack_range, stopping_distance + 4.0)

func _update_radius_shapes() -> void:
	if not is_inside_tree():
		return
	if attack_collision and attack_collision.shape is CircleShape2D:
		attack_collision.shape = attack_collision.shape.duplicate()
		(attack_collision.shape as CircleShape2D).radius = _get_effective_attack_range()
	if detection_collision and detection_collision.shape is CircleShape2D:
		detection_collision.shape = detection_collision.shape.duplicate()
		(detection_collision.shape as CircleShape2D).radius = detection_radius

func _setup_timers() -> void:
	if not cooldown_timer:
		cooldown_timer = get_node_or_null("AttackCooldownTimer") as Timer
	if cooldown_timer:
		cooldown_timer.wait_time = attack_cooldown
		cooldown_timer.one_shot = true
		if not cooldown_timer.timeout.is_connected(_on_cooldown_timeout):
			cooldown_timer.timeout.connect(_on_cooldown_timeout)

	if not summon_timer:
		summon_timer = get_node_or_null("SummonTimer") as Timer
	if not summon_timer:
		summon_timer = Timer.new()
		summon_timer.name = "SummonTimer"
		add_child(summon_timer)
	summon_timer.wait_time = summon_interval
	summon_timer.one_shot = true
	summon_timer.stop()
	if not summon_timer.timeout.is_connected(_on_summon_timer_timeout):
		summon_timer.timeout.connect(_on_summon_timer_timeout)

func _stop_all_timers() -> void:
	if cooldown_timer and is_instance_valid(cooldown_timer) and not cooldown_timer.is_stopped():
		cooldown_timer.stop()
	if summon_timer and is_instance_valid(summon_timer) and not summon_timer.is_stopped():
		summon_timer.stop()

func _setup_signals() -> void:
	if detection_area:
		if not detection_area.body_entered.is_connected(_on_detection_area_body_entered):
			detection_area.body_entered.connect(_on_detection_area_body_entered)
	if animated_sprite:
		if not animated_sprite.frame_changed.is_connected(_on_sprite_frame_changed):
			animated_sprite.frame_changed.connect(_on_sprite_frame_changed)
		if not animated_sprite.animation_finished.is_connected(_on_sprite_animation_finished):
			animated_sprite.animation_finished.connect(_on_sprite_animation_finished)

# ==============================================================================
# CUTSCENE & FIGHT LIFECYCLE
# ==============================================================================

func configure_arena(bounds: Rect2, spawn_points: Array[Vector2], summon_parent: Node) -> void:
	arena_bounds = bounds
	_enemy_spawn_points = spawn_points
	_summon_container = summon_parent

func prepare_for_intro() -> void:
	is_fight_active = false
	is_cutscene_locked = true
	pending_summon = false
	_stop_all_timers()
	velocity = Vector2.ZERO
	current_direction = "down"
	modulate.a = 0.0
	_update_state(State.IDLE, "Prepared for intro cutscene", true)

func play_intro_emote() -> void:
	if is_dead or not animated_sprite:
		return
	current_direction = "down"
	_play_action_animation("attack")

func start_boss_fight() -> void:
	if is_dead:
		return
	modulate.a = 1.0
	is_cutscene_locked = false
	is_fight_active = true
	can_attack = true
	pending_summon = false
	target_player = _find_player()

	if summon_timer and summon_timer.is_inside_tree():
		summon_timer.stop()
		summon_timer.wait_time = summon_interval
		summon_timer.start(summon_interval)

	_update_state(State.WALK, "Boss fight started", true)
	print("[OrcBoss] Boss fight dimulai! HP: %d/%d | Summon setiap %.1fs" % [current_health, max_health, summon_interval])

# ==============================================================================
# STATE MACHINE & PHYSICS
# ==============================================================================

func _physics_process(delta: float) -> void:
	if is_dead or current_state == State.DEATH:
		velocity = Vector2.ZERO
		return

	if not is_fight_active or is_cutscene_locked:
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
	_clamp_to_arena()

func _clamp_to_arena() -> void:
	if arena_bounds.size.x <= 0.0 or arena_bounds.size.y <= 0.0:
		return
	global_position.x = clampf(global_position.x, arena_bounds.position.x, arena_bounds.end.x)
	global_position.y = clampf(global_position.y, arena_bounds.position.y, arena_bounds.end.y)

func _physics_process_state(delta: float) -> void:
	match current_state:
		State.IDLE:
			_process_idle_state(delta)
		State.WALK:
			_process_walk_state(delta)
		State.RUN:
			_process_run_state(delta)
		State.ATTACK:
			_process_attack_state(delta)
		State.SUMMON:
			_process_summon_state(delta)
		State.HURT:
			_process_hurt_state(delta)
		State.DEATH:
			velocity = Vector2.ZERO

func _update_state(new_state: State, reason: String = "", force: bool = false) -> void:
	if current_state == State.DEATH and not force:
		return
	if current_state == new_state and not force:
		return

	var old_state := current_state
	_exit_state(old_state)
	current_state = new_state
	state_timer = 0.0
	_enter_state(new_state)
	state_changed.emit(old_state, new_state)

func _exit_state(old_state: State) -> void:
	match old_state:
		State.ATTACK:
			_start_attack_cooldown()
		State.SUMMON:
			if animated_sprite:
				animated_sprite.modulate = Color(1, 1, 1, 1)
			if not is_dead and is_fight_active and summon_timer and summon_timer.is_inside_tree():
				summon_timer.wait_time = summon_interval
				summon_timer.start(summon_interval)

func _enter_state(new_state: State) -> void:
	match new_state:
		State.IDLE:
			velocity = Vector2.ZERO
			play_animation("idle")
		State.WALK:
			_pick_new_walk_target()
			play_animation("walk")
		State.RUN:
			play_animation("walk" if _get_alive_minion_count() > 0 else "run")
		State.ATTACK:
			velocity = Vector2.ZERO
			can_attack = false
			damage_applied_this_attack = false
			attack_anim_duration = _get_animation_duration("attack", 0.8)
			if _is_target_valid(target_player):
				var dir := (target_player.global_position - global_position).normalized()
				_update_direction(dir, true)
			_play_action_animation("attack")
		State.SUMMON:
			velocity = Vector2.ZERO
			pending_summon = false
			_summon_executed_in_state = false
			current_direction = "down"
			play_animation("idle")
			if animated_sprite and is_inside_tree():
				var tw := create_tween()
				tw.tween_property(animated_sprite, "modulate", Color(1.6, 1.2, 0.4, 1.0), summon_telegraph_duration * 0.5)
				tw.tween_property(animated_sprite, "modulate", Color(1.0, 1.0, 1.0, 1.0), summon_telegraph_duration * 0.5)
		State.HURT:
			velocity = Vector2.ZERO
			hurt_anim_duration = _get_animation_duration("hurt", 0.6)
			_play_action_animation("hurt")
		State.DEATH:
			velocity = Vector2.ZERO
			can_attack = false
			_stop_all_timers()
			_play_action_animation("death")

func _process_idle_state(delta: float) -> void:
	velocity = Vector2.ZERO

	if pending_summon and _try_enter_pending_summon():
		return

	if _is_target_valid(target_player):
		var dist := global_position.distance_to(target_player.global_position)
		if dist <= _get_effective_attack_range() and can_attack:
			_update_state(State.ATTACK, "Player in attack range")
			return
		if dist <= detection_radius and dist > _get_effective_attack_range() + 18.0:
			_update_state(State.RUN, "Approaching player")
			return

	play_animation("idle")
	state_timer += delta
	if state_timer >= idle_duration:
		_update_state(State.WALK, "Idle finished -> walk around arena")

func _process_walk_state(delta: float) -> void:
	if pending_summon and _try_enter_pending_summon():
		return

	if _is_target_valid(target_player):
		var dist := global_position.distance_to(target_player.global_position)
		if dist <= _get_effective_attack_range() and can_attack:
			_update_state(State.ATTACK, "Player entered attack range during WALK")
			return
		if dist <= detection_radius and dist > _get_effective_attack_range() + 24.0:
			_update_state(State.RUN, "Player detected -> RUN")
			return

	if get_slide_collision_count() > 0:
		_pick_new_walk_target()

	var to_target := walk_target - global_position
	if to_target.length() <= 12.0:
		_update_state(State.IDLE, "Reached walk target")
		return

	var dir := to_target.normalized()
	_update_direction(dir)
	velocity = dir * walk_speed
	play_animation("walk")

	state_timer += delta
	if state_timer >= walk_duration:
		_update_state(State.IDLE, "Walk duration finished")

func _pick_new_walk_target() -> void:
	var min_x := arena_bounds.position.x + 24.0
	var max_x := arena_bounds.end.x - 24.0
	var min_y := arena_bounds.position.y + 24.0
	var max_y := arena_bounds.end.y - 24.0
	if max_x <= min_x:
		max_x = min_x + 1.0
	if max_y <= min_y:
		max_y = min_y + 1.0
	walk_target = Vector2(randf_range(min_x, max_x), randf_range(min_y, max_y))

func _process_run_state(_delta: float) -> void:
	if pending_summon and _try_enter_pending_summon():
		return

	if not _is_target_valid(target_player):
		_update_state(State.WALK, "No valid player -> walk")
		return

	var to_player := target_player.global_position - global_position
	var dist := to_player.length()
	var eff_range := _get_effective_attack_range()

	if dist <= eff_range and can_attack:
		_update_state(State.ATTACK, "Player in attack range")
		return

	if dist <= stopping_distance:
		velocity = Vector2.ZERO
		if dist > 0.001:
			_update_direction(to_player.normalized())
		play_animation("idle")
		return

	if dist > detection_radius * 1.1:
		_update_state(State.WALK, "Player outside detection radius")
		return

	var has_minions := _get_alive_minion_count() > 0
	var move_speed := walk_speed if has_minions else run_speed
	var move_anim := "walk" if has_minions else "run"

	var run_dir := _apply_obstacle_avoidance(to_player.normalized())
	_update_direction(run_dir)
	velocity = run_dir * move_speed
	play_animation(move_anim)

func _apply_obstacle_avoidance(desired_dir: Vector2) -> Vector2:
	if get_slide_collision_count() == 0:
		return desired_dir
	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		if not col:
			continue
		var collider := col.get_collider()
		if collider is Node2D and _is_player(collider):
			continue
		var normal := col.get_normal()
		if desired_dir.dot(normal) < -0.25:
			var t1 := Vector2(-normal.y, normal.x)
			var t2 := Vector2(normal.y, -normal.x)
			var chosen := t1 if t1.dot(desired_dir) >= t2.dot(desired_dir) else t2
			var slide_dir := (desired_dir.slide(normal) + chosen * 0.75).normalized()
			if slide_dir.length_squared() > 0.001:
				return slide_dir
	return desired_dir

func _process_attack_state(delta: float) -> void:
	velocity = Vector2.ZERO
	state_timer += delta

	if not damage_applied_this_attack:
		var hit_time := attack_anim_duration * (float(attack_hit_frame) / 8.0)
		if (animated_sprite and animated_sprite.frame >= attack_hit_frame) or state_timer >= hit_time:
			_check_and_apply_attack_damage()

	var anim_done := false
	if not animated_sprite or not animated_sprite.is_playing():
		if state_timer >= 0.1:
			anim_done = true
	if state_timer >= attack_anim_duration + 0.05:
		anim_done = true

	if anim_done:
		_finish_attack_state()

func _process_summon_state(delta: float) -> void:
	velocity = Vector2.ZERO
	state_timer += delta

	if not _summon_executed_in_state and state_timer >= summon_telegraph_duration * 0.6:
		_summon_executed_in_state = true
		_perform_summon()

	if state_timer >= summon_telegraph_duration:
		if _is_target_valid(target_player):
			var dist := global_position.distance_to(target_player.global_position)
			if dist <= _get_effective_attack_range() and can_attack:
				_update_state(State.ATTACK, "Summon done -> player in attack range")
			elif dist <= detection_radius:
				_update_state(State.RUN, "Summon done -> chase player")
			else:
				_update_state(State.WALK, "Summon done -> walk")
		else:
			_update_state(State.WALK, "Summon done -> walk")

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
		_finish_hurt_state()

# ==============================================================================
# SUMMON SYSTEM
# ==============================================================================

func _on_summon_timer_timeout() -> void:
	if is_dead or not is_fight_active or is_cutscene_locked:
		return
	if _get_alive_minion_count() > max_active_minions_to_summon:
		pending_summon = false
		if summon_timer and summon_timer.is_inside_tree():
			summon_timer.wait_time = summon_interval
			summon_timer.start(summon_interval)
		return
	if current_state == State.ATTACK or current_state == State.HURT or current_state == State.SUMMON:
		pending_summon = true
	else:
		_update_state(State.SUMMON, "SummonTimer triggered (10s)")

func _try_enter_pending_summon() -> bool:
	pending_summon = false
	if _get_alive_minion_count() > max_active_minions_to_summon:
		if not is_dead and is_fight_active and summon_timer and summon_timer.is_inside_tree():
			summon_timer.wait_time = summon_interval
			summon_timer.start(summon_interval)
		return false
	_update_state(State.SUMMON, "Pending summon triggered")
	return true

func _get_alive_minion_count() -> int:
	if not is_inside_tree():
		return 0
	var count := 0
	for node in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(node) or not node.is_inside_tree() or node.is_queued_for_deletion():
			continue
		if node == self or node.is_in_group("orc_boss"):
			continue
		if "is_dead" in node and bool(node.is_dead):
			continue
		count += 1
	return count

func _perform_summon() -> void:
	if is_dead or not is_inside_tree():
		return

	var parent_node: Node = _summon_container if is_instance_valid(_summon_container) else get_parent()
	if not parent_node:
		return

	var positions := _compute_summon_positions(summon_count)
	var spawned: Array[Node2D] = []
	var enemy_scene: PackedScene = GUARDIAN_ENEMY_SCENE if current_phase >= 2 else ORC_ENEMY_SCENE

	for i in range(summon_count):
		var enemy := enemy_scene.instantiate() as Node2D
		if not enemy:
			continue
		parent_node.add_child(enemy)
		enemy.global_position = positions[i]
		enemy.add_to_group("summoned_orc")
		if current_phase >= 2:
			enemy.add_to_group("guardian_enemy")
		if "detection_radius" in enemy:
			enemy.detection_radius = maxf(float(enemy.detection_radius), 450.0)
		spawned.append(enemy)

	print("[OrcBoss] Summoned %d %s!" % [spawned.size(), ("guardian_enemy" if current_phase >= 2 else "orc_enemy")])
	summoned_enemies.emit(spawned)

func _compute_summon_positions(count: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var candidate_pool: Array[Vector2] = []
	var margin := 36.0
	var min_x := arena_bounds.position.x + margin
	var max_x := arena_bounds.end.x - margin
	var min_y := arena_bounds.position.y + margin
	var max_y := arena_bounds.end.y - margin

	# Random positions spread across the entire arena so minions surround from multiple directions
	for i in range(count * 8):
		var pos := Vector2(randf_range(min_x, max_x), randf_range(min_y, max_y))
		candidate_pool.append(pos)

	# Include shuffled configured spawn points from arena as fallbacks
	var shuffled_spawns := _enemy_spawn_points.duplicate()
	shuffled_spawns.shuffle()
	for pt in shuffled_spawns:
		candidate_pool.append(pt)

	var space_state := get_world_2d().direct_space_state if get_world_2d() else null
	var player_pos := target_player.global_position if _is_target_valid(target_player) else Vector2.INF

	for pos in candidate_pool:
		if result.size() >= count:
			break
		if player_pos != Vector2.INF and pos.distance_to(player_pos) < 80.0:
			continue
		if _is_position_clear(pos, space_state) and not _is_too_close_to_list(pos, result, 80.0):
			result.append(pos)

	# Fallback if arena is crowded
	var fallback_idx := 0
	while result.size() < count:
		var fallback_pos: Vector2
		if shuffled_spawns.size() > 0:
			fallback_pos = shuffled_spawns[fallback_idx % shuffled_spawns.size()]
		else:
			fallback_pos = Vector2(randf_range(min_x, max_x), randf_range(min_y, max_y))
		result.append(fallback_pos)
		fallback_idx += 1

	return result

func _is_position_clear(pos: Vector2, space_state: PhysicsDirectSpaceState2D) -> bool:
	if not arena_bounds.grow(-16.0).has_point(pos):
		return false
	if not space_state:
		return true
	var query := PhysicsPointQueryParameters2D.new()
	query.position = pos
	query.collision_mask = 1
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var hits := space_state.intersect_point(query, 4)
	return hits.is_empty()

func _is_too_close_to_list(pos: Vector2, list: Array[Vector2], min_dist: float) -> bool:
	for existing in list:
		if pos.distance_to(existing) < min_dist:
			return true
	return false

# ==============================================================================
# ANIMATION & DIRECTION
# ==============================================================================

func _update_direction(dir: Vector2, force: bool = false) -> void:
	if dir.length_squared() < 0.001:
		return
	var threshold := 0.0 if force else 0.12
	var new_dir := current_direction
	if abs(dir.x) >= abs(dir.y) + threshold:
		new_dir = "left" if dir.x < 0.0 else "right"
	elif abs(dir.y) > abs(dir.x) + threshold:
		new_dir = "up" if dir.y < 0.0 else "down"
	current_direction = new_dir

func _get_animation_duration(anim_prefix: String, default_duration: float) -> float:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return default_duration
	var full_name := anim_prefix + "_" + current_direction
	var sf := animated_sprite.sprite_frames
	if not sf.has_animation(full_name):
		return default_duration
	var fps := sf.get_animation_speed(full_name)
	var frame_count := sf.get_frame_count(full_name)
	if fps <= 0.0 or frame_count <= 0:
		return default_duration
	return float(frame_count) / fps

func play_animation(anim_prefix: String) -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	var full_name := anim_prefix + "_" + current_direction
	if animated_sprite.sprite_frames.has_animation(full_name):
		if animated_sprite.animation != full_name or not animated_sprite.is_playing():
			animated_sprite.play(full_name)

func _play_action_animation(anim_prefix: String) -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	var full_name := anim_prefix + "_" + current_direction
	if animated_sprite.sprite_frames.has_animation(full_name):
		animated_sprite.stop()
		animated_sprite.play(full_name)
		animated_sprite.frame = 0

func _on_sprite_frame_changed() -> void:
	if is_dead or not is_fight_active or is_cutscene_locked:
		return
	if current_state == State.ATTACK and not damage_applied_this_attack:
		if animated_sprite and animated_sprite.frame >= attack_hit_frame:
			_check_and_apply_attack_damage()

func _check_and_apply_attack_damage() -> void:
	if damage_applied_this_attack or is_dead or not is_fight_active:
		return
	damage_applied_this_attack = true

	if not _is_target_valid(target_player):
		target_player = _find_player()
	if _is_target_valid(target_player):
		var dist := global_position.distance_to(target_player.global_position)
		var is_overlapping := attack_area != null and attack_area.overlaps_body(target_player)
		var hit_reach := _get_effective_attack_range() + 16.0
		if is_overlapping or dist <= hit_reach:
			if target_player.has_method("take_damage"):
				target_player.take_damage(attack_damage)
			attacked.emit(target_player, attack_damage)
			print("[OrcBoss] Tebasan pedang boss mengenai Player! Damage: %d" % attack_damage)

func _on_sprite_animation_finished() -> void:
	if is_dead or current_state == State.DEATH:
		if animated_sprite:
			animated_sprite.stop()
			var sf := animated_sprite.sprite_frames
			var anim_name := animated_sprite.animation
			if sf and sf.has_animation(anim_name):
				animated_sprite.frame = maxi(0, sf.get_frame_count(anim_name) - 1)
		return

	if not is_fight_active or is_cutscene_locked:
		return

	match current_state:
		State.ATTACK:
			_finish_attack_state()
		State.HURT:
			_finish_hurt_state()

func _finish_attack_state() -> void:
	if current_state != State.ATTACK or is_dead:
		return
	if not damage_applied_this_attack:
		_check_and_apply_attack_damage()
	if pending_summon and _try_enter_pending_summon():
		return
	if not _is_target_valid(target_player):
		target_player = _find_player()
	if _is_target_valid(target_player):
		var dist := global_position.distance_to(target_player.global_position)
		if dist <= detection_radius:
			_update_state(State.RUN, "Attack done -> evaluate player")
		else:
			_update_state(State.WALK, "Attack done -> walk")
	else:
		_update_state(State.WALK, "Attack done -> walk")

func _finish_hurt_state() -> void:
	if current_state != State.HURT or is_dead:
		return
	if pending_summon and _try_enter_pending_summon():
		return
	if _is_target_valid(target_player):
		var dist := global_position.distance_to(target_player.global_position)
		if dist <= _get_effective_attack_range() and can_attack:
			_update_state(State.ATTACK, "Hurt done -> counter-attack")
		elif dist <= detection_radius:
			_update_state(State.RUN, "Hurt done -> chase")
		else:
			_update_state(State.WALK, "Hurt done -> walk")
	else:
		_update_state(State.WALK, "Hurt done -> walk")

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
# COMBAT, WHITE LIGHT VULNERABILITY & DEATH
# ==============================================================================

func take_damage(amount: int) -> void:
	if is_dead or current_state == State.DEATH:
		return
	if not is_fight_active or is_cutscene_locked:
		return

	var player := _find_player()
	if current_phase == 1:
		var can_hurt_boss := player != null and ("has_white_light" in player) and bool(player.has_white_light)
		if not can_hurt_boss:
			print("[OrcBoss] Serangan diblokir! Boss kebal tanpa White Light Power.")
			_play_immune_flash()
			immune_hit_blocked.emit()
			return

		# Konsumsi tepat 1 pukulan White Light Power pada Fase 1
		if player.has_method("consume_white_light"):
			player.consume_white_light()

	current_health = max(0, current_health - amount)
	health_changed.emit(current_health, max_health)
	print("[OrcBoss] Terkena Hit (Phase %d)! Damage: %d | Sisa HP: %d/%d" % [current_phase, amount, current_health, max_health])

	_play_hurt_flash()

	if current_health <= 0:
		if current_phase == 1:
			_enter_phase_2()
		else:
			die()
	else:
		if _is_target_valid(player):
			var dir := (player.global_position - global_position).normalized()
			_update_direction(dir, true)
		_update_state(State.HURT, "Took %d damage (Phase %d)" % [amount, current_phase], true)

func _enter_phase_2() -> void:
	current_phase = 2
	is_cutscene_locked = true
	is_fight_active = false
	pending_summon = false
	_stop_all_timers()
	velocity = Vector2.ZERO

	summon_count = phase_2_summon_count
	summon_interval = phase_2_summon_interval

	max_health = phase_2_max_health
	current_health = max_health
	health_changed.emit(current_health, max_health)
	_update_state(State.IDLE, "Phase 2 transition started", true)
	print("[OrcBoss] Memasuki Phase 2! HP pulih %d/%d | Summon: %d Guardian tiap %.1fs" % [current_health, max_health, summon_count, summon_interval])
	phase_2_started.emit()

func resume_phase_2() -> void:
	if is_dead:
		return
	is_cutscene_locked = false
	is_fight_active = true
	can_attack = true
	pending_summon = false
	target_player = _find_player()

	if summon_timer and summon_timer.is_inside_tree():
		summon_timer.stop()
		summon_timer.wait_time = summon_interval
		summon_timer.start(summon_interval)

	_update_state(State.WALK, "Phase 2 fight resumed", true)

func die() -> void:
	if is_dead:
		return
	is_dead = true
	is_fight_active = false
	can_attack = false
	pending_summon = false
	_stop_all_timers()

	var score_mgr := get_node_or_null("/root/ScoreManager")
	if score_mgr and score_mgr.has_method("award_enemy_kill"):
		score_mgr.award_enemy_kill(self, score_value)

	_update_state(State.DEATH, "HP reached 0", true)
	print("[OrcBoss] Orc Boss telah dikalahkan!")
	died.emit()

	if collision_shape:
		collision_shape.set_deferred("disabled", true)
	if attack_area:
		attack_area.set_deferred("monitoring", false)
		attack_area.set_deferred("monitorable", false)
	if detection_area:
		detection_area.set_deferred("monitoring", false)
		detection_area.set_deferred("monitorable", false)

func _play_hurt_flash() -> void:
	if not animated_sprite or not is_inside_tree():
		return
	var tween := create_tween()
	tween.tween_property(animated_sprite, "modulate", Color(2.5, 2.5, 2.5, 1.0), 0.08)
	tween.tween_property(animated_sprite, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.12)

func _play_immune_flash() -> void:
	if not animated_sprite or not is_inside_tree():
		return
	var tween := create_tween()
	tween.tween_property(animated_sprite, "modulate", Color(0.6, 0.85, 1.5, 1.0), 0.08)
	tween.tween_property(animated_sprite, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.1)

# ==============================================================================
# HELPERS
# ==============================================================================

func _on_detection_area_body_entered(body: Node2D) -> void:
	if is_dead:
		return
	if _is_player(body):
		target_player = body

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
	var players := get_tree().get_nodes_in_group("player")
	for p in players:
		if _is_target_valid(p):
			return p
	return null

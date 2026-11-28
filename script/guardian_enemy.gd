class_name GuardianEnemy
extends OrcEnemy

## Guardian Enemy:
## - Menggunakan data & state machine OrcEnemy sebagai dasar
## - 2x lebih tebal dari Orc biasa (max_health = 120)
## - Kecepatan sama dengan Orc biasa (walk_speed = 45, chase_speed = 95, sprint_speed = 138)
## - Bisa berjalan & berlari sambil menyerang (walk_attack / run_attack)

const WALK_ATTACK_TEX: Texture2D = preload("res://assets/images/guardian/orc2_walk_attack_full.png")
const RUN_ATTACK_TEX: Texture2D = preload("res://assets/images/guardian/orc2_run_attack_full.png")

var _current_attack_anim_prefix: String = "attack"

func _init() -> void:
	max_health = 120
	walk_speed = 45.0
	chase_speed = 95.0
	sprint_speed = 138.0
	detection_radius = 200.0

func _ready() -> void:
	walk_speed = 45.0
	chase_speed = 95.0
	sprint_speed = 138.0
	detection_radius = 200.0
	super._ready()
	_register_moving_attack_animations()

func _register_moving_attack_animations() -> void:
	if not animated_sprite or not animated_sprite.sprite_frames:
		return
	var sf := animated_sprite.sprite_frames
	var dir_rows := {
		"down": 0,
		"up": 1,
		"left": 2,
		"right": 3
	}

	for dir_name in dir_rows.keys():
		var row: int = dir_rows[dir_name]
		_add_strip_animation(sf, "walk_attack_" + dir_name, WALK_ATTACK_TEX, row, 6, 8.0)
		_add_strip_animation(sf, "run_attack_" + dir_name, RUN_ATTACK_TEX, row, 8, 10.0)

func _add_strip_animation(sf: SpriteFrames, anim_name: String, atlas: Texture2D, row: int, frame_count: int, fps: float) -> void:
	if sf.has_animation(anim_name):
		sf.remove_animation(anim_name)
	sf.add_animation(anim_name)
	sf.set_animation_speed(anim_name, fps)
	sf.set_animation_loop(anim_name, false)
	for col in range(frame_count):
		var frame_tex := AtlasTexture.new()
		frame_tex.atlas = atlas
		frame_tex.region = Rect2(col * 64, row * 64, 64, 64)
		sf.add_frame(anim_name, frame_tex)

func _enter_state(new_state: State) -> void:
	if new_state != State.ATTACK:
		super._enter_state(new_state)
		return

	can_attack = false
	damage_applied_this_attack = false

	if _is_target_valid(target_player):
		var to_p := target_player.global_position - global_position
		var dist := to_p.length()
		if dist > 0.001:
			_update_direction(to_p.normalized(), true)
		if dist > stopping_distance:
			_current_attack_anim_prefix = "run_attack"
			var active_speed := sprint_speed if _is_sprinting else chase_speed
			velocity = to_p.normalized() * active_speed
		else:
			_current_attack_anim_prefix = "walk_attack"
			velocity = to_p.normalized() * walk_speed
	else:
		_current_attack_anim_prefix = "walk_attack"
		velocity = Vector2.ZERO

	attack_anim_duration = _get_animation_duration(_current_attack_anim_prefix, 0.8)
	_play_action_animation(_current_attack_anim_prefix)

func _process_attack_state(delta: float) -> void:
	state_timer += delta

	# Tetap bergerak (lari/jalan) mendekati player selama animasi serangan
	if _is_target_valid(target_player):
		var to_player := target_player.global_position - global_position
		var dist := to_player.length()
		var move_dir := to_player.normalized() if dist > 0.001 else Vector2.ZERO
		if dist > stopping_distance * 0.5 and move_dir.length_squared() > 0.001:
			move_dir = _apply_enemy_separation(move_dir)
			move_dir = _apply_obstacle_avoidance(move_dir)
			_update_direction(move_dir)
			var move_speed := (sprint_speed if _is_sprinting else chase_speed) if _current_attack_anim_prefix == "run_attack" else walk_speed
			velocity = move_dir * move_speed
		else:
			velocity = Vector2.ZERO
	else:
		velocity = Vector2.ZERO

	# Berikan damage satu kali pada timing frame tebasan
	if not damage_applied_this_attack:
		var total_frames := 6.0 if _current_attack_anim_prefix == "walk_attack" else 8.0
		var hit_frame := mini(attack_hit_frame, int(total_frames) - 1)
		var hit_time := attack_anim_duration * (float(hit_frame) / total_frames)
		if (animated_sprite and animated_sprite.frame >= hit_frame) or state_timer >= hit_time:
			_check_and_apply_attack_damage()

	var anim_done := false
	if not animated_sprite or not animated_sprite.is_playing():
		if state_timer >= 0.1:
			anim_done = true
	if state_timer >= attack_anim_duration + 0.05:
		anim_done = true

	if anim_done:
		_finish_attack_state("Guardian moving attack completed (%.2fs)" % state_timer)

class_name Player
extends CharacterBody2D

signal health_changed(current_hp: int, max_hp: int)
signal healed(amount: int, current_hp: int, max_hp: int)
signal auto_healer_status_changed(is_active: bool)
signal died
signal attack_performed(target: Node2D, damage: int)
signal white_light_activated(duration: float)
signal white_light_ended

@export_group("Movement")
@export var speed: float = 150.0
@export var acceleration: float = 1200.0
@export var friction: float = 1200.0

@export_group("Combat")
@export var max_health: int = 100
var current_health: int = 100
var is_invulnerable: bool = false
@export var invulnerability_duration: float = 0.5

@export_group("Auto Healer")
## Mengaktifkan fitur autohealer saat darah kurang dari kapasitas full
@export var auto_heal_enabled: bool = true
## Interval waktu pemulihan darah (detik)
@export var auto_heal_interval: float = 5.0
## Jumlah darah yang ditambahkan setiap 5 detik
@export var auto_heal_amount: int = 2

var auto_heal_timer: Timer
var is_auto_healing: bool = false

var is_burned: bool = false
var _burn_tween: Tween = null
var _flash_tween: Tween = null
var _lunge_tween: Tween = null
var _base_speed: float = -1.0
var is_speed_boosted: bool = false
var _speed_boost_tween: Tween = null
var is_input_locked: bool = false
var has_white_light: bool = false
var _white_light_timer: Timer = null
var _white_light_tween: Tween = null

@export_group("Attack")
## Damage yang diberikan ke musuh per pukulan
@export var attack_damage: int = 15
## Waktu cooldown setelah memukul (detik)
@export var attack_cooldown: float = 1.5
## Jarak radius jangkauan serangan (dalam pixel)
@export var attack_range: float = 32.0
## Sudut lebar busur jangkauan serangan di depan player (derajat, 90 derajat = +/- 45 derajat)
@export var attack_arc_angle: float = 90.0
## Durasi aktif hitbox saat senjata diayunkan (detik)
@export var attack_active_duration: float = 0.12

const SFX_PLAYER_PUNCH := preload("res://assets/sounds/player_punch.wav")
const SFX_PLAYER_HURT := preload("res://assets/sounds/player_hurt.wav")
const SFX_COLLECT_ITEM := preload("res://assets/sounds/collect_item.wav")
const SFX_PLAYER_DEATH_PATH := "res://assets/sounds/player_death.mp3"

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_area: Area2D = get_node_or_null("AttackArea")
@onready var attack_collision: CollisionShape2D = get_node_or_null("AttackArea/CollisionShape2D")
@onready var attack_timer: Timer = get_node_or_null("AttackCooldownTimer")

var _sfx_punch: AudioStreamPlayer = null
var _sfx_hurt: AudioStreamPlayer = null
var _sfx_collect_item: AudioStreamPlayer = null
var _sfx_death: AudioStreamPlayer = null
var _is_dead: bool = false

var last_direction: Vector2 = Vector2.DOWN
var can_attack: bool = true
var is_attacking_anim: bool = false
var is_hitbox_active: bool = false
var slash_draw: bool = false
var slash_dir: Vector2 = Vector2.DOWN
var _damaged_targets_current_swing: Array[Node2D] = []

func _ready() -> void:
	current_health = max_health
	add_to_group("player")
	_apply_game_settings()
	_setup_inputs()
	_setup_sfx()
	_setup_attack_system()
	_setup_auto_healer()
	_connect_radial_hold_signals()
	if animated_sprite:
		animated_sprite.play("idle_front")

func _apply_game_settings() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if not gs:
		return
	auto_heal_enabled = bool(gs.auto_heal_enabled)
	var cam := get_node_or_null("Camera2D") as Camera2D
	if cam:
		cam.zoom = Vector2(float(gs.camera_zoom), float(gs.camera_zoom))
	_update_auto_healer_state()
	if gs.has_signal("settings_changed") and not gs.settings_changed.is_connected(_apply_game_settings):
		gs.settings_changed.connect(_apply_game_settings)

func _setup_sfx() -> void:
	_sfx_punch = _ensure_sfx_player("PunchSfx", SFX_PLAYER_PUNCH)
	_sfx_hurt = _ensure_sfx_player("HurtSfx", SFX_PLAYER_HURT)
	_sfx_collect_item = _ensure_sfx_player("CollectItemSfx", SFX_COLLECT_ITEM)
	_sfx_death = _ensure_sfx_player("DeathSfx", _load_death_sfx_stream())
	if _sfx_death:
		_sfx_death.process_mode = Node.PROCESS_MODE_ALWAYS

func _load_death_sfx_stream() -> AudioStream:
	if ResourceLoader.exists(SFX_PLAYER_DEATH_PATH):
		var loaded := load(SFX_PLAYER_DEATH_PATH) as AudioStream
		if loaded:
			if loaded is AudioStreamMP3:
				(loaded as AudioStreamMP3).loop = false
			return loaded
	if FileAccess.file_exists(SFX_PLAYER_DEATH_PATH):
		var bytes := FileAccess.get_file_as_bytes(SFX_PLAYER_DEATH_PATH)
		if bytes.size() > 0:
			var mp3 := AudioStreamMP3.new()
			mp3.data = bytes
			mp3.loop = false
			return mp3
	return null

func _ensure_sfx_player(node_name: String, stream: AudioStream) -> AudioStreamPlayer:
	var sfx := get_node_or_null(node_name) as AudioStreamPlayer
	if not sfx:
		sfx = AudioStreamPlayer.new()
		sfx.name = node_name
		add_child(sfx)
	if sfx.stream == null:
		sfx.stream = stream
	return sfx

func play_collect_item_sfx() -> void:
	if not _sfx_collect_item:
		_sfx_collect_item = _ensure_sfx_player("CollectItemSfx", SFX_COLLECT_ITEM)
	if _sfx_collect_item:
		_sfx_collect_item.play()

func _setup_attack_system() -> void:
	if not attack_timer:
		attack_timer = Timer.new()
		attack_timer.name = "AttackCooldownTimer"
		attack_timer.one_shot = true
		add_child(attack_timer)
	
	attack_timer.wait_time = attack_cooldown
	if not attack_timer.timeout.is_connected(_on_attack_cooldown_timeout):
		attack_timer.timeout.connect(_on_attack_cooldown_timeout)
	
	if not attack_area:
		attack_area = get_node_or_null("AttackArea")
	if attack_area:
		if not attack_area.body_entered.is_connected(_on_attack_area_body_entered):
			attack_area.body_entered.connect(_on_attack_area_body_entered)
	
	_update_attack_hitbox(get_facing_direction())
	_set_hitbox_active(false)

func _unhandled_input(event: InputEvent) -> void:
	if is_input_locked or current_health <= 0:
		return
	if event.is_action_pressed("attack"):
		if is_holding_potion() or is_holding_bomb():
			return
		attack()

func get_radial_item_bar() -> RadialItemBarUI:
	var radial := get_node_or_null("RadialItemBarUI") as RadialItemBarUI
	if not radial and get_tree():
		radial = get_tree().root.find_child("RadialItemBarUI", true, false) as RadialItemBarUI
	return radial

func get_held_item() -> RadialItemData:
	var radial := get_radial_item_bar()
	return radial.get_held_item() if radial else null

func get_active_attack_damage() -> int:
	var held := get_held_item()
	if held and held.id == "mighty_sword":
		return maxi(attack_damage * 2, held.damage)
	return attack_damage

func get_active_attack_cooldown() -> float:
	var held := get_held_item()
	if held and held.id == "mighty_sword":
		return minf(attack_cooldown * 0.4, 0.6)
	return attack_cooldown

func is_holding_potion() -> bool:
	var radial := get_radial_item_bar()
	return radial != null and radial.is_holding_potion()

func is_holding_bomb() -> bool:
	var radial := get_radial_item_bar()
	return radial != null and radial.is_holding_bomb()

func _connect_radial_hold_signals() -> void:
	var radial := get_radial_item_bar()
	if not radial:
		return
	if not radial.potion_hold_progressed.is_connected(_on_potion_hold_changed):
		radial.potion_hold_progressed.connect(_on_potion_hold_changed)
	if not radial.potion_hold_cancelled.is_connected(_on_potion_hold_ended):
		radial.potion_hold_cancelled.connect(_on_potion_hold_ended)
	if not radial.potion_hold_completed.is_connected(_on_potion_hold_ended):
		radial.potion_hold_completed.connect(_on_potion_hold_ended)

func _on_potion_hold_changed(_item: RadialItemData, _progress: float) -> void:
	queue_redraw()

func _on_potion_hold_ended(_item: RadialItemData) -> void:
	queue_redraw()

func get_facing_direction() -> Vector2:
	if abs(last_direction.x) >= abs(last_direction.y):
		return Vector2.LEFT if last_direction.x < 0.0 else Vector2.RIGHT
	else:
		return Vector2.UP if last_direction.y < 0.0 else Vector2.DOWN

func get_cursor_attack_direction() -> Vector2:
	if is_inside_tree() and get_viewport():
		var to_mouse := get_global_mouse_position() - global_position
		if to_mouse.length_squared() > 0.001:
			return to_mouse.normalized()
	return get_facing_direction()

func set_facing_direction(dir: Vector2) -> void:
	if dir == Vector2.ZERO:
		return
	last_direction = dir
	_update_attack_hitbox(get_facing_direction())
	update_animation(Vector2.ZERO)

func restore_saved_health(saved_hp: int) -> void:
	if saved_hp <= 0:
		return
	current_health = clampi(saved_hp, 1, max_health)
	var hb := get_node_or_null("HealthBarUI")
	if hb and hb.has_method("setup"):
		hb.call("setup", self)
	else:
		health_changed.emit(current_health, max_health)
	_update_auto_healer_state()

func _update_attack_hitbox(facing: Vector2) -> void:
	if not attack_area:
		attack_area = get_node_or_null("AttackArea")
	if not attack_collision and attack_area:
		attack_collision = attack_area.get_node_or_null("CollisionShape2D")
	
	if attack_area:
		attack_area.position = facing * (attack_range * 0.5)
	if attack_collision and attack_collision.shape is CircleShape2D:
		(attack_collision.shape as CircleShape2D).radius = attack_range * 0.5

func _set_hitbox_active(active: bool) -> void:
	is_hitbox_active = active
	if not attack_collision and attack_area:
		attack_collision = attack_area.get_node_or_null("CollisionShape2D")
	if attack_collision:
		attack_collision.set_deferred("disabled", not active)

func is_target_in_attack_sector(target: Node2D, attack_dir: Vector2) -> bool:
	if not is_instance_valid(target) or target == self:
		return false
	
	var to_target = target.global_position - global_position
	var dist = to_target.length()
	
	# Verifikasi jarak jangkauan
	var max_reach = attack_range
	if dist > max_reach:
		if attack_area and attack_area.overlaps_body(target) and dist <= attack_range + 8.0:
			pass
		else:
			return false
	
	if dist < 0.001:
		return true
	
	# Verifikasi sudut terhadap arah hadap serangan (facing)
	if attack_dir == Vector2.ZERO:
		attack_dir = get_facing_direction()
	var dir_to_target = to_target.normalized()
	var dot = attack_dir.normalized().dot(dir_to_target)
	var min_dot = cos(deg_to_rad(attack_arc_angle * 0.5))
	
	return dot >= min_dot

func attack() -> void:
	if is_input_locked:
		return
	# Jika sedang memegang potion atau bomb, blokir serangan melee
	if is_holding_potion() or is_holding_bomb():
		return
	# Jika sedang cooldown atau sudah mati, tidak bisa menyerang
	if not can_attack or current_health <= 0:
		return
	
	can_attack = false
	is_attacking_anim = true
	velocity = Vector2.ZERO
	var facing := get_cursor_attack_direction()
	last_direction = facing
	slash_dir = facing
	update_animation(Vector2.ZERO)
	
	var current_cd := get_active_attack_cooldown()
	print("[Player] Menyerang ke arah %s! (Cooldown %.1fs)" % [facing, current_cd])
	if _sfx_punch:
		_sfx_punch.play()
	
	_update_attack_hitbox(facing)
	_set_hitbox_active(true)
	_damaged_targets_current_swing.clear()
	
	# Efek visual animasi serangan
	_play_attack_visual(facing)
	
	# Deteksi dan berikan damage ke target di depan arah serangan
	_check_and_damage_targets(facing)
	
	# Matikan hitbox setelah durasi ayunan tebasan selesai
	if is_inside_tree():
		get_tree().create_timer(attack_active_duration).timeout.connect(func():
			if not is_instance_valid(self):
				return
			_set_hitbox_active(false)
			_damaged_targets_current_swing.clear()
			_update_attack_hitbox(get_facing_direction())
		)
		var attack_freeze_duration := maxf(attack_active_duration, 0.2)
		get_tree().create_timer(attack_freeze_duration).timeout.connect(func():
			if not is_instance_valid(self):
				return
			is_attacking_anim = false
		)
	else:
		_set_hitbox_active(false)
		_damaged_targets_current_swing.clear()
		is_attacking_anim = false
	
	# Jalankan cooldown timer
	if attack_timer and attack_timer.is_inside_tree():
		attack_timer.start(current_cd)
	
	# Sinkronkan cooldown ke slot sword di hotbar
	var radial := get_radial_item_bar()
	if radial and radial.inventory_state:
		var sword_idx := radial.inventory_state.find_sword_slot()
		if sword_idx >= 0:
			var sword_item := radial.inventory_state.get_item(sword_idx)
			if sword_item != null:
				sword_item.cooldown_duration = current_cd
				sword_item.cooldown_remaining = current_cd
				radial.inventory_state.slot_state_changed.emit(sword_idx, sword_item)

func _check_and_damage_targets(facing: Vector2) -> void:
	var candidates: Array[Node2D] = []
	
	# 1. Dari AttackArea (Area2D directional di depan player)
	if attack_area:
		for body in attack_area.get_overlapping_bodies():
			if body != self and _is_enemy(body) and not candidates.has(body):
				candidates.append(body)
	
	# 2. Pemeriksaan node di grup "enemy" di sekitar player
	if is_inside_tree() and get_tree():
		var enemies = get_tree().get_nodes_in_group("enemy")
		for enemy_node in enemies:
			if is_instance_valid(enemy_node) and enemy_node is Node2D and enemy_node != self:
				if not candidates.has(enemy_node):
					candidates.append(enemy_node)
	elif get_parent():
		for child in get_parent().get_children():
			if is_instance_valid(child) and child is Node2D and child != self and _is_enemy(child):
				if not candidates.has(child):
					candidates.append(child)
	
	# Saring kandidat menggunakan sektor arah hadap dan cegah double damage
	var dmg := get_active_attack_damage()
	var hit_count = 0
	for target in candidates:
		if is_instance_valid(target) and not _damaged_targets_current_swing.has(target):
			if is_target_in_attack_sector(target, facing):
				_damaged_targets_current_swing.append(target)
				if target.has_method("take_damage"):
					target.take_damage(dmg)
				attack_performed.emit(target, dmg)
				hit_count += 1
	
	if hit_count > 0:
		print("[Player] Berhasil mengenai %d musuh di depan arah serangan! (-%d HP)" % [hit_count, dmg])

func _on_attack_area_body_entered(body: Node2D) -> void:
	if not is_hitbox_active or body == self or not _is_enemy(body):
		return
	if _damaged_targets_current_swing.has(body):
		return
	var attack_dir := slash_dir if slash_dir != Vector2.ZERO else get_facing_direction()
	if is_target_in_attack_sector(body, attack_dir):
		var dmg := get_active_attack_damage()
		_damaged_targets_current_swing.append(body)
		if body.has_method("take_damage"):
			body.take_damage(dmg)
		attack_performed.emit(body, dmg)
		print("[Player] Musuh memasuki jangkauan ayunan serangan! (-%d HP)" % dmg)

func _on_attack_cooldown_timeout() -> void:
	can_attack = true
	print("[Player] Cooldown selesai, siap memukul kembali.")

func _play_attack_visual(direction: Vector2) -> void:
	if not is_inside_tree():
		return
	
	# Animasi lunge kecil ke arah pukulan
	if animated_sprite:
		if _lunge_tween and _lunge_tween.is_valid():
			_lunge_tween.kill()
		_lunge_tween = create_tween()
		var orig_pos = Vector2.ZERO
		var lunge_offset = direction * 8.0
		_lunge_tween.tween_property(animated_sprite, "position", lunge_offset, 0.08)
		_lunge_tween.tween_property(animated_sprite, "position", orig_pos, 0.12)
	
	# Efek tebasan grafis singkat
	slash_draw = true
	queue_redraw()
	get_tree().create_timer(attack_active_duration).timeout.connect(func():
		if not is_instance_valid(self):
			return
		slash_draw = false
		queue_redraw()
	)

func _draw() -> void:
	# Efek tebasan putih transparan saat memukul
	if slash_draw:
		var angle = slash_dir.angle()
		var half_arc = deg_to_rad(attack_arc_angle * 0.5)
		draw_arc(Vector2.ZERO, attack_range * 0.85, angle - half_arc, angle + half_arc, 16, Color(1, 1, 1, 0.85), 3.0)
	
	# Bar progres channeling saat menahan penggunaan potion (2 detik)
	var radial := get_radial_item_bar()
	if radial and radial.get_hold_progress() > 0.001:
		var prog := radial.get_hold_progress()
		var held := radial.get_held_item()
		var fill_col := Color("#58d8ff") if (held and held.id == "speed_potion") else Color("#58f268")
		var bar_w := 28.0
		var bar_h := 5.0
		var bar_pos := Vector2(-bar_w * 0.5, -26.0)
		draw_rect(Rect2(bar_pos - Vector2(1, 1), Vector2(bar_w + 2, bar_h + 2)), Color("#111318"))
		draw_rect(Rect2(bar_pos, Vector2(bar_w * prog, bar_h)), fill_col)

func _is_enemy(body: Node2D) -> bool:
	return body.is_in_group("enemy") or (body.get_script() and "enemy" in body.get_script().resource_path.to_lower())

func _setup_auto_healer() -> void:
	if not auto_heal_timer:
		auto_heal_timer = get_node_or_null("AutoHealTimer")
	if not auto_heal_timer:
		auto_heal_timer = Timer.new()
		auto_heal_timer.name = "AutoHealTimer"
		auto_heal_timer.one_shot = false
		add_child(auto_heal_timer)
	
	auto_heal_timer.wait_time = auto_heal_interval
	if not auto_heal_timer.timeout.is_connected(_on_auto_heal_timeout):
		auto_heal_timer.timeout.connect(_on_auto_heal_timeout)
	
	_update_auto_healer_state()

func _update_auto_healer_state() -> void:
	if not auto_heal_enabled or current_health <= 0 or current_health >= max_health:
		if is_auto_healing:
			is_auto_healing = false
			if auto_heal_timer and not auto_heal_timer.is_stopped():
				auto_heal_timer.stop()
			auto_healer_status_changed.emit(false)
			if current_health >= max_health:
				print("[Player] Darah penuh (%d/%d)! Autohealer padam (standby)." % [current_health, max_health])
		return

	# Jika darah kurang dari kapasitas full dan player masih hidup
	if not is_auto_healing:
		is_auto_healing = true
		auto_healer_status_changed.emit(true)
		print("[Player] Darah kurang dari full (%d/%d)! Autohealer menyala (+%d HP setiap %.1fs)" % [current_health, max_health, auto_heal_amount, auto_heal_interval])
	
	if auto_heal_timer and auto_heal_timer.is_stopped():
		auto_heal_timer.start(auto_heal_interval)

func _on_auto_heal_timeout() -> void:
	if current_health <= 0:
		_update_auto_healer_state()
		return
	
	if current_health < max_health:
		heal(auto_heal_amount)
	
	_update_auto_healer_state()

func heal(amount: int) -> void:
	if current_health <= 0 or current_health >= max_health or amount <= 0:
		return
	
	var old_hp = current_health
	current_health = min(max_health, current_health + amount)
	var gained = current_health - old_hp
	
	if gained > 0:
		health_changed.emit(current_health, max_health)
		healed.emit(gained, current_health, max_health)
		print("[Player] Autohealer menyembuhkan +%d darah! (HP saat ini: %d/%d)" % [gained, current_health, max_health])
	
	_update_auto_healer_state()

func apply_speed_boost(bonus_speed: float = 80.0, duration: float = 5.0) -> void:
	if current_health <= 0 or bonus_speed <= 0.0 or duration <= 0.0:
		return
	if _base_speed < 0.0 or not is_speed_boosted:
		_base_speed = speed
	is_speed_boosted = true
	speed = _base_speed + bonus_speed
	if _speed_boost_tween and _speed_boost_tween.is_valid():
		_speed_boost_tween.kill()
	if animated_sprite and not is_burned and not has_white_light:
		animated_sprite.modulate = Color(0.75, 1.0, 1.35, 1.0)
	if is_inside_tree():
		_speed_boost_tween = create_tween()
		_speed_boost_tween.tween_interval(duration)
		_speed_boost_tween.tween_callback(func():
			speed = _base_speed
			is_speed_boosted = false
			if not has_white_light:
				_restore_sprite_modulate()
		)
	print("[Player] Speed Potion aktif! +%.0f speed (total %.0f) selama %.1f detik." % [bonus_speed, speed, duration])

func apply_burn_effect(duration: float = 2.0) -> void:
	if not animated_sprite or not is_inside_tree() or current_health <= 0:
		return
	
	is_burned = true
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	if _burn_tween and _burn_tween.is_valid():
		_burn_tween.kill()
	
	# Berubah menjadi merah
	animated_sprite.modulate = Color(1.8, 0.3, 0.3, 1.0)
	print("[Player] Avatar terbakar menjadi merah selama %.1f detik!" % duration)
	
	_burn_tween = create_tween()
	_burn_tween.tween_interval(duration)
	_burn_tween.tween_property(animated_sprite, "modulate", Color(1, 1, 1, 1), 0.2)
	_burn_tween.tween_callback(func(): is_burned = false)

func take_damage(amount: int) -> void:
	if current_health <= 0 or is_invulnerable:
		return
	
	current_health = max(0, current_health - amount)
	health_changed.emit(current_health, max_health)
	if _sfx_hurt:
		_sfx_hurt.play()
	print("[Player] Terkena serangan! Damage: %d | Sisa HP: %d/%d" % [amount, current_health, max_health])
	
	# Efek visual flash merah ketika terkena serangan (hanya jika tidak sedang berstatus terbakar merah atau white light)
	if animated_sprite and is_inside_tree() and not is_burned and not has_white_light:
		if _flash_tween and _flash_tween.is_valid():
			_flash_tween.kill()
		_flash_tween = create_tween()
		_flash_tween.tween_property(animated_sprite, "modulate", Color(1, 0.2, 0.2), 0.1)
		_flash_tween.tween_property(animated_sprite, "modulate", Color(1, 1, 1), 0.1)
	
	if current_health <= 0:
		die()
	else:
		_update_auto_healer_state()
		if is_inside_tree():
			is_invulnerable = true
			await get_tree().create_timer(invulnerability_duration).timeout
			is_invulnerable = false

func die() -> void:
	if _is_dead:
		return
	_is_dead = true
	print("[Player] Player mati!")
	velocity = Vector2.ZERO
	if _sfx_hurt and _sfx_hurt.playing:
		_sfx_hurt.stop()
	if not _sfx_death:
		_sfx_death = _ensure_sfx_player("DeathSfx", _load_death_sfx_stream())
	if _sfx_death:
		_sfx_death.process_mode = Node.PROCESS_MODE_ALWAYS
		if _sfx_death.stream == null:
			_sfx_death.stream = _load_death_sfx_stream()
		if _sfx_death.stream != null:
			_sfx_death.play()
	if _burn_tween and _burn_tween.is_valid():
		_burn_tween.kill()
	is_burned = false
	if _speed_boost_tween and _speed_boost_tween.is_valid():
		_speed_boost_tween.kill()
	if is_speed_boosted and _base_speed >= 0.0:
		speed = _base_speed
	is_speed_boosted = false
	clear_white_light()
	_update_auto_healer_state()
	died.emit()

func _exit_tree() -> void:
	clear_white_light()

func set_cutscene_locked(locked: bool) -> void:
	is_input_locked = locked
	if locked:
		velocity = Vector2.ZERO
		update_animation(Vector2.ZERO)

func activate_white_light(duration: float = 5.0) -> void:
	if current_health <= 0 or duration <= 0.0:
		return

	# Clean up any existing tween/timer to prevent duplicates or stacking
	if _white_light_tween and _white_light_tween.is_valid():
		_white_light_tween.kill()
		_white_light_tween = null

	if not _white_light_timer:
		_white_light_timer = get_node_or_null("WhiteLightTimer") as Timer
	if not _white_light_timer:
		_white_light_timer = Timer.new()
		_white_light_timer.name = "WhiteLightTimer"
		_white_light_timer.one_shot = true
		add_child(_white_light_timer)
	if not _white_light_timer.timeout.is_connected(_on_white_light_timeout):
		_white_light_timer.timeout.connect(_on_white_light_timeout)

	has_white_light = true
	_white_light_timer.stop()
	_white_light_timer.wait_time = duration
	_white_light_timer.start(duration)

	_start_white_light_flash()
	white_light_activated.emit(duration)
	print("[Player] White Light Power aktif selama %.1f detik!" % duration)

func consume_white_light() -> bool:
	if not has_white_light:
		return false
	print("[Player] White Light Power digunakan untuk menyerang Boss!")
	clear_white_light()
	return true

func clear_white_light() -> void:
	var was_active := has_white_light
	has_white_light = false

	if _white_light_timer and is_instance_valid(_white_light_timer) and not _white_light_timer.is_stopped():
		_white_light_timer.stop()
	if _white_light_tween and _white_light_tween.is_valid():
		_white_light_tween.kill()
		_white_light_tween = null

	_restore_sprite_modulate()
	if was_active:
		white_light_ended.emit()

func _on_white_light_timeout() -> void:
	if has_white_light:
		print("[Player] White Light Power habis (timeout 5 detik).")
		clear_white_light()

func _start_white_light_flash() -> void:
	if not animated_sprite or not is_inside_tree():
		return
	if _white_light_tween and _white_light_tween.is_valid():
		_white_light_tween.kill()
	# Slow, clear white pulse (0.35s fade up, 0.35s fade back)
	_white_light_tween = create_tween()
	_white_light_tween.set_loops()
	_white_light_tween.tween_property(animated_sprite, "modulate", Color(2.2, 2.2, 2.2, 1.0), 0.35)
	_white_light_tween.tween_property(animated_sprite, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.35)

func _restore_sprite_modulate() -> void:
	if not animated_sprite or not is_instance_valid(animated_sprite):
		return
	if is_burned:
		animated_sprite.modulate = Color(1.8, 0.3, 0.3, 1.0)
	elif is_speed_boosted:
		animated_sprite.modulate = Color(0.75, 1.0, 1.35, 1.0)
	else:
		animated_sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)

func _physics_process(delta: float) -> void:
	if is_input_locked or current_health <= 0:
		is_attacking_anim = false
		velocity = Vector2.ZERO
		move_and_slide()
		update_animation(Vector2.ZERO)
		return

	if is_attacking_anim:
		velocity = Vector2.ZERO
		move_and_slide()
		update_animation(Vector2.ZERO)
		return

	var direction := get_input_direction()
	
	if direction != Vector2.ZERO:
		velocity = velocity.move_toward(direction * speed, acceleration * delta)
		last_direction = direction
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
	
	move_and_slide()
	update_animation(direction)
	if not is_hitbox_active:
		_update_attack_hitbox(get_facing_direction())

func get_input_direction() -> Vector2:
	var dir := Vector2.ZERO
	
	# Prioritaskan custom actions (move_left, move_right, move_up, move_down)
	dir.x = Input.get_axis("move_left", "move_right")
	dir.y = Input.get_axis("move_up", "move_down")
	
	# Fallback ke ui_* jika move_* tidak memberikan input
	if dir == Vector2.ZERO:
		dir.x = Input.get_axis("ui_left", "ui_right")
		dir.y = Input.get_axis("ui_up", "ui_down")
	
	# Normalisasi vektor pergerakan diagonal agar kecepatan tetap konsisten
	return dir.normalized()

func update_animation(direction: Vector2) -> void:
	if not animated_sprite:
		animated_sprite = get_node_or_null("AnimatedSprite2D")
	if not animated_sprite:
		return
	if direction != Vector2.ZERO:
		# Animasi saat bergerak
		if abs(direction.x) >= abs(direction.y):
			animated_sprite.play("side")
			animated_sprite.flip_h = direction.x < 0
		else:
			if direction.y > 0:
				animated_sprite.play("forward")
			else:
				animated_sprite.play("backward")
			animated_sprite.flip_h = false
	else:
		# Animasi saat diam (idle) sesuai arah hadap terakhir
		if abs(last_direction.x) >= abs(last_direction.y):
			animated_sprite.play("idle_side")
			animated_sprite.flip_h = last_direction.x < 0
		else:
			if last_direction.y > 0:
				animated_sprite.play("idle_front")
			else:
				animated_sprite.play("idle_backward")
			animated_sprite.flip_h = false

func _setup_inputs() -> void:
	# Daftarkan aksi move_* secara otomatis jika belum ada di InputMap
	var bindings = {
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN]
	}
	
	for action in bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in bindings[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			if not InputMap.action_has_event(action, ev):
				InputMap.action_add_event(action, ev)

	# Daftarkan aksi attack (Left Mouse Button) jika belum ada di InputMap
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")
	var mouse_ev := InputEventMouseButton.new()
	mouse_ev.button_index = MOUSE_BUTTON_LEFT
	if not InputMap.action_has_event("attack", mouse_ev):
		InputMap.action_add_event("attack", mouse_ev)

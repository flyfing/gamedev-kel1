class_name Player
extends CharacterBody2D

signal health_changed(current_hp: int, max_hp: int)
signal healed(amount: int, current_hp: int, max_hp: int)
signal auto_healer_status_changed(is_active: bool)
signal died
signal attack_performed(target: Node2D, damage: int)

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

@export_group("Attack")
## Damage yang diberikan ke musuh per pukulan
@export var attack_damage: int = 15
## Waktu cooldown setelah memukul (detik)
@export var attack_cooldown: float = 1.5
## Jarak radius jangkauan serangan (dalam pixel)
@export var attack_range: float = 30.0

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_area: Area2D = get_node_or_null("AttackArea")
@onready var attack_timer: Timer = get_node_or_null("AttackCooldownTimer")

var last_direction: Vector2 = Vector2.DOWN
var can_attack: bool = true
var is_attacking_anim: bool = false
var slash_draw: bool = false
var slash_dir: Vector2 = Vector2.RIGHT

func _ready() -> void:
	current_health = max_health
	add_to_group("player")
	_apply_game_settings()
	_setup_inputs()
	_setup_attack_system()
	_setup_auto_healer()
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

func _setup_attack_system() -> void:
	if not attack_timer:
		attack_timer = Timer.new()
		attack_timer.name = "AttackCooldownTimer"
		attack_timer.one_shot = true
		add_child(attack_timer)
	
	attack_timer.wait_time = attack_cooldown
	if not attack_timer.timeout.is_connected(_on_attack_cooldown_timeout):
		attack_timer.timeout.connect(_on_attack_cooldown_timeout)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("attack"):
		attack()

func attack() -> void:
	# Jika sedang cooldown atau sudah mati, tidak bisa menyerang
	if not can_attack or current_health <= 0:
		return
	
	can_attack = false
	print("[Player] Menyerang! (Cooldown %.1fs)" % attack_cooldown)
	
	# Menghadap ke arah kursor mouse (atau arah hadap terakhir jika tidak ada mouse)
	var to_mouse = last_direction
	if is_inside_tree() and get_viewport():
		var mouse_pos = get_global_mouse_position()
		var dir = (mouse_pos - global_position).normalized()
		if dir != Vector2.ZERO:
			to_mouse = dir
	
	last_direction = to_mouse
	update_animation(Vector2.ZERO)
	slash_dir = to_mouse
	
	# Efek visual animasi serangan
	_play_attack_visual(to_mouse)
	
	# Cari musuh di sekitar dalam jangkauan attack_range / attack_area
	var hit_targets: Array[Node2D] = []
	
	# 1. Dari AttackArea (jika ada)
	if attack_area:
		for body in attack_area.get_overlapping_bodies():
			if body != self and _is_enemy(body) and not hit_targets.has(body):
				hit_targets.append(body)
	
	# 2. Pemeriksaan jarak ke semua node di grup "enemy"
	if is_inside_tree() and get_tree():
		var enemies = get_tree().get_nodes_in_group("enemy")
		for enemy_node in enemies:
			if is_instance_valid(enemy_node) and enemy_node is Node2D and enemy_node != self:
				if global_position.distance_to(enemy_node.global_position) <= attack_range:
					if not hit_targets.has(enemy_node):
						hit_targets.append(enemy_node)
	elif get_parent():
		# Fallback jika di luar tree penuh (misal unit test)
		for child in get_parent().get_children():
			if is_instance_valid(child) and child is Node2D and child != self and _is_enemy(child):
				if global_position.distance_to(child.global_position) <= attack_range:
					if not hit_targets.has(child):
						hit_targets.append(child)
	
	# Berikan damage ke target yang terkena
	var hit_count = 0
	for target in hit_targets:
		if is_instance_valid(target) and target.has_method("take_damage"):
			target.take_damage(attack_damage)
			attack_performed.emit(target, attack_damage)
			hit_count += 1
	
	if hit_count > 0:
		print("[Player] Berhasil mengenai %d musuh! (-%d HP)" % [hit_count, attack_damage])
	
	# Jalankan cooldown timer
	if attack_timer and attack_timer.is_inside_tree():
		attack_timer.start(attack_cooldown)

func _on_attack_cooldown_timeout() -> void:
	can_attack = true
	print("[Player] Cooldown selesai, siap memukul kembali.")

func _play_attack_visual(direction: Vector2) -> void:
	if not is_inside_tree():
		return
	
	# Animasi lunge kecil ke arah pukulan
	if animated_sprite:
		var tween = create_tween()
		var orig_pos = Vector2.ZERO
		var lunge_offset = direction * 8.0
		tween.tween_property(animated_sprite, "position", lunge_offset, 0.08)
		tween.tween_property(animated_sprite, "position", orig_pos, 0.12)
	
	# Efek tebasan grafis singkat
	slash_draw = true
	queue_redraw()
	get_tree().create_timer(0.12).timeout.connect(func():
		slash_draw = false
		queue_redraw()
	)

func _draw() -> void:
	# Efek tebasan putih transparan saat memukul
	if slash_draw:
		var angle = slash_dir.angle()
		draw_arc(Vector2.ZERO, attack_range * 0.8, angle - PI / 3.5, angle + PI / 3.5, 16, Color(1, 1, 1, 0.85), 3.0)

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
	print("[Player] Terkena serangan! Damage: %d | Sisa HP: %d/%d" % [amount, current_health, max_health])
	
	# Efek visual flash merah ketika terkena serangan (hanya jika tidak sedang berstatus terbakar merah)
	if animated_sprite and is_inside_tree() and not is_burned:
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
	print("[Player] Player mati!")
	velocity = Vector2.ZERO
	if _burn_tween and _burn_tween.is_valid():
		_burn_tween.kill()
	is_burned = false
	_update_auto_healer_state()
	died.emit()

func _physics_process(delta: float) -> void:
	var direction := get_input_direction()
	
	if direction != Vector2.ZERO:
		velocity = velocity.move_toward(direction * speed, acceleration * delta)
		last_direction = direction
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
	
	move_and_slide()
	update_animation(direction)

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

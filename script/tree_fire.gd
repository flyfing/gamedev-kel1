class_name TreeFire
extends StaticBody2D

signal player_burned(player: Node2D, damage: int)

@export_group("Burn Damage")
## Jumlah damage yang diterima player saat menyentuh pohon terbakar
@export var damage_amount: int = 2
## Durasi efek avatar berubah menjadi merah (detik)
@export var burn_duration: float = 2.0
## Jeda waktu pemberian damage jika player terus menyentuh pohon (detik)
@export var damage_cooldown: float = 2.0

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var burn_area: Area2D = $BurnArea
@onready var cooldown_timer: Timer = $BurnCooldownTimer

var _overlapping_players: Array[Node2D] = []

func _ready() -> void:
	add_to_group("burn_hazard")
	_setup_timer()
	_setup_signals()
	if animated_sprite and not animated_sprite.is_playing():
		animated_sprite.play("burn")

func _setup_timer() -> void:
	if not cooldown_timer:
		cooldown_timer = get_node_or_null("BurnCooldownTimer")
	if not cooldown_timer:
		cooldown_timer = Timer.new()
		cooldown_timer.name = "BurnCooldownTimer"
		cooldown_timer.one_shot = true
		add_child(cooldown_timer)
	
	cooldown_timer.wait_time = damage_cooldown
	if not cooldown_timer.timeout.is_connected(_on_cooldown_timeout):
		cooldown_timer.timeout.connect(_on_cooldown_timeout)

func _setup_signals() -> void:
	if burn_area:
		if not burn_area.body_entered.is_connected(_on_burn_area_body_entered):
			burn_area.body_entered.connect(_on_burn_area_body_entered)
		if not burn_area.body_exited.is_connected(_on_burn_area_body_exited):
			burn_area.body_exited.connect(_on_burn_area_body_exited)

func _on_burn_area_body_entered(body: Node2D) -> void:
	if _is_player(body):
		if not _overlapping_players.has(body):
			_overlapping_players.append(body)
		
		# Jika timer tidak sedang berjalan, langsung beri damage
		if cooldown_timer and cooldown_timer.is_stopped():
			_burn_target(body)
			cooldown_timer.start(damage_cooldown)

func _on_burn_area_body_exited(body: Node2D) -> void:
	if _overlapping_players.has(body):
		_overlapping_players.erase(body)

func _on_cooldown_timeout() -> void:
	# Filter instans yang masih valid
	_overlapping_players = _overlapping_players.filter(func(p): return is_instance_valid(p))
	
	# Jika player masih menyentuh pohon, berikan damage kembali
	if _overlapping_players.size() > 0:
		for player in _overlapping_players:
			_burn_target(player)
		if cooldown_timer:
			cooldown_timer.start(damage_cooldown)

func _burn_target(target: Node2D) -> void:
	if not is_instance_valid(target):
		return
	
	print("[TreeFire] Player menyentuh pohon terbakar! (-%d HP)" % damage_amount)
	
	# 1. Buat avatar berubah menjadi merah selama 2 detik
	if target.has_method("apply_burn_effect"):
		target.apply_burn_effect(burn_duration)
	else:
		var sprite = target.get_node_or_null("AnimatedSprite2D")
		if sprite:
			var tween = target.create_tween()
			sprite.modulate = Color(1.8, 0.3, 0.3, 1.0)
			tween.tween_interval(burn_duration)
			tween.tween_property(sprite, "modulate", Color(1, 1, 1, 1), 0.2)
	
	# 2. Kurangi darah 2
	if target.has_method("take_damage"):
		target.take_damage(damage_amount)
	
	player_burned.emit(target, damage_amount)

func _is_player(body: Node2D) -> bool:
	return body.is_in_group("player") or body is Player or "player" in body.name.to_lower()

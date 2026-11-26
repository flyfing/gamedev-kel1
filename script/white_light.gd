class_name WhiteLight
extends Area2D

signal collected(player: Node2D)
signal expired

@export var power_duration: float = 5.0
@export var despawn_duration: float = 10.0
@export var blink_warning_time: float = 2.0

var _time: float = 0.0
var _collected: bool = false

func _ready() -> void:
	name = "white_light"
	add_to_group("white_light")
	y_sort_enabled = true
	monitoring = true
	monitorable = true
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

func _process(delta: float) -> void:
	if _collected:
		return
	_time += delta
	if despawn_duration > 0.0:
		if _time >= despawn_duration:
			_expire()
			return
		var time_left := despawn_duration - _time
		if time_left <= blink_warning_time:
			# Blink faster as it gets closer to disappearing
			var blink_freq := 14.0 if time_left <= 1.0 else 8.0
			modulate.a = 0.25 if sin(_time * blink_freq) < 0.0 else 1.0
		else:
			modulate.a = 1.0
	queue_redraw()

func _expire() -> void:
	if _collected:
		return
	_collected = true
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	expired.emit()
	queue_free()

func _draw() -> void:
	if _collected:
		return
	var bob_y := -6.0 + sin(_time * 3.0) * 2.5
	var center := Vector2(0.0, bob_y)
	var pulse := 0.85 + 0.15 * sin(_time * 4.0)

	# Ground shadow / halo
	draw_circle(Vector2(0.0, 4.0), 11.0 * pulse, Color(1.0, 1.0, 1.0, 0.22))
	draw_arc(Vector2(0.0, 4.0), 11.0 * pulse, 0.0, TAU, 20, Color(1.0, 1.0, 1.0, 0.65), 1.5)

	# Outer radiant glow
	draw_circle(center, 12.0 * pulse, Color(1.0, 1.0, 1.0, 0.28))
	draw_circle(center, 8.0 * pulse, Color(0.95, 0.98, 1.0, 0.55))

	# Bright white core
	draw_circle(center, 4.5, Color(1.0, 1.0, 1.0, 1.0))

	# Subtle 4-point star rays
	var ray_len := 11.0 * pulse
	draw_line(center + Vector2(-ray_len, 0), center + Vector2(ray_len, 0), Color(1.0, 1.0, 1.0, 0.85), 1.5)
	draw_line(center + Vector2(0, -ray_len), center + Vector2(0, ray_len), Color(1.0, 1.0, 1.0, 0.85), 1.5)

func _on_body_entered(body: Node2D) -> void:
	if _collected or not is_instance_valid(body):
		return
	if not (body is Player or body.is_in_group("player")):
		return
	if "current_health" in body and body.current_health <= 0:
		return

	_collected = true
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)

	if body.has_method("play_collect_item_sfx"):
		body.play_collect_item_sfx()
	if body.has_method("activate_white_light"):
		body.activate_white_light(power_duration)

	collected.emit(body)
	queue_free()

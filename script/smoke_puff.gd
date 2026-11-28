class_name SmokePuff
extends Node2D

## Efek asap saat musuh muncul (spawn)

@export var duration: float = 0.55
@export var puff_count: int = 9
@export var base_color: Color = Color(0.82, 0.84, 0.9, 0.85)

var _timer: float = 0.0
var _puffs: Array[Dictionary] = []

func _ready() -> void:
	z_index = 10
	for i in range(puff_count):
		var angle := (TAU * float(i)) / float(puff_count) + randf_range(-0.25, 0.25)
		var speed := randf_range(22.0, 52.0)
		_puffs.append({
			"pos": Vector2(cos(angle) * 6.0, sin(angle) * 4.0),
			"vel": Vector2(cos(angle) * speed, sin(angle) * speed - 18.0),
			"radius": randf_range(8.0, 14.0),
			"grow": randf_range(12.0, 22.0)
		})

func _process(delta: float) -> void:
	_timer += delta
	if _timer >= duration:
		queue_free()
		return

	for p in _puffs:
		p["pos"] += p["vel"] * delta
		p["vel"] *= 0.94

	queue_redraw()

func _draw() -> void:
	var t := clampf(_timer / maxf(duration, 0.01), 0.0, 1.0)
	var alpha := (1.0 - t) * base_color.a
	for p in _puffs:
		var r: float = p["radius"] + p["grow"] * t
		draw_circle(p["pos"], r, Color(base_color.r, base_color.g, base_color.b, alpha))
		draw_circle(p["pos"] + Vector2(-2.0, -2.0), r * 0.55, Color(1.0, 1.0, 1.0, alpha * 0.45))

@tool
class_name LostSoul
extends Area2D

## Sinyal dipancarkan saat Lost Soul diambil oleh player
signal collected(soul: LostSoul)

@export var orb_radius: float = 7.0
@export var glow_color: Color = Color(0.4, 0.88, 1.0, 1.0)
@export var core_color: Color = Color(0.85, 0.97, 1.0, 1.0)
@export var bob_amplitude: float = 3.5
@export var bob_speed: float = 3.0

var _time: float = 0.0
var _is_collected: bool = false

func _ready() -> void:
	_time = randf() * TAU
	if Engine.is_editor_hint():
		return
	add_to_group("lost_soul")
	monitoring = true
	monitorable = true
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

func _process(delta: float) -> void:
	_time += delta
	queue_redraw()

func _draw() -> void:
	var pulse := 0.5 + 0.5 * sin(_time * 4.0)
	var bob_y := sin(_time * bob_speed) * bob_amplitude
	var center := Vector2(0.0, bob_y)

	# Outer soft light-blue glow rings
	draw_circle(center, orb_radius * (2.6 + pulse * 0.45), Color(glow_color.r, glow_color.g, glow_color.b, 0.14 + pulse * 0.06))
	draw_circle(center, orb_radius * (1.85 + pulse * 0.25), Color(glow_color.r, glow_color.g, glow_color.b, 0.28 + pulse * 0.1))
	draw_circle(center, orb_radius * (1.3 + pulse * 0.12), Color(glow_color.r, glow_color.g, glow_color.b, 0.55))

	# Main light-blue orb
	draw_circle(center, orb_radius, glow_color)

	# Bright white-cyan core
	draw_circle(center, orb_radius * 0.52, core_color)

	# Orbiting tiny glowing motes
	for i in range(3):
		var angle := _time * 2.2 + float(i) * (TAU / 3.0)
		var mote_pos := center + Vector2(cos(angle) * (orb_radius * 1.6), sin(angle) * (orb_radius * 1.1))
		draw_circle(mote_pos, 1.6, Color(core_color.r, core_color.g, core_color.b, 0.75))

func _on_body_entered(body: Node2D) -> void:
	if _is_collected or not is_instance_valid(body):
		return
	if body is Player or body.is_in_group("player") or body.name == "Player":
		_is_collected = true
		set_deferred("monitoring", false)
		collected.emit(self)
		var tween := create_tween()
		tween.set_parallel(true)
		tween.tween_property(self, "scale", Vector2(1.8, 1.8), 0.22)
		tween.tween_property(self, "modulate:a", 0.0, 0.22)
		tween.chain().tween_callback(queue_free)

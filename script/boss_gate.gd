extends Node2D

## Visual animasi portal gerbang menuju Boss Fight di Area 5 (Underworld / Earth Core)
@export var portal_label_text: String = "BOSS FIGHT"
@export var glow_color_inner: Color = Color(1.0, 0.72, 0.22, 0.88)
@export var glow_color_outer: Color = Color(0.95, 0.16, 0.08, 0.55)
@export var pulse_speed: float = 2.8

var _time: float = 0.0

func _ready() -> void:
	var lbl := get_node_or_null("GateLabel") as Label
	if lbl and not portal_label_text.is_empty():
		lbl.text = portal_label_text

func _process(delta: float) -> void:
	_time += delta
	queue_redraw()

func _draw() -> void:
	var pulse := 0.5 + 0.5 * sin(_time * pulse_speed)
	var center := Vector2(0.0, 4.0)

	# Aura dasar merah menyala di bawah & dalam lengkungan gerbang
	var outer_rx := 28.0 + pulse * 4.0
	var outer_ry := 24.0 + pulse * 3.0
	_draw_ellipse(center, outer_rx, outer_ry, Color(glow_color_outer.r, glow_color_outer.g, glow_color_outer.b, 0.35 + pulse * 0.2), 24)

	# Vortex portal energi di tengah bukaan gerbang
	var mid_rx := 20.0 + pulse * 2.5
	var mid_ry := 19.0 + pulse * 2.0
	_draw_ellipse(center, mid_rx, mid_ry, Color(1.0, 0.34, 0.08, 0.62 + pulse * 0.18), 20)

	# Inti cahaya kuning-emas berdenyut
	var core_rx := 11.0 + pulse * 2.0
	var core_ry := 13.0 + pulse * 1.5
	_draw_ellipse(center, core_rx, core_ry, Color(glow_color_inner.r, glow_color_inner.g, glow_color_inner.b, 0.75 + pulse * 0.2), 18)

	# Cincin energi berputar
	var ring_rot := _time * 1.6
	draw_arc(center, 18.0 + pulse * 1.5, ring_rot, ring_rot + PI * 1.25, 18, Color(1.0, 0.85, 0.38, 0.8), 2.0)
	draw_arc(center, 14.0, -ring_rot * 1.3, -ring_rot * 1.3 + PI, 16, Color(1.0, 0.48, 0.15, 0.85), 1.8)

	# Percikan bara api naik di dalam portal
	for i in range(6):
		var phase := fmod(_time * 0.85 + float(i) * 0.17, 1.0)
		var px := sin(_time * 2.2 + float(i) * 1.9) * 14.0
		var py := center.y + 18.0 - phase * 40.0
		var alpha := sin(phase * PI) * 0.9
		var radius := 1.5 + (1.0 - phase) * 1.5
		draw_circle(Vector2(px, py), radius, Color(1.0, 0.78, 0.28, alpha))

func _draw_ellipse(center: Vector2, rx: float, ry: float, color: Color, segments: int = 20) -> void:
	var pts := PackedVector2Array()
	pts.resize(segments)
	for i in range(segments):
		var angle := (TAU * float(i)) / float(segments)
		pts[i] = center + Vector2(cos(angle) * rx, sin(angle) * ry)
	draw_colored_polygon(pts, color)

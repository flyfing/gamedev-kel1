class_name FireStrike
extends Node2D

## Efek semburan / hujan api di satu titik:
## 1) Lingkaran peringatan dari kecil membesar (telegraph)
## 2) Bola api jatuh dari udara
## 3) Ledakan api yang memberi damage ke player jika berada dalam radius

@export var impact_radius: float = 54.0
@export var damage: int = 20
@export var telegraph_duration: float = 2.5
@export var fall_duration: float = 0.35
@export var burst_duration: float = 0.45

enum Phase {
	TELEGRAPH,
	FALLING,
	BURST
}

var _phase: Phase = Phase.TELEGRAPH
var _timer: float = 0.0
var _damage_applied: bool = false
var _embers: Array[Dictionary] = []

func _ready() -> void:
	z_index = 6

func _process(delta: float) -> void:
	_timer += delta

	match _phase:
		Phase.TELEGRAPH:
			if _timer >= telegraph_duration:
				_phase = Phase.FALLING
				_timer = 0.0
		Phase.FALLING:
			if _timer >= fall_duration:
				_phase = Phase.BURST
				_timer = 0.0
				_on_impact()
		Phase.BURST:
			for ember in _embers:
				ember["pos"] += ember["vel"] * delta
			if _timer >= burst_duration:
				queue_free()
				return

	queue_redraw()

func _on_impact() -> void:
	if not _damage_applied:
		_damage_applied = true
		_apply_area_damage()

	# Buat partikel bara api saat ledakan
	_embers.clear()
	for i in range(12):
		var angle := (TAU * float(i)) / 12.0 + randf_range(-0.2, 0.2)
		var speed := randf_range(45.0, 110.0)
		_embers.append({
			"pos": Vector2.ZERO,
			"vel": Vector2(cos(angle) * speed, sin(angle) * speed - 35.0),
			"size": randf_range(2.5, 5.0)
		})

func _apply_area_damage() -> void:
	if not is_inside_tree():
		return
	for p in get_tree().get_nodes_in_group("player"):
		if not is_instance_valid(p) or not (p is Node2D):
			continue
		if "current_health" in p and p.current_health <= 0:
			continue
		var dist := global_position.distance_to((p as Node2D).global_position)
		if dist <= impact_radius:
			if p.has_method("take_damage"):
				p.take_damage(damage)

func _draw() -> void:
	match _phase:
		Phase.TELEGRAPH:
			var t := clampf(_timer / maxf(telegraph_duration, 0.01), 0.0, 1.0)
			# Lingkaran batas luar (indikator area ledakan)
			draw_arc(Vector2.ZERO, impact_radius, 0.0, TAU, 36, Color(1.0, 0.3, 0.08, 0.75), 2.0)
			# Lingkaran dalam membesar dari kecil ke ukuran penuh
			var fill_r := impact_radius * t
			draw_circle(Vector2.ZERO, fill_r, Color(1.0, 0.25, 0.05, 0.22 + 0.25 * t))
			draw_arc(Vector2.ZERO, fill_r, 0.0, TAU, 32, Color(1.0, 0.7, 0.2, 0.85), 1.5)

		Phase.FALLING:
			var t := clampf(_timer / maxf(fall_duration, 0.01), 0.0, 1.0)
			# Lingkaran target tetap menyala terang saat api jatuh
			draw_circle(Vector2.ZERO, impact_radius, Color(1.0, 0.25, 0.05, 0.42))
			draw_arc(Vector2.ZERO, impact_radius, 0.0, TAU, 36, Color(1.0, 0.55, 0.12, 0.95), 2.5)

			# Bola api jatuh dari udara (y = -240 -> 0)
			var start_y := -240.0
			var cur_y := lerpf(start_y, 0.0, t * t)
			var fire_pos := Vector2(0.0, cur_y)
			# Ekor api di belakang bola api
			draw_line(fire_pos + Vector2(0.0, -48.0), fire_pos, Color(1.0, 0.45, 0.08, 0.75), 8.0)
			draw_line(fire_pos + Vector2(0.0, -28.0), fire_pos, Color(1.0, 0.85, 0.28, 0.9), 4.0)
			# Inti bola api
			draw_circle(fire_pos, 12.0, Color(1.0, 0.35, 0.05, 0.9))
			draw_circle(fire_pos, 7.0, Color(1.0, 0.88, 0.35, 1.0))

		Phase.BURST:
			var t := clampf(_timer / maxf(burst_duration, 0.01), 0.0, 1.0)
			var alpha := 1.0 - t
			# Gelombang ledakan api
			var burst_r := impact_radius * (0.85 + 0.35 * t)
			draw_circle(Vector2.ZERO, impact_radius * (1.0 - t * 0.3), Color(1.0, 0.35, 0.05, 0.55 * alpha))
			draw_circle(Vector2.ZERO, impact_radius * 0.55 * (1.0 - t * 0.4), Color(1.0, 0.85, 0.3, 0.7 * alpha))
			draw_arc(Vector2.ZERO, burst_r, 0.0, TAU, 36, Color(1.0, 0.55, 0.1, 0.9 * alpha), 3.0 * alpha)

			# Bara api menyebar
			for ember in _embers:
				draw_circle(ember["pos"], ember["size"] * alpha, Color(1.0, 0.72, 0.18, alpha))

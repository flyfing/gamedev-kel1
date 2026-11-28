class_name FireRainSpawner
extends Node2D

## Setiap 10 detik memunculkan semburan hujan api di 5 titik random di Map 5

@export var interval: float = 10.0
@export var strikes_per_wave: int = 5
@export var damage: int = 20
@export var impact_radius: float = 54.0
@export var telegraph_duration: float = 2.5
@export var spawn_radius_around_player: float = 420.0
@export var min_spacing_between_strikes: float = 150.0
@export var map_bounds: Rect2 = Rect2(96.0, 96.0, 2208.0, 1408.0)

var _timer: Timer = null

func _ready() -> void:
	_timer = Timer.new()
	_timer.name = "FireRainTimer"
	_timer.wait_time = interval
	_timer.one_shot = false
	_timer.autostart = true
	_timer.timeout.connect(_spawn_wave)
	add_child(_timer)

func _spawn_wave() -> void:
	if not is_inside_tree():
		return

	var center := _get_wave_center()
	var points: Array[Vector2] = []
	var max_attempts := strikes_per_wave * 10

	for _i in range(max_attempts):
		if points.size() >= strikes_per_wave:
			break
		var angle := randf() * TAU
		var dist := randf_range(24.0, spawn_radius_around_player)
		var candidate := center + Vector2(cos(angle) * dist, sin(angle) * dist)
		candidate.x = clampf(candidate.x, map_bounds.position.x, map_bounds.end.x)
		candidate.y = clampf(candidate.y, map_bounds.position.y, map_bounds.end.y)

		var too_close := false
		for existing in points:
			if existing.distance_to(candidate) < min_spacing_between_strikes:
				too_close = true
				break
		if not too_close:
			points.append(candidate)

	while points.size() < strikes_per_wave:
		var angle := randf() * TAU
		var dist := randf_range(24.0, spawn_radius_around_player)
		var fallback := center + Vector2(cos(angle) * dist, sin(angle) * dist)
		fallback.x = clampf(fallback.x, map_bounds.position.x, map_bounds.end.x)
		fallback.y = clampf(fallback.y, map_bounds.position.y, map_bounds.end.y)
		points.append(fallback)

	var parent_node := get_parent() if get_parent() else self
	for pt in points:
		var strike := FireStrike.new()
		strike.global_position = pt
		strike.damage = damage
		strike.impact_radius = impact_radius
		strike.telegraph_duration = telegraph_duration
		parent_node.add_child(strike)

func _get_wave_center() -> Vector2:
	for p in get_tree().get_nodes_in_group("player"):
		if is_instance_valid(p) and p is Node2D:
			return (p as Node2D).global_position
	return map_bounds.get_center()

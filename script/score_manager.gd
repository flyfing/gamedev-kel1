extends Node

signal score_changed(new_score: int, delta: int)
signal score_reset

const DEFAULT_ENEMY_SCORE: int = 20

var current_score: int = 0
var _awarded_enemy_ids: Dictionary = {}

func get_score() -> int:
	return current_score

func add_score(amount: int) -> void:
	if amount == 0:
		return
	var prev := current_score
	current_score = maxi(0, current_score + amount)
	var applied_delta := current_score - prev
	if applied_delta != 0:
		score_changed.emit(current_score, applied_delta)

## Menambahkan skor dari enemy yang dikalahkan dengan pengaman anti double-trigger per instance
func award_enemy_kill(enemy: Object, points: int = DEFAULT_ENEMY_SCORE) -> bool:
	if enemy == null:
		return false
	var iid := enemy.get_instance_id()
	if _awarded_enemy_ids.has(iid):
		return false
	_awarded_enemy_ids[iid] = true
	var safe_points := maxi(0, points)
	if safe_points > 0:
		add_score(safe_points)
	return true

func reset_score() -> void:
	current_score = 0
	_awarded_enemy_ids.clear()
	score_reset.emit()
	score_changed.emit(0, 0)

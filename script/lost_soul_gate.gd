@tool
class_name LostSoulGate
extends Node2D

signal gate_unlocked

@export var required_souls: int = 4
@export var lost_soul_scene: PackedScene = preload("res://scenes/lost_soul.tscn")
## Daftar kandidat posisi di dalam maze; 4 lokasi akan dipilih secara acak saat map dimulai
@export var spawn_candidates: Array[Vector2] = []

var collected_souls: int = 0
var is_unlocked: bool = false
var _time: float = 0.0
var _player_in_prompt_area: bool = false
var _toast_timer: float = 0.0

@onready var door_blocker: StaticBody2D = $DoorBlocker
@onready var door_collision: CollisionShape2D = $DoorBlocker/CollisionShape2D
@onready var prompt_area: Area2D = $PromptArea
@onready var world_label: Label = $WorldLabel
@onready var hud_panel: PanelContainer = $CanvasLayer/MessagePanel
@onready var hud_title_label: Label = $CanvasLayer/MessagePanel/VBoxContainer/TitleLabel
@onready var hud_sub_label: Label = $CanvasLayer/MessagePanel/VBoxContainer/SubLabel

func _ready() -> void:
	if Engine.is_editor_hint():
		return

	if prompt_area:
		if not prompt_area.body_entered.is_connected(_on_prompt_area_body_entered):
			prompt_area.body_entered.connect(_on_prompt_area_body_entered)
		if not prompt_area.body_exited.is_connected(_on_prompt_area_body_exited):
			prompt_area.body_exited.connect(_on_prompt_area_body_exited)

	if hud_panel:
		hud_panel.visible = false
	if world_label:
		world_label.visible = false

	call_deferred("_connect_scene_souls")

func _process(delta: float) -> void:
	_time += delta
	queue_redraw()

	if Engine.is_editor_hint():
		return

	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0 and not _player_in_prompt_area and hud_panel:
			hud_panel.visible = false

func _connect_scene_souls() -> void:
	if not is_inside_tree():
		return
	var scene_souls := get_tree().get_nodes_in_group("lost_soul")
	for node in scene_souls:
		if node is LostSoul:
			var soul := node as LostSoul
			if not soul.collected.is_connected(_on_soul_collected):
				soul.collected.connect(_on_soul_collected)
	if scene_souls.is_empty():
		_spawn_random_souls()

func _spawn_random_souls() -> void:
	if not lost_soul_scene or spawn_candidates.is_empty():
		return

	var pool := spawn_candidates.duplicate()
	pool.shuffle()
	var count := mini(required_souls, pool.size())
	var parent_node := get_parent() if get_parent() else self

	for i in range(count):
		var soul := lost_soul_scene.instantiate() as LostSoul
		if not soul:
			continue
		soul.name = "LostSoul_%d" % (i + 1)
		soul.global_position = pool[i]
		soul.collected.connect(_on_soul_collected)
		parent_node.call_deferred("add_child", soul)

func _on_soul_collected(_soul: LostSoul) -> void:
	collected_souls += 1
	if collected_souls >= required_souls and not is_unlocked:
		_unlock_gate()
		_show_hud_message("All 4 Lost Souls collected!", "The exit gate is now open.", 3.5)
	else:
		_show_hud_message("Lost Soul collected!", "Souls: %d / %d" % [collected_souls, required_souls], 2.5)

func _unlock_gate() -> void:
	is_unlocked = true
	if door_collision:
		door_collision.set_deferred("disabled", true)
	if world_label:
		world_label.visible = false
	gate_unlocked.emit()

func _on_prompt_area_body_entered(body: Node2D) -> void:
	if not _is_player(body):
		return
	_player_in_prompt_area = true
	if not is_unlocked:
		if world_label:
			world_label.text = "Need %d Lost Souls to continue (%d/%d)" % [required_souls, collected_souls, required_souls]
			world_label.visible = true
		_show_hud_message("Need %d Lost Souls to continue" % required_souls, "Collected: %d / %d" % [collected_souls, required_souls], 0.0)

func _on_prompt_area_body_exited(body: Node2D) -> void:
	if not _is_player(body):
		return
	_player_in_prompt_area = false
	if world_label:
		world_label.visible = false
	if _toast_timer <= 0.0 and hud_panel:
		hud_panel.visible = false

func _show_hud_message(title_text: String, sub_text: String, duration: float) -> void:
	if not hud_panel or not hud_title_label or not hud_sub_label:
		return
	hud_title_label.text = title_text
	hud_sub_label.text = sub_text
	hud_panel.visible = true
	_toast_timer = duration

func _is_player(body: Node2D) -> bool:
	if not is_instance_valid(body):
		return false
	return body is Player or body.is_in_group("player") or body.name == "Player"

func _draw() -> void:
	var pulse := 0.5 + 0.5 * sin(_time * 3.0)
	if is_unlocked:
		# Gerbang terbuka: aura biru muda lembut di sisi pintu
		draw_rect(Rect2(-16, -64, 32, 128), Color(0.35, 0.88, 1.0, 0.12 + pulse * 0.06))
		draw_rect(Rect2(-14, -64, 6, 128), Color(0.4, 0.9, 1.0, 0.7))
		draw_rect(Rect2(8, -64, 6, 128), Color(0.4, 0.9, 1.0, 0.7))
		return

	# Gerbang terkunci: pintu batu gelap + segel rune biru muda glowing
	draw_rect(Rect2(-16, -64, 32, 128), Color(0.08, 0.12, 0.18, 0.92))
	draw_rect(Rect2(-16, -64, 32, 128), Color(0.38, 0.86, 1.0, 0.75 + pulse * 0.2), false, 2.0)

	# 4 slot rune jiwa di pintu (menyala biru muda sesuai jumlah soul yang sudah terkumpul)
	for i in range(required_souls):
		var slot_y := -36.0 + float(i) * 24.0
		var active := i < collected_souls
		var c := Color(0.45, 0.92, 1.0, 0.95) if active else Color(0.2, 0.35, 0.45, 0.6)
		draw_circle(Vector2(0, slot_y), 5.0 + (pulse * 1.2 if active else 0.0), c)
		if active:
			draw_circle(Vector2(0, slot_y), 2.5, Color(0.9, 0.98, 1.0, 0.95))

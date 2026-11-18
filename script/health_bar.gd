class_name HealthBarUI
extends CanvasLayer

## Node references
@onready var container: Control = $BarContainer
@onready var background: TextureRect = $BarContainer/Background
@onready var ghost_bar: TextureProgressBar = $BarContainer/GhostBar
@onready var fill_bar: TextureProgressBar = $BarContainer/FillBar
@onready var heart_icon: TextureRect = $BarContainer/HeartIcon
@onready var auto_heal_indicator: TextureRect = $BarContainer/AutoHealIndicator
@onready var hp_label: Label = $BarContainer/HPLabel
@onready var heal_popup: Label = $BarContainer/HealPopup

@export_group("Settings")
## Tampilkan teks angka HP (contoh: 100 / 100)
@export var show_hp_text: bool = true
## Durasi animasi pergerakan bar darah (detik)
@export var bar_tween_duration: float = 0.25
## Jeda sebelum bar ghost mengejar darah saat terkena damage (detik)
@export var ghost_delay: float = 0.35
## Durasi bar ghost mengejar darah (detik)
@export var ghost_duration: float = 0.45
## Path opsional ke node Player (jika kosong akan otomatis mencari)
@export var player_node: Node2D

var _target_player: Node2D = null
var _fill_tween: Tween = null
var _ghost_tween: Tween = null
var _heart_tween: Tween = null
var _indicator_tween: Tween = null
var _last_hp: int = -1

func _ready() -> void:
	layer = 10
	if heal_popup:
		heal_popup.modulate.a = 0.0
	if auto_heal_indicator:
		auto_heal_indicator.visible = false
	_apply_game_settings()
	
	_find_and_connect_player()

func _apply_game_settings() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs:
		show_hp_text = bool(gs.show_hp_text)
		if gs.has_signal("settings_changed") and not gs.settings_changed.is_connected(_apply_game_settings):
			gs.settings_changed.connect(_apply_game_settings)
	if hp_label:
		hp_label.visible = show_hp_text
		if show_hp_text and is_instance_valid(_target_player):
			var max_hp = _target_player.get("max_health") if "max_health" in _target_player else 100
			var cur_hp = _target_player.get("current_health") if "current_health" in _target_player else max_hp
			_update_hp_text(cur_hp, max_hp)

func _find_and_connect_player() -> void:
	if is_instance_valid(player_node):
		setup(player_node)
		return
	
	var parent = get_parent()
	if parent is Player:
		setup(parent)
		return
	
	var players = get_tree().get_nodes_in_group("player")
	if players.size() > 0 and is_instance_valid(players[0]):
		setup(players[0])
		return
	
	get_tree().node_added.connect(_on_node_added)

func _on_node_added(node: Node) -> void:
	if not is_instance_valid(_target_player) and node is Player:
		setup(node)
		if get_tree().node_added.is_connected(_on_node_added):
			get_tree().node_added.disconnect(_on_node_added)

func setup(player: Node2D) -> void:
	if not is_instance_valid(player):
		return
	
	_target_player = player
	
	if player.has_signal("health_changed") and not player.health_changed.is_connected(_on_health_changed):
		player.health_changed.connect(_on_health_changed)
	if player.has_signal("healed") and not player.healed.is_connected(_on_player_healed):
		player.healed.connect(_on_player_healed)
	if player.has_signal("auto_healer_status_changed") and not player.auto_healer_status_changed.is_connected(_on_auto_healer_status_changed):
		player.auto_healer_status_changed.connect(_on_auto_healer_status_changed)
	if player.has_signal("died") and not player.died.is_connected(_on_player_died):
		player.died.connect(_on_player_died)
	
	var max_hp = player.get("max_health") if "max_health" in player else 100
	var cur_hp = player.get("current_health") if "current_health" in player else max_hp
	
	if fill_bar:
		fill_bar.max_value = max_hp
		fill_bar.value = cur_hp
	if ghost_bar:
		ghost_bar.max_value = max_hp
		ghost_bar.value = cur_hp
	
	_last_hp = cur_hp
	_update_hp_text(cur_hp, max_hp)
	
	if "is_auto_healing" in player:
		_on_auto_healer_status_changed(player.is_auto_healing)
	elif cur_hp < max_hp and cur_hp > 0:
		_on_auto_healer_status_changed(true)

func _on_health_changed(current_hp: int, max_hp: int) -> void:
	if not fill_bar:
		return
	
	fill_bar.max_value = max_hp
	if ghost_bar:
		ghost_bar.max_value = max_hp
	
	_update_hp_text(current_hp, max_hp)
	
	# Deteksi apakah terkena damage atau pemulihan
	if _last_hp != -1 and current_hp < _last_hp:
		# TERKENA DAMAGE:
		# 1. Bar hijau langsung berkurang secara halus
		if _fill_tween and _fill_tween.is_valid():
			_fill_tween.kill()
		_fill_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_fill_tween.tween_property(fill_bar, "value", float(current_hp), bar_tween_duration * 0.7)
		
		# 2. Bar ghost (kuning/amber) menunggu sebentar lalu mengejar
		if _ghost_tween and _ghost_tween.is_valid():
			_ghost_tween.kill()
		_ghost_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_ghost_tween.tween_interval(ghost_delay)
		_ghost_tween.tween_property(ghost_bar, "value", float(current_hp), ghost_duration)
		
		# 3. Goyangkan ikon hati dan flash merah
		_play_damage_shake()
	else:
		# PEMULIHAN HP (HEAL):
		# Bar hijau naik halus
		if _fill_tween and _fill_tween.is_valid():
			_fill_tween.kill()
		_fill_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_fill_tween.tween_property(fill_bar, "value", float(current_hp), bar_tween_duration)
		
		if ghost_bar:
			ghost_bar.value = float(current_hp)
	
	_last_hp = current_hp

func _on_player_healed(amount: int, current_hp: int, max_hp: int) -> void:
	# 1. Detak bouncing jantung
	_play_heartbeat_animation()
	
	# 2. Kilatan hijau lembut pada ikon hati
	if heart_icon:
		var flash = create_tween()
		flash.tween_property(heart_icon, "modulate", Color(1.2, 1.9, 1.2), 0.1)
		flash.tween_property(heart_icon, "modulate", Color.WHITE, 0.2)
	
	# 3. Teks melayang +2 yang mulus
	_show_heal_popup(amount)

func _on_auto_healer_status_changed(is_active: bool) -> void:
	if not auto_heal_indicator:
		return
	
	if is_active:
		auto_heal_indicator.visible = true
		_start_indicator_pulse()
	else:
		_stop_indicator_pulse()
		auto_heal_indicator.visible = false

func _start_indicator_pulse() -> void:
	if _indicator_tween and _indicator_tween.is_valid():
		_indicator_tween.kill()
	
	if not auto_heal_indicator:
		return
	
	# Efek glowing berdenyut lembut
	auto_heal_indicator.modulate = Color(1, 1, 1, 1)
	auto_heal_indicator.scale = Vector2.ONE
	_indicator_tween = create_tween().set_loops()
	_indicator_tween.tween_property(auto_heal_indicator, "modulate:a", 0.35, 0.6).set_trans(Tween.TRANS_SINE)
	_indicator_tween.tween_property(auto_heal_indicator, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)

func _stop_indicator_pulse() -> void:
	if _indicator_tween and _indicator_tween.is_valid():
		_indicator_tween.kill()
		_indicator_tween = null
	if auto_heal_indicator:
		auto_heal_indicator.modulate = Color.WHITE
		auto_heal_indicator.scale = Vector2.ONE

func _play_heartbeat_animation() -> void:
	if not heart_icon:
		return
	
	if _heart_tween and _heart_tween.is_valid():
		_heart_tween.kill()
	
	_heart_tween = create_tween()
	_heart_tween.tween_property(heart_icon, "scale", Vector2(1.25, 1.25), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_heart_tween.tween_property(heart_icon, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _play_damage_shake() -> void:
	if not heart_icon:
		return
	
	if _heart_tween and _heart_tween.is_valid():
		_heart_tween.kill()
	
	_heart_tween = create_tween()
	heart_icon.modulate = Color(2.0, 0.3, 0.3)
	var base_pos_x = 4.0
	_heart_tween.tween_property(heart_icon, "position:x", base_pos_x - 3.0, 0.04)
	_heart_tween.tween_property(heart_icon, "position:x", base_pos_x + 3.0, 0.04)
	_heart_tween.tween_property(heart_icon, "position:x", base_pos_x, 0.04)
	_heart_tween.parallel().tween_property(heart_icon, "modulate", Color.WHITE, 0.16)

func _show_heal_popup(amount: int) -> void:
	if not heal_popup:
		return
	
	heal_popup.text = "+%d" % amount
	heal_popup.position = Vector2(36, -2)
	heal_popup.modulate = Color(0.4, 1.0, 0.4, 1.0)
	
	var popup_tween = create_tween()
	popup_tween.parallel().tween_property(heal_popup, "position:y", -20.0, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	popup_tween.parallel().tween_property(heal_popup, "modulate:a", 0.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _on_player_died() -> void:
	_on_auto_healer_status_changed(false)
	if heart_icon:
		var death_tween = create_tween()
		death_tween.tween_property(heart_icon, "modulate", Color(0.3, 0.3, 0.35, 0.8), 0.5)

func _update_hp_text(cur: int, maximum: int) -> void:
	if hp_label and show_hp_text:
		hp_label.text = "%d / %d" % [cur, maximum]

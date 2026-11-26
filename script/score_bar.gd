class_name ScoreBarUI
extends CanvasLayer

@export_group("Appearance")
## Durasi animasi rolling angka skor (detik)
@export var roll_duration: float = 0.28
## Tampilkan teks awalan "SCORE " sebelum angka
@export var show_score_prefix: bool = false
## Aktifkan kilauan cahaya berkala yang melintas di bar emas
@export var enable_idle_shimmer: bool = true
## Jeda waktu antar kilauan berkala (detik)
@export var shimmer_interval: float = 4.2
## Aktifkan denyut kilau bintang kecil di dekat ikon piala
@export var enable_sparkle_pulse: bool = true
## Kelipatan poin untuk efek kilau ekstra (contoh: 100, 200, 300)
@export var milestone_step: int = 100

## Node references
@onready var bar_container: Control = $BarContainer
@onready var background: TextureRect = $BarContainer/Background
@onready var fill_bar: TextureRect = $BarContainer/FillBar
@onready var shimmer_overlay: Control = $BarContainer/ShimmerOverlay
@onready var score_label: Label = $BarContainer/ScoreLabel
@onready var trophy_icon: TextureRect = $BarContainer/TrophyIcon
@onready var sparkle_icon: TextureRect = $BarContainer/SparkleIcon
@onready var gain_popup: Label = $BarContainer/GainPopup

var _displayed_score: int = 0
var _last_score: int = 0
var _roll_tween: Tween = null
var _trophy_tween: Tween = null
var _label_tween: Tween = null
var _popup_tween: Tween = null
var _flash_tween: Tween = null
var _shimmer_tween: Tween = null
var _sparkle_tween: Tween = null

var _flash_alpha: float = 0.0
var _shimmer_pos: float = -24.0
var _shimmer_alpha: float = 0.0
var _idle_shimmer_timer: float = 1.6

func _ready() -> void:
	layer = 10
	if gain_popup:
		gain_popup.modulate.a = 0.0
	if shimmer_overlay and not shimmer_overlay.draw.is_connected(_on_shimmer_overlay_draw):
		shimmer_overlay.draw.connect(_on_shimmer_overlay_draw)
	
	var score_mgr: Node = get_node_or_null("/root/ScoreManager")
	if score_mgr:
		_displayed_score = int(score_mgr.get("current_score"))
		_last_score = _displayed_score
		_update_score_text(_displayed_score)
		if score_mgr.has_signal("score_changed") and not score_mgr.is_connected("score_changed", _on_score_changed):
			score_mgr.connect("score_changed", _on_score_changed)
		if score_mgr.has_signal("score_reset") and not score_mgr.is_connected("score_reset", _on_score_reset):
			score_mgr.connect("score_reset", _on_score_reset)
	else:
		_update_score_text(0)
	
	if enable_sparkle_pulse:
		_start_sparkle_idle()
	elif sparkle_icon:
		sparkle_icon.visible = false
	
	if shimmer_overlay:
		shimmer_overlay.queue_redraw()

func _process(delta: float) -> void:
	if not enable_idle_shimmer or not is_inside_tree():
		return
	if _shimmer_tween and _shimmer_tween.is_valid():
		return
	_idle_shimmer_timer -= delta
	if _idle_shimmer_timer <= 0.0:
		_idle_shimmer_timer = maxf(1.5, shimmer_interval)
		_play_shimmer_sweep(0.42, 0.50)

func _on_score_reset() -> void:
	_kill_tween(_roll_tween)
	_kill_tween(_flash_tween)
	_kill_tween(_label_tween)
	_kill_tween(_trophy_tween)
	_displayed_score = 0
	_last_score = 0
	_flash_alpha = 0.0
	_update_score_text(0)
	if score_label:
		score_label.scale = Vector2.ONE
		score_label.modulate = Color.WHITE
	if trophy_icon:
		trophy_icon.scale = Vector2.ONE
		trophy_icon.rotation = 0.0
		trophy_icon.modulate = Color.WHITE
	if shimmer_overlay:
		shimmer_overlay.queue_redraw()

func _on_score_changed(new_score: int, delta: int) -> void:
	_kill_tween(_roll_tween)
	
	var prev_score: int = _last_score
	_last_score = maxi(0, new_score)
	var start_val: int = _displayed_score
	
	if roll_duration > 0.0 and is_inside_tree():
		_roll_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_roll_tween.tween_method(_set_rolled_score, float(start_val), float(_last_score), roll_duration)
	else:
		_displayed_score = _last_score
		_update_score_text(_displayed_score)
	
	if delta > 0:
		var hit_milestone: bool = false
		if milestone_step > 0:
			var step_f: float = float(milestone_step)
			hit_milestone = floori(float(_last_score) / step_f) > floori(float(prev_score) / step_f)
		_play_gain_feedback(delta, hit_milestone)

func _set_rolled_score(v: float) -> void:
	_displayed_score = roundi(v)
	_update_score_text(_displayed_score)

func _update_score_text(val: int) -> void:
	if not score_label:
		return
	var safe_val: int = maxi(0, val)
	score_label.text = ("SCORE %d" % safe_val) if show_score_prefix else str(safe_val)

func _play_gain_feedback(delta: int, is_milestone: bool = false) -> void:
	if not is_inside_tree():
		return
	
	# 1. Kilatan emas + sapuan cahaya melintas di bar
	_kill_tween(_flash_tween)
	_flash_alpha = 1.0 if is_milestone else 0.78
	if shimmer_overlay:
		shimmer_overlay.queue_redraw()
	_flash_tween = create_tween()
	_flash_tween.tween_method(_set_flash_alpha, _flash_alpha, 0.0, 0.34 if is_milestone else 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	
	_idle_shimmer_timer = maxf(2.0, shimmer_interval)
	_play_shimmer_sweep(0.82 if is_milestone else 0.65, 0.34)
	
	# 2. Animasi piala memantul & miring singkat dengan kilau emas
	_play_trophy_celebrate_animation(is_milestone)
	
	# 3. Kilau bintang sparkle menyala terang
	if enable_sparkle_pulse:
		_play_sparkle_burst(is_milestone)
	
	# 4. Angka skor membesar singkat dengan kilatan warna emas hangat
	_play_score_label_pop(is_milestone)
	
	# 5. Popup melayang (+20) di sisi kiri bar agar selalu aman di pojok kanan atas
	_show_gain_popup(delta, is_milestone)

func _set_flash_alpha(v: float) -> void:
	_flash_alpha = v
	if shimmer_overlay:
		shimmer_overlay.queue_redraw()

func _play_trophy_celebrate_animation(is_milestone: bool) -> void:
	if not trophy_icon:
		return
	_kill_tween(_trophy_tween)
	trophy_icon.scale = Vector2.ONE
	trophy_icon.rotation = 0.0
	trophy_icon.modulate = Color(1.65, 1.48, 0.95) if is_milestone else Color(1.42, 1.32, 0.95)
	
	var peak_scale: Vector2 = Vector2(1.34, 1.34) if is_milestone else Vector2(1.24, 1.24)
	var tilt_rad: float = deg_to_rad(12.0 if is_milestone else 8.0)
	_trophy_tween = create_tween()
	_trophy_tween.tween_property(trophy_icon, "scale", peak_scale, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_trophy_tween.parallel().tween_property(trophy_icon, "rotation", -tilt_rad, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_trophy_tween.tween_property(trophy_icon, "rotation", tilt_rad * 0.65, 0.09).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_trophy_tween.parallel().tween_property(trophy_icon, "modulate", Color.WHITE, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_trophy_tween.tween_property(trophy_icon, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_trophy_tween.parallel().tween_property(trophy_icon, "rotation", 0.0, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _play_score_label_pop(is_milestone: bool) -> void:
	if not score_label:
		return
	_kill_tween(_label_tween)
	score_label.pivot_offset = score_label.size * 0.5
	score_label.modulate = Color(1.0, 0.95, 0.58)
	var target_sc: Vector2 = Vector2(1.26, 1.26) if is_milestone else Vector2(1.18, 1.18)
	_label_tween = create_tween()
	_label_tween.tween_property(score_label, "scale", target_sc, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_label_tween.tween_property(score_label, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_label_tween.parallel().tween_property(score_label, "modulate", Color.WHITE, 0.24)

func _show_gain_popup(delta: int, is_milestone: bool) -> void:
	if not gain_popup:
		return
	_kill_tween(_popup_tween)
	gain_popup.text = "+%d" % delta
	gain_popup.position = Vector2(-64.0, 16.0)
	gain_popup.scale = Vector2(0.82, 0.82)
	gain_popup.modulate = Color(1.0, 0.96, 0.55, 1.0) if is_milestone else Color(1.0, 0.90, 0.38, 1.0)
	
	_popup_tween = create_tween().set_parallel(true)
	_popup_tween.tween_property(gain_popup, "scale", Vector2(1.12, 1.12) if is_milestone else Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_popup_tween.tween_property(gain_popup, "position:y", -6.0, 0.72).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_popup_tween.tween_property(gain_popup, "modulate:a", 0.0, 0.54).set_delay(0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _start_sparkle_idle() -> void:
	if not sparkle_icon or not is_inside_tree():
		return
	_kill_tween(_sparkle_tween)
	sparkle_icon.visible = true
	sparkle_icon.rotation = 0.0
	sparkle_icon.scale = Vector2.ONE
	sparkle_icon.modulate = Color(1.0, 1.0, 1.0, 0.92)
	_sparkle_tween = create_tween().set_loops()
	_sparkle_tween.tween_property(sparkle_icon, "modulate:a", 0.42, 0.75).set_trans(Tween.TRANS_SINE)
	_sparkle_tween.parallel().tween_property(sparkle_icon, "scale", Vector2(0.84, 0.84), 0.75).set_trans(Tween.TRANS_SINE)
	_sparkle_tween.tween_property(sparkle_icon, "modulate:a", 1.0, 0.75).set_trans(Tween.TRANS_SINE)
	_sparkle_tween.parallel().tween_property(sparkle_icon, "scale", Vector2(1.06, 1.06), 0.75).set_trans(Tween.TRANS_SINE)

func _play_sparkle_burst(is_milestone: bool) -> void:
	if not sparkle_icon or not is_inside_tree():
		return
	_kill_tween(_sparkle_tween)
	sparkle_icon.visible = true
	sparkle_icon.modulate = Color(1.5, 1.45, 1.1, 1.0)
	var burst_scale: Vector2 = Vector2(1.55, 1.55) if is_milestone else Vector2(1.38, 1.38)
	_sparkle_tween = create_tween()
	_sparkle_tween.tween_property(sparkle_icon, "scale", burst_scale, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_sparkle_tween.parallel().tween_property(sparkle_icon, "rotation", deg_to_rad(45.0), 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_sparkle_tween.tween_property(sparkle_icon, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_sparkle_tween.parallel().tween_property(sparkle_icon, "rotation", 0.0, 0.20)
	_sparkle_tween.parallel().tween_property(sparkle_icon, "modulate", Color.WHITE, 0.20)
	_sparkle_tween.tween_callback(_on_sparkle_burst_finished)

func _on_sparkle_burst_finished() -> void:
	call_deferred("_start_sparkle_idle")

func _play_shimmer_sweep(intensity: float, duration: float) -> void:
	if not shimmer_overlay or not is_inside_tree():
		return
	_kill_tween(_shimmer_tween)
	_shimmer_alpha = intensity
	_shimmer_pos = -24.0
	shimmer_overlay.queue_redraw()
	_shimmer_tween = create_tween()
	_shimmer_tween.tween_method(_set_shimmer_pos, -24.0, 136.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_shimmer_tween.tween_callback(_on_shimmer_finished)

func _set_shimmer_pos(x: float) -> void:
	_shimmer_pos = x
	if shimmer_overlay:
		shimmer_overlay.queue_redraw()

func _on_shimmer_finished() -> void:
	_shimmer_alpha = 0.0
	_shimmer_pos = -24.0
	if shimmer_overlay:
		shimmer_overlay.queue_redraw()

func _on_shimmer_overlay_draw() -> void:
	if not shimmer_overlay:
		return
	if _flash_alpha <= 0.01 and _shimmer_alpha <= 0.01:
		return
	
	# Gambar kilatan & sapuan cahaya secara pixel-stepped (4px) mengikuti bentuk bevel score_bar_fill.png
	var px: float = 4.0
	var max_x: float = 112.0 # menyatu mulus tepat di balik tepi ikon piala
	
	for r in range(6):
		var row_left: float = float(r) * px
		var row_y: float = float(r) * px
		var row_w: float = max_x - row_left
		if row_w <= 0.0:
			continue
		
		# 1. Kilatan merata singkat saat skor bertambah
		if _flash_alpha > 0.01:
			shimmer_overlay.draw_rect(
				Rect2(row_left, row_y, row_w, px),
				Color(1.0, 0.97, 0.72, _flash_alpha * 0.42)
			)
		
		# 2. Sapuan kilau diagonal (pixel-snapped) melintasi bar emas
		if _shimmer_alpha > 0.01:
			var band_x: float = floorf((_shimmer_pos - float(r) * px) / px) * px
			var core_l: float = maxf(row_left, band_x)
			var core_r: float = minf(max_x, band_x + px * 3.0)
			if core_r > core_l:
				shimmer_overlay.draw_rect(
					Rect2(core_l, row_y, core_r - core_l, px),
					Color(1.0, 0.99, 0.88, _shimmer_alpha * 0.55)
				)
			var trail_l: float = maxf(row_left, band_x - px * 2.0)
			var trail_r: float = minf(max_x, band_x)
			if trail_r > trail_l:
				shimmer_overlay.draw_rect(
					Rect2(trail_l, row_y, trail_r - trail_l, px),
					Color(1.0, 0.95, 0.65, _shimmer_alpha * 0.24)
				)

func _kill_tween(t: Tween) -> void:
	if t and t.is_valid():
		t.kill()

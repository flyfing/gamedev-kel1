class_name ScoreBarUI
extends CanvasLayer

@export_group("Appearance")
@export var roll_duration: float = 0.25
@export var show_score_prefix: bool = false

@onready var bar_container: Control = $BarContainer
@onready var bar_visual: Control = $BarContainer/BarVisual
@onready var score_label: Label = $BarContainer/ScoreLabel
@onready var gain_popup: Label = $BarContainer/GainPopup

var _displayed_score: int = 0
var _roll_tween: Tween = null
var _popup_tween: Tween = null
var _flash_tween: Tween = null
var _flash_alpha: float = 0.0
var _coin_scale: float = 1.0

func _ready() -> void:
	layer = 10
	if gain_popup:
		gain_popup.modulate.a = 0.0
	if bar_visual:
		bar_visual.draw.connect(_on_bar_visual_draw)
	
	var score_mgr := get_node_or_null("/root/ScoreManager")
	if score_mgr:
		_displayed_score = int(score_mgr.current_score)
		_update_score_text(_displayed_score)
		if score_mgr.has_signal("score_changed") and not score_mgr.score_changed.is_connected(_on_score_changed):
			score_mgr.score_changed.connect(_on_score_changed)
		if score_mgr.has_signal("score_reset") and not score_mgr.score_reset.is_connected(_on_score_reset):
			score_mgr.score_reset.connect(_on_score_reset)
	else:
		_update_score_text(0)
	
	if bar_visual:
		bar_visual.queue_redraw()

func _on_score_reset() -> void:
	if _roll_tween and _roll_tween.is_valid():
		_roll_tween.kill()
	_displayed_score = 0
	_update_score_text(0)
	if bar_visual:
		bar_visual.queue_redraw()

func _on_score_changed(new_score: int, delta: int) -> void:
	if _roll_tween and _roll_tween.is_valid():
		_roll_tween.kill()
	
	var start_val := _displayed_score
	if roll_duration > 0.0 and is_inside_tree():
		_roll_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_roll_tween.tween_method(func(v: float) -> void:
			_displayed_score = int(round(v))
			_update_score_text(_displayed_score)
		, float(start_val), float(new_score), roll_duration)
	else:
		_displayed_score = new_score
		_update_score_text(_displayed_score)
	
	if delta > 0:
		_play_gain_feedback(delta)

func _update_score_text(val: int) -> void:
	if not score_label:
		return
	var safe_val := maxi(0, val)
	score_label.text = ("SCORE %d" % safe_val) if show_score_prefix else str(safe_val)

func _play_gain_feedback(delta: int) -> void:
	# 1. Kilatan & pantulan ringan pada bar/koin
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_alpha = 0.85
	_coin_scale = 1.28
	if bar_visual:
		bar_visual.queue_redraw()
	if is_inside_tree():
		_flash_tween = create_tween().set_parallel(true)
		_flash_tween.tween_method(func(v: float) -> void:
			_flash_alpha = v
			if bar_visual:
				bar_visual.queue_redraw()
		, 0.85, 0.0, 0.24)
		_flash_tween.tween_method(func(v: float) -> void:
			_coin_scale = v
			if bar_visual:
				bar_visual.queue_redraw()
		, 1.28, 1.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	
	# 2. Floating gain popup (+20)
	if gain_popup and is_inside_tree():
		if _popup_tween and _popup_tween.is_valid():
			_popup_tween.kill()
		gain_popup.text = "+%d" % delta
		gain_popup.position = Vector2(142.0, 2.0)
		gain_popup.modulate = Color(1.0, 0.88, 0.34, 1.0)
		_popup_tween = create_tween().set_parallel(true)
		_popup_tween.tween_property(gain_popup, "position:y", -18.0, 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_popup_tween.tween_property(gain_popup, "modulate:a", 0.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _on_bar_visual_draw() -> void:
	if not bar_visual:
		return
	var w := 152.0
	var h := 28.0
	var px := 2.0 # ukuran langkah pixel-stepped
	
	# 1. Bingkai luar putih tegas (#FFFFFF) dengan ujung kanan terpotong miring pixel-stepped
	_draw_stepped_slanted_box(bar_visual, 0.0, 0.0, w, h, px, Color("#FFFFFF"))
	# 2. Inner outline hitam (#111318)
	_draw_stepped_slanted_box(bar_visual, px, px, w - px * 2.0, h - px * 2.0, px, Color("#111318"))
	# 3. Isian dark slate (#222730)
	_draw_stepped_slanted_box(bar_visual, px * 2.0, px * 2.0, w - px * 4.0, h - px * 4.0, px, Color("#222730"))
	
	# 4. Kilatan singkat saat skor bertambah
	if _flash_alpha > 0.01:
		_draw_stepped_slanted_box(
			bar_visual,
			px * 2.0,
			px * 2.0,
			w - px * 4.0,
			h - px * 4.0,
			px,
			Color(1.0, 0.90, 0.42, _flash_alpha * 0.35)
		)
	
	# 5. Ikon koin pixel-art di sisi kiri bar
	_draw_pixel_coin(bar_visual, Vector2(18.0, h * 0.5), _coin_scale)

func _draw_stepped_slanted_box(canvas: Control, x: float, y: float, w: float, h: float, step: float, col: Color) -> void:
	var rows := int(h / step)
	for r in range(rows):
		var cut := float(r) * step
		var row_w := maxf(step, w - cut)
		canvas.draw_rect(Rect2(x, y + float(r) * step, row_w, step), col)

func _draw_pixel_coin(canvas: Control, center: Vector2, sc: float) -> void:
	var p := 2.0 * sc
	# Outline gelap koin
	canvas.draw_rect(Rect2(center.x - 4.0 * p, center.y - 3.0 * p, 8.0 * p, 6.0 * p), Color("#111318"))
	canvas.draw_rect(Rect2(center.x - 3.0 * p, center.y - 4.0 * p, 6.0 * p, 8.0 * p), Color("#111318"))
	# Badan emas utama
	canvas.draw_rect(Rect2(center.x - 3.0 * p, center.y - 2.0 * p, 6.0 * p, 4.0 * p), Color("#f6b93b"))
	canvas.draw_rect(Rect2(center.x - 2.0 * p, center.y - 3.0 * p, 4.0 * p, 6.0 * p), Color("#f6b93b"))
	# Highlight terang koin
	canvas.draw_rect(Rect2(center.x - 2.0 * p, center.y - 2.0 * p, 2.0 * p, 3.0 * p), Color("#ffe885"))
	# Detail tengah vertikal
	canvas.draw_rect(Rect2(center.x - 0.5 * p, center.y - 1.5 * p, 1.0 * p, 3.0 * p), Color("#c27d18"))

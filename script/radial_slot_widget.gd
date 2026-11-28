class_name RadialSlotWidget
extends Control

signal slot_clicked(slot_index: int)
signal slot_pressed(slot_index: int)
signal slot_released(slot_index: int)

var slot_index: int = 0
var item: RadialItemData = null
var is_focused: bool = false
var active_frame_tex: Texture2D = null
var inactive_frame_tex: Texture2D = null

var _recoil_offset: Vector2 = Vector2.ZERO
var _pulse_scale: float = 1.0
var _slash_alpha: float = 0.0
var _slash_color: Color = Color.WHITE
var _hold_progress: float = 0.0
var _anim_tween: Tween = null
var _font: Font = null

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sys_font := SystemFont.new()
	sys_font.font_names = PackedStringArray(["Consolas", "Courier New", "Lucida Console", "Monospace"])
	sys_font.font_weight = 800
	sys_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	_font = sys_font

func setup_slot(idx: int, p_item: RadialItemData, p_active_tex: Texture2D, p_inactive_tex: Texture2D) -> void:
	slot_index = idx
	item = p_item
	active_frame_tex = p_active_tex
	inactive_frame_tex = p_inactive_tex
	queue_redraw()

func set_focused(focused: bool) -> void:
	if is_focused != focused:
		is_focused = focused
		if not is_focused:
			_hold_progress = 0.0
		queue_redraw()

func set_hold_progress(progress: float) -> void:
	var clamped := clampf(progress, 0.0, 1.0)
	if not is_equal_approx(_hold_progress, clamped):
		_hold_progress = clamped
		queue_redraw()

func play_trigger_pulse(accent_color: Color = Color.WHITE) -> void:
	if _anim_tween and _anim_tween.is_valid():
		_anim_tween.kill()
	_slash_color = accent_color
	_slash_alpha = 1.0
	_pulse_scale = 1.20
	_recoil_offset = Vector2(-5.0, 0.0)
	queue_redraw()
	
	_anim_tween = create_tween().set_parallel(true)
	_anim_tween.tween_method(func(v: float) -> void:
		_pulse_scale = v
		queue_redraw()
	, 1.20, 1.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_anim_tween.tween_method(func(v: Vector2) -> void:
		_recoil_offset = v
		queue_redraw()
	, Vector2(-5.0, 0.0), Vector2.ZERO, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_anim_tween.tween_method(func(v: float) -> void:
		_slash_alpha = v
		queue_redraw()
	, 1.0, 0.0, 0.22)

func play_blocked_shake() -> void:
	if _anim_tween and _anim_tween.is_valid():
		_anim_tween.kill()
	_slash_color = Color("#ff4554")
	_slash_alpha = 0.85
	_anim_tween = create_tween()
	_anim_tween.tween_method(func(x: float) -> void:
		_recoil_offset = Vector2(x, 0.0)
		queue_redraw()
	, -4.0, 4.0, 0.05)
	_anim_tween.tween_method(func(x: float) -> void:
		_recoil_offset = Vector2(x, 0.0)
		queue_redraw()
	, 4.0, -3.0, 0.05)
	_anim_tween.tween_method(func(x: float) -> void:
		_recoil_offset = Vector2(x, 0.0)
		_slash_alpha = 0.0
		queue_redraw()
	, -3.0, 0.0, 0.06)

func play_nudge(dir: int) -> void:
	if _anim_tween and _anim_tween.is_valid():
		_anim_tween.kill()
	var dy := 5.0 * float(-dir)
	_anim_tween = create_tween()
	_anim_tween.tween_method(func(y: float) -> void:
		_recoil_offset = Vector2(0.0, y)
		queue_redraw()
	, 0.0, dy, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_anim_tween.tween_method(func(y: float) -> void:
		_recoil_offset = Vector2(0.0, y)
		queue_redraw()
	, dy, 0.0, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func play_empty_flash() -> void:
	if _anim_tween and _anim_tween.is_valid():
		_anim_tween.kill()
	_slash_color = Color(0.55, 0.60, 0.70, 1.0)
	_slash_alpha = 0.6
	_pulse_scale = 0.90
	queue_redraw()
	_anim_tween = create_tween().set_parallel(true)
	_anim_tween.tween_method(func(v: float) -> void:
		_pulse_scale = v
		queue_redraw()
	, 0.90, 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_anim_tween.tween_method(func(v: float) -> void:
		_slash_alpha = v
		queue_redraw()
	, 0.6, 0.0, 0.16)

func play_claim_pop() -> void:
	if _anim_tween and _anim_tween.is_valid():
		_anim_tween.kill()
	_slash_color = Color("#FFFFFF")
	_slash_alpha = 1.0
	_pulse_scale = 1.30
	queue_redraw()
	_anim_tween = create_tween().set_parallel(true)
	_anim_tween.tween_method(func(v: float) -> void:
		_pulse_scale = v
		queue_redraw()
	, 1.30, 1.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_anim_tween.tween_method(func(v: float) -> void:
		_slash_alpha = v
		queue_redraw()
	, 1.0, 0.0, 0.30)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed:
			slot_pressed.emit(slot_index)
			slot_clicked.emit(slot_index)
		else:
			slot_released.emit(slot_index)

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	
	var center := size * 0.5 + _recoil_offset
	var draw_sz := size * _pulse_scale
	var rect := Rect2(center - draw_sz * 0.5, draw_sz)
	var radius := minf(draw_sz.x, draw_sz.y) * 0.5
	
	# 1. Gambar bingkai lingkaran pixel-art
	var is_empty := (item == null or not item.unlocked)
	var frame_tex := active_frame_tex if (is_focused and not is_empty) else inactive_frame_tex
	var frame_mod := Color(0.55, 0.58, 0.65, 0.45) if is_empty else Color.WHITE
	if frame_tex:
		draw_texture_rect(frame_tex, rect, false, frame_mod)
	else:
		draw_circle(center, radius, Color("#FFFFFF") if (is_focused and not is_empty) else Color("#111318"))
		draw_circle(center, radius - 3.0, Color("#222730"))
	
	if is_empty:
		if _slash_alpha > 0.01:
			var ec := Color(_slash_color.r, _slash_color.g, _slash_color.b, _slash_alpha)
			draw_arc(center, radius - 2.0, 0.0, TAU, 24, ec, 2.0)
		return
	
	# 2. Indikator cincin menyala jika item TOGGLE sedang aktif (misal Lentera ON)
	if item.item_type == RadialItemData.ItemType.TOGGLE and item.is_active:
		draw_arc(center, radius - 5.0, 0.0, TAU, 24, Color("#ffcc38"), 2.5)
		draw_circle(center, radius - 7.0, Color(1.0, 0.80, 0.22, 0.16))
	
	# 3. Gambar ikon item di tengah slot
	if item.icon:
		var icon_sz := Vector2(32.0, 32.0) if is_focused else Vector2(24.0, 24.0)
		icon_sz *= _pulse_scale
		var icon_rect := Rect2(center - icon_sz * 0.5, icon_sz)
		var icon_mod := Color.WHITE
		if item.is_depleted():
			icon_mod = Color(0.42, 0.42, 0.48, 0.45)
		elif item.is_on_cooldown():
			icon_mod = Color(0.55, 0.58, 0.65, 0.65)
		elif not is_focused:
			icon_mod = Color(0.88, 0.90, 0.94, 0.88)
		draw_texture_rect(item.icon, icon_rect, false, icon_mod)
	
	# 4. Indikator Cooldown Melingkar (Pie Sweep + Hitung Mundur)
	if item.is_on_cooldown():
		var ratio := item.get_cooldown_ratio()
		_draw_cooldown_sector(center, radius - 4.0, ratio)
		if item.item_type != RadialItemData.ItemType.MELEE:
			draw_arc(center, radius - 4.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 24, Color("#ff8c24"), 2.5)
			if _font:
				var cd_text := "%.1f" % item.cooldown_remaining
				var f_sz := 11 if is_focused else 9
				var t_sz := _font.get_string_size(cd_text, HORIZONTAL_ALIGNMENT_CENTER, -1, f_sz)
				var t_pos := Vector2(center.x - t_sz.x * 0.5, center.y + t_sz.y * 0.3)
				draw_string_outline(_font, t_pos, cd_text, HORIZONTAL_ALIGNMENT_LEFT, -1, f_sz, 3, Color("#111318"))
				draw_string(_font, t_pos, cd_text, HORIZONTAL_ALIGNMENT_LEFT, -1, f_sz, Color("#ffdf78"))
	
	# 5. Efek Slash / Pulse saat item dipicu
	if _slash_alpha > 0.01:
		var c := Color(_slash_color.r, _slash_color.g, _slash_color.b, _slash_alpha)
		draw_arc(center, radius - 2.0, -PI * 0.75, PI * 0.35, 16, c, 3.0)
	
	# 5b. Cincin progres Hold 2 detik saat menggunakan Potion
	if is_focused and _hold_progress > 0.001 and item != null:
		var hold_col := Color("#58d8ff") if item.id == "speed_potion" else Color("#58f268")
		draw_arc(center, radius - 2.0, 0.0, TAU, 24, Color(0.08, 0.10, 0.14, 0.7), 3.0)
		draw_arc(center, radius - 2.0, -PI * 0.5, -PI * 0.5 + TAU * _hold_progress, 28, hold_col, 3.5)
	
	# 6. Badge Nomor Slot (1..5) di kiri atas
	if _font:
		var num_str := str(slot_index + 1)
		var num_pos := center + Vector2(-radius + 4.0, -radius + 11.0)
		var num_col := Color("#FFFFFF") if is_focused else Color("#8a95a6")
		draw_string_outline(_font, num_pos, num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color("#111318"))
		draw_string(_font, num_pos, num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, num_col)
	
	# 7. Badge Stok (Consumable / item terbatas seperti Bomb) atau Status ON/OFF (Toggle) di kanan bawah
	if _font:
		if item.item_type == RadialItemData.ItemType.CONSUMABLE or item.count >= 0:
			var cnt_str := "x%d" % item.count if item.count > 0 else "0"
			var cnt_col := Color("#ffffff") if item.count > 0 else Color("#ff4d5e")
			var f_sz := 11 if is_focused else 9
			var t_sz := _font.get_string_size(cnt_str, HORIZONTAL_ALIGNMENT_LEFT, -1, f_sz)
			var b_pos := center + Vector2(radius - t_sz.x - 2.0, radius - 3.0)
			var bg_rect := Rect2(b_pos.x - 3.0, b_pos.y - f_sz, t_sz.x + 6.0, f_sz + 3.0)
			draw_rect(bg_rect, Color("#111318"))
			draw_rect(bg_rect.grow(-1.0), Color("#222730"))
			draw_string(_font, b_pos, cnt_str, HORIZONTAL_ALIGNMENT_LEFT, -1, f_sz, cnt_col)
		elif item.item_type == RadialItemData.ItemType.TOGGLE:
			var st_str := "ON" if item.is_active else "OFF"
			var st_col := Color("#68e838") if item.is_active else Color("#7d8796")
			var f_sz := 10 if is_focused else 8
			var t_sz := _font.get_string_size(st_str, HORIZONTAL_ALIGNMENT_LEFT, -1, f_sz)
			var b_pos := center + Vector2(radius - t_sz.x - 2.0, radius - 3.0)
			var bg_rect := Rect2(b_pos.x - 3.0, b_pos.y - f_sz, t_sz.x + 6.0, f_sz + 3.0)
			draw_rect(bg_rect, Color("#111318"))
			draw_rect(bg_rect.grow(-1.0), Color("#222730"))
			draw_string(_font, b_pos, st_str, HORIZONTAL_ALIGNMENT_LEFT, -1, f_sz, st_col)

func _draw_cooldown_sector(center: Vector2, r: float, ratio: float) -> void:
	if ratio <= 0.0:
		return
	var col := Color(0.07, 0.08, 0.10, 0.72)
	if ratio >= 0.99:
		draw_circle(center, r, col)
		return
	var steps := maxi(6, int(20.0 * ratio))
	var pts := PackedVector2Array([center])
	var start_ang := -PI * 0.5
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var ang := start_ang + TAU * ratio * t
		pts.append(center + Vector2(cos(ang), sin(ang)) * r)
	draw_colored_polygon(pts, col)

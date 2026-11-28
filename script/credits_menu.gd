class_name CreditsMenu
extends Control

signal closed

@export_group("Credits Data")
## Daftar data credits. Anda dapat menambahkan kategori & item langsung dari Inspector
## atau mengedit array ini di GDScript. Item baru otomatis tersusun ke bawah dan bisa di-scroll.
@export var credits_data: Array[Dictionary] = [
	{
		"category": "Game System & Logic",
		"items": [
			"- Hafy",
			"- Abner",
		]
	},
	{
		"category": "Scene",
		"items": [
			"- Abner",
			"- Fajar",
			"- Kayla",
			"- Andrew",
			"- Hafy",
		]
	},
	{
		"category": "Audio",
		"items": [
			"- Kayla",
			"- Fajar",
			"- Abner",
		]
	},
		{
		"category": "Asset Source",
		"items": [
			"- Itch.io",
			"- Mixkit.co",
			"- Gemini.google.com",
		]
	}
]

@onready var dim_overlay: ColorRect = $DimOverlay
@onready var credits_panel: PanelContainer = $CenterContainer/CreditsPanel
@onready var title_label: Label = $CenterContainer/CreditsPanel/MarginContainer/MainVBox/TitleLabel
@onready var scroll_container: ScrollContainer = $CenterContainer/CreditsPanel/MarginContainer/MainVBox/InnerCard/ScrollContainer
@onready var content_vbox: VBoxContainer = $CenterContainer/CreditsPanel/MarginContainer/MainVBox/InnerCard/ScrollContainer/MarginContainer/ContentVBox
@onready var close_button: Button = $CenterContainer/CreditsPanel/MarginContainer/MainVBox/CloseButton
@onready var close_label: Label = $CenterContainer/CreditsPanel/MarginContainer/MainVBox/CloseButton/CloseLabel

var _tweens: Dictionary = {}
var _is_closing: bool = false
var _bold_font: SystemFont

func _ready() -> void:
	_init_font()
	_setup_scrollbar()
	_populate_credits()
	_setup_button_hover(close_button)
	
	if close_button:
		close_button.pressed.connect(_on_close_pressed)
	
	call_deferred("_sync_pivots")
	resized.connect(_sync_pivots)

func _unhandled_input(event: InputEvent) -> void:
	if visible and not _is_closing and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_close_pressed()

func open_menu() -> void:
	if not is_node_ready():
		await ready
	
	_is_closing = false
	visible = true
	
	if scroll_container:
		scroll_container.scroll_vertical = 0
	
	if credits_panel:
		credits_panel.pivot_offset = credits_panel.size * 0.5
		credits_panel.scale = Vector2(0.88, 0.88)
		credits_panel.modulate.a = 0.0
	if dim_overlay:
		dim_overlay.modulate.a = 0.0
	
	var tween := create_tween().set_parallel(true)
	if dim_overlay:
		tween.tween_property(dim_overlay, "modulate:a", 1.0, 0.18)
	if credits_panel:
		tween.tween_property(credits_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(credits_panel, "modulate:a", 1.0, 0.18)

func close_menu() -> void:
	if not is_node_ready():
		await ready
	
	if _is_closing:
		return
	_is_closing = true
	
	var tween := create_tween().set_parallel(true)
	if dim_overlay:
		tween.tween_property(dim_overlay, "modulate:a", 0.0, 0.15)
	if credits_panel:
		credits_panel.pivot_offset = credits_panel.size * 0.5
		tween.tween_property(credits_panel, "scale", Vector2(0.90, 0.90), 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(credits_panel, "modulate:a", 0.0, 0.15)
	await tween.finished
	visible = false
	_is_closing = false
	closed.emit()

func _on_close_pressed() -> void:
	close_menu()

## Tambahkan kategori baru beserta daftar itemnya
func add_section(category: String, items: Array = []) -> void:
	var string_items: Array[String] = []
	for it in items:
		string_items.append(str(it))
	credits_data.append({
		"category": category,
		"items": string_items
	})
	if is_node_ready():
		_populate_credits()

## Tambahkan satu item ke dalam kategori tertentu (kategori akan dibuat jika belum ada)
func add_item(category_name: String, item_text: String) -> void:
	var found := false
	for section in credits_data:
		if str(section.get("category", "")).to_lower() == category_name.to_lower():
			if not section.has("items") or not (section["items"] is Array):
				section["items"] = []
			section["items"].append(item_text)
			found = true
			break
	if not found:
		add_section(category_name, [item_text])
		return
	if is_node_ready():
		_populate_credits()

## Mengganti seluruh isi credits_data
func set_credits_data(new_data: Array[Dictionary]) -> void:
	credits_data = new_data
	if is_node_ready():
		_populate_credits()

## Menghapus seluruh isi credits
func clear_credits() -> void:
	credits_data.clear()
	if is_node_ready():
		_populate_credits()

## Re-render teks credits ke dalam ContentVBox di dalam ScrollContainer
func _populate_credits() -> void:
	if not content_vbox:
		return
	
	for child in content_vbox.get_children():
		content_vbox.remove_child(child)
		child.queue_free()
	
	var is_first_section := true
	
	for section in credits_data:
		var category: String = str(section.get("category", ""))
		var raw_items = section.get("items", [])
		
		# Separator antar kategori
		if not is_first_section:
			var sep := HSeparator.new()
			sep.add_theme_constant_override("separation", 16)
			var sep_style := StyleBoxFlat.new()
			sep_style.bg_color = Color(1.0, 0.88, 0.71, 0.16)
			sep_style.content_margin_top = 1.0
			sep_style.content_margin_bottom = 1.0
			sep.add_theme_stylebox_override("separator", sep_style)
			content_vbox.add_child(sep)
		else:
			is_first_section = false
		
		# Category Header
		if category != "":
			var cat_lbl := Label.new()
			cat_lbl.text = category
			cat_lbl.add_theme_color_override("font_color", Color(1.0, 0.824, 0.42, 1.0))
			cat_lbl.add_theme_color_override("font_shadow_color", Color(0.118, 0.067, 0.035, 0.85))
			cat_lbl.add_theme_color_override("font_outline_color", Color(0.118, 0.067, 0.035, 1.0))
			cat_lbl.add_theme_constant_override("shadow_offset_y", 2)
			cat_lbl.add_theme_constant_override("outline_size", 6)
			cat_lbl.add_theme_font_size_override("font_size", 20)
			if _bold_font:
				cat_lbl.add_theme_font_override("font", _bold_font)
			content_vbox.add_child(cat_lbl)
		
		# Items
		if raw_items is Array:
			for it in raw_items:
				var item_lbl := Label.new()
				item_lbl.text = str(it)
				item_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				item_lbl.add_theme_color_override("font_color", Color(0.953, 0.922, 0.878, 1.0))
				item_lbl.add_theme_color_override("font_shadow_color", Color(0.118, 0.067, 0.035, 0.75))
				item_lbl.add_theme_color_override("font_outline_color", Color(0.118, 0.067, 0.035, 1.0))
				item_lbl.add_theme_constant_override("shadow_offset_y", 1)
				item_lbl.add_theme_constant_override("outline_size", 4)
				item_lbl.add_theme_font_size_override("font_size", 16)
				if _bold_font:
					item_lbl.add_theme_font_override("font", _bold_font)
				content_vbox.add_child(item_lbl)

func _setup_scrollbar() -> void:
	if not scroll_container:
		return
	var v_bar := scroll_container.get_v_scroll_bar()
	if not v_bar:
		return
	
	v_bar.custom_minimum_size.x = 8.0
	
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.118, 0.067, 0.035, 0.5)
	track.corner_radius_top_left = 4
	track.corner_radius_top_right = 4
	track.corner_radius_bottom_right = 4
	track.corner_radius_bottom_left = 4
	v_bar.add_theme_stylebox_override("scroll", track)
	
	var grabber := StyleBoxFlat.new()
	grabber.bg_color = Color(0.702, 0.490, 0.322, 1.0)
	grabber.corner_radius_top_left = 4
	grabber.corner_radius_top_right = 4
	grabber.corner_radius_bottom_right = 4
	grabber.corner_radius_bottom_left = 4
	grabber.border_width_left = 1
	grabber.border_width_top = 1
	grabber.border_width_right = 1
	grabber.border_width_bottom = 1
	grabber.border_color = Color(0.118, 0.067, 0.035, 1.0)
	v_bar.add_theme_stylebox_override("grabber", grabber)
	
	var grabber_hi := grabber.duplicate() as StyleBoxFlat
	grabber_hi.bg_color = Color(0.85, 0.62, 0.42, 1.0)
	v_bar.add_theme_stylebox_override("grabber_highlight", grabber_hi)
	
	var grabber_pr := grabber.duplicate() as StyleBoxFlat
	grabber_pr.bg_color = Color(0.56, 0.38, 0.23, 1.0)
	v_bar.add_theme_stylebox_override("grabber_pressed", grabber_pr)

func _init_font() -> void:
	_bold_font = SystemFont.new()
	_bold_font.font_names = PackedStringArray([
		"Fredoka",
		"Nunito",
		"Arial Rounded MT Bold",
		"Segoe UI Black",
		"Arial Black",
		"Trebuchet MS",
		"Sans-Serif"
	])
	_bold_font.font_weight = 900
	_bold_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	
	if title_label:
		title_label.add_theme_font_override("font", _bold_font)
	if close_label:
		close_label.add_theme_font_override("font", _bold_font)

func _sync_pivots() -> void:
	if credits_panel:
		credits_panel.pivot_offset = credits_panel.size * 0.5
	if close_button:
		close_button.pivot_offset = close_button.size * 0.5

func _setup_button_hover(btn: Button) -> void:
	if not btn:
		return
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.mouse_entered.connect(func() -> void:
		_animate_button(btn, Vector2(1.05, 1.05), Color(1.08, 1.08, 1.08, 1.0), 0.15)
	)
	btn.mouse_exited.connect(func() -> void:
		_animate_button(btn, Vector2.ONE, Color.WHITE, 0.18)
	)
	btn.button_down.connect(func() -> void:
		_animate_button(btn, Vector2(0.96, 0.96), Color(0.92, 0.92, 0.92, 1.0), 0.08)
	)
	btn.button_up.connect(func() -> void:
		var is_hovered := btn.is_hovered()
		var target_scale := Vector2(1.05, 1.05) if is_hovered else Vector2.ONE
		var target_mod := Color(1.08, 1.08, 1.08, 1.0) if is_hovered else Color.WHITE
		_animate_button(btn, target_scale, target_mod, 0.12)
	)

func _animate_button(btn: Button, target_scale: Vector2, target_modulate: Color, duration: float) -> void:
	btn.pivot_offset = btn.size * 0.5
	if _tweens.has(btn) and is_instance_valid(_tweens[btn]):
		_tweens[btn].kill()
	var tween := create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(btn, "scale", target_scale, duration)
	tween.tween_property(btn, "modulate", target_modulate, duration)
	_tweens[btn] = tween

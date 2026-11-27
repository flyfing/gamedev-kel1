class_name HotbarAssignSlot
extends Control

signal slot_swap_requested(from_index: int, to_index: int)

const SLOT_SIZE := Vector2(52.0, 52.0)

var slot_index: int = 0
var item: RadialItemData = null
var is_active_slot: bool = false
var _is_hovered: bool = false

var _box_style: StyleBoxFlat = null
var _icon_rect: TextureRect = null
var _index_label: Label = null
var _stack_label: Label = null

func _init() -> void:
	custom_minimum_size = SLOT_SIZE
	size = SLOT_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_setup_style()
	_build_children()

func _ready() -> void:
	mouse_entered.connect(func() -> void:
		_is_hovered = true
		queue_redraw()
	)
	mouse_exited.connect(func() -> void:
		_is_hovered = false
		queue_redraw()
	)
	_refresh_visuals()

func _setup_style() -> void:
	_box_style = StyleBoxFlat.new()
	_box_style.bg_color = Color(0.08, 0.08, 0.10, 0.45)
	_box_style.set_border_width_all(1)
	_box_style.border_color = Color(1.0, 1.0, 1.0, 0.20)
	_box_style.set_corner_radius_all(6)

func _build_children() -> void:
	if _icon_rect != null:
		return
	
	_icon_rect = TextureRect.new()
	_icon_rect.name = "IconRect"
	_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.position = Vector2(10.0, 10.0)
	_icon_rect.size = Vector2(32.0, 32.0)
	add_child(_icon_rect)
	
	_index_label = Label.new()
	_index_label.name = "IndexLabel"
	_index_label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_index_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_index_label.position = Vector2(4.0, 2.0)
	_index_label.size = Vector2(18.0, 14.0)
	_index_label.add_theme_font_size_override("font_size", 10)
	_index_label.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94, 0.85))
	_index_label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 0.95))
	_index_label.add_theme_constant_override("outline_size", 2)
	add_child(_index_label)
	
	_stack_label = Label.new()
	_stack_label.name = "StackLabel"
	_stack_label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_stack_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack_label.position = Vector2(16.0, 35.0)
	_stack_label.size = Vector2(32.0, 14.0)
	_stack_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stack_label.add_theme_font_size_override("font_size", 10)
	_stack_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.70, 0.95))
	_stack_label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 0.95))
	_stack_label.add_theme_constant_override("outline_size", 2)
	add_child(_stack_label)

func setup_slot(idx: int, p_item: RadialItemData, p_active: bool = false) -> void:
	slot_index = idx
	item = p_item
	is_active_slot = p_active
	_refresh_visuals()

func set_active_slot(p_active: bool) -> void:
	if is_active_slot != p_active:
		is_active_slot = p_active
		_refresh_visuals()

func _refresh_visuals() -> void:
	if _index_label:
		_index_label.text = str(slot_index + 1)
		_index_label.add_theme_color_override(
			"font_color",
			Color(1.0, 1.0, 1.0, 1.0) if is_active_slot else Color(0.82, 0.86, 0.92, 0.78)
		)
	
	var has_item := (item != null and item.unlocked)
	if _icon_rect:
		_icon_rect.visible = has_item and item.icon != null
		_icon_rect.texture = item.icon if has_item else null
	
	if _stack_label:
		if has_item and item.item_type == RadialItemData.ItemType.CONSUMABLE and item.count >= 2:
			_stack_label.visible = true
			_stack_label.text = "x%d" % item.count
		else:
			_stack_label.visible = false
			_stack_label.text = ""
	
	queue_redraw()

func _draw() -> void:
	if _box_style == null:
		_setup_style()
	if is_active_slot:
		_box_style.set_border_width_all(2)
		_box_style.border_color = Color(1.0, 1.0, 1.0, 0.65)
		_box_style.bg_color = Color(0.12, 0.13, 0.17, 0.55)
	elif _is_hovered:
		_box_style.set_border_width_all(1)
		_box_style.border_color = Color(1.0, 1.0, 1.0, 0.42)
		_box_style.bg_color = Color(0.10, 0.10, 0.13, 0.50)
	else:
		_box_style.set_border_width_all(1)
		_box_style.border_color = Color(1.0, 1.0, 1.0, 0.20)
		_box_style.bg_color = Color(0.08, 0.08, 0.10, 0.45)
	draw_style_box(_box_style, Rect2(Vector2.ZERO, size))

func _get_drag_data(_at_position: Vector2) -> Variant:
	if item == null or not item.unlocked:
		return null
	
	if get_viewport() and get_viewport().gui_is_dragging():
		var preview := Control.new()
		preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		
		if item.icon != null:
			var preview_icon := TextureRect.new()
			preview_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			preview_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			preview_icon.texture = item.icon
			preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			preview_icon.size = Vector2(36.0, 36.0)
			preview_icon.position = Vector2(-18.0, -18.0)
			preview_icon.modulate = Color(1.0, 1.0, 1.0, 0.92)
			preview.add_child(preview_icon)
		
		set_drag_preview(preview)
	return {
		"type": "hotbar_assign_slot",
		"from_index": slot_index,
		"item": item
	}

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var dict := data as Dictionary
	if dict.get("type", "") != "hotbar_assign_slot":
		return false
	var from_idx := int(dict.get("from_index", -1))
	return from_idx >= 0

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not _can_drop_data(_at_position, data):
		return
	var dict := data as Dictionary
	var from_idx := int(dict.get("from_index", -1))
	if from_idx >= 0 and from_idx != slot_index:
		slot_swap_requested.emit(from_idx, slot_index)

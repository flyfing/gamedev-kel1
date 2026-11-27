class_name HotbarAssignDrawer
extends Control

signal drawer_toggled(is_open: bool)

const SLOT_COUNT := 5
const SLOT_PX := 52.0
const SLOT_GAP := 6.0
const PANEL_PAD := 6.0
const HANDLE_W := 44.0
const HANDLE_H := 20.0
const PANEL_W := SLOT_COUNT * SLOT_PX + (SLOT_COUNT - 1) * SLOT_GAP + PANEL_PAD * 2.0 # 296 px
const PANEL_H := SLOT_PX + PANEL_PAD * 2.0 # 64 px
const OPEN_BOTTOM_MARGIN := 6.0

var inventory_state: RadialInventoryState = null
var is_open: bool = false
var has_unread_notification: bool = false

var _slide_container: Control = null
var _handle_button: Button = null
var _drawer_panel: Panel = null
var _slots_hbox: HBoxContainer = null
var _slot_widgets: Array[HotbarAssignSlot] = []
var _slide_tween: Tween = null

func _init() -> void:
	name = "BottomAssignDrawer"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	_build_ui()

func _ready() -> void:
	_apply_slide_position_immediate()

func _build_ui() -> void:
	if _slide_container != null:
		return
	
	_slide_container = Control.new()
	_slide_container.name = "SlideContainer"
	_slide_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_slide_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slide_container.size = Vector2(PANEL_W, HANDLE_H + PANEL_H)
	add_child(_slide_container)
	
	# 1. Toggle Handle (compact tab at top-center containing ONLY ▲ or ▼)
	_handle_button = Button.new()
	_handle_button.name = "ToggleHandle"
	_handle_button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_handle_button.focus_mode = Control.FOCUS_NONE
	_handle_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_handle_button.position = Vector2((PANEL_W - HANDLE_W) * 0.5, 0.0)
	_handle_button.size = Vector2(HANDLE_W, HANDLE_H)
	_handle_button.text = "▲"
	_handle_button.add_theme_font_size_override("font_size", 11)
	_handle_button.add_theme_color_override("font_color", Color(0.90, 0.93, 0.98, 0.88))
	_handle_button.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	_handle_button.add_theme_color_override("font_pressed_color", Color(1.0, 1.0, 1.0, 1.0))
	
	var handle_style := StyleBoxFlat.new()
	handle_style.bg_color = Color(0.08, 0.08, 0.10, 0.45)
	handle_style.set_border_width_all(1)
	handle_style.border_width_bottom = 0
	handle_style.border_color = Color(1.0, 1.0, 1.0, 0.20)
	handle_style.corner_radius_top_left = 6
	handle_style.corner_radius_top_right = 6
	handle_style.corner_radius_bottom_left = 0
	handle_style.corner_radius_bottom_right = 0
	
	var handle_hover := handle_style.duplicate() as StyleBoxFlat
	handle_hover.bg_color = Color(0.11, 0.12, 0.15, 0.58)
	handle_hover.border_color = Color(1.0, 1.0, 1.0, 0.35)
	
	_handle_button.add_theme_stylebox_override("normal", handle_style)
	_handle_button.add_theme_stylebox_override("hover", handle_hover)
	_handle_button.add_theme_stylebox_override("pressed", handle_hover)
	_handle_button.pressed.connect(toggle_drawer)
	_handle_button.draw.connect(_on_handle_draw)
	_slide_container.add_child(_handle_button)
	
	# 2. Semi-transparent 5-Slot Drawer Panel
	_drawer_panel = Panel.new()
	_drawer_panel.name = "DrawerPanel"
	_drawer_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_drawer_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_drawer_panel.position = Vector2(0.0, HANDLE_H)
	_drawer_panel.size = Vector2(PANEL_W, PANEL_H)
	
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.08, 0.08, 0.10, 0.45)
	panel_style.set_border_width_all(1)
	panel_style.border_color = Color(1.0, 1.0, 1.0, 0.20)
	panel_style.set_corner_radius_all(6)
	_drawer_panel.add_theme_stylebox_override("panel", panel_style)
	_slide_container.add_child(_drawer_panel)
	
	# 3. 5-Slot HBoxContainer (6px separation, 52x52 boxes)
	_slots_hbox = HBoxContainer.new()
	_slots_hbox.name = "SlotsHBox"
	_slots_hbox.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_slots_hbox.mouse_filter = Control.MOUSE_FILTER_PASS
	_slots_hbox.position = Vector2(PANEL_PAD, PANEL_PAD)
	_slots_hbox.size = Vector2(PANEL_W - PANEL_PAD * 2.0, SLOT_PX)
	_slots_hbox.add_theme_constant_override("separation", int(SLOT_GAP))
	_drawer_panel.add_child(_slots_hbox)
	
	_slot_widgets.clear()
	for i in range(SLOT_COUNT):
		var slot := HotbarAssignSlot.new()
		slot.name = "AssignSlot_%d" % i
		slot.setup_slot(i, null, i == 0)
		slot.slot_swap_requested.connect(_on_slot_swap_requested)
		_slots_hbox.add_child(slot)
		_slot_widgets.append(slot)

func bind_inventory_state(state: RadialInventoryState) -> void:
	if inventory_state == state:
		refresh_all_slots()
		return
	inventory_state = state
	if inventory_state == null:
		return
	if not inventory_state.slot_state_changed.is_connected(_on_slot_state_changed):
		inventory_state.slot_state_changed.connect(_on_slot_state_changed)
	if not inventory_state.active_slot_changed.is_connected(_on_active_slot_changed):
		inventory_state.active_slot_changed.connect(_on_active_slot_changed)
	if not inventory_state.slots_swapped.is_connected(_on_slots_swapped):
		inventory_state.slots_swapped.connect(_on_slots_swapped)
	if not inventory_state.item_claimed.is_connected(_on_item_claimed):
		inventory_state.item_claimed.connect(_on_item_claimed)
	refresh_all_slots()

func refresh_all_slots() -> void:
	if inventory_state == null:
		return
	var active_idx := inventory_state.active_index
	for i in range(_slot_widgets.size()):
		_slot_widgets[i].setup_slot(i, inventory_state.get_item(i), i == active_idx)

func toggle_drawer() -> void:
	set_open(not is_open)

func set_open(open: bool, animate: bool = true) -> void:
	if is_open == open and _slide_tween == null:
		return
	is_open = open
	if is_open and has_unread_notification:
		set_unread_notification(false)
	
	if _handle_button:
		_handle_button.text = "▼" if is_open else "▲"
		_handle_button.queue_redraw()
	
	var target_y := _get_target_slide_y(is_open)
	if _slide_tween and _slide_tween.is_valid():
		_slide_tween.kill()
		_slide_tween = null
	
	if _drawer_panel:
		_drawer_panel.visible = true
	
	if animate and is_inside_tree():
		_slide_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_slide_tween.tween_property(_slide_container, "position:y", target_y, 0.20)
		_slide_tween.tween_callback(func() -> void:
			if not is_open and _drawer_panel:
				_drawer_panel.visible = false
		)
	else:
		_apply_slide_position_immediate()
	
	drawer_toggled.emit(is_open)

func set_unread_notification(unread: bool) -> void:
	if has_unread_notification != unread:
		has_unread_notification = unread
		if _handle_button:
			_handle_button.queue_redraw()

func _get_target_slide_y(open_state: bool) -> float:
	if open_state:
		return -(HANDLE_H + PANEL_H + OPEN_BOTTOM_MARGIN)
	return -HANDLE_H

func _apply_slide_position_immediate() -> void:
	if _slide_container == null:
		return
	_slide_container.position = Vector2(-PANEL_W * 0.5, _get_target_slide_y(is_open))
	if _handle_button:
		_handle_button.text = "▼" if is_open else "▲"
	if _drawer_panel:
		_drawer_panel.visible = is_open

func _on_handle_draw() -> void:
	if not has_unread_notification or _handle_button == null:
		return
	# Titik notifikasi kecil di sudut kanan atas tab saat item baru masuk dalam keadaan tertutup
	var dot_pos := Vector2(_handle_button.size.x - 7.0, 6.0)
	_handle_button.draw_circle(dot_pos, 3.5, Color(0.06, 0.07, 0.09, 0.9))
	_handle_button.draw_circle(dot_pos, 2.5, Color(0.35, 0.95, 0.55, 0.95))

func _on_slot_swap_requested(from_idx: int, to_idx: int) -> void:
	if inventory_state != null:
		inventory_state.swap_slots(from_idx, to_idx)

func _on_slot_state_changed(index: int, item: RadialItemData) -> void:
	if index >= 0 and index < _slot_widgets.size() and inventory_state != null:
		_slot_widgets[index].setup_slot(index, item, index == inventory_state.active_index)

func _on_active_slot_changed(_new_index: int, _item: RadialItemData) -> void:
	refresh_all_slots()

func _on_slots_swapped(_index_a: int, _index_b: int) -> void:
	refresh_all_slots()

func _on_item_claimed(_index: int, _item: RadialItemData, was_stacked: bool, _added_amount: int) -> void:
	refresh_all_slots()
	if not was_stacked and not is_open:
		set_unread_notification(true)

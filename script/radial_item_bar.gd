class_name RadialItemBarUI
extends CanvasLayer

signal active_item_changed(index: int, item: RadialItemData)
signal item_activated(index: int, item: RadialItemData)
signal item_activation_blocked(index: int, item: RadialItemData, reason: String)
signal item_claimed(index: int, item: RadialItemData, was_stacked: bool)
signal item_claim_failed(item: RadialItemData, reason: String)
signal potion_hold_started(item: RadialItemData, duration: float)
signal potion_hold_progressed(item: RadialItemData, progress: float)
signal potion_hold_cancelled(item: RadialItemData)
signal potion_hold_completed(item: RadialItemData)

@export_group("Radial Layout")
## Radius lengkungan melingkar di tepi kanan layar (pixel)
@export var arc_radius: float = 116.0
## Jarak pusat lingkaran dari tepi kanan layar (pixel)
@export var arc_center_offset_x: float = 38.0
## Sudut antar slot pada lengkungan (derajat)
@export var slot_angle_step_deg: float = 33.0
## Kecepatan interpolasi perputaran lengkungan
@export var rotation_smooth_speed: float = 14.0

@export_group("Claim")
## Otomatis memindahkan fokus aktif ke item yang baru di-claim
@export var auto_focus_on_claim: bool = false

@export_group("Controls")
## Izinkan Arrow Up / Arrow Down untuk menggeser slot ketika mode gerak bukan Arrow
@export var allow_arrow_key_cycle: bool = true
## Durasi tahan layar/tombol (detik) untuk menggunakan potion
@export_range(0.5, 5.0, 0.1) var potion_hold_duration: float = 2.0

@onready var root_control: Control = $RootControl
@onready var arc_anchor: Control = $RootControl/ArcAnchor
@onready var slots_container: Control = $RootControl/ArcAnchor/SlotsContainer
@onready var toast_label: Label = get_node_or_null("RootControl/ArcAnchor/ClaimToastLabel") as Label
@onready var bottom_drawer: HotbarAssignDrawer = get_node_or_null("RootControl/BottomAssignDrawer") as HotbarAssignDrawer

## State inventaris yang terpisah penuh dari rendering
var inventory_state: RadialInventoryState = RadialInventoryState.new()

var _slot_widgets: Array[RadialSlotWidget] = []
var _visual_active_index: float = 0.0
var _target_visual_index: float = 0.0
var _target_player: Node2D = null
var _lantern_aura_node: Node2D = null

var _tex_active_frame: Texture2D = preload("res://assets/images/ui/slot_active_frame.png")
var _tex_inactive_frame: Texture2D = preload("res://assets/images/ui/slot_inactive_frame.png")
var _tex_sword: Texture2D = preload("res://assets/images/ui/icon_sword.png")
var _tex_mighty_sword: Texture2D = preload("res://ItemCollectable/mighty_sword.png")
var _tex_bow: Texture2D = preload("res://assets/images/ui/icon_bow.png")
var _tex_potion: Texture2D = preload("res://assets/images/ui/icon_potion.png")
var _tex_speed_potion: Texture2D = preload("res://assets/images/ui/icon_speed_potion.png")
var _tex_bomb: Texture2D = preload("res://assets/images/ui/icon_bomb.png")
var _tex_lantern: Texture2D = preload("res://assets/images/ui/icon_lantern.png")

var _toast_tween: Tween = null
var _is_holding_potion_input: bool = false
var _hold_elapsed: float = 0.0
var _hold_source: String = ""

func _ready() -> void:
	layer = 10
	inventory_state.setup_initial_state(_tex_sword)
	var map_mgr := get_node_or_null("/root/MapStateManager")
	if map_mgr and map_mgr.has_method("apply_player_inventory"):
		map_mgr.apply_player_inventory(self)
	inventory_state.active_slot_changed.connect(_on_active_slot_changed)
	inventory_state.navigation_nudged.connect(_on_navigation_nudged)
	inventory_state.empty_slot_rejected.connect(_on_empty_slot_rejected)
	inventory_state.item_used.connect(_on_item_used)
	inventory_state.item_use_blocked.connect(_on_item_use_blocked)
	inventory_state.slot_state_changed.connect(_on_slot_state_changed)
	inventory_state.item_claimed.connect(_on_item_claimed)
	inventory_state.claim_failed.connect(_on_claim_failed)
	
	if toast_label:
		toast_label.modulate.a = 0.0
	_build_slot_widgets()
	_layout_slots_immediate()
	_setup_bottom_drawer()
	_find_and_bind_player()

func _setup_bottom_drawer() -> void:
	if bottom_drawer == null and root_control != null:
		bottom_drawer = root_control.get_node_or_null("BottomAssignDrawer") as HotbarAssignDrawer
		if bottom_drawer == null:
			bottom_drawer = HotbarAssignDrawer.new()
			root_control.add_child(bottom_drawer)
	if bottom_drawer != null:
		bottom_drawer.bind_inventory_state(inventory_state)

func toggle_bottom_drawer() -> void:
	if bottom_drawer != null:
		bottom_drawer.toggle_drawer()

func _find_and_bind_player() -> void:
	var parent := get_parent()
	if parent is Player or (parent is Node2D and parent.is_in_group("player")):
		setup_player(parent as Node2D)
		return
	var players := get_tree().get_nodes_in_group("player")
	if players.size() > 0 and players[0] is Node2D:
		setup_player(players[0] as Node2D)

func setup_player(player: Node2D) -> void:
	_target_player = player
	call_deferred("_ensure_lantern_aura")

func _build_slot_widgets() -> void:
	for child in slots_container.get_children():
		child.queue_free()
	_slot_widgets.clear()
	
	var count := inventory_state.get_slot_count()
	for i in range(count):
		var w := RadialSlotWidget.new()
		w.name = "RadialSlot_%d" % i
		w.setup_slot(i, inventory_state.get_item(i), _tex_active_frame, _tex_inactive_frame)
		w.set_focused(i == inventory_state.active_index)
		w.slot_pressed.connect(_on_slot_widget_pressed)
		w.slot_released.connect(_on_slot_widget_released)
		slots_container.add_child(w)
		_slot_widgets.append(w)

func _compute_ring_offset(slot_idx: int, active_val: float, count: int) -> float:
	if count <= 0:
		return 0.0
	var fcount := float(count)
	var half := fcount * 0.5
	return fposmod(float(slot_idx) - active_val + half, fcount) - half

func _layout_slots_immediate() -> void:
	_visual_active_index = float(inventory_state.active_index)
	_target_visual_index = _visual_active_index
	_apply_slot_transforms()

func _process(delta: float) -> void:
	inventory_state.tick_cooldowns(delta)
	_update_potion_hold(delta)
	
	var needs_update := false
	if not is_equal_approx(_visual_active_index, _target_visual_index):
		_visual_active_index = lerpf(_visual_active_index, _target_visual_index, clampf(delta * rotation_smooth_speed, 0.0, 1.0))
		if absf(_visual_active_index - _target_visual_index) < 0.002:
			_visual_active_index = float(inventory_state.active_index)
			_target_visual_index = _visual_active_index
		needs_update = true
	
	for i in range(_slot_widgets.size()):
		var itm := inventory_state.get_item(i)
		if itm != null and itm.is_on_cooldown():
			_slot_widgets[i].queue_redraw()
	
	if needs_update:
		_apply_slot_transforms()

func _apply_slot_transforms() -> void:
	var count := _slot_widgets.size()
	if count == 0:
		return
	var arc_center := Vector2(arc_center_offset_x, 0.0)
	var step_rad := deg_to_rad(slot_angle_step_deg)
	
	for i in range(count):
		var w := _slot_widgets[i]
		var rel := _compute_ring_offset(i, _visual_active_index, count)
		var abs_rel := absf(rel)
		
		# Posisi pada lengkungan radial di kanan layar (PI = menghadap ke kiri layar)
		var angle := PI - rel * step_rad
		var pos := arc_center + Vector2(cos(angle), sin(angle)) * arc_radius
		
		# Ukuran slot: fokus (64x64), sekunder dekat (48x48), sekunder ujung (40x40)
		var slot_px := lerpf(64.0, 48.0, clampf(abs_rel, 0.0, 1.0))
		if abs_rel > 1.0:
			slot_px = lerpf(48.0, 40.0, clampf(abs_rel - 1.0, 0.0, 1.0))
		
		w.size = Vector2(slot_px, slot_px)
		w.position = (pos - w.size * 0.5).round()
		w.set_focused(i == inventory_state.active_index)
		
		# Transparansi redup untuk slot sekunder & fade halus saat sliding berpindah dari ujung atas <-> bawah
		var alpha := 1.0
		if abs_rel > 2.0:
			alpha = lerpf(0.72, 0.0, clampf((abs_rel - 2.0) * 2.0, 0.0, 1.0))
		elif abs_rel > 0.05:
			alpha = lerpf(0.95, 0.72, clampf((abs_rel - 0.5) / 1.5, 0.0, 1.0))
		w.modulate.a = alpha
		w.z_index = 10 - int(round(abs_rel * 3.0))
		w.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if get_tree() and get_tree().paused:
		return
	var cheat := get_node_or_null("/root/CheatConsole")
	if cheat and cheat.get("is_open") == true:
		return
	
	# 1. Mouse Scroll Wheel (Atas / Bawah) & Hold Layar untuk Potion
	if event is InputEventMouseButton:
		if event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				cycle_slot(-1)
				get_viewport().set_input_as_handled()
				return
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				cycle_slot(1)
				get_viewport().set_input_as_handled()
				return
			elif event.button_index == MOUSE_BUTTON_LEFT and is_holding_potion():
				_start_potion_hold("mouse")
				get_viewport().set_input_as_handled()
				return
			elif event.button_index == MOUSE_BUTTON_LEFT and is_holding_bomb():
				trigger_active_item()
				get_viewport().set_input_as_handled()
				return
		elif event.button_index == MOUSE_BUTTON_LEFT and _is_holding_potion_input and _hold_source == "mouse":
			_cancel_potion_hold()
			get_viewport().set_input_as_handled()
			return
	
	# 1b. Screen Touch Hold untuk Potion
	if event is InputEventScreenTouch and is_holding_potion():
		if event.pressed:
			_start_potion_hold("touch")
			get_viewport().set_input_as_handled()
			return
		elif _is_holding_potion_input and _hold_source == "touch":
			_cancel_potion_hold()
			get_viewport().set_input_as_handled()
			return
	
	# 2. Keyboard Navigasi (Q/E, Arrow Up/Down, Angka 1-5, Space untuk Use / Hold Potion)
	if event is InputEventKey:
		var code: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if code == KEY_SPACE:
			if event.pressed and not event.echo:
				if is_holding_potion():
					_start_potion_hold("space")
				elif is_holding_bomb():
					return
				else:
					trigger_active_item()
				get_viewport().set_input_as_handled()
				return
			elif not event.pressed and _is_holding_potion_input and _hold_source == "space":
				_cancel_potion_hold()
				get_viewport().set_input_as_handled()
				return
		if event.pressed and not event.echo:
			match code:
				KEY_Q:
					cycle_slot(-1)
					get_viewport().set_input_as_handled()
					return
				KEY_E:
					cycle_slot(1)
					get_viewport().set_input_as_handled()
					return
				KEY_UP:
					if _should_arrow_cycle():
						cycle_slot(-1)
						get_viewport().set_input_as_handled()
						return
				KEY_DOWN:
					if _should_arrow_cycle():
						cycle_slot(1)
						get_viewport().set_input_as_handled()
						return
				KEY_1:
					select_slot(0)
					get_viewport().set_input_as_handled()
					return
				KEY_2:
					select_slot(1)
					get_viewport().set_input_as_handled()
					return
				KEY_3:
					select_slot(2)
					get_viewport().set_input_as_handled()
					return
				KEY_4:
					select_slot(3)
					get_viewport().set_input_as_handled()
					return
				KEY_5:
					select_slot(4)
					get_viewport().set_input_as_handled()
					return
				KEY_TAB, KEY_B:
					toggle_bottom_drawer()
					get_viewport().set_input_as_handled()
					return

func _should_arrow_cycle() -> bool:
	if not allow_arrow_key_cycle:
		return false
	var gs := get_node_or_null("/root/GameSettings")
	if gs and "movement_mode" in gs and gs.movement_mode == "arrow":
		return false
	return true

func cycle_slot(step: int) -> void:
	if inventory_state.get_slot_count() <= 0:
		return
	inventory_state.cycle_slot(step)

func select_slot(index: int) -> void:
	if inventory_state.get_slot_count() <= 0:
		return
	inventory_state.select_slot(index)

func _sync_target_visual_index(target_idx: int) -> void:
	var count := inventory_state.get_slot_count()
	if count <= 0:
		return
	var fcount := float(count)
	var half := fcount * 0.5
	var current_mod := fposmod(_target_visual_index, fcount)
	var shortest := fposmod(float(target_idx) - current_mod + half, fcount) - half
	_target_visual_index += shortest

func trigger_active_item() -> bool:
	return inventory_state.use_active_item()

# ==============================================================================
# STATUS ITEM DIPEGANG (ONPICK / EQUIPPED) & MEKANIKA HOLD 2 DETIK POTION
# ==============================================================================

func get_held_item() -> RadialItemData:
	return inventory_state.get_active_item()

func get_equipped_slot() -> int:
	return inventory_state.active_index

func is_holding_potion() -> bool:
	var item := get_held_item()
	return item != null and item.unlocked and item.item_type == RadialItemData.ItemType.CONSUMABLE

func is_holding_bomb() -> bool:
	var item := get_held_item()
	return item != null and item.unlocked and item.id == "bomb"

func can_player_attack() -> bool:
	return not is_holding_potion() and not is_holding_bomb()

func get_hold_progress() -> float:
	if not _is_holding_potion_input or potion_hold_duration <= 0.0:
		return 0.0
	return clampf(_hold_elapsed / potion_hold_duration, 0.0, 1.0)

func _start_potion_hold(source: String) -> void:
	var item := get_held_item()
	if not is_holding_potion() or item == null:
		return
	if item.count < 1 or item.is_on_cooldown():
		var idx := inventory_state.active_index
		if idx >= 0 and idx < _slot_widgets.size():
			_slot_widgets[idx].play_blocked_shake()
		return
	if _is_holding_potion_input:
		return
	_is_holding_potion_input = true
	_hold_elapsed = 0.0
	_hold_source = source
	potion_hold_started.emit(item, potion_hold_duration)

func _update_potion_hold(delta: float) -> void:
	if not _is_holding_potion_input:
		return
	if get_tree() and get_tree().paused:
		_cancel_potion_hold()
		return
	var item := get_held_item()
	if not is_holding_potion() or item == null or item.count < 1:
		_cancel_potion_hold()
		return
	_hold_elapsed += delta
	var progress := clampf(_hold_elapsed / maxf(0.01, potion_hold_duration), 0.0, 1.0)
	var idx := inventory_state.active_index
	if idx >= 0 and idx < _slot_widgets.size():
		_slot_widgets[idx].set_hold_progress(progress)
	potion_hold_progressed.emit(item, progress)
	if _hold_elapsed >= potion_hold_duration:
		_complete_potion_hold()

func _cancel_potion_hold() -> void:
	if not _is_holding_potion_input:
		return
	var item := get_held_item()
	_is_holding_potion_input = false
	_hold_elapsed = 0.0
	_hold_source = ""
	for w in _slot_widgets:
		w.set_hold_progress(0.0)
	potion_hold_cancelled.emit(item)

func _complete_potion_hold() -> void:
	var item := get_held_item()
	_is_holding_potion_input = false
	_hold_elapsed = 0.0
	_hold_source = ""
	for w in _slot_widgets:
		w.set_hold_progress(0.0)
	if trigger_active_item():
		potion_hold_completed.emit(item)

## Fungsi publik claimItem(itemData) sesuai spesifikasi
func claimItem(item_data: RadialItemData) -> bool:
	return claim_item(item_data)

func claim_item(item_data: RadialItemData) -> bool:
	return inventory_state.claim_item(item_data, auto_focus_on_claim)

func claim_item_with_remainder(item_data: RadialItemData) -> int:
	return inventory_state.claim_item_amount(item_data, auto_focus_on_claim)

func claim_item_by_id(item_id: String) -> bool:
	var data := create_item_data(item_id)
	if data == null:
		return false
	return claim_item(data)

func create_item_data(item_id: String) -> RadialItemData:
	match item_id.to_lower():
		"sword":
			return RadialItemData.create("sword", "Pedang Besi", RadialItemData.ItemType.MELEE, _tex_sword, -1, 0.0, 15, 0)
		"mighty_sword":
			return RadialItemData.create("mighty_sword", "Mighty Sword", RadialItemData.ItemType.MELEE, _tex_mighty_sword, -1, 0.0, 30, 0)
		"bow":
			return RadialItemData.create("bow", "Busur Kayu", RadialItemData.ItemType.RANGED, _tex_bow, -1, 0.35, 12, 0)
		"heal_potion", "potion":
			return RadialItemData.create("heal_potion", "Heal Potion", RadialItemData.ItemType.CONSUMABLE, _tex_potion, 1, 0.0, 0, 25, 10, 0.0, 0.0)
		"speed_potion":
			return RadialItemData.create("speed_potion", "Speed Potion", RadialItemData.ItemType.CONSUMABLE, _tex_speed_potion, 1, 0.0, 0, 0, 10, 80.0, 5.0)
		"bomb":
			return RadialItemData.create("bomb", "Bom Api", RadialItemData.ItemType.COOLDOWN, _tex_bomb, 1, 4.0, 30, 0, 10)
		"lantern":
			return RadialItemData.create("lantern", "Lentera Jiwa", RadialItemData.ItemType.TOGGLE, _tex_lantern, -1, 0.0, 0, 0)
	return null

func _on_slot_widget_pressed(slot_idx: int) -> void:
	if slot_idx == inventory_state.active_index:
		if is_holding_potion():
			_start_potion_hold("slot_mouse")
		else:
			trigger_active_item()
	else:
		select_slot(slot_idx)

func _on_slot_widget_released(_slot_idx: int) -> void:
	if _is_holding_potion_input and _hold_source == "slot_mouse":
		_cancel_potion_hold()

func _on_active_slot_changed(new_index: int, item: RadialItemData) -> void:
	if _is_holding_potion_input:
		_cancel_potion_hold()
	_sync_target_visual_index(new_index)
	if new_index >= 0 and new_index < _slot_widgets.size():
		_slot_widgets[new_index].play_trigger_pulse(Color("#ffffff"))
	active_item_changed.emit(new_index, item)

func _on_navigation_nudged(current_idx: int, dir: int) -> void:
	if current_idx >= 0 and current_idx < _slot_widgets.size():
		_slot_widgets[current_idx].play_nudge(dir)

func _on_empty_slot_rejected(slot_idx: int) -> void:
	if slot_idx >= 0 and slot_idx < _slot_widgets.size():
		_slot_widgets[slot_idx].play_empty_flash()

func _on_item_claimed(index: int, item: RadialItemData, was_stacked: bool, added_amount: int) -> void:
	if index >= 0 and index < _slot_widgets.size():
		_slot_widgets[index].setup_slot(index, item, _tex_active_frame, _tex_inactive_frame)
		_slot_widgets[index].play_claim_pop()
	var msg := "+%d %s" % [added_amount, item.display_name] if (was_stacked or added_amount > 1) else "+ %s" % item.display_name
	_show_claim_toast(msg, Color("#88ff99"))
	item_claimed.emit(index, item, was_stacked)

func _on_claim_failed(item: RadialItemData, reason: String) -> void:
	_show_claim_toast(reason, Color("#ff6b6b"))
	item_claim_failed.emit(item, reason)

func _show_claim_toast(text: String, col: Color) -> void:
	if not toast_label:
		return
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	toast_label.text = text
	toast_label.modulate = Color(col.r, col.g, col.b, 1.0)
	toast_label.position = Vector2(-240.0, -14.0)
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.1)
	_toast_tween.tween_property(toast_label, "modulate:a", 0.0, 0.4)

func _on_slot_state_changed(index: int, item: RadialItemData) -> void:
	if index >= 0 and index < _slot_widgets.size():
		_slot_widgets[index].setup_slot(index, item, _tex_active_frame, _tex_inactive_frame)

func _on_item_use_blocked(index: int, item: RadialItemData, reason: String) -> void:
	if index >= 0 and index < _slot_widgets.size():
		_slot_widgets[index].play_blocked_shake()
	item_activation_blocked.emit(index, item, reason)

func _on_item_used(index: int, item: RadialItemData) -> void:
	var accent := Color.WHITE
	match item.item_type:
		RadialItemData.ItemType.MELEE:
			accent = Color("#88e8ff")
			_execute_melee_item(item)
		RadialItemData.ItemType.RANGED:
			accent = Color("#ffd866")
			_execute_ranged_item(item)
		RadialItemData.ItemType.CONSUMABLE:
			accent = Color("#58f268")
			_execute_consumable_item(item)
		RadialItemData.ItemType.COOLDOWN:
			accent = Color("#ff8830")
			_execute_cooldown_item(item)
		RadialItemData.ItemType.TOGGLE:
			accent = Color("#ffdf58") if item.is_active else Color("#8a95a6")
			_execute_toggle_item(item)
	
	if index >= 0 and index < _slot_widgets.size():
		_slot_widgets[index].play_trigger_pulse(accent)
	item_activated.emit(index, item)

# ==============================================================================
# EKSEKUSI EFEK TIAP TIPE ITEM KE GAMEPLAY / PLAYER
# ==============================================================================

func _get_aim_direction() -> Vector2:
	if is_instance_valid(_target_player):
		if _target_player.has_method("get_facing_direction"):
			return _target_player.call("get_facing_direction")
		if "last_direction" in _target_player and _target_player.last_direction != Vector2.ZERO:
			return _target_player.last_direction.normalized()
	return Vector2.DOWN

func _execute_melee_item(_item: RadialItemData) -> void:
	if is_instance_valid(_target_player) and _target_player.has_method("attack"):
		_target_player.call("attack")

func _execute_ranged_item(item: RadialItemData) -> void:
	if not is_instance_valid(_target_player) or not _target_player.is_inside_tree():
		return
	var dir := _get_aim_direction()
	if _target_player.get_viewport():
		var to_mouse := _target_player.get_global_mouse_position() - _target_player.global_position
		if to_mouse.length() > 4.0:
			dir = to_mouse.normalized()
			if _target_player.has_method("set_facing_direction"):
				_target_player.call("set_facing_direction", dir)
	
	var proj := _ArrowProjectile.new()
	proj.global_position = _target_player.global_position + dir * 12.0
	proj.setup(dir, item.damage, _target_player)
	var parent_scene := _target_player.get_parent()
	if parent_scene:
		parent_scene.add_child(proj)

func _execute_consumable_item(item: RadialItemData) -> void:
	if not is_instance_valid(_target_player):
		return
	if item.id == "speed_potion" or item.speed_boost > 0.0:
		if _target_player.has_method("apply_speed_boost"):
			var boost := item.speed_boost if item.speed_boost > 0.0 else 80.0
			var dur := item.effect_duration if item.effect_duration > 0.0 else 5.0
			_target_player.call("apply_speed_boost", boost, dur)
	elif _target_player.has_method("heal"):
		_target_player.call("heal", item.heal_amount)

func _execute_cooldown_item(item: RadialItemData) -> void:
	if not is_instance_valid(_target_player) or not _target_player.is_inside_tree():
		return
	var dir := _get_aim_direction()
	var bomb := _PlacedBomb.new()
	bomb.global_position = _target_player.global_position + dir * 20.0
	bomb.setup(item.damage, _target_player, _tex_bomb)
	var parent_scene := _target_player.get_parent()
	if parent_scene:
		parent_scene.add_child(bomb)

func _execute_toggle_item(item: RadialItemData) -> void:
	_ensure_lantern_aura()
	if is_instance_valid(_lantern_aura_node):
		_lantern_aura_node.visible = item.is_active

func _ensure_lantern_aura() -> void:
	if not is_instance_valid(_target_player):
		return
	if is_instance_valid(_lantern_aura_node):
		return
	var existing := _target_player.get_node_or_null("LanternAura") as Node2D
	if existing:
		_lantern_aura_node = existing
		return
	var aura := _LanternAura.new()
	aura.name = "LanternAura"
	aura.visible = false
	aura.z_index = -1
	_target_player.add_child(aura)
	_lantern_aura_node = aura

# ==============================================================================
# NODE EFEK GAMEPLAY INTERNAL (PROYEKTIL BUSUR, BOM API, AURA LENTERA)
# ==============================================================================

class _ArrowProjectile extends Node2D:
	var direction: Vector2 = Vector2.RIGHT
	var speed: float = 300.0
	var damage: int = 12
	var shooter: Node2D = null
	var lifetime: float = 1.2

	func setup(p_dir: Vector2, p_dmg: int, p_shooter: Node2D) -> void:
		direction = p_dir.normalized() if p_dir != Vector2.ZERO else Vector2.RIGHT
		damage = p_dmg
		shooter = p_shooter
		rotation = direction.angle()
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _process(delta: float) -> void:
		global_position += direction * speed * delta
		lifetime -= delta
		if lifetime <= 0.0:
			queue_free()
			return
		if get_tree():
			for enemy in get_tree().get_nodes_in_group("enemy"):
				if is_instance_valid(enemy) and enemy is Node2D and enemy != shooter:
					if global_position.distance_to(enemy.global_position) <= 18.0:
						if enemy.has_method("take_damage"):
							enemy.call("take_damage", damage)
						queue_free()
						return

	func _draw() -> void:
		# Anak panah pixel-art tajam
		draw_rect(Rect2(-8, -2, 16, 4), Color("#111318"))
		draw_rect(Rect2(-6, -1, 10, 2), Color("#c27638"))
		draw_rect(Rect2(4, -2, 4, 4), Color("#e6f0ff"))
		draw_rect(Rect2(-8, -2, 3, 4), Color("#f44455"))

class _PlacedBomb extends Node2D:
	var damage: int = 30
	var owner_node: Node2D = null
	var icon_tex: Texture2D = null
	var fuse_time: float = 2.0
	var elapsed: float = 0.0
	var exploded: bool = false
	var blast_radius: float = 56.0

	func setup(p_dmg: int, p_owner: Node2D, p_tex: Texture2D) -> void:
		damage = p_dmg
		owner_node = p_owner
		icon_tex = p_tex
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _process(delta: float) -> void:
		elapsed += delta
		queue_redraw()
		if not exploded and elapsed >= fuse_time:
			exploded = true
			_detonate()
		elif exploded and elapsed >= fuse_time + 0.25:
			queue_free()

	func _detonate() -> void:
		if not get_tree():
			return
		for enemy in get_tree().get_nodes_in_group("enemy"):
			if is_instance_valid(enemy) and enemy is Node2D and enemy != owner_node:
				if global_position.distance_to(enemy.global_position) <= blast_radius:
					if enemy.has_method("take_damage"):
						enemy.call("take_damage", damage)

	func _draw() -> void:
		if not exploded:
			var pulse := 1.0 + sin(elapsed * 28.0) * 0.15
			var sz := Vector2(20, 20) * pulse
			if icon_tex:
				draw_texture_rect(icon_tex, Rect2(-sz * 0.5, sz), false)
			else:
				draw_circle(Vector2.ZERO, 8.0 * pulse, Color("#222730"))
		else:
			var t := clampf((elapsed - fuse_time) / 0.25, 0.0, 1.0)
			var r := lerpf(12.0, blast_radius, t)
			draw_circle(Vector2.ZERO, r, Color(1.0, 0.52, 0.12, (1.0 - t) * 0.45))
			draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, Color(1.0, 0.88, 0.35, 1.0 - t), 3.0)

class _LanternAura extends Node2D:
	var _t: float = 0.0

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _process(delta: float) -> void:
		if visible:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var pulse := 1.0 + sin(_t * 4.5) * 0.04
		var r_outer := 64.0 * pulse
		var r_mid := 42.0 * pulse
		var r_inner := 24.0 * pulse
		draw_circle(Vector2.ZERO, r_outer, Color(1.0, 0.78, 0.25, 0.10))
		draw_circle(Vector2.ZERO, r_mid, Color(1.0, 0.84, 0.35, 0.16))
		draw_circle(Vector2.ZERO, r_inner, Color(1.0, 0.92, 0.55, 0.22))
		draw_arc(Vector2.ZERO, r_outer, 0.0, TAU, 32, Color(1.0, 0.82, 0.30, 0.28), 1.5)

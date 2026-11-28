class_name RadialInventoryState
extends RefCounted

const SLOT_COUNT := 5

signal active_slot_changed(new_index: int, item: RadialItemData)
signal navigation_nudged(current_index: int, direction: int)
signal empty_slot_rejected(slot_index: int)
signal item_used(index: int, item: RadialItemData)
signal item_use_blocked(index: int, item: RadialItemData, reason: String)
signal slot_state_changed(index: int, item: RadialItemData)
signal slots_swapped(index_a: int, index_b: int)
signal item_claimed(index: int, item: RadialItemData, was_stacked: bool, added_amount: int)
signal claim_failed(item: RadialItemData, reason: String)

var slots: Array[RadialItemData] = []
var active_index: int = 0

func setup_initial_state(sword_icon: Texture2D = null) -> void:
	slots.clear()
	slots.resize(SLOT_COUNT)
	# Slot 1 (Index 0) terisi Pedang Besi bawaan; Slot 2-5 kosong (null)
	var sword := RadialItemData.create(
		"sword", "Pedang Besi", RadialItemData.ItemType.MELEE,
		sword_icon, -1, 0.0, 15, 0
	)
	sword.unlocked = true
	slots[0] = sword
	for i in range(1, SLOT_COUNT):
		slots[i] = null
	active_index = 0

func get_slot_count() -> int:
	return slots.size()

func get_item(index: int) -> RadialItemData:
	if index < 0 or index >= slots.size():
		return null
	return slots[index]

func get_active_item() -> RadialItemData:
	return get_item(active_index)

func is_slot_unlocked(index: int) -> bool:
	if index < 0 or index >= slots.size():
		return false
	return slots[index] != null and slots[index].unlocked

func get_unlocked_count() -> int:
	var c := 0
	for s in slots:
		if s != null and s.unlocked:
			c += 1
	return c

func find_first_empty_slot() -> int:
	for i in range(slots.size()):
		if slots[i] == null:
			return i
	return -1

func get_empty_slot_indices() -> Array[int]:
	var empty_indices: Array[int] = []
	for i in range(slots.size()):
		if slots[i] == null:
			empty_indices.append(i)
	return empty_indices

func find_random_empty_slot() -> int:
	var empty_indices := get_empty_slot_indices()
	if empty_indices.is_empty():
		return -1
	return empty_indices[randi() % empty_indices.size()]

func find_nearest_available_slot(from_index: int) -> int:
	var n := slots.size()
	for offset in range(1, n):
		var left := from_index - offset
		if left >= 0 and is_slot_unlocked(left):
			return left
		var right := from_index + offset
		if right < n and is_slot_unlocked(right):
			return right
	if is_slot_unlocked(0):
		return 0
	return -1

func find_stackable_slot(item_id: String) -> int:
	for i in range(slots.size()):
		var s := slots[i]
		if s != null and s.unlocked and s.id == item_id and (s.item_type == RadialItemData.ItemType.CONSUMABLE or s.count >= 0):
			return i
	return -1

func is_sword_item(item: RadialItemData) -> bool:
	if item == null:
		return false
	return item.id == "sword" or item.id == "mighty_sword" or item.item_type == RadialItemData.ItemType.MELEE

func find_sword_slot() -> int:
	if active_index >= 0 and active_index < slots.size() and is_sword_item(slots[active_index]):
		return active_index
	for i in range(slots.size()):
		if is_sword_item(slots[i]):
			return i
	return -1

func cycle_slot(step: int) -> void:
	var n := slots.size()
	if n == 0 or step == 0:
		return
	if get_unlocked_count() <= 1:
		navigation_nudged.emit(active_index, 1 if step > 0 else -1)
		return
	
	var dir := 1 if step > 0 else -1
	var candidate := active_index
	for _attempt in range(n):
		candidate = ((candidate + dir) % n + n) % n
		if is_slot_unlocked(candidate):
			if candidate != active_index:
				active_index = candidate
				active_slot_changed.emit(active_index, get_active_item())
			return

func select_slot(index: int) -> void:
	var n := slots.size()
	if index < 0 or index >= n:
		return
	if not is_slot_unlocked(index):
		empty_slot_rejected.emit(index)
		return
	if index == active_index:
		return
	active_index = index
	active_slot_changed.emit(active_index, get_active_item())

## Alias camelCase sesuai spesifikasi claimItem(itemData)
func claimItem(item_data: RadialItemData, auto_focus: bool = false) -> bool:
	return claim_item(item_data, auto_focus)

func claim_item(item_data: RadialItemData, auto_focus: bool = false) -> bool:
	return claim_item_amount(item_data, auto_focus) > 0

## Mengembalikan jumlah item yang berhasil ditambahkan ke slot (0 jika ditolak / penuh)
## Mendukung partial pickup: jika sisa ruang < pickup_amount, hanya mengisi sampai max_count
func claim_item_amount(item_data: RadialItemData, auto_focus: bool = false) -> int:
	if item_data == null:
		return 0
	
	# 1. Jika mengambil sword biasa atau mighty_sword, hapus/gantikan sword lama di slot yang sama (cegah duplicate sword)
	if is_sword_item(item_data):
		var sword_idx := find_sword_slot()
		if sword_idx >= 0:
			for i in range(slots.size()):
				if i != sword_idx and is_sword_item(slots[i]):
					slots[i] = null
					slot_state_changed.emit(i, null)
			var replaced_sword := item_data.duplicate_item()
			replaced_sword.unlocked = true
			slots[sword_idx] = replaced_sword
			slot_state_changed.emit(sword_idx, replaced_sword)
			item_claimed.emit(sword_idx, replaced_sword, false, 1)
			if sword_idx == active_index:
				active_slot_changed.emit(active_index, replaced_sword)
			elif auto_focus or get_active_item() == null:
				select_slot(sword_idx)
			return 1
	
	# 2. Jika item bertipe stackable/consumable (atau memiliki jumlah terbatas) & sudah ada di slot, tambah hingga batas max_count
	if item_data.item_type == RadialItemData.ItemType.CONSUMABLE or item_data.count > 0:
		var stack_idx := find_stackable_slot(item_data.id)
		if stack_idx >= 0:
			var existing := slots[stack_idx]
			var limit := mini(existing.max_count, item_data.max_count) if item_data.max_count > 0 else existing.max_count
			if existing.count >= limit:
				claim_failed.emit(item_data, "Max %d / Penuh" % limit)
				return 0
			var want := maxi(1, item_data.count)
			var space := limit - existing.count
			var added := mini(want, space)
			existing.count += added
			slot_state_changed.emit(stack_idx, existing)
			item_claimed.emit(stack_idx, existing, true, added)
			if (auto_focus or get_active_item() == null) and stack_idx != active_index:
				select_slot(stack_idx)
			return added
	
	# 2. Kumpulkan semua slot kosong dan pilih satu secara acak (random auto-assign)
	var empty_idx := find_random_empty_slot()
	if empty_idx == -1:
		claim_failed.emit(item_data, "Slot Penuh")
		return 0
	
	var new_item := item_data.duplicate_item()
	var added_initial := 1
	if new_item.item_type == RadialItemData.ItemType.CONSUMABLE or new_item.count > 0:
		var want := maxi(1, new_item.count)
		added_initial = mini(want, new_item.max_count)
		new_item.count = added_initial
	
	slots[empty_idx] = new_item
	slot_state_changed.emit(empty_idx, new_item)
	item_claimed.emit(empty_idx, new_item, false, added_initial)
	if auto_focus or get_active_item() == null:
		select_slot(empty_idx)
	return added_initial

func swap_slots(index_a: int, index_b: int) -> bool:
	var n := slots.size()
	if index_a < 0 or index_a >= n or index_b < 0 or index_b >= n or index_a == index_b:
		return false
	if slots[index_a] == null and slots[index_b] == null:
		return false
	
	var temp := slots[index_a]
	slots[index_a] = slots[index_b]
	slots[index_b] = temp
	
	slot_state_changed.emit(index_a, slots[index_a])
	slot_state_changed.emit(index_b, slots[index_b])
	slots_swapped.emit(index_a, index_b)
	
	if active_index == index_a or active_index == index_b:
		if slots[active_index] == null:
			var other_idx := index_b if active_index == index_a else index_a
			if slots[other_idx] != null and slots[other_idx].unlocked:
				active_index = other_idx
			else:
				var fallback := find_nearest_available_slot(active_index)
				if fallback >= 0:
					active_index = fallback
		active_slot_changed.emit(active_index, get_active_item())
	return true

func use_active_item() -> bool:
	var item := get_active_item()
	if item == null or not item.unlocked:
		return false
	
	if item.is_on_cooldown():
		item_use_blocked.emit(active_index, item, "cooldown")
		return false
	
	if item.is_depleted():
		item_use_blocked.emit(active_index, item, "depleted")
		return false
	
	match item.item_type:
		RadialItemData.ItemType.MELEE:
			if item.cooldown_duration > 0.0:
				item.cooldown_remaining = item.cooldown_duration
			slot_state_changed.emit(active_index, item)
			item_used.emit(active_index, item)
			return true
			
		RadialItemData.ItemType.RANGED:
			if item.cooldown_duration > 0.0:
				item.cooldown_remaining = item.cooldown_duration
			slot_state_changed.emit(active_index, item)
			item_used.emit(active_index, item)
			return true
			
		RadialItemData.ItemType.CONSUMABLE:
			var used_idx := active_index
			item.count = maxi(0, item.count - 1)
			if item.cooldown_duration > 0.0:
				item.cooldown_remaining = item.cooldown_duration
			item_used.emit(used_idx, item)
			if item.count < 1:
				slots[used_idx] = null
				slot_state_changed.emit(used_idx, null)
				var next_idx := find_nearest_available_slot(used_idx)
				if next_idx >= 0:
					active_index = next_idx
					active_slot_changed.emit(active_index, get_active_item())
			else:
				slot_state_changed.emit(used_idx, item)
			return true
			
		RadialItemData.ItemType.COOLDOWN:
			var cd_idx := active_index
			if item.count > 0:
				item.count = maxi(0, item.count - 1)
				if item.cooldown_duration > 0.0:
					item.cooldown_remaining = item.cooldown_duration
				item_used.emit(cd_idx, item)
				if item.count < 1:
					slots[cd_idx] = null
					slot_state_changed.emit(cd_idx, null)
					var next_cd_idx := find_nearest_available_slot(cd_idx)
					if next_cd_idx >= 0:
						active_index = next_cd_idx
						active_slot_changed.emit(active_index, get_active_item())
				else:
					slot_state_changed.emit(cd_idx, item)
			else:
				item.cooldown_remaining = maxf(0.1, item.cooldown_duration)
				slot_state_changed.emit(cd_idx, item)
				item_used.emit(cd_idx, item)
			return true
			
		RadialItemData.ItemType.TOGGLE:
			item.is_active = not item.is_active
			slot_state_changed.emit(active_index, item)
			item_used.emit(active_index, item)
			return true
			
	return false

func tick_cooldowns(delta: float) -> void:
	if delta <= 0.0:
		return
	for i in range(slots.size()):
		var item := slots[i]
		if item != null and item.cooldown_remaining > 0.0:
			item.cooldown_remaining = maxf(0.0, item.cooldown_remaining - delta)
			slot_state_changed.emit(i, item)

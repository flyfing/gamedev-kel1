extends Node

## Menyimpan state tiap map per sesi (berdasarkan map_key -> Dictionary)
## Struktur per map:
## {
##   "collected_items": Dictionary[String, bool],
##   "defeated_enemies": Dictionary[String, bool],
##   "initial_items": Array[String],
##   "initial_enemies": Array[String],
##   "flags": Dictionary
## }
var _map_states: Dictionary = {}
var _saved_inventory_slots: Array[RadialItemData] = []
var _saved_active_slot: int = 0
var _has_saved_inventory: bool = false

var _has_saved_checkpoint: bool = false
var _saved_checkpoint_scene: String = ""
var _saved_checkpoint_pos: Vector2 = Vector2.ZERO
var _saved_checkpoint_dir: Vector2 = Vector2.DOWN
var _saved_checkpoint_hp: int = -1
var _pending_checkpoint_restore: bool = false

func get_map_key(map_root: Node) -> String:
	if map_root == null:
		return ""
	if "map_id" in map_root:
		var custom_id := String(map_root.get("map_id")).strip_edges()
		if not custom_id.is_empty():
			return custom_id
	if not map_root.scene_file_path.is_empty():
		return map_root.scene_file_path
	return String(map_root.name)

func get_entity_id(node: Node, map_root: Node = null) -> String:
	if node == null:
		return ""
	if "entity_id" in node:
		var custom_id := String(node.get("entity_id")).strip_edges()
		if not custom_id.is_empty():
			return custom_id
	var root_node := map_root
	if root_node == null and get_tree():
		root_node = get_tree().current_scene
	if root_node != null and root_node.is_ancestor_of(node):
		return String(root_node.get_path_to(node))
	if node.is_inside_tree():
		return String(node.get_path())
	return String(node.name)

func _ensure_map_entry(map_key: String) -> Dictionary:
	if not _map_states.has(map_key):
		_map_states[map_key] = {
			"collected_items": {},
			"defeated_enemies": {},
			"initial_items": [],
			"initial_enemies": [],
			"flags": {}
		}
	return _map_states[map_key]

func has_map_state(map_key: String) -> bool:
	return _map_states.has(map_key)

func mark_item_collected(item_node: Node, map_root: Node = null) -> void:
	if item_node == null:
		return
	var root_node := map_root if map_root != null else (get_tree().current_scene if get_tree() else null)
	var map_key := get_map_key(root_node)
	if map_key.is_empty():
		return
	var eid := get_entity_id(item_node, root_node)
	if eid.is_empty():
		return
	var entry := _ensure_map_entry(map_key)
	entry["collected_items"][eid] = true

func mark_enemy_defeated(enemy_node: Node, map_root: Node = null) -> void:
	if enemy_node == null:
		return
	var root_node := map_root if map_root != null else (get_tree().current_scene if get_tree() else null)
	var map_key := get_map_key(root_node)
	if map_key.is_empty():
		return
	var eid := get_entity_id(enemy_node, root_node)
	if eid.is_empty():
		return
	var entry := _ensure_map_entry(map_key)
	entry["defeated_enemies"][eid] = true

func set_map_flag(map_key: String, flag_name: String, value: Variant) -> void:
	if map_key.is_empty() or flag_name.is_empty():
		return
	var entry := _ensure_map_entry(map_key)
	entry["flags"][flag_name] = value

func get_map_flag(map_key: String, flag_name: String, default_value: Variant = null) -> Variant:
	if not _map_states.has(map_key):
		return default_value
	var flags: Dictionary = _map_states[map_key].get("flags", {})
	return flags.get(flag_name, default_value)

func has_saved_inventory() -> bool:
	return _has_saved_inventory

func save_player_inventory(map_root: Node) -> void:
	if map_root == null or not is_instance_valid(map_root):
		return
	var radial := map_root.find_child("RadialItemBarUI", true, false) as RadialItemBarUI
	if radial == null or radial.inventory_state == null:
		return
	_saved_inventory_slots.clear()
	for s in radial.inventory_state.slots:
		if s != null:
			_saved_inventory_slots.append(s.duplicate_item())
		else:
			_saved_inventory_slots.append(null)
	_saved_active_slot = radial.inventory_state.active_index
	_has_saved_inventory = true

func apply_player_inventory(radial: RadialItemBarUI) -> bool:
	if not _has_saved_inventory or radial == null or radial.inventory_state == null:
		return false
	var restored: Array[RadialItemData] = []
	for s in _saved_inventory_slots:
		if s != null:
			restored.append(s.duplicate_item())
		else:
			restored.append(null)
	radial.inventory_state.slots = restored
	var count := restored.size()
	if count > 0:
		radial.inventory_state.active_index = clampi(_saved_active_slot, 0, count - 1)
	else:
		radial.inventory_state.active_index = 0
	return true

func has_saved_checkpoint() -> bool:
	return _has_saved_checkpoint and not _saved_checkpoint_scene.is_empty()

func get_checkpoint_scene() -> String:
	return _saved_checkpoint_scene

func get_checkpoint_position() -> Vector2:
	return _saved_checkpoint_pos

func save_checkpoint(map_root: Node, player_node: Node = null) -> void:
	if map_root == null or not is_instance_valid(map_root):
		return
	var scene_path := map_root.scene_file_path.strip_edges()
	if scene_path.is_empty():
		return
	var resolved_player: Node2D = player_node as Node2D
	if resolved_player == null or not is_instance_valid(resolved_player):
		resolved_player = map_root.find_child("Player", true, false) as Node2D
	if (resolved_player == null or not is_instance_valid(resolved_player)) and get_tree():
		resolved_player = get_tree().get_first_node_in_group("player") as Node2D
	if resolved_player == null or not is_instance_valid(resolved_player):
		return
	if "current_health" in resolved_player and int(resolved_player.get("current_health")) <= 0:
		return
	
	_saved_checkpoint_scene = scene_path
	_saved_checkpoint_pos = resolved_player.global_position
	if "last_direction" in resolved_player:
		var dir_val: Variant = resolved_player.get("last_direction")
		if dir_val is Vector2 and (dir_val as Vector2) != Vector2.ZERO:
			_saved_checkpoint_dir = dir_val as Vector2
	if "current_health" in resolved_player:
		_saved_checkpoint_hp = int(resolved_player.get("current_health"))
	_has_saved_checkpoint = true
	save_map_state(map_root)

func prepare_checkpoint_restore() -> void:
	_pending_checkpoint_restore = has_saved_checkpoint()

func apply_pending_checkpoint_to_player(player_node: Node2D) -> bool:
	if not _pending_checkpoint_restore or not has_saved_checkpoint():
		return false
	_pending_checkpoint_restore = false
	if player_node == null or not is_instance_valid(player_node):
		return false
	player_node.global_position = _saved_checkpoint_pos
	if _saved_checkpoint_dir != Vector2.ZERO and player_node.has_method("set_facing_direction"):
		player_node.call("set_facing_direction", _saved_checkpoint_dir)
	if _saved_checkpoint_hp > 0 and player_node.has_method("restore_saved_health"):
		player_node.call("restore_saved_health", _saved_checkpoint_hp)
	return true

func clear_checkpoint() -> void:
	_has_saved_checkpoint = false
	_saved_checkpoint_scene = ""
	_saved_checkpoint_pos = Vector2.ZERO
	_saved_checkpoint_dir = Vector2.DOWN
	_saved_checkpoint_hp = -1
	_pending_checkpoint_restore = false

func _is_gameplay_map(map_root: Node) -> bool:
	if map_root == null or not is_instance_valid(map_root):
		return false
	if map_root.find_child("Player", true, false) != null:
		return true
	var players := _get_nodes_in_group_under(map_root, "player")
	return not players.is_empty()

## Dipanggil sebelum keluar dari map saat ini (melalui Transition / SceneManager)
func save_map_state(map_root: Node) -> void:
	if not _is_gameplay_map(map_root):
		return
	save_player_inventory(map_root)
	var map_key := get_map_key(map_root)
	if map_key.is_empty():
		return
	var entry := _ensure_map_entry(map_key)
	var collected: Dictionary = entry["collected_items"]
	var defeated: Dictionary = entry["defeated_enemies"]
	
	# Cek item yang masih ada di map; item awal yang sudah hilang otomatis ditandai terambil
	var current_item_ids: Dictionary = {}
	for node in _get_nodes_in_group_under(map_root, "item_pickup"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if "respawn_on_pickup" in node and bool(node.get("respawn_on_pickup")):
			continue
		var eid := get_entity_id(node, map_root)
		if not eid.is_empty():
			current_item_ids[eid] = true
	for initial_eid in entry["initial_items"]:
		if not current_item_ids.has(initial_eid):
			collected[initial_eid] = true
	
	# Cek monster yang masih ada di map; monster awal yang hilang/mati otomatis ditandai kalah
	var current_enemy_ids: Dictionary = {}
	for node in _get_nodes_in_group_under(map_root, "enemy"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var eid := get_entity_id(node, map_root)
		if eid.is_empty():
			continue
		if "is_dead" in node and bool(node.get("is_dead")):
			defeated[eid] = true
		else:
			current_enemy_ids[eid] = true
	for initial_eid in entry["initial_enemies"]:
		if not current_enemy_ids.has(initial_eid):
			defeated[initial_eid] = true
	
	var boss_mgr := map_root.find_child("BossFightManager", true, false)
	if boss_mgr and boss_mgr.has_method("save_boss_state_to_flags"):
		boss_mgr.call("save_boss_state_to_flags", self, map_key)

## Dipanggil setelah map baru dimuat (melalui Transition / SceneManager)
func apply_map_state(map_root: Node) -> void:
	if not _is_gameplay_map(map_root):
		return
	var map_key := get_map_key(map_root)
	if map_key.is_empty():
		return
	
	# Kunjungan pertama: catat daftar entitas awal dan biarkan semua muncul normal
	if not _map_states.has(map_key):
		var entry := _ensure_map_entry(map_key)
		var init_items: Array = entry["initial_items"]
		var init_enemies: Array = entry["initial_enemies"]
		for node in _get_nodes_in_group_under(map_root, "item_pickup"):
			if "respawn_on_pickup" in node and bool(node.get("respawn_on_pickup")):
				continue
			var eid := get_entity_id(node, map_root)
			if not eid.is_empty() and not init_items.has(eid):
				init_items.append(eid)
		for node in _get_nodes_in_group_under(map_root, "enemy"):
			var eid := get_entity_id(node, map_root)
			if not eid.is_empty() and not init_enemies.has(eid):
				init_enemies.append(eid)
		return
	
	# Kunjungan ulang: hapus item yang sudah diambil & monster yang sudah dikalahkan
	var state: Dictionary = _map_states[map_key]
	var collected: Dictionary = state["collected_items"]
	var defeated: Dictionary = state["defeated_enemies"]
	
	for node in _get_nodes_in_group_under(map_root, "item_pickup"):
		if "respawn_on_pickup" in node and bool(node.get("respawn_on_pickup")):
			continue
		var eid := get_entity_id(node, map_root)
		if collected.has(eid):
			if node is CanvasItem:
				(node as CanvasItem).visible = false
			if node is Area2D:
				node.set_deferred("monitoring", false)
				node.set_deferred("monitorable", false)
			node.queue_free()
	
	for node in _get_nodes_in_group_under(map_root, "enemy"):
		var eid := get_entity_id(node, map_root)
		if defeated.has(eid):
			if node is CanvasItem:
				(node as CanvasItem).visible = false
			node.set_physics_process(false)
			node.set_process(false)
			node.queue_free()
	
	var boss_mgr := map_root.find_child("BossFightManager", true, false)
	if boss_mgr and boss_mgr.has_method("restore_boss_state_from_flags"):
		boss_mgr.call("restore_boss_state_from_flags", self, map_key)

func _get_nodes_in_group_under(root_node: Node, group_name: String) -> Array[Node]:
	var result: Array[Node] = []
	if not get_tree():
		return result
	for node in get_tree().get_nodes_in_group(group_name):
		if is_instance_valid(node) and (node == root_node or root_node.is_ancestor_of(node)):
			result.append(node)
	return result

func reset_map_state(map_key: String) -> void:
	_map_states.erase(map_key)
	var target_base := map_key.get_file().get_basename().to_lower()
	if target_base.is_empty():
		return
	var keys_to_erase: Array[String] = []
	for key in _map_states.keys():
		var key_str := String(key)
		if key_str.get_file().get_basename().to_lower() == target_base:
			keys_to_erase.append(key_str)
	for key_str in keys_to_erase:
		_map_states.erase(key_str)

func reset_all_states() -> void:
	_map_states.clear()
	_saved_inventory_slots.clear()
	_saved_active_slot = 0
	_has_saved_inventory = false
	clear_checkpoint()

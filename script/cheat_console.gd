extends CanvasLayer

var is_open: bool = false

var _root_control: Control
var _dim_backdrop: ColorRect
var _toggle_button: Button
var _console_container: CenterContainer
var _panel: PanelContainer
var _input_field: LineEdit
var _is_animating: bool = false
var _locked_player: Node = null
var _player_was_locked: bool = false

const SCENE_MAP := {
	"1": "res://scenes/area1.tscn",
	"area1": "res://scenes/area1.tscn",
	"1b": "res://scenes/area1b.tscn",
	"area1b": "res://scenes/area1b.tscn",
	"2": "res://scenes/area2.tscn",
	"area2": "res://scenes/area2.tscn",
	"3": "res://scenes/area3.tscn",
	"area3": "res://scenes/area3.tscn",
	"4": "res://scenes/area4.tscn",
	"area4": "res://scenes/area4.tscn",
	"5": "res://scenes/area5.tscn",
	"area5": "res://scenes/area5.tscn",
	"boss": "res://scenes/boss_fight.tscn",
	"bossfight": "res://scenes/boss_fight.tscn",
	"boss_fight": "res://scenes/boss_fight.tscn",
	"homescreen": "res://scenes/homescreen.tscn",
	"menu": "res://scenes/homescreen.tscn",
	"mainmenu": "res://scenes/homescreen.tscn",
	"prototype": "res://scenes/prototype_map.tscn",
	"prototypemap": "res://scenes/prototype_map.tscn",
	"prototype_map": "res://scenes/prototype_map.tscn"
}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 125
	_build_ui()
	_close_console(false)
	_sync_cheat_enabled()
	var gs := get_node_or_null("/root/GameSettings")
	if gs and gs.has_signal("settings_changed") and not gs.settings_changed.is_connected(_sync_cheat_enabled):
		gs.settings_changed.connect(_sync_cheat_enabled)

func _is_cheat_enabled() -> bool:
	var gs := get_node_or_null("/root/GameSettings")
	return gs != null and bool(gs.get("cheat_enabled"))

func _sync_cheat_enabled() -> void:
	var enabled := _is_cheat_enabled()
	if _toggle_button:
		_toggle_button.visible = enabled
	if not enabled and is_open:
		_close_console(false)

func _build_ui() -> void:
	var font_bold := SystemFont.new()
	font_bold.font_names = PackedStringArray(["Fredoka", "Nunito", "Arial Rounded MT Bold", "Segoe UI Black", "Sans-Serif"])
	font_bold.font_weight = 900
	font_bold.antialiasing = TextServer.FONT_ANTIALIASING_GRAY

	_root_control = Control.new()
	_root_control.name = "CheatRoot"
	_root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_control)

	# Backdrop transparan saat input terbuka (klik di luar untuk menutup)
	_dim_backdrop = ColorRect.new()
	_dim_backdrop.name = "DimBackdrop"
	_dim_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim_backdrop.color = Color(0.0, 0.0, 0.0, 0.25)
	_dim_backdrop.visible = false
	_dim_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_close_console(true)
	)
	_root_control.add_child(_dim_backdrop)

	# 1. Tombol Command (`) di pojok kiri bawah layar
	_toggle_button = Button.new()
	_toggle_button.name = "CheatToggleButton"
	_toggle_button.text = "`"
	_toggle_button.custom_minimum_size = Vector2(42, 42)
	_toggle_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_toggle_button.offset_left = 20.0
	_toggle_button.offset_top = -62.0
	_toggle_button.offset_right = 62.0
	_toggle_button.offset_bottom = -20.0
	_toggle_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_toggle_button.focus_mode = Control.FOCUS_NONE

	var btn_style := StyleBoxFlat.new()
	btn_style.bg_color = Color(0.24, 0.14, 0.07, 0.92)
	btn_style.border_color = Color(0.12, 0.07, 0.035, 1.0)
	btn_style.border_width_left = 3
	btn_style.border_width_top = 3
	btn_style.border_width_right = 3
	btn_style.border_width_bottom = 5
	btn_style.corner_radius_top_left = 10
	btn_style.corner_radius_top_right = 10
	btn_style.corner_radius_bottom_right = 10
	btn_style.corner_radius_bottom_left = 10
	btn_style.shadow_color = Color(0, 0, 0, 0.35)
	btn_style.shadow_size = 4
	btn_style.shadow_offset = Vector2(0, 2)

	var btn_hover := btn_style.duplicate() as StyleBoxFlat
	btn_hover.bg_color = Color(0.35, 0.21, 0.11, 0.98)
	btn_hover.border_color = Color(1.0, 0.82, 0.36, 1.0)

	var btn_pressed := btn_style.duplicate() as StyleBoxFlat
	btn_pressed.bg_color = Color(0.18, 0.10, 0.05, 1.0)
	btn_pressed.border_width_bottom = 3

	_toggle_button.add_theme_stylebox_override("normal", btn_style)
	_toggle_button.add_theme_stylebox_override("hover", btn_hover)
	_toggle_button.add_theme_stylebox_override("pressed", btn_pressed)
	_toggle_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_toggle_button.add_theme_font_override("font", font_bold)
	_toggle_button.add_theme_font_size_override("font_size", 22)
	_toggle_button.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	_toggle_button.add_theme_color_override("font_outline_color", Color(0.12, 0.07, 0.035, 1.0))
	_toggle_button.add_theme_constant_override("outline_size", 4)
	_toggle_button.pressed.connect(toggle_console)
	_root_control.add_child(_toggle_button)

	# 2. Kotak Input Area Saja (Minimalis, tanpa teks contoh/shortcut)
	_console_container = CenterContainer.new()
	_console_container.name = "ConsoleContainer"
	_console_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_console_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(_console_container)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(380, 0)

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.24, 0.13, 0.06, 0.98)
	panel_style.border_color = Color(0.12, 0.07, 0.035, 1.0)
	panel_style.border_width_left = 4
	panel_style.border_width_top = 4
	panel_style.border_width_right = 4
	panel_style.border_width_bottom = 7
	panel_style.corner_radius_top_left = 14
	panel_style.corner_radius_top_right = 14
	panel_style.corner_radius_bottom_right = 14
	panel_style.corner_radius_bottom_left = 14
	panel_style.shadow_color = Color(0, 0, 0, 0.55)
	panel_style.shadow_size = 14
	panel_style.shadow_offset = Vector2(0, 5)
	_panel.add_theme_stylebox_override("panel", panel_style)
	_console_container.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_panel.add_child(margin)

	_input_field = LineEdit.new()
	_input_field.placeholder_text = "Command..."
	_input_field.custom_minimum_size = Vector2(360, 40)
	_input_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var input_style := StyleBoxFlat.new()
	input_style.bg_color = Color(0.11, 0.06, 0.03, 0.98)
	input_style.border_color = Color(0.45, 0.30, 0.18, 1.0)
	input_style.border_width_left = 2
	input_style.border_width_top = 2
	input_style.border_width_right = 2
	input_style.border_width_bottom = 2
	input_style.corner_radius_top_left = 8
	input_style.corner_radius_top_right = 8
	input_style.corner_radius_bottom_right = 8
	input_style.corner_radius_bottom_left = 8
	input_style.content_margin_left = 12
	input_style.content_margin_right = 12
	_input_field.add_theme_stylebox_override("normal", input_style)

	var input_focus := input_style.duplicate() as StyleBoxFlat
	input_focus.border_color = Color(1.0, 0.82, 0.35, 1.0)
	_input_field.add_theme_stylebox_override("focus", input_focus)
	_input_field.add_theme_color_override("font_color", Color.WHITE)
	_input_field.text_changed.connect(_on_input_text_changed)
	_input_field.text_submitted.connect(_on_command_submitted)
	margin.add_child(_input_field)

func _on_input_text_changed(new_text: String) -> void:
	if new_text.contains("`") or new_text.contains("~"):
		var cleaned := new_text.replace("`", "").replace("~", "")
		_input_field.text = cleaned
		_input_field.caret_column = cleaned.length()

func _input(event: InputEvent) -> void:
	if not _is_cheat_enabled():
		return
	if not (event is InputEventKey and event.is_pressed() and not event.is_echo()):
		return
	var key_event := event as InputEventKey

	# Tombol Backtick / Tilde (`) di keyboard
	var is_backtick := (
		key_event.keycode == KEY_QUOTELEFT
		or key_event.physical_keycode == KEY_QUOTELEFT
		or key_event.unicode == 96
		or key_event.unicode == 126
	)
	if is_backtick:
		var vp := get_viewport()
		if vp:
			vp.set_input_as_handled()
		toggle_console()
		return

	if is_open and key_event.keycode == KEY_ESCAPE:
		var vp := get_viewport()
		if vp:
			vp.set_input_as_handled()
		_close_console(true)

func toggle_console() -> void:
	if not _is_cheat_enabled():
		return
	if is_open:
		_close_console(true)
	else:
		_open_console()

func _set_player_typing_lock(locked: bool) -> void:
	if locked:
		var tree := get_tree()
		if not tree:
			return
		var p := tree.get_first_node_in_group("player")
		if p and "is_input_locked" in p:
			_locked_player = p
			_player_was_locked = bool(p.get("is_input_locked"))
			p.set("is_input_locked", true)
			if "velocity" in p:
				p.set("velocity", Vector2.ZERO)
	else:
		if is_instance_valid(_locked_player) and "is_input_locked" in _locked_player:
			_locked_player.set("is_input_locked", _player_was_locked)
		_locked_player = null
		_player_was_locked = false

func _open_console() -> void:
	if _is_animating or not _is_cheat_enabled():
		return
	var sm := get_node_or_null("/root/SceneManager")
	if sm and sm.get("is_transitioning") == true:
		return
	is_open = true
	_set_player_typing_lock(true)
	_dim_backdrop.visible = true
	_console_container.visible = true
	_panel.pivot_offset = _panel.get_combined_minimum_size() * 0.5
	_panel.scale = Vector2(0.92, 0.92)
	_panel.modulate.a = 0.0

	var tw := create_tween().set_parallel(true)
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.12)

	_input_field.text = ""
	_input_field.call_deferred("grab_focus")

func _close_console(animated: bool = true) -> void:
	_set_player_typing_lock(false)
	if not is_open and not _console_container.visible:
		return
	is_open = false
	if _input_field and _input_field.has_focus():
		_input_field.release_focus()
	_dim_backdrop.visible = false
	if animated and is_inside_tree():
		_is_animating = true
		var tw := create_tween().set_parallel(true)
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(_panel, "scale", Vector2(0.92, 0.92), 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(_panel, "modulate:a", 0.0, 0.1)
		await tw.finished
		_is_animating = false
	if not is_open:
		_console_container.visible = false

func _on_command_submitted(command_text: String) -> void:
	var raw := command_text.replace("`", "").replace("~", "").strip_edges()
	if raw.is_empty():
		_close_console(true)
		return
	execute_command(raw)

func execute_command(cmd: String) -> void:
	var clean := cmd.replace("`", "").replace("~", "").strip_edges()
	var lower := clean.to_lower()

	# 1. Teleport command: .tp <target> atau tp <target>
	if lower == ".tp" or lower == "tp" or lower.begins_with(".tp ") or lower.begins_with("tp "):
		var prefix_len := 3 if lower.begins_with(".tp") else 2
		var target_arg := lower.substr(prefix_len).strip_edges()
		if not target_arg.is_empty():
			_execute_teleport(target_arg)
		return

	# 2. Heal command: .heal
	if lower == ".heal" or lower == "heal":
		var player := get_tree().get_first_node_in_group("player") as Player
		if player:
			var max_hp: int = int(player.get("max_health")) if "max_health" in player else 100
			if player.has_method("restore_saved_health"):
				player.call("restore_saved_health", max_hp)
			else:
				player.set("current_health", max_hp)
				if player.has_signal("health_changed"):
					player.health_changed.emit(max_hp, max_hp)
		_close_console(true)
		return

	# 3. God mode toggle: .god
	if lower == ".god" or lower == "god":
		var player := get_tree().get_first_node_in_group("player")
		if player and "is_invulnerable" in player:
			var inv: bool = bool(player.get("is_invulnerable"))
			player.set("is_invulnerable", not inv)
		_close_console(true)
		return

	# 4. Give command: .give (potion) (value) - hanya bisa speed potion dan health potion
	if lower == ".give" or lower == "give" or lower.begins_with(".give ") or lower.begins_with("give "):
		var prefix_len := 5 if lower.begins_with(".give") else 4
		var give_arg := clean.substr(prefix_len).strip_edges()
		_parse_give_command(give_arg)
		return

	_close_console(true)

func _parse_give_command(raw_arg: String) -> void:
	var clean := raw_arg.replace("(", " ").replace(")", " ").strip_edges()
	if clean.is_empty():
		_close_console(true)
		return

	var tokens: Array[String] = []
	for part in clean.split(" ", false):
		var p := part.strip_edges()
		if not p.is_empty():
			tokens.append(p)

	if tokens.is_empty():
		_close_console(true)
		return

	var value := 1
	var potion_tokens: Array[String] = []

	# Cek apakah token terakhir adalah angka (format: .give (potion) (value))
	if tokens.size() >= 2 and tokens[-1].is_valid_int():
		value = tokens[-1].to_int()
		potion_tokens = tokens.slice(0, tokens.size() - 1)
	elif tokens[0].is_valid_int() and tokens.size() >= 2:
		# Format terbalik yang mungkin diketik: .give 5 health
		value = tokens[0].to_int()
		potion_tokens = tokens.slice(1)
	else:
		# Default value = 1 jika tidak diisi
		potion_tokens = tokens.duplicate()
		value = 1

	value = maxi(1, value)

	var potion_raw := "".join(potion_tokens).to_lower().replace("_", "").replace("-", "")

	# Filter ketat: Cuma bisa speed potion dan health potion
	var resolved_id := ""
	match potion_raw:
		"health", "heal", "hp", "healthpotion", "healpotion", "potion":
			resolved_id = "heal_potion"
		"speed", "spd", "speedpotion", "spdpotion":
			resolved_id = "speed_potion"
		_:
			# Item lain tidak diizinkan!
			_close_console(true)
			return

	_execute_give(resolved_id, value)

func _execute_give(item_id: String, amount: int) -> void:
	var tree := get_tree()
	if not tree:
		_close_console(true)
		return

	var radial: RadialItemBarUI = null
	var player := tree.get_first_node_in_group("player") as Player
	if player and player.has_method("get_radial_item_bar"):
		radial = player.get_radial_item_bar()
	if not radial:
		radial = tree.root.find_child("RadialItemBarUI", true, false) as RadialItemBarUI

	if not radial or not radial.inventory_state:
		_close_console(true)
		return

	var inv := radial.inventory_state
	var count_to_add := maxi(1, amount)

	# 1. Jika potion sudah ada di salah satu slot, tambahkan count-nya
	var existing_idx := -1
	for i in range(inv.slots.size()):
		var s := inv.slots[i]
		if s != null and s.id == item_id:
			existing_idx = i
			break

	if existing_idx >= 0:
		var item: RadialItemData = inv.slots[existing_idx]
		item.count += count_to_add
		inv.slot_state_changed.emit(existing_idx, item)
		inv.item_claimed.emit(existing_idx, item, true, count_to_add)
	else:
		# 2. Jika belum ada, masukkan ke slot kosong pertama
		var empty_idx := inv.find_first_empty_slot()
		if empty_idx >= 0:
			var new_item := radial.create_item_data(item_id)
			if new_item == null:
				var tex: Texture2D = null
				if item_id == "heal_potion":
					tex = load("res://assets/images/ui/icon_potion.png")
					new_item = RadialItemData.create("heal_potion", "Heal Potion", RadialItemData.ItemType.CONSUMABLE, tex, count_to_add, 0.0, 0, 25, 10, 0.0, 0.0)
				elif item_id == "speed_potion":
					tex = load("res://assets/images/ui/icon_speed_potion.png")
					new_item = RadialItemData.create("speed_potion", "Speed Potion", RadialItemData.ItemType.CONSUMABLE, tex, count_to_add, 0.0, 0, 0, 10, 80.0, 5.0)
			else:
				new_item.count = count_to_add

			inv.slots[empty_idx] = new_item
			inv.slot_state_changed.emit(empty_idx, new_item)
			inv.item_claimed.emit(empty_idx, new_item, false, count_to_add)
			if inv.get_active_item() == null:
				inv.select_slot(empty_idx)
		else:
			inv.claim_failed.emit(null, "Slot Penuh")

	# Simpan perubahan inventory ke MapStateManager jika aktif
	var map_mgr := get_node_or_null("/root/MapStateManager")
	if map_mgr and map_mgr.has_method("save_player_inventory"):
		var curr := tree.current_scene
		if curr:
			map_mgr.save_player_inventory(curr)

	_close_console(true)

func _execute_teleport(target_arg: String) -> void:
	var target_scene := ""
	var raw_key := target_arg.trim_suffix(".tscn").strip_edges()
	var compact_key := raw_key.replace(" ", "").replace("-", "_")
	var no_underscore_key := compact_key.replace("_", "")

	if SCENE_MAP.has(raw_key):
		target_scene = SCENE_MAP[raw_key]
	elif SCENE_MAP.has(compact_key):
		target_scene = SCENE_MAP[compact_key]
	elif SCENE_MAP.has(no_underscore_key):
		target_scene = SCENE_MAP[no_underscore_key]
	elif ResourceLoader.exists(target_arg):
		target_scene = target_arg
	elif ResourceLoader.exists("res://scenes/" + raw_key + ".tscn"):
		target_scene = "res://scenes/" + raw_key + ".tscn"
	elif ResourceLoader.exists("res://scenes/" + compact_key + ".tscn"):
		target_scene = "res://scenes/" + compact_key + ".tscn"

	if target_scene.is_empty():
		return

	_close_console(false)

	var scene_mgr := get_node_or_null("/root/SceneManager")
	if scene_mgr and scene_mgr.has_method("change_scene"):
		scene_mgr.change_scene(target_scene, Vector2.ZERO, "", true, 0.3, false)
	elif get_tree():
		get_tree().paused = false
		get_tree().change_scene_to_file(target_scene)

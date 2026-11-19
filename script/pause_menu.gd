class_name PauseMenu
extends CanvasLayer

const COLOR_NORMAL := Color(0.8, 0.8, 0.8, 1.0)
const COLOR_HIGHLIGHT := Color(1.0, 0.85, 0.2, 1.0)

@export_file("*.tscn") var main_menu_scene: String = "res://scenes/homescreen.tscn"

@onready var menu_container: Control = $MenuContainer
@onready var resume_button: Button = $MenuContainer/CenterContainer/VBoxContainer/ResumeButton
@onready var settings_button: Button = $MenuContainer/CenterContainer/VBoxContainer/SettingsButton
@onready var quit_button: Button = $MenuContainer/CenterContainer/VBoxContainer/QuitButton

var buttons: Array[Button] = []
var current_index: int = 0
var is_menu_open: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_nodes()
	_setup_buttons()
	close_pause_menu(false)

func _ensure_nodes() -> void:
	if not menu_container:
		menu_container = get_node_or_null("MenuContainer")
	if not resume_button:
		resume_button = find_child("ResumeButton", true, false)
	if not settings_button:
		settings_button = find_child("SettingsButton", true, false)
	if not quit_button:
		quit_button = find_child("QuitButton", true, false)
	
	if buttons.is_empty():
		if resume_button:
			buttons.append(resume_button)
		if settings_button:
			buttons.append(settings_button)
		if quit_button:
			buttons.append(quit_button)

func _setup_buttons() -> void:
	_ensure_nodes()
	for i in range(buttons.size()):
		var btn = buttons[i]
		if not btn:
			continue
		
		# Gunakan StyleBoxEmpty agar tampilan murni teks tanpa kotak tombol
		var empty_style := StyleBoxEmpty.new()
		btn.add_theme_stylebox_override("normal", empty_style)
		btn.add_theme_stylebox_override("hover", empty_style)
		btn.add_theme_stylebox_override("pressed", empty_style)
		btn.add_theme_stylebox_override("focus", empty_style)
		
		btn.focus_mode = Control.FOCUS_ALL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		
		var index := i
		if not btn.mouse_entered.is_connected(_on_button_mouse_entered):
			btn.mouse_entered.connect(func(): _on_button_mouse_entered(index))
		if not btn.pressed.is_connected(_on_button_pressed):
			btn.pressed.connect(func(): _on_button_pressed(index))

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.is_pressed() and not event.is_echo()):
		return
	
	var key_event := event as InputEventKey
	
	# Tombol Escape: Membuka dan menutup Pause Menu
	if key_event.keycode == KEY_ESCAPE:
		toggle_pause()
		var vp := get_viewport()
		if vp:
			vp.set_input_as_handled()
		return
	
	# Jika Pause Menu sedang terbuka, tangani navigasi keyboard
	if is_menu_open:
		var handled := false
		if key_event.keycode == KEY_W or key_event.keycode == KEY_UP:
			_move_selection(-1)
			handled = true
		elif key_event.keycode == KEY_S or key_event.keycode == KEY_DOWN:
			_move_selection(1)
			handled = true
		elif key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER:
			_activate_current_selection()
			handled = true
		
		if handled:
			var vp := get_viewport()
			if vp:
				vp.set_input_as_handled()

func toggle_pause() -> void:
	if is_menu_open:
		resume_game()
	else:
		open_pause_menu()

func open_pause_menu() -> void:
	# Cek apakah sedang dalam transisi scene
	var sm = get_node_or_null("/root/SceneManager")
	if sm and sm.get("is_transitioning") == true:
		return
	
	_ensure_nodes()
	is_menu_open = true
	var tree := get_tree()
	if tree:
		tree.paused = true
	
	if menu_container:
		menu_container.visible = true
	else:
		visible = true
	
	current_index = 0
	if buttons.size() > 0 and buttons[0]:
		buttons[0].grab_focus()
	_update_button_highlights()

func close_pause_menu(unpause: bool = true) -> void:
	_ensure_nodes()
	is_menu_open = false
	var tree := get_tree()
	if unpause and tree:
		tree.paused = false
	
	if menu_container:
		menu_container.visible = false
	else:
		visible = false

func resume_game() -> void:
	close_pause_menu(true)

func on_settings_selected() -> void:
	print("Settings selected")

func quit_to_menu() -> void:
	close_pause_menu(true)
	var scene_manager = get_node_or_null("/root/SceneManager")
	if scene_manager and scene_manager.has_method("change_scene"):
		scene_manager.change_scene(main_menu_scene, Vector2.ZERO, "", true, 0.3)
	elif is_inside_tree() and get_tree():
		get_tree().change_scene_to_file(main_menu_scene)

func _move_selection(delta_idx: int) -> void:
	_ensure_nodes()
	if buttons.is_empty():
		return
	current_index = posmod(current_index + delta_idx, buttons.size())
	if buttons[current_index]:
		buttons[current_index].grab_focus()
	_update_button_highlights()

func _on_button_mouse_entered(index: int) -> void:
	_ensure_nodes()
	current_index = index
	if buttons[current_index]:
		buttons[current_index].grab_focus()
	_update_button_highlights()

func _on_button_pressed(index: int) -> void:
	current_index = index
	_activate_current_selection()

func _activate_current_selection() -> void:
	match current_index:
		0:
			resume_game()
		1:
			on_settings_selected()
		2:
			quit_to_menu()

func _update_button_highlights() -> void:
	_ensure_nodes()
	for i in range(buttons.size()):
		var btn = buttons[i]
		if not btn:
			continue
		if i == current_index:
			btn.add_theme_color_override("font_color", COLOR_HIGHLIGHT)
			btn.add_theme_color_override("font_hover_color", COLOR_HIGHLIGHT)
			btn.add_theme_color_override("font_focus_color", COLOR_HIGHLIGHT)
			btn.add_theme_color_override("font_pressed_color", COLOR_HIGHLIGHT)
		else:
			btn.add_theme_color_override("font_color", COLOR_NORMAL)
			btn.add_theme_color_override("font_hover_color", COLOR_HIGHLIGHT)
			btn.add_theme_color_override("font_focus_color", COLOR_NORMAL)
			btn.add_theme_color_override("font_pressed_color", COLOR_HIGHLIGHT)

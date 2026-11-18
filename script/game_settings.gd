extends Node

const SETTINGS_PATH := "user://game_settings.cfg"
const DEFAULT_AUTO_HEAL := true
const DEFAULT_SHOW_HP_TEXT := true
const DEFAULT_CAMERA_ZOOM := 1.5
const DEFAULT_FULLSCREEN := false

signal settings_changed

var auto_heal_enabled: bool = DEFAULT_AUTO_HEAL
var show_hp_text: bool = DEFAULT_SHOW_HP_TEXT
var camera_zoom: float = DEFAULT_CAMERA_ZOOM
var fullscreen: bool = DEFAULT_FULLSCREEN

func _ready() -> void:
	load_settings()
	apply_display_settings()

func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(SETTINGS_PATH)
	if err == OK:
		auto_heal_enabled = bool(cfg.get_value("gameplay", "auto_heal_enabled", DEFAULT_AUTO_HEAL))
		show_hp_text = bool(cfg.get_value("hud", "show_hp_text", DEFAULT_SHOW_HP_TEXT))
		camera_zoom = clampf(float(cfg.get_value("camera", "camera_zoom", DEFAULT_CAMERA_ZOOM)), 1.0, 2.0)
		fullscreen = bool(cfg.get_value("display", "fullscreen", DEFAULT_FULLSCREEN))
	else:
		reset_to_defaults(false)

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("gameplay", "auto_heal_enabled", auto_heal_enabled)
	cfg.set_value("hud", "show_hp_text", show_hp_text)
	cfg.set_value("camera", "camera_zoom", camera_zoom)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.save(SETTINGS_PATH)
	apply_display_settings()
	settings_changed.emit()

func reset_to_defaults(save_after: bool = true) -> void:
	auto_heal_enabled = DEFAULT_AUTO_HEAL
	show_hp_text = DEFAULT_SHOW_HP_TEXT
	camera_zoom = DEFAULT_CAMERA_ZOOM
	fullscreen = DEFAULT_FULLSCREEN
	if save_after:
		save_settings()
	else:
		settings_changed.emit()

func apply_display_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var target_mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != target_mode:
		DisplayServer.window_set_mode(target_mode)

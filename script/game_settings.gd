extends Node

const SETTINGS_PATH := "user://game_settings.cfg"
const DEFAULT_AUTO_HEAL := true
const DEFAULT_SHOW_HP_TEXT := true
const DEFAULT_CAMERA_ZOOM := 1.5
const DEFAULT_FULLSCREEN := false
const DEFAULT_MASTER_VOLUME := 1.0

signal settings_changed

var auto_heal_enabled: bool = DEFAULT_AUTO_HEAL
var show_hp_text: bool = DEFAULT_SHOW_HP_TEXT
var camera_zoom: float = DEFAULT_CAMERA_ZOOM
var fullscreen: bool = DEFAULT_FULLSCREEN
var master_volume: float = DEFAULT_MASTER_VOLUME
var cheat_enabled: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	apply_display_settings()
	apply_audio_settings()

func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(SETTINGS_PATH)
	if err == OK:
		auto_heal_enabled = DEFAULT_AUTO_HEAL
		show_hp_text = DEFAULT_SHOW_HP_TEXT
		camera_zoom = clampf(float(cfg.get_value("camera", "camera_zoom", DEFAULT_CAMERA_ZOOM)), 1.0, 2.0)
		fullscreen = bool(cfg.get_value("display", "fullscreen", DEFAULT_FULLSCREEN))
		master_volume = clampf(float(cfg.get_value("audio", "master_volume", DEFAULT_MASTER_VOLUME)), 0.0, 1.0)
	else:
		reset_to_defaults(false)

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("gameplay", "auto_heal_enabled", auto_heal_enabled)
	cfg.set_value("hud", "show_hp_text", show_hp_text)
	cfg.set_value("camera", "camera_zoom", camera_zoom)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.save(SETTINGS_PATH)
	apply_display_settings()
	apply_audio_settings()
	settings_changed.emit()

func reset_to_defaults(save_after: bool = true) -> void:
	auto_heal_enabled = DEFAULT_AUTO_HEAL
	show_hp_text = DEFAULT_SHOW_HP_TEXT
	camera_zoom = DEFAULT_CAMERA_ZOOM
	fullscreen = DEFAULT_FULLSCREEN
	master_volume = DEFAULT_MASTER_VOLUME
	cheat_enabled = false
	if save_after:
		save_settings()
	else:
		apply_audio_settings()
		settings_changed.emit()

func set_cheat_enabled(enabled: bool) -> void:
	if cheat_enabled == enabled:
		return
	cheat_enabled = enabled
	settings_changed.emit()

func set_master_volume(volume_linear: float, save_after: bool = true) -> void:
	master_volume = clampf(volume_linear, 0.0, 1.0)
	apply_audio_settings()
	if save_after:
		save_settings()
	else:
		settings_changed.emit()

func apply_audio_settings() -> void:
	var bus_idx := AudioServer.get_bus_index("Master")
	if bus_idx == -1:
		bus_idx = 0
	if bus_idx < 0 or bus_idx >= AudioServer.bus_count:
		return
	var vol := clampf(master_volume, 0.0, 1.0)
	if vol <= 0.001:
		AudioServer.set_bus_mute(bus_idx, true)
		AudioServer.set_bus_volume_db(bus_idx, -80.0)
	else:
		AudioServer.set_bus_mute(bus_idx, false)
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(vol))

func apply_display_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var target_mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != target_mode:
		DisplayServer.window_set_mode(target_mode)

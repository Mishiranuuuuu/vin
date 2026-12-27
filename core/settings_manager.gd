extends Node
## Manages persistent user settings (volume, text speed, auto-read delay, fullscreen).

signal settings_changed

const SETTINGS_PATH := "user://settings.cfg"

var music_volume: float = 0.8
var sfx_volume: float = 0.85
var text_speed: float = 45.0 # characters per second (0 = instant)
var auto_delay: float = 1.6 # seconds after line finishes in auto mode
var fullscreen: bool = false
var allow_os_effects: bool = true # master kill-switch for desktop/OS fourth-wall effects
var show_in_game_crash_screen: bool = true # show Ren'Py-style report screen on runtime errors
var enable_error_reporting: bool = false # opt-in toggle for optional error report submission


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	music_volume = clampf(float(cfg.get_value("audio", "music_volume", 0.8)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 0.85)), 0.0, 1.0)
	text_speed = clampf(float(cfg.get_value("text", "text_speed", 45.0)), 0.0, 150.0)
	auto_delay = clampf(float(cfg.get_value("text", "auto_delay", 1.6)), 0.3, 6.0)
	fullscreen = bool(cfg.get_value("display", "fullscreen", false))
	allow_os_effects = bool(cfg.get_value("meta", "allow_os_effects", true))
	show_in_game_crash_screen = bool(cfg.get_value("diagnostics", "show_in_game_crash_screen", true))
	enable_error_reporting = bool(cfg.get_value("diagnostics", "enable_error_reporting", false))
	settings_changed.emit()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("text", "text_speed", text_speed)
	cfg.set_value("text", "auto_delay", auto_delay)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("meta", "allow_os_effects", allow_os_effects)
	cfg.set_value("diagnostics", "show_in_game_crash_screen", show_in_game_crash_screen)
	cfg.set_value("diagnostics", "enable_error_reporting", enable_error_reporting)
	cfg.save(SETTINGS_PATH)
	settings_changed.emit()

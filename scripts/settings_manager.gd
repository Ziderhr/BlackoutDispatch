extends Node
## SettingsManager autoload singleton - no class_name to avoid hiding autoload

signal settings_changed
signal language_changed(lang_code: String)

const SETTINGS_FILE := "user://settings.cfg"

## Defaults
var _settings: Dictionary = {
	"graphics": {
		"window_mode": 0,          # 0: Windowed, 1: Fullscreen, 2: Borderless
		"resolution": "1920x1080",
		"vsync": true,
		"fps_limit": 60,
		"shadow_quality": 2,
		"fov": 75.0,
		"brightness": 1.0
	},
	"audio": {
		"master_volume": 0.8,
		"sfx_volume": 0.8,
		"ambient_volume": 0.7,
		"voice_volume": 1.0
	},
	"controls": {
		"mouse_sensitivity": 0.25,
		"invert_y": false,
		"head_bob_enabled": true
	},
	"language": "es"
}

func _ready() -> void:
	_load_settings()
	_apply_all_settings()
	_ensure_audio_buses()

func _ensure_audio_buses() -> void:
	_update_audio_volumes()

func _load_settings() -> void:
	var config := ConfigFile.new()
	var err := config.load(SETTINGS_FILE)
	if err != OK:
		return
	for section in _settings.keys():
		if section == "language":
			continue
		if config.has_section(section):
			for key in _settings[section].keys():
				if config.has_section_key(section, key):
					_settings[section][key] = config.get_value(section, key)
	if config.has_section_key("general", "language"):
		_settings["language"] = config.get_value("general", "language")

func _save_settings() -> void:
	var config := ConfigFile.new()
	for section in _settings.keys():
		if section == "language":
			continue
		for key in _settings[section].keys():
			config.set_value(section, key, _settings[section][key])
	config.set_value("general", "language", _settings["language"])
	var err := config.save(SETTINGS_FILE)
	if err != OK:
		push_error("Failed to save settings: %s" % err)

func _apply_all_settings() -> void:
	_apply_graphics()
	_apply_audio()
	_apply_language()

func _apply_graphics() -> void:
	var g: Dictionary = _settings["graphics"]
	match g["window_mode"]:
		0: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		1: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		2: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	var res_parts: PackedStringArray = g["resolution"].split("x")
	if res_parts.size() == 2:
		DisplayServer.window_set_size(Vector2i(res_parts[0].to_int(), res_parts[1].to_int()))
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if g["vsync"] else DisplayServer.VSYNC_DISABLED
	)
	if g["fps_limit"] > 0:
		Engine.max_fps = int(g["fps_limit"])
	else:
		Engine.max_fps = 0

	apply_world_brightness()
	_apply_shadow_quality(int(g["shadow_quality"]))

func apply_world_brightness() -> void:
	var world_env := get_node_or_null("/root/Main/WorldEnvironment") as WorldEnvironment
	if world_env and world_env.environment:
		world_env.environment.adjustment_enabled = true
		world_env.environment.adjustment_brightness = clampf(float(_settings.graphics.brightness), 0.6, 1.3)

func _apply_shadow_quality(quality: int) -> void:
	# The positional atlas drives the flashlight and other spot/omni shadows;
	# the directional atlas covers directional lights. The selected value is
	# re-applied after loading user://settings.cfg on each launch.
	var atlas_sizes := [1024, 2048, 4096]
	var atlas_size: int = atlas_sizes[clampi(quality, 0, atlas_sizes.size() - 1)]
	var root_viewport := get_tree().root
	if root_viewport:
		root_viewport.positional_shadow_atlas_size = atlas_size
	RenderingServer.directional_shadow_atlas_set_size(atlas_size, true)

func _apply_audio() -> void:
	_update_audio_volumes()

func _update_audio_volumes() -> void:
	var a: Dictionary = _settings["audio"]
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Master"), linear_to_db(a["master_volume"]))
	var sfx_idx := AudioServer.get_bus_index("SFX")
	if sfx_idx >= 0:
		AudioServer.set_bus_volume_db(sfx_idx, linear_to_db(a["sfx_volume"]))
	var amb_idx := AudioServer.get_bus_index("Ambient")
	if amb_idx >= 0:
		AudioServer.set_bus_volume_db(amb_idx, linear_to_db(a["ambient_volume"]))
	var voice_idx := AudioServer.get_bus_index("Voice")
	if voice_idx >= 0:
		AudioServer.set_bus_volume_db(voice_idx, linear_to_db(a["voice_volume"]))

func _apply_language() -> void:
	var lang: String = _settings["language"]
	TranslationServer.set_locale(lang)
	language_changed.emit(lang)

## Public getters
func get_graphics_setting(key: String) -> Variant:
	return _settings["graphics"].get(key)

func get_audio_setting(key: String) -> Variant:
	return _settings["audio"].get(key)

func get_controls_setting(key: String) -> Variant:
	return _settings["controls"].get(key)

func get_language() -> String:
	return _settings["language"]

## Public setters
func set_graphics_setting(key: String, value: Variant) -> void:
	if _settings["graphics"].has(key):
		_settings["graphics"][key] = value
		if key in ["window_mode", "resolution", "vsync", "fps_limit", "shadow_quality", "fov", "brightness"]:
			_apply_graphics()
		settings_changed.emit()

func set_audio_setting(key: String, value: Variant) -> void:
	if _settings["audio"].has(key):
		_settings["audio"][key] = value
		_update_audio_volumes()
		settings_changed.emit()

func set_controls_setting(key: String, value: Variant) -> void:
	if _settings["controls"].has(key):
		_settings["controls"][key] = value
		settings_changed.emit()

func set_language(lang: String) -> void:
	if lang in ["es", "en", "pt", "fr"]:
		_settings["language"] = lang
		_apply_language()
		settings_changed.emit()

func apply_and_save() -> void:
	_save_settings()
	settings_changed.emit()

func reset_to_defaults() -> void:
	_settings = {
		"graphics": {
			"window_mode": 0,
			"resolution": "1920x1080",
			"vsync": true,
			"fps_limit": 60,
			"shadow_quality": 2,
			"fov": 75.0,
			"brightness": 1.0
		},
		"audio": {
			"master_volume": 0.8,
			"sfx_volume": 0.8,
			"ambient_volume": 0.7,
			"voice_volume": 1.0
		},
		"controls": {
			"mouse_sensitivity": 0.25,
			"invert_y": false,
			"head_bob_enabled": true
		},
		"language": "es"
	}
	_apply_all_settings()
	_save_settings()
	settings_changed.emit()

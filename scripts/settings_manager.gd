extends Node

signal settings_changed
signal language_changed(lang_code: String)

const SETTINGS_FILE := "user://settings.cfg"
const LANGUAGES := ["es", "en", "pt", "fr"]
const ACTIONS := {
	"move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D,
	"interact": KEY_E, "toggle_flashlight": KEY_F, "crouch": KEY_C, "sprint": KEY_SHIFT, "field_map": KEY_M,
}
const RESERVED_KEYS := [KEY_NONE, KEY_ESCAPE, KEY_F10, KEY_SPACE, KEY_TAB, KEY_P, KEY_ENTER, KEY_KP_ENTER]
const PROFILES := {
	"native": [1.0, Viewport.MSAA_DISABLED, 2, 60],
	"opt60": [0.80, Viewport.MSAA_DISABLED, 1, 60],
	"max": [1.0, Viewport.MSAA_4X, 2, 0],
}
const AUDIO_BUSES := {
	"master_volume": "Master", "sfx_volume": "SFX", "ambient_volume": "Ambient", "voice_volume": "Voice",
}
const DEFAULTS := {
	"graphics": {"window_mode": 0, "resolution": "1920x1080", "vsync": true, "fps_limit": 60,
		"shadow_quality": 2, "fov": 75.0, "brightness": 1.0, "preset": "native"},
	"audio": {"master_volume": 0.8, "sfx_volume": 0.8, "ambient_volume": 0.7, "voice_volume": 1.0},
	"controls": {"mouse_sensitivity": 0.25, "invert_y": false, "head_bob_enabled": true},
	"accessibility": {"subtitles": true, "subtitle_size": 19, "subtitle_opacity": 0.88,
		"captions": false, "reduced_motion": false, "interaction_contrast": false},
	"bindings": ACTIONS,
	"language": "es",
}
var _settings: Dictionary = DEFAULTS.duplicate(true)

func _ready() -> void:
	_load_settings()
	_apply_all()

func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_FILE) != OK:
		return
	for section in _settings:
		if section == "language":
			continue
		for key in _settings[section]:
			var prior: Variant = config.get_value(section, key, _settings[section][key])
			if typeof(prior) == typeof(_settings[section][key]):
				_settings[section][key] = prior
	var saved_language: Variant = config.get_value("general", "language", "es")
	if saved_language in LANGUAGES:
		_settings.language = saved_language
	if not PROFILES.has(_settings.graphics.preset):
		_settings.graphics.preset = "native"
	var used := {}
	for action in ACTIONS:
		var key: int = _settings.bindings[action]
		if RESERVED_KEYS.has(key) or OS.get_keycode_string(key).is_empty() or used.has(key):
			_settings.bindings = ACTIONS.duplicate()
			break
		used[key] = true

func _apply_all() -> void:
	_apply_graphics()
	_update_audio_volumes()
	_apply_bindings()
	TranslationServer.set_locale(_settings.language)
	language_changed.emit(_settings.language)
	settings_changed.emit()

func _apply_graphics() -> void:
	var graphics: Dictionary = _settings.graphics
	if DisplayServer.get_name() != "headless":
		var mode: int = [DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
			DisplayServer.WINDOW_MODE_FULLSCREEN][clampi(graphics.window_mode, 0, 2)]
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
		if mode == DisplayServer.WINDOW_MODE_WINDOWED:
			var parts: PackedStringArray = graphics.resolution.split("x")
			if parts.size() == 2:
				var dimensions := Vector2i(parts[0].to_int(), parts[1].to_int())
				if dimensions.x >= 960 and dimensions.y >= 540 and DisplayServer.window_get_size() != dimensions:
					DisplayServer.window_set_size(dimensions)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if graphics.vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = maxi(0, graphics.fps_limit)
	var profile: Array = PROFILES[graphics.preset]
	var viewport := get_tree().root
	viewport.scaling_3d_scale = profile[0]
	viewport.msaa_3d = profile[1]
	var atlas_size: int = [1024, 2048, 4096][clampi(graphics.shadow_quality, 0, 2)]
	viewport.positional_shadow_atlas_size = atlas_size
	RenderingServer.directional_shadow_atlas_set_size(atlas_size, true)
	apply_world_brightness()

func apply_world_brightness(scene: Node = null) -> void:
	var world := scene if scene else get_tree().current_scene
	if not world:
		return
	var light := world.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if light and light.environment:
		light.environment.adjustment_enabled = true
		light.environment.adjustment_brightness = clampf(float(_settings.graphics.brightness), 0.6, 1.3)

func _update_audio_volumes() -> void:
	for key in AUDIO_BUSES:
		var bus := AudioServer.get_bus_index(AUDIO_BUSES[key])
		if bus >= 0:
			var volume := clampf(_settings.audio[key], 0.0, 1.0)
			AudioServer.set_bus_mute(bus, is_zero_approx(volume))
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)))

func _apply_bindings() -> void:
	for action in ACTIONS:
		Input.action_release(action)
		for event in InputMap.action_get_events(action):
			if event is InputEventKey:
				InputMap.action_erase_event(action, event)
		var event := InputEventKey.new()
		event.device = -1
		event.physical_keycode = _settings.bindings[action]
		InputMap.action_add_event(action, event)

func key_name(key: int) -> String:
	if DisplayServer.get_name() == "headless":
		return OS.get_keycode_string(key)
	var mapped := DisplayServer.keyboard_get_keycode_from_physical(key)
	return OS.get_keycode_string(mapped if mapped != KEY_NONE else key)

func action_name(action: String) -> String:
	return key_name(_settings.bindings.get(action, KEY_NONE))

func get_graphics_setting(key: String) -> Variant:
	return _settings.graphics.get(key)

func get_audio_setting(key: String) -> Variant:
	return _settings.audio.get(key)

func get_controls_setting(key: String) -> Variant:
	return _settings.controls.get(key)

func get_accessibility_setting(key: String) -> Variant:
	return _settings.accessibility.get(key)

func get_language() -> String:
	return _settings.language

func section(name: String) -> Dictionary:
	return _settings[name].duplicate(true)

func set_graphics_setting(key: String, value: Variant) -> void:
	if _settings.graphics.has(key):
		_settings.graphics[key] = value
		_apply_graphics()
		settings_changed.emit()

func set_audio_setting(key: String, value: Variant) -> void:
	if AUDIO_BUSES.has(key):
		_settings.audio[key] = value
		_update_audio_volumes()
		settings_changed.emit()

func set_controls_setting(key: String, value: Variant) -> void:
	if _settings.controls.has(key):
		_settings.controls[key] = value
		settings_changed.emit()

func set_language(lang: String) -> void:
	if lang in LANGUAGES:
		_settings.language = lang
		TranslationServer.set_locale(lang)
		language_changed.emit(lang)
		settings_changed.emit()

func apply_preferences(changes: Dictionary, lang: String) -> void:
	for name in ["graphics", "audio", "controls", "accessibility", "bindings"]:
		_settings[name].merge(changes[name], true)
	_settings.language = lang
	_apply_all()

func apply_and_save() -> Error:
	var config := ConfigFile.new()
	for name in _settings:
		if name != "language":
			for key in _settings[name]:
				config.set_value(name, key, _settings[name][key])
	config.set_value("general", "language", _settings.language)
	var temp := SETTINGS_FILE + ".tmp"
	var error := config.save(temp)
	if error == OK:
		error = DirAccess.rename_absolute(temp, SETTINGS_FILE)
	return error

func reset_to_defaults() -> void:
	_settings = DEFAULTS.duplicate(true)
	_apply_all()
	apply_and_save()

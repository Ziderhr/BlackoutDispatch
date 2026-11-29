extends Control

@onready var tab_container: TabContainer = $"Panel/VBoxContainer/TabContainer"
@onready var graphics_tab: Control = $"Panel/VBoxContainer/TabContainer/GraphicsTab"
@onready var audio_tab: Control = $"Panel/VBoxContainer/TabContainer/AudioTab"
@onready var controls_tab: Control = $"Panel/VBoxContainer/TabContainer/ControlsTab"
@onready var language_tab: Control = $"Panel/VBoxContainer/TabContainer/LanguageTab"
@onready var apply_btn: Button = $"Panel/VBoxContainer/ButtonContainer/ApplyButton"
@onready var save_btn: Button = $"Panel/VBoxContainer/ButtonContainer/SaveButton"
@onready var back_btn: Button = $"Panel/VBoxContainer/ButtonContainer/BackButton"

var _settings_manager
var _applying_ui := false

func _ready() -> void:
	_settings_manager = get_node("/root/SettingsManager")
	if _settings_manager:
		_settings_manager.settings_changed.connect(_on_settings_changed)
	var translations = get_node_or_null("/root/Translations")
	if translations:
		translations.language_changed.connect(_translate_ui)
	_ensure_static_options()
	_translate_ui()
	_connect_slider_labels()
	_populate_ui()
	apply_btn.pressed.connect(_on_apply_pressed)
	save_btn.pressed.connect(_on_save_pressed)
	back_btn.pressed.connect(_on_back_pressed)

func _ensure_static_options() -> void:
	var res_opt: OptionButton = graphics_tab.get_node("ResolutionRow/ResolutionOption")
	if res_opt.get_item_count() == 0:
		res_opt.add_item("1280x720")
		res_opt.add_item("1600x900")
		res_opt.add_item("1920x1080")

func _connect_slider_labels() -> void:
	var bindings := [
		[graphics_tab, "FOVRow/FOVSlider", "FOVRow/FOVValue", "%.0f"],
		[graphics_tab, "BrightnessRow/BrightnessSlider", "BrightnessRow/BrightnessValue", "%.2f"],
		[audio_tab, "MasterVolumeRow/MasterVolumeSlider", "MasterVolumeRow/MasterVolumeValue", "%.2f"],
		[audio_tab, "SFXVolumeRow/SFXVolumeSlider", "SFXVolumeRow/SFXVolumeValue", "%.2f"],
		[audio_tab, "AmbientVolumeRow/AmbientVolumeSlider", "AmbientVolumeRow/AmbientVolumeValue", "%.2f"],
		[audio_tab, "VoiceVolumeRow/VoiceVolumeSlider", "VoiceVolumeRow/VoiceVolumeValue", "%.2f"],
		[controls_tab, "MouseSensitivityRow/MouseSensitivitySlider", "MouseSensitivityRow/MouseSensitivityValue", "%.2f"],
	]
	for b in bindings:
		var tab: Control = b[0]
		var slider := tab.get_node_or_null(b[1]) as HSlider
		var label := tab.get_node_or_null(b[2]) as Label
		var fmt: String = b[3]
		if slider and label:
			slider.value_changed.connect(func(v: float) -> void: label.text = fmt % v)

func _update_slider_labels() -> void:
	graphics_tab.get_node("FOVRow/FOVValue").text = "%.0f" % graphics_tab.get_node("FOVRow/FOVSlider").value
	graphics_tab.get_node("BrightnessRow/BrightnessValue").text = "%.2f" % graphics_tab.get_node("BrightnessRow/BrightnessSlider").value
	audio_tab.get_node("MasterVolumeRow/MasterVolumeValue").text = "%.2f" % audio_tab.get_node("MasterVolumeRow/MasterVolumeSlider").value
	audio_tab.get_node("SFXVolumeRow/SFXVolumeValue").text = "%.2f" % audio_tab.get_node("SFXVolumeRow/SFXVolumeSlider").value
	audio_tab.get_node("AmbientVolumeRow/AmbientVolumeValue").text = "%.2f" % audio_tab.get_node("AmbientVolumeRow/AmbientVolumeSlider").value
	audio_tab.get_node("VoiceVolumeRow/VoiceVolumeValue").text = "%.2f" % audio_tab.get_node("VoiceVolumeRow/VoiceVolumeSlider").value
	controls_tab.get_node("MouseSensitivityRow/MouseSensitivityValue").text = "%.2f" % controls_tab.get_node("MouseSensitivityRow/MouseSensitivitySlider").value

func _on_settings_changed() -> void:
	if _applying_ui:
		return
	_populate_ui()

func _populate_ui() -> void:
	if not _settings_manager:
		return
	# Graphics tab
	var window_mode_opt: OptionButton = graphics_tab.get_node("WindowModeRow/WindowModeOption")
	window_mode_opt.selected = int(_settings_manager.get_graphics_setting("window_mode"))

	var resolution_opt: OptionButton = graphics_tab.get_node("ResolutionRow/ResolutionOption")
	var res_text: String = _settings_manager.get_graphics_setting("resolution")
	for i in range(resolution_opt.get_item_count()):
		if resolution_opt.get_item_text(i) == res_text:
			resolution_opt.selected = i
			break

	var vsync_check: CheckButton = graphics_tab.get_node("VSyncRow/VSyncCheck")
	vsync_check.button_pressed = _settings_manager.get_graphics_setting("vsync")

	var fps_opt: OptionButton = graphics_tab.get_node("FPSLimitRow/FPSLimitOption")
	var fps_val: int = int(_settings_manager.get_graphics_setting("fps_limit"))
	for i in range(fps_opt.get_item_count()):
		if fps_opt.get_item_text(i).to_int() == fps_val:
			fps_opt.selected = i
			break

	var shadow_opt: OptionButton = graphics_tab.get_node("ShadowQualityRow/ShadowQualityOption")
	shadow_opt.selected = int(_settings_manager.get_graphics_setting("shadow_quality"))

	var fov_slider: HSlider = graphics_tab.get_node("FOVRow/FOVSlider")
	fov_slider.value = float(_settings_manager.get_graphics_setting("fov"))

	var brightness_slider: HSlider = graphics_tab.get_node("BrightnessRow/BrightnessSlider")
	brightness_slider.value = float(_settings_manager.get_graphics_setting("brightness"))

	# Audio tab
	var master_slider: HSlider = audio_tab.get_node("MasterVolumeRow/MasterVolumeSlider")
	master_slider.value = float(_settings_manager.get_audio_setting("master_volume"))

	var sfx_slider: HSlider = audio_tab.get_node("SFXVolumeRow/SFXVolumeSlider")
	sfx_slider.value = float(_settings_manager.get_audio_setting("sfx_volume"))

	var amb_slider: HSlider = audio_tab.get_node("AmbientVolumeRow/AmbientVolumeSlider")
	amb_slider.value = float(_settings_manager.get_audio_setting("ambient_volume"))

	var voice_slider: HSlider = audio_tab.get_node("VoiceVolumeRow/VoiceVolumeSlider")
	voice_slider.value = float(_settings_manager.get_audio_setting("voice_volume"))

	# Controls tab
	var sens_slider: HSlider = controls_tab.get_node("MouseSensitivityRow/MouseSensitivitySlider")
	sens_slider.value = float(_settings_manager.get_controls_setting("mouse_sensitivity"))

	var invert_check: CheckButton = controls_tab.get_node("InvertYRow/InvertYCheck")
	invert_check.button_pressed = _settings_manager.get_controls_setting("invert_y")

	var head_bob_check: CheckButton = controls_tab.get_node("HeadBobRow/HeadBobCheck")
	head_bob_check.button_pressed = _settings_manager.get_controls_setting("head_bob_enabled")

	# Language tab
	var lang_opt: OptionButton = language_tab.get_node("LanguageRow/LanguageOption")
	var langs := ["es", "en", "pt", "fr"]
	var lang_idx := langs.find(_settings_manager.get_language())
	if lang_idx >= 0:
		lang_opt.selected = lang_idx
	_update_slider_labels()

func _on_apply_pressed() -> void:
	_apply_current_ui()
	if _settings_manager:
		_settings_manager.settings_changed.emit()

func _on_save_pressed() -> void:
	_apply_current_ui()
	if _settings_manager:
		_settings_manager.apply_and_save()

func _on_back_pressed() -> void:
	hide()

func _apply_current_ui() -> void:
	if not _settings_manager:
		return
	_applying_ui = true
	# Graphics
	_settings_manager.set_graphics_setting("window_mode", maxi(0, graphics_tab.get_node("WindowModeRow/WindowModeOption").selected))
	var res_opt: OptionButton = graphics_tab.get_node("ResolutionRow/ResolutionOption")
	if res_opt.selected >= 0 and res_opt.selected < res_opt.get_item_count():
		_settings_manager.set_graphics_setting("resolution", res_opt.get_item_text(res_opt.selected))
	_settings_manager.set_graphics_setting("vsync", graphics_tab.get_node("VSyncRow/VSyncCheck").button_pressed)
	var fps_opt: OptionButton = graphics_tab.get_node("FPSLimitRow/FPSLimitOption")
	if fps_opt.selected >= 0 and fps_opt.selected < fps_opt.get_item_count():
		_settings_manager.set_graphics_setting("fps_limit", int(fps_opt.get_item_text(fps_opt.selected)))
	_settings_manager.set_graphics_setting("shadow_quality", maxi(0, graphics_tab.get_node("ShadowQualityRow/ShadowQualityOption").selected))
	_settings_manager.set_graphics_setting("fov", graphics_tab.get_node("FOVRow/FOVSlider").value)
	_settings_manager.set_graphics_setting("brightness", graphics_tab.get_node("BrightnessRow/BrightnessSlider").value)

	# Audio
	_settings_manager.set_audio_setting("master_volume", audio_tab.get_node("MasterVolumeRow/MasterVolumeSlider").value)
	_settings_manager.set_audio_setting("sfx_volume", audio_tab.get_node("SFXVolumeRow/SFXVolumeSlider").value)
	_settings_manager.set_audio_setting("ambient_volume", audio_tab.get_node("AmbientVolumeRow/AmbientVolumeSlider").value)
	_settings_manager.set_audio_setting("voice_volume", audio_tab.get_node("VoiceVolumeRow/VoiceVolumeSlider").value)

	# Controls
	_settings_manager.set_controls_setting("mouse_sensitivity", controls_tab.get_node("MouseSensitivityRow/MouseSensitivitySlider").value)
	_settings_manager.set_controls_setting("invert_y", controls_tab.get_node("InvertYRow/InvertYCheck").button_pressed)
	_settings_manager.set_controls_setting("head_bob_enabled", controls_tab.get_node("HeadBobRow/HeadBobCheck").button_pressed)

	# Language
	var lang_opt: OptionButton = language_tab.get_node("LanguageRow/LanguageOption")
	var langs := ["es", "en", "pt", "fr"]
	if lang_opt.selected >= 0 and lang_opt.selected < langs.size():
		_settings_manager.set_language(langs[lang_opt.selected])
	_applying_ui = false
	_populate_ui()

func show_menu() -> void:
	show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_populate_ui()

func _translate_ui(_lang_code: String = "") -> void:
	var tr := TranslationServer
	var title_lbl := get_node_or_null("Panel/VBoxContainer/Title") as Label
	if title_lbl:
		title_lbl.text = tr.translate("settings.title").to_upper()
	# Tab titles
	tab_container.set_tab_title(0, tr.translate("settings.graphics"))
	tab_container.set_tab_title(1, tr.translate("settings.audio"))
	tab_container.set_tab_title(2, tr.translate("settings.controls"))
	tab_container.set_tab_title(3, tr.translate("settings.language"))
	# Graphics labels
	graphics_tab.get_node("WindowModeRow/WindowModeLabel").text = tr.translate("settings.window_mode")
	graphics_tab.get_node("ResolutionRow/ResolutionLabel").text = tr.translate("settings.resolution")
	graphics_tab.get_node("VSyncRow/VSyncLabel").text = tr.translate("settings.vsync")
	graphics_tab.get_node("FPSLimitRow/FPSLimitLabel").text = tr.translate("settings.fps_limit")
	graphics_tab.get_node("ShadowQualityRow/ShadowQualityLabel").text = tr.translate("settings.shadow_quality")
	graphics_tab.get_node("FOVRow/FOVLabel").text = tr.translate("settings.fov")
	graphics_tab.get_node("BrightnessRow/BrightnessLabel").text = tr.translate("settings.brightness")
	# Audio labels
	audio_tab.get_node("MasterVolumeRow/MasterVolumeLabel").text = tr.translate("settings.master_volume")
	audio_tab.get_node("SFXVolumeRow/SFXVolumeLabel").text = tr.translate("settings.sfx_volume")
	audio_tab.get_node("AmbientVolumeRow/AmbientVolumeLabel").text = tr.translate("settings.ambient_volume")
	audio_tab.get_node("VoiceVolumeRow/VoiceVolumeLabel").text = tr.translate("settings.voice_volume")
	# Controls labels
	controls_tab.get_node("MouseSensitivityRow/MouseSensitivityLabel").text = tr.translate("settings.mouse_sensitivity")
	controls_tab.get_node("InvertYRow/InvertYLabel").text = tr.translate("settings.invert_y")
	controls_tab.get_node("HeadBobRow/HeadBobLabel").text = tr.translate("settings.head_bob")
	# Language labels
	language_tab.get_node("LanguageRow/LanguageLabel").text = tr.translate("settings.language_select")
	# Buttons
	apply_btn.text = tr.translate("settings.apply")
	save_btn.text = tr.translate("settings.save")
	back_btn.text = tr.translate("menu.back")
	# Window mode items
	var wmo: OptionButton = graphics_tab.get_node("WindowModeRow/WindowModeOption")
	wmo.clear()
	wmo.add_item(tr.translate("settings.windowed"))
	wmo.add_item(tr.translate("settings.fullscreen"))
	wmo.add_item(tr.translate("settings.borderless"))
	# Resolution items stay numeric
	# FPS limit items
	var fopt: OptionButton = graphics_tab.get_node("FPSLimitRow/FPSLimitOption")
	fopt.clear()
	fopt.add_item("60")
	fopt.add_item("120")
	fopt.add_item(tr.translate("settings.unlimited"))
	# Shadow quality
	var sopt: OptionButton = graphics_tab.get_node("ShadowQualityRow/ShadowQualityOption")
	sopt.clear()
	sopt.add_item(tr.translate("settings.low"))
	sopt.add_item(tr.translate("settings.medium"))
	sopt.add_item(tr.translate("settings.high"))
	# Language option
	var lopt: OptionButton = language_tab.get_node("LanguageRow/LanguageOption")
	lopt.clear()
	lopt.add_item("Español")
	lopt.add_item("English")
	lopt.add_item("Português")
	lopt.add_item("Français")
	if not _applying_ui and _settings_manager:
		_populate_ui()

extends Control

const AUDIO_PREVIEW := preload("res://scripts/bd055/audio_preview.gd")
const PREFERENCES := preload("res://scripts/settings_manager.gd")

@onready var _preferences: PREFERENCES = get_node("/root/SettingsManager")

const SECTIONS := ["graphics", "audio", "controls", "accessibility", "bindings"]
const PROFILE_NAMES := ["opt60", "native", "max"]
var _draft: Dictionary
var _fields := {}
var _choices := {}
var _key_buttons := {}
var _listening := ""
var _status: Label
var _tabs: TabContainer
var _language: OptionButton
var _save: Button
var _back: Button

func _ready() -> void:
	var shade := ColorRect.new()
	shade.color = Color("#081015dd")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	add_child(panel)
	panel.anchor_left = 0.10
	panel.anchor_right = 0.90
	panel.anchor_top = 0.08
	panel.anchor_bottom = 0.92
	panel.name = "Preferences"
	var layout := VBoxContainer.new()
	panel.add_child(layout)
	var heading := Label.new()
	heading.text = "settings.title"
	heading.add_theme_font_size_override("font_size", 30)
	layout.add_child(heading)
	layout.add_child(HSeparator.new())
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = SIZE_EXPAND_FILL
	layout.add_child(_tabs)
	_tabs.get_tab_bar().focus_mode = FOCUS_ALL
	_build_graphics(_tab("settings.graphics"))
	_build_audio(_tab("settings.audio"))
	_build_controls(_tab("settings.controls"))
	_build_access(_tab("bd055.accessibility"))
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y = 27.0
	layout.add_child(_status)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	layout.add_child(footer)
	var reset := _button(footer, "bd055.reset", _reset_draft)
	reset.size_flags_horizontal = SIZE_EXPAND_FILL
	reset.size_flags_stretch_ratio = 1.0
	_back = _button(footer, "menu.back", hide)
	_save = _button(footer, "settings.save", _commit)
	visibility_changed.connect(_visibility_changed)

func _tab(key: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "Tab%d" % _tabs.get_child_count()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_tabs.add_child(scroll)
	_tabs.set_tab_title(scroll.get_index(), key)
	var margins := MarginContainer.new()
	margins.size_flags_horizontal = SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 12)
	scroll.add_child(margins)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = SIZE_EXPAND_FILL
	margins.add_child(content)
	return content

func _row(parent: VBoxContainer, key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = key
	label.custom_minimum_size.x = 185.0
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(label)
	return row

func _button(parent: Control, key: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _choose(parent: VBoxContainer, field: String, key: String, labels: Array, values: Array) -> OptionButton:
	var row := _row(parent, key)
	var options := OptionButton.new()
	options.custom_minimum_size.x = 154.0
	row.add_child(options)
	for label in labels:
		options.add_item(label)
	_fields[field] = options
	_choices[field] = values
	return options

func _check(parent: VBoxContainer, field: String, key: String) -> void:
	var row := _row(parent, key)
	var control := CheckButton.new()
	control.tooltip_text = key
	row.add_child(control)
	_fields[field] = control

func _range(parent: VBoxContainer, field: String, key: String, low: float, high: float, step: float, format: String) -> void:
	var row := _row(parent, key)
	var slider := HSlider.new()
	slider.custom_minimum_size.x = 120.0
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.tooltip_text = key
	row.add_child(slider)
	_fields[field] = slider
	var value := Label.new()
	value.custom_minimum_size.x = 48.0
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	slider.value_changed.connect(func(number: float) -> void: value.text = format % number)
	value.text = format % slider.value

func _build_graphics(tab: VBoxContainer) -> void:
	var presets := _choose(tab, "preset", "bd055.preset", ["Opt60", "Native", "Max"], PROFILE_NAMES)
	presets.item_selected.connect(_preset_selected)
	_choose(tab, "window_mode", "settings.window_mode",
		["settings.windowed", "settings.fullscreen", "settings.borderless"], [0, 1, 2])
	var sizes := ["1280x720", "1600x900", "1920x1080", "2560x1440", "3840x2160"]
	_choose(tab, "resolution", "settings.resolution", sizes, sizes)
	_check(tab, "vsync", "settings.vsync")
	_choose(tab, "fps_limit", "settings.fps_limit", ["30", "60", "120", "settings.unlimited"], [30, 60, 120, 0])
	_choose(tab, "shadow_quality", "settings.shadow_quality", ["settings.low", "settings.medium", "settings.high"], [0, 1, 2])
	_range(tab, "fov", "settings.fov", 60.0, 105.0, 1.0, "%.0f°")
	_range(tab, "brightness", "settings.brightness", 0.60, 1.30, 0.05, "%.2f")

func _build_audio(tab: VBoxContainer) -> void:
	for field in PREFERENCES.AUDIO_BUSES:
		var key: String = "bd055.voice_radio" if field == "voice_volume" else "settings." + field
		_range(tab, field, key, 0.0, 1.0, 0.01, "%.2f")
	var preview := AUDIO_PREVIEW.new()
	preview.name = "AudioPreview"
	tab.add_child(preview)

func _build_controls(tab: VBoxContainer) -> void:
	_range(tab, "mouse_sensitivity", "settings.mouse_sensitivity", 0.05, 1.0, 0.01, "%.2f")
	_check(tab, "invert_y", "settings.invert_y")
	tab.add_child(HSeparator.new())
	for action in PREFERENCES.ACTIONS:
		var button := _button(_row(tab, "bd055.action." + action), "", _begin_binding.bind(action))
		button.custom_minimum_size.x = 150.0
		_key_buttons[action] = button

func _build_access(tab: VBoxContainer) -> void:
	_check(tab, "subtitles", "bd055.subtitles")
	_choose(tab, "subtitle_size", "bd055.subtitle_size", ["19", "23", "28"], [19, 23, 28])
	_range(tab, "subtitle_opacity", "bd055.subtitle_opacity", 0.55, 1.0, 0.05, "%.2f")
	_check(tab, "captions", "bd055.captions")
	_check(tab, "reduced_motion", "bd055.reduced_motion")
	_check(tab, "head_bob_enabled", "settings.head_bob")
	_check(tab, "interaction_contrast", "bd055.prompt_contrast")
	_language = _choose(tab, "language", "settings.language_select",
		["Español", "English", "Português", "Français"], PREFERENCES.LANGUAGES)

func _preset_selected(index: int) -> void:
	var profile: Array = PREFERENCES.PROFILES[PROFILE_NAMES[index]]
	_fields.shadow_quality.select(profile[2])
	_fields.fps_limit.select(_choices.fps_limit.find(profile[3]))

func _begin_binding(action: String) -> void:
	_listening = action
	_status.text = tr("bd055.bind_prompt") % tr("bd055.action." + action)

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if _listening.is_empty():
			hide()
		else:
			_listening = ""
			_status.text = ""
		return
	if _listening.is_empty():
		return
	get_viewport().set_input_as_handled()
	var key: int = event.physical_keycode if event.physical_keycode else event.keycode
	if PREFERENCES.RESERVED_KEYS.has(key):
		_status.text = "bd055.bind_reserved"
		return
	var existing: Variant = _draft.bindings.find_key(key)
	if existing != null and existing != _listening:
		_status.text = tr("bd055.bind_conflict") % tr("bd055.action." + str(existing))
		return
	_draft.bindings[_listening] = key
	_key_buttons[_listening].text = _preferences.key_name(key)
	_listening = ""
	_status.text = ""

func _load_draft(from_defaults: bool) -> void:
	_listening = ""
	_draft = {}
	for name in SECTIONS:
		_draft[name] = PREFERENCES.DEFAULTS[name].duplicate(true) if from_defaults else _preferences.section(name)
		for field in _draft[name]:
			if name == "bindings":
				_key_buttons[field].text = _preferences.key_name(_draft[name][field])
			else:
				_write_field(field, _draft[name][field])
	_write_field("language", "es" if from_defaults else _preferences.get_language())

func _write_field(field: String, value: Variant) -> void:
	var control: Control = _fields[field]
	if control is Range:
		control.value = float(value)
	elif control is BaseButton and not control is OptionButton:
		control.set_pressed_no_signal(value)
	else:
		var index: int = _choices[field].find(value)
		if index < 0 and field == "resolution":
			_choices[field] = _choices[field].duplicate()
			_choices[field].append(value)
			control.add_item(value)
			index = _choices[field].size() - 1
		control.select(maxi(0, index))

func _reset_draft() -> void:
	_load_draft(true)
	_status.text = "bd055.reset_pending"

func _commit() -> void:
	_listening = ""
	for name in SECTIONS:
		if name == "bindings":
			continue
		for field in _draft[name]:
			var control: Control = _fields[field]
			var old: Variant = _draft[name][field]
			if control is OptionButton:
				_draft[name][field] = _choices[field][control.selected]
			elif control is Range:
				_draft[name][field] = int(control.value) if old is int else control.value
			elif control is BaseButton:
				_draft[name][field] = control.button_pressed
	_preferences.apply_preferences(_draft, PREFERENCES.LANGUAGES[_language.selected])
	_status.text = "bd055.settings_saved" if _preferences.apply_and_save() == OK else "bd055.settings_error"

func show_menu() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_load_draft(false)
	show()
	_status.text = ""
	_tabs.get_tab_bar().grab_focus()

func _visibility_changed() -> void:
	if not visible:
		_listening = ""

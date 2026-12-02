extends Control

@onready var panel: Panel = $Panel
@onready var resume_btn: Button = $Panel/VBoxContainer/ResumeButton
@onready var settings_btn: Button = $Panel/VBoxContainer/SettingsButton
@onready var main_menu_btn: Button = $Panel/VBoxContainer/MainMenuButton
@onready var settings_menu: Control = $"/root/Main/UI/SettingsMenu"
@onready var main_menu: Control = $"/root/Main/UI/MainMenu"
@onready var game_manager: Node = $"/root/Main/GameManager"

var _was_captured := false

func _ready() -> void:
	resume_btn.pressed.connect(_on_resume)
	settings_btn.pressed.connect(_on_settings)
	main_menu_btn.pressed.connect(_on_main_menu)
	if settings_menu and not settings_menu.visibility_changed.is_connected(_on_settings_visibility_changed):
		settings_menu.visibility_changed.connect(_on_settings_visibility_changed)
	visible = false

	_translate_ui()
	# Connect to language changes via autoload
	var trans = get_node("/root/Translations")
	if trans:
		trans.language_changed.connect(_translate_ui)

func _translate_ui(_lang_code: String = "") -> void:
	var tr = TranslationServer
	resume_btn.text = tr.translate("menu.resume")
	settings_btn.text = tr.translate("menu.settings")
	main_menu_btn.text = tr.translate("menu.main_menu")

func show_pause() -> void:
	visible = true
	if panel:
		panel.visible = true
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_resume() -> void:
	if settings_menu and settings_menu.visible:
		settings_menu.hide()
	visible = false
	if panel:
		panel.visible = true
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_settings() -> void:
	if settings_menu:
		if panel:
			panel.visible = false
		settings_menu.call("show_menu")
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_settings_visibility_changed() -> void:
	if settings_menu and not settings_menu.visible and visible:
		if panel:
			panel.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_main_menu() -> void:
	if settings_menu and settings_menu.visible:
		settings_menu.hide()
	visible = false
	if panel:
		panel.visible = true
	var main_node := get_node_or_null("/root/Main")
	if main_node and main_node.has_method("cleanup_session"):
		main_node.cleanup_session()
		if main_node.is_in_group("campaign_chapters"):
			main_node.campaign_service().leave(main_node)
	elif multiplayer.has_multiplayer_peer():
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	if main_menu:
		main_menu.call("show_menu")

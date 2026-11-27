extends Control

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
	visible = false

	_translate_ui()
	# Connect to language changes via autoload
	var trans = get_node("/root/Translations")
	if trans:
		trans.language_changed.connect(_translate_ui)

func _translate_ui() -> void:
	var tr = TranslationServer
	resume_btn.text = tr.translate("menu.resume")
	settings_btn.text = tr.translate("menu.settings")
	main_menu_btn.text = tr.translate("menu.main_menu")

func show_pause() -> void:
	visible = true
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_resume() -> void:
	visible = false
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_settings() -> void:
	if settings_menu:
		settings_menu.call("show_menu")

func _on_main_menu() -> void:
	visible = false
	if multiplayer.has_multiplayer_peer():
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	if game_manager:
		game_manager.call("reset_game")
	if main_menu:
		main_menu.call("show_menu")

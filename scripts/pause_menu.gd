extends Control

const UI_STYLE := preload("res://scripts/bd048/erebus_ui.gd")
const CARD := preload("res://scripts/bd055/checkpoint_card.gd")

@onready var panel: PanelContainer = $Panel
@onready var resume_btn: Button = $Panel/VBoxContainer/ResumeButton
@onready var settings_btn: Button = $Panel/VBoxContainer/SettingsButton
@onready var main_menu_btn: Button = $Panel/VBoxContainer/MainMenuButton
@onready var map_btn: Button = $Panel/VBoxContainer/MapButton
@onready var retry_btn: Button = $Panel/VBoxContainer/RetryButton
@onready var settings_menu: Control = get_parent().get_node("SettingsMenu")
@onready var world: Node = get_parent().get_parent()

var _was_captured := false
var _freezes := false
var _map_open := false
var _retry_confirm: ConfirmationDialog

func _ready() -> void:
	resume_btn.pressed.connect(_on_resume)
	settings_btn.pressed.connect(_on_settings)
	main_menu_btn.pressed.connect(_on_main_menu)
	map_btn.pressed.connect(_open_map)
	$MapBack.pressed.connect(_close_map)
	retry_btn.pressed.connect(_confirm_retry)
	settings_menu.visibility_changed.connect(_on_settings_visibility_changed)
	_retry_confirm = ConfirmationDialog.new()
	_retry_confirm.theme = theme
	_retry_confirm.confirmed.connect(_retry)
	add_child(_retry_confirm)
	_freezes = world.is_in_group("campaign_chapters") or world.has_method("return_from_intro_menu")
	map_btn.visible = world.has_method("set_pause_map")
	retry_btn.visible = _freezes
	hide()

func _input(event: InputEvent) -> void:
	if not visible or settings_menu.visible or _retry_confirm.visible or not event.is_pressed() or event.is_echo():
		return
	if UI_STYLE.cancel_pressed(event) or (world.has_method("return_from_intro_menu")
			and event is InputEventKey and (event.physical_keycode == KEY_P or event.keycode == KEY_P)):
		get_viewport().set_input_as_handled()
		if _map_open:
			_close_map()
		else:
			_on_resume()

func show_pause() -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	panel.show()
	show()
	if _freezes:
		get_tree().paused = true
	_refresh_checkpoint()
	resume_btn.grab_focus()

func _refresh_checkpoint() -> void:
	var label: Label = $Panel/VBoxContainer/Checkpoint
	label.visible = _freezes
	if _freezes:
		var summary: Dictionary = world.campaign_service().save_summary()
		label.text = CARD.describe(summary) if not summary.is_empty() else tr("bd055.no_checkpoint")
		retry_btn.disabled = not world.campaign_service().can_continue()
	if map_btn.visible:
		map_btn.disabled = not world.get_node("GameManager").map_found
		map_btn.tooltip_text = "" if not map_btn.disabled else tr("depth.map_find")

func _on_resume() -> void:
	_dismiss()
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _dismiss() -> void:
	if _map_open:
		_close_map()
	if settings_menu.visible:
		settings_menu.hide()
	if _freezes:
		get_tree().paused = false
	hide()
	panel.show()

func _on_settings() -> void:
	panel.hide()
	settings_menu.show_menu()

func _on_settings_visibility_changed() -> void:
	if not settings_menu.visible and visible:
		panel.show()
		_refresh_checkpoint()
		settings_btn.grab_focus()

func _open_map() -> void:
	if world.set_pause_map(true):
		_map_open = true
		panel.hide()
		$MapBack.show()
		$MapBack.grab_focus()

func _close_map() -> void:
	_map_open = false
	$MapBack.hide()
	world.set_pause_map(false)
	panel.show()
	map_btn.grab_focus()

func _confirm_retry() -> void:
	_retry_confirm.title = tr("bd055.retry")
	_retry_confirm.dialog_text = tr("bd055.retry_confirm")
	_retry_confirm.ok_button_text = tr("bd055.retry")
	_retry_confirm.cancel_button_text = tr("menu.back")
	_retry_confirm.popup_centered(Vector2i(430, 0))

func _retry() -> void:
	_dismiss()
	world.campaign_service().retry_checkpoint()

func _on_main_menu() -> void:
	_dismiss()
	if world.has_method("return_from_intro_menu"):
		world.return_from_intro_menu()
		return
	world.cleanup_session()
	if world.is_in_group("campaign_chapters"):
		world.campaign_service().leave(world)
	get_parent().get_node("MainMenu").show_menu()

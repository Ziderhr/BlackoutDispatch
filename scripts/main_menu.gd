extends Control

const ART := preload("res://ui/erebus_art.tres")
const CARD := preload("res://scripts/bd055/checkpoint_card.gd")

@onready var single_player_btn: Button = $MenuContainer/ButtonsVBox/SinglePlayerButton
@onready var host_btn: Button = $MenuContainer/ButtonsVBox/HostButton
@onready var join_btn: Button = $MenuContainer/ButtonsVBox/JoinButton
@onready var settings_btn: Button = $MenuContainer/ButtonsVBox/SettingsButton
@onready var quit_btn: Button = $MenuContainer/ButtonsVBox/QuitButton
@onready var join_panel: Panel = $MenuContainer/JoinPanel
@onready var join_ip: LineEdit = $MenuContainer/JoinPanel/JoinVBox/IPEdit
@onready var join_port: LineEdit = $MenuContainer/JoinPanel/JoinVBox/PortEdit
@onready var join_connect: Button = $MenuContainer/JoinPanel/JoinVBox/ConnectButton
@onready var join_back: Button = $MenuContainer/JoinPanel/JoinVBox/BackButton
@onready var settings_menu: Control = get_parent().get_node("SettingsMenu")
@onready var menu_camera: Camera3D = $"/root/Main/MenuCamera"
@onready var main_script: Node = $"/root/Main"
@onready var menu_container: Control = $MenuContainer
@onready var buttons_vbox: Control = $MenuContainer/ButtonsVBox

var continue_btn: Button
var _campaign_status: Label
var _load_button: Button
var _load_view: ConfirmationDialog
var _title_yaw := 0.0
var _title_pitch := 0.0
var _camera_time := 0.0
var _campaign_confirm: ConfirmationDialog
var _connection_status: Label
var _connection_pending := false
var _connection_message := ""

func _ready() -> void:
	_connection_status = Label.new()
	_connection_status.name = "ConnectionStatus"
	_connection_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_connection_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var join_fields := join_connect.get_parent()
	join_fields.add_child(_connection_status)
	join_fields.move_child(_connection_status, join_connect.get_index())
	main_script.client_connection_status_changed.connect(_on_connection_status_changed)

	single_player_btn.pressed.connect(_on_single_player)
	if main_script.campaign_chapter:
		host_btn.hide()
		join_btn.hide()
		host_btn.disabled = true
		join_btn.disabled = true
		_setup_campaign_menu()
	else:
		host_btn.pressed.connect(_on_host)
		join_btn.pressed.connect(_on_join)
	settings_btn.pressed.connect(_on_settings)
	quit_btn.pressed.connect(_on_quit)
	join_connect.pressed.connect(_on_join_connect)
	join_back.pressed.connect(_on_join_back)
	join_panel.visible = false

	if menu_camera:
		menu_camera.current = true
		menu_camera.make_current()

	set_camera_pose()
	mount_title_art()
	_translate_ui()
	if continue_btn:
		_focus_campaign_menu.call_deferred()
	if settings_menu and not settings_menu.visibility_changed.is_connected(_on_settings_visibility_changed):
		settings_menu.visibility_changed.connect(_on_settings_visibility_changed)
	var trans = get_node("/root/Translations")
	if trans:
		trans.language_changed.connect(_translate_ui)

func _translate_ui(_lang_code: String = "") -> void:
	var tr := TranslationServer
	single_player_btn.text = tr.translate("campaign.new" if continue_btn else "menu.single_player")
	if continue_btn:
		continue_btn.text = tr.translate("campaign.continue")
		_campaign_confirm.title = tr.translate("campaign.new")
		_campaign_confirm.dialog_text = tr.translate("campaign.confirm_new")
		_campaign_confirm.ok_button_text = tr.translate("campaign.new")
		_campaign_confirm.cancel_button_text = tr.translate("menu.back")
		_refresh_campaign_status(main_script.campaign_service().message_key)
	host_btn.text = tr.translate("menu.host")
	join_btn.text = tr.translate("menu.join")
	settings_btn.text = tr.translate("menu.settings")
	quit_btn.text = tr.translate("menu.quit")
	_refresh_connection_controls()

	join_panel.get_node("JoinVBox/JoinTitle").text = tr.translate("menu.join_title")
	join_panel.get_node("JoinVBox/IPLabel").text = tr.translate("menu.ip_label")
	join_panel.get_node("JoinVBox/PortLabel").text = tr.translate("menu.port_label")

	if is_instance_valid(_load_button):
		_load_button.text = tr.translate("bd055.load")
		_load_view.title = _load_button.text
		_load_view.ok_button_text = tr.translate("bd055.load")
		_load_view.cancel_button_text = tr.translate("menu.back")

func _process(delta: float) -> void:
	if not menu_camera or not menu_camera.current or ART.menu_backdrop:
		return
	if get_node("/root/SettingsManager").get_accessibility_setting("reduced_motion"):
		menu_camera.rotation.y = _title_yaw
		menu_camera.rotation.x = _title_pitch
		return
	_camera_time += delta
	menu_camera.rotation.y = _title_yaw + sin(_camera_time * 0.28) * 0.075
	menu_camera.rotation.x = _title_pitch + sin(_camera_time * 0.19) * 0.035

func mount_title_art() -> void:
	$Backdrop.texture = ART.menu_backdrop
	var title := $MenuContainer/TitleContainer
	title.get_node("Wordmark").texture = ART.title_wordmark
	title.get_node("Wordmark").visible = ART.title_wordmark != null
	title.get_node("TitleLine1").visible = not title.get_node("Wordmark").visible
	title.get_node("TitleLine2").visible = not title.get_node("Wordmark").visible

func set_camera_pose() -> void:
	_title_yaw = menu_camera.rotation.y
	_title_pitch = menu_camera.rotation.x

func _setup_campaign_menu() -> void:
	continue_btn = single_player_btn.duplicate(0) as Button
	continue_btn.name = "ContinueButton"
	buttons_vbox.add_child(continue_btn)
	buttons_vbox.move_child(continue_btn, 0)
	continue_btn.pressed.connect(main_script.campaign_service().resume)
	_load_button = single_player_btn.duplicate(0) as Button
	_load_button.name = "LoadButton"
	buttons_vbox.add_child(_load_button)
	buttons_vbox.move_child(_load_button, single_player_btn.get_index() + 1)
	_load_button.pressed.connect(_open_load)
	_load_view = ConfirmationDialog.new()
	_load_view.theme = theme
	_load_view.confirmed.connect(main_script.campaign_service().resume)
	add_child(_load_view)
	_campaign_status = Label.new()
	_campaign_status.theme_type_variation = &"ErebusSecondary"
	_campaign_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	buttons_vbox.add_child(_campaign_status)
	_campaign_confirm = ConfirmationDialog.new()
	_campaign_confirm.theme = theme
	_campaign_confirm.confirmed.connect(main_script.campaign_service().new_campaign)
	add_child(_campaign_confirm)
	main_script.campaign_service().status_changed.connect(_refresh_campaign_status)

func _refresh_campaign_status(key: String) -> void:
	continue_btn.disabled = not main_script.campaign_service().can_continue()
	single_player_btn.disabled = not main_script.campaign_service().can_start_new()
	_load_button.disabled = continue_btn.disabled
	var summary: Dictionary = main_script.campaign_service().save_summary()
	var status: String = "" if key == "campaign.checkpoint_saved" else TranslationServer.translate(key)
	if not summary.is_empty():
		var checkpoint := CARD.describe(summary)
		status = checkpoint if status.is_empty() else checkpoint + "\n" + status
	_campaign_status.visible = not status.is_empty()
	_campaign_status.text = status

func _open_load() -> void:
	var service: Node = main_script.campaign_service()
	service.refresh_save()
	if not service.can_continue():
		return
	_load_view.dialog_text = CARD.describe(service.save_summary())
	_load_view.popup_centered(Vector2i(440, 0))

func _on_single_player() -> void:
	if continue_btn:
		if main_script.campaign_service().requires_new_confirmation():
			_campaign_confirm.popup_centered()
		else:
			main_script.campaign_service().new_campaign()
	else:
		main_script.start_single_player()

func _on_host() -> void:
	if main_script:
		main_script.start_host(4)

func _on_join() -> void:
	_show_join_panel()
	_on_connection_status_changed(false, "")

func _show_join_panel() -> void:
	menu_container.visible = true
	buttons_vbox.visible = false
	join_panel.visible = true

func _on_join_connect() -> void:
	var port_text := join_port.text.strip_edges()
	main_script.start_client(join_ip.text, port_text.to_int() if port_text.is_valid_int() else -1)

func _on_join_back() -> void:
	if _connection_pending:
		main_script.cancel_client_connection()
		return
	join_panel.visible = false
	buttons_vbox.visible = true
	menu_container.visible = true
	_on_connection_status_changed(false, "")

func handle_join_cancel() -> bool:
	if settings_menu.is_visible_in_tree():
		return false
	if not join_panel.is_visible_in_tree():
		return false
	_on_join_back()
	return true

func _on_connection_status_changed(pending: bool, message_key: String) -> void:
	_connection_pending = pending
	_connection_message = message_key
	if not message_key.is_empty():
		if not visible:
			show_menu()
		_show_join_panel()
	_refresh_connection_controls()
	if pending:
		join_back.grab_focus()
	elif not message_key.is_empty():
		join_connect.grab_focus()

func _refresh_connection_controls() -> void:
	_connection_status.visible = not _connection_message.is_empty()
	_connection_status.text = TranslationServer.translate(_connection_message) if _connection_status.visible else ""
	join_connect.disabled = _connection_pending
	join_ip.editable = not _connection_pending
	join_port.editable = not _connection_pending
	var retry := not _connection_pending and not _connection_message.is_empty()
	join_connect.text = TranslationServer.translate("menu.connect_retry" if retry else "menu.connect")
	join_back.text = TranslationServer.translate("menu.connect_cancel" if _connection_pending else "menu.back")

func _on_settings() -> void:
	settings_menu.show_menu()
	menu_container.visible = false

func _on_settings_visibility_changed() -> void:
	if settings_menu and not settings_menu.visible and visible and not join_panel.visible:
		menu_container.visible = true
		buttons_vbox.visible = true
		settings_btn.grab_focus()

func _on_quit() -> void:
	main_script.quit_game()

func hide_menu() -> void:
	visible = false
	if menu_camera:
		menu_camera.current = false
	if settings_menu:
		settings_menu.hide()

func show_menu() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if menu_camera:
		menu_camera.current = true
		menu_camera.make_current()
	join_panel.visible = false
	buttons_vbox.visible = true
	menu_container.visible = true
	_focus_campaign_menu()

func _focus_campaign_menu() -> void:
	if not is_inside_tree() or not visible or not is_instance_valid(continue_btn):
		return
	if not continue_btn.disabled:
		continue_btn.grab_focus()
	elif not single_player_btn.disabled:
		single_player_btn.grab_focus()
	else:
		settings_btn.grab_focus()

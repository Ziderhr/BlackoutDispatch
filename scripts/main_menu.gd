extends Control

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
@onready var settings_menu: Control = $SettingsMenu
@onready var menu_camera: Camera3D = $"/root/Main/MenuCamera"
@onready var main_script: Node = $"/root/Main"
@onready var menu_container: Control = $MenuContainer
@onready var buttons_vbox: Control = $MenuContainer/ButtonsVBox

func _ready() -> void:
	single_player_btn.pressed.connect(_on_single_player)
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

	_translate_ui()
	if settings_menu and not settings_menu.visibility_changed.is_connected(_on_settings_visibility_changed):
		settings_menu.visibility_changed.connect(_on_settings_visibility_changed)
	var trans = get_node("/root/Translations")
	if trans:
		trans.language_changed.connect(_translate_ui)

func _translate_ui(_lang_code: String = "") -> void:
	var tr := TranslationServer
	single_player_btn.text = tr.translate("menu.single_player")
	host_btn.text = tr.translate("menu.host")
	join_btn.text = tr.translate("menu.join")
	settings_btn.text = tr.translate("menu.settings")
	quit_btn.text = tr.translate("menu.quit")
	join_connect.text = tr.translate("menu.connect")
	join_back.text = tr.translate("menu.back")

	join_panel.get_node("JoinVBox/JoinTitle").text = tr.translate("menu.join_title")
	join_panel.get_node("JoinVBox/IPLabel").text = tr.translate("menu.ip_label")
	join_panel.get_node("JoinVBox/PortLabel").text = tr.translate("menu.port_label")

	if settings_menu:
		settings_menu.call("_translate_ui")

func _process(delta: float) -> void:
	if not menu_camera or not menu_camera.current:
		return
	var time := Time.get_ticks_msec() * 0.001
	var sway_amount := 0.15
	menu_camera.rotation.y = sin(time * 0.3) * sway_amount * 0.5
	menu_camera.rotation.x = cos(time * 0.2) * sway_amount * 0.3

func _on_single_player() -> void:
	_start_game(1)

func _on_host() -> void:
	_start_game(4)

func _start_game(max_clients: int) -> void:
	if main_script:
		main_script.start_host(max_clients)
	hide_menu()

func _on_join() -> void:
	menu_container.visible = true
	buttons_vbox.visible = false
	join_panel.visible = true
	join_ip.text = "127.0.0.1"
	join_port.text = "7777"

func _on_join_connect() -> void:
	var ip := join_ip.text.strip_edges()
	var port := join_port.text.to_int()
	if ip.is_empty() or port <= 0:
		return
	if main_script:
		main_script.start_client(ip, port)
	hide_menu()

func _on_join_back() -> void:
	join_panel.visible = false
	buttons_vbox.visible = true
	menu_container.visible = true

func _on_settings() -> void:
	settings_menu.show_menu()
	menu_container.visible = false

func _on_settings_visibility_changed() -> void:
	if settings_menu and not settings_menu.visible and visible and not join_panel.visible:
		menu_container.visible = true
		buttons_vbox.visible = true

func _on_quit() -> void:
	get_tree().quit()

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

extends Node3D

const PORT = 7777
const DEFAULT_IP = "127.0.0.1"

@export var player_scene: PackedScene = preload("res://scenes/player.tscn")

@onready var players_container: Node3D = $Players
@onready var main_menu: Control = $UI/MainMenu
@onready var pause_menu: Control = $UI/PauseMenu
@onready var menu_camera: Camera3D = $MenuCamera

func _ready() -> void:
	# Menu buttons are now handled by MainMenu UI
	# Ensure menu camera starts active
	if menu_camera:
		menu_camera.current = true
		menu_camera.make_current()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _on_pause_toggled():
			get_viewport().set_input_as_handled()

func _is_authoritative_server() -> bool:
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer is OfflineMultiplayerPeer:
		return true
	if peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return multiplayer.is_server()

func _on_pause_toggled() -> bool:
	var settings_menu := get_node_or_null("UI/SettingsMenu") as Control
	if settings_menu and settings_menu.visible:
		settings_menu.hide()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return true
	if pause_menu.visible:
		pause_menu._on_resume()
		return true
	# Only allow pause during gameplay (not in menus)
	var game_over := get_node_or_null("UI/GameOverOverlay") as Control
	if not main_menu.visible and not get_tree().is_paused() and (game_over == null or not game_over.visible):
		pause_menu.show_pause()
		return true
	return false

func start_host(max_clients: int) -> void:
	_clear_players()
	if multiplayer.connection_failed.is_connected(_on_client_connection_lost):
		multiplayer.connection_failed.disconnect(_on_client_connection_lost)
	if multiplayer.server_disconnected.is_connected(_on_client_connection_lost):
		multiplayer.server_disconnected.disconnect(_on_client_connection_lost)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, max_clients)
	if err != OK:
		push_error("Error al crear servidor ENet en puerto %d: %s" % [PORT, err])
		return
	multiplayer.multiplayer_peer = peer
	if not multiplayer.peer_connected.is_connected(_spawn_player):
		multiplayer.peer_connected.connect(_spawn_player)
	if not multiplayer.peer_disconnected.is_connected(_remove_player):
		multiplayer.peer_disconnected.connect(_remove_player)

	var game_manager := get_node_or_null("GameManager") as GameManager
	if game_manager:
		game_manager.reset_local_state()
	var director := get_node_or_null("AmbientEventDirector")
	if director and director.has_method("reset_schedule"):
		director.reset_schedule()

	_spawn_player(1)
	if game_manager:
		game_manager.start_round()
	_hide_menus()
	_switch_to_player_camera()

func start_client(ip: String, port: int) -> void:
	_clear_players()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(ip, port)
	if error != OK:
		push_error("Error al conectar al servidor: %s" % error)
		return

	if not multiplayer.connection_failed.is_connected(_on_client_connection_lost):
		multiplayer.connection_failed.connect(_on_client_connection_lost)
	if not multiplayer.server_disconnected.is_connected(_on_client_connection_lost):
		multiplayer.server_disconnected.connect(_on_client_connection_lost)
	multiplayer.multiplayer_peer = peer
	_hide_menus()
	# Camera will be activated by player's _ready()

func _on_client_connection_lost() -> void:
	cleanup_session()
	if main_menu and main_menu.has_method("show_menu"):
		main_menu.show_menu()

func cleanup_session() -> void:
	if multiplayer.connection_failed.is_connected(_on_client_connection_lost):
		multiplayer.connection_failed.disconnect(_on_client_connection_lost)
	if multiplayer.server_disconnected.is_connected(_on_client_connection_lost):
		multiplayer.server_disconnected.disconnect(_on_client_connection_lost)
	if multiplayer.has_multiplayer_peer():
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	_clear_players()
	var game_manager := get_node_or_null("GameManager") as GameManager
	if game_manager:
		game_manager.reset_local_state()
	var director := get_node_or_null("AmbientEventDirector")
	if director and director.has_method("reset_schedule"):
		director.reset_schedule()
	if menu_camera:
		menu_camera.current = true
		menu_camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _clear_players() -> void:
	if players_container == null:
		return
	for child in players_container.get_children():
		players_container.remove_child(child)
		child.queue_free()

func _spawn_player(id: int) -> void:
	if not _is_authoritative_server():
		return

	var player := player_scene.instantiate()
	player.name = str(id)
	player.velocity = Vector3.ZERO
	if id == 1:
		player.position = Vector3(-2.0, 0.2, 9.0)
	else:
		player.position = Vector3(2.0, 0.2, 9.0)
	players_container.add_child(player, true)
	var game_manager := get_node_or_null("GameManager") as GameManager
	if game_manager:
		game_manager.call_deferred("sync_player_state", id)

func _remove_player(id: int) -> void:
	if not _is_authoritative_server():
		return

	var player := players_container.get_node_or_null(str(id))
	if player:
		player.queue_free()

func _hide_menus() -> void:
	if main_menu:
		main_menu.hide_menu()
	if pause_menu:
		pause_menu.visible = false
	var settings_menu := get_node_or_null("UI/SettingsMenu") as Control
	if settings_menu:
		settings_menu.visible = false

func _switch_to_player_camera() -> void:
	if menu_camera:
		menu_camera.current = false

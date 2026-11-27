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
		_on_pause_toggled()

func _on_pause_toggled() -> void:
	if pause_menu.visible:
		pause_menu._on_resume()
	else:
		# Only allow pause during gameplay (not in menus)
		if not main_menu.visible and not get_tree().is_paused():
			pause_menu.show_pause()

func start_host(max_clients: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	peer.create_server(PORT, max_clients)
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_spawn_player)
	multiplayer.peer_disconnected.connect(_remove_player)

	_spawn_player(1)
	_hide_menus()
	_switch_to_player_camera()

func start_client(ip: String, port: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(ip, port)
	if error != OK:
		push_error("Error al conectar al servidor: %s" % error)
		return

	multiplayer.multiplayer_peer = peer
	_hide_menus()
	# Camera will be activated by player's _ready()

func _spawn_player(id: int) -> void:
	if not multiplayer.is_server():
		return

	var player := player_scene.instantiate()
	player.name = str(id)
	player.velocity = Vector3.ZERO
	if id == 1:
		player.position = Vector3(-2.0, 1.5, 9.0)
	else:
		player.position = Vector3(2.0, 1.5, 9.0)
	players_container.add_child(player, true)

func _remove_player(id: int) -> void:
	if not multiplayer.is_server():
		return

	var player := players_container.get_node_or_null(str(id))
	if player:
		player.queue_free()

func _hide_menus() -> void:
	if main_menu:
		main_menu.hide_menu()
	if pause_menu:
		pause_menu.visible = false

func _switch_to_player_camera() -> void:
	if menu_camera:
		menu_camera.current = false

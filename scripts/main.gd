extends Node3D

signal client_connection_status_changed(pending: bool, message_key: String)

const UI_INPUT := preload("res://scripts/bd048/erebus_ui.gd")
const PORT = 7777
const DEFAULT_IP = "127.0.0.1"

@export var campaign_chapter := false
@export var campaign_id := ""
@export var campaign_service_name := "Campaign"
@export var campaign_extraction_offset := Vector3.ZERO
@export var player_scene: PackedScene = preload("res://scenes/player.tscn")
@export_range(0.1, 60.0, 0.1) var client_connection_timeout := 10.0

var _client_connecting := false
var _client_deadline_msec := 0
var _client_resolve_id := IP.RESOLVER_INVALID_ID
var _client_port := 0
var _quitting := false

@onready var players_container: Node3D = $Players
@onready var main_menu: Control = $UI/MainMenu
@onready var pause_menu: Control = $UI/PauseMenu
@onready var menu_camera: Camera3D = $MenuCamera
@onready var _ambient_director: Node3D = $AmbientEventDirector
@onready var _audio_director: AudioDirector = get_node_or_null("AudioDirector") as AudioDirector

var _client_disconnect_handler: Callable
var _campaign_message: Label
var _campaign_message_timer: Timer

func campaign_service() -> Node:
	return get_tree().root.get_node(campaign_service_name)

func _enter_tree() -> void:
	if campaign_chapter:
		add_to_group("campaign_chapters")
		get_node("LevelGreybox/ExtractionZone").position += campaign_extraction_offset
		var spawner := get_node("MultiplayerSpawner")
		remove_child(spawner)
		spawner.free()
		var relay := get_node("Entity")
		var sync := relay.get_node("MultiplayerSynchronizer")
		relay.remove_child(sync)
		sync.free()

func _ready() -> void:
	$GameManager.round_restarted.connect(_restart_round_audio)
	if campaign_chapter:
		# This callback only polls pending ENet connections in the legacy scene.
		set_process(false)
		for node in find_children("*", "Area3D", true, false):
			if node is CampaignCheckpoint:
				node.body_entered.connect(_on_checkpoint_entered.bind(node.checkpoint_id))
		_campaign_message = Label.new()
		_campaign_message.position = Vector2(22, 22)
		_campaign_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_campaign_message.hide()
		$UI.add_child(_campaign_message)
		_campaign_message_timer = Timer.new()
		_campaign_message_timer.one_shot = true
		_campaign_message_timer.timeout.connect(_campaign_message.hide)
		add_child(_campaign_message_timer)
		campaign_service().status_changed.connect(_display_campaign_status)
		get_node("/root/SettingsManager").apply_world_brightness(self)
	get_tree().auto_accept_quit = false
	# Menu buttons are now handled by MainMenu UI
	# Ensure menu camera starts active
	if menu_camera:
		menu_camera.current = true
		menu_camera.make_current()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if not campaign_chapter or not campaign_service().is_transitioning():
			quit_game()

func quit_game() -> void:
	if _quitting:
		return
	_quitting = true
	_quit_after_cleanup.call_deferred()

func _quit_after_cleanup() -> void:
	cleanup_session()
	await AudioDirector.wait_for_playback_release(get_tree())
	get_tree().quit()

func _input(event: InputEvent) -> void:
	if UI_INPUT.cancel_pressed(event):
		if _on_pause_toggled():
			get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if not _client_connecting:
		return
	if Time.get_ticks_msec() >= _client_deadline_msec:
		_finish_client_attempt("menu.connection_timeout")
		return
	if _client_resolve_id != IP.RESOLVER_INVALID_ID:
		var status := IP.get_resolve_item_status(_client_resolve_id)
		if status == IP.RESOLVER_STATUS_DONE:
			var address := IP.get_resolve_item_address(_client_resolve_id)
			IP.erase_resolve_item(_client_resolve_id)
			_client_resolve_id = IP.RESOLVER_INVALID_ID
			_connect_client(address)
		elif status == IP.RESOLVER_STATUS_ERROR or status == IP.RESOLVER_STATUS_NONE:
			_finish_client_attempt("menu.connection_address_failed")
		return
	var peer := multiplayer.multiplayer_peer
	if peer is ENetMultiplayerPeer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		if players_container.has_node(str(multiplayer.get_unique_id())):
			_client_connecting = false
			client_connection_status_changed.emit(false, "")
			_hide_menus()
			_start_round_audio()
			if _audio_director:
				_audio_director.trigger_dispatch_duck()

func _is_authoritative_server() -> bool:
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer is OfflineMultiplayerPeer:
		return true
	if peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return multiplayer.is_server()

func _on_pause_toggled() -> bool:
	if main_menu.visible and main_menu.settings_menu.visible:
		main_menu.settings_menu.hide()
		return true
	if main_menu.handle_join_cancel():
		return true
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

func start_single_player() -> void:
	if _quitting:
		return
	cleanup_session()
	_start_local_round()

func start_campaign_round(snapshot: Dictionary, spawn: Vector3, show_intro: bool) -> void:
	var manager := $GameManager as GameManager
	var player := _spawn_local_campaign_player(spawn, show_intro)
	_hide_menus()
	player.camera.make_current()
	manager.restore_checkpoint(snapshot)
	manager.start_round()
	_start_round_audio()
	if show_intro and _audio_director:
		_audio_director.trigger_dispatch_duck()

func _spawn_local_campaign_player(spawn: Vector3, show_intro: bool) -> CharacterBody3D:
	var player := player_scene.instantiate() as CharacterBody3D
	var sync := player.get_node("MultiplayerSynchronizer")
	player.remove_child(sync)
	sync.free()
	player.name = "1"
	player.campaign_spawn = spawn
	player.show_intro = show_intro
	players_container.add_child(player)
	return player

func _display_campaign_status(key: String) -> void:
	_campaign_message.text = TranslationServer.translate(key) if not key.is_empty() else ""
	_campaign_message.visible = not key.is_empty() and not main_menu.visible
	_campaign_message_timer.stop()
	if key == "campaign.checkpoint_saved" and _campaign_message.visible:
		_campaign_message_timer.start(3.0)

func _on_checkpoint_entered(body: Node3D, checkpoint_id: String) -> void:
	var player := players_container.get_node_or_null("1") as CharacterBody3D
	if body == player and player.is_alive and not $GameManager.victory and not $GameManager.defeat:
		campaign_service().reach_checkpoint(self, checkpoint_id)

func prepare_campaign_unload() -> void:
	cleanup_session()
	_campaign_message_timer.stop()
	_campaign_message.hide()
	process_mode = Node.PROCESS_MODE_DISABLED

func show_campaign_menu() -> void:
	process_mode = Node.PROCESS_MODE_INHERIT
	main_menu.show_menu()

func start_host(max_clients: int) -> void:
	if campaign_chapter or _quitting:
		return
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, max_clients)
	if err != OK:
		push_error("Error al crear servidor ENet en puerto %d: %s" % [PORT, err])
		return
	cleanup_session()
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_spawn_player)
	multiplayer.peer_disconnected.connect(_remove_player)
	_start_local_round()

func _start_local_round() -> void:
	if campaign_chapter:
		start_campaign_round({"doors": [], "breakers": []}, Vector3(-2.0, 0.2, 9.0), true)
		return
	var game_manager := get_node_or_null("GameManager") as GameManager
	_start_round_audio()
	_spawn_player(1)
	if game_manager:
		game_manager.start_round()
	_hide_menus()
	_switch_to_player_camera()

func start_client(ip: String, port: int) -> void:
	if campaign_chapter or _quitting or _client_connecting:
		return
	var address := ip.strip_edges()
	if address.is_empty() or port < 1 or port > 65535:
		client_connection_status_changed.emit(false, "menu.connection_invalid")
		return
	cleanup_session()
	_client_connecting = true
	_client_port = port
	_client_deadline_msec = Time.get_ticks_msec() + roundi(client_connection_timeout * 1000.0)
	client_connection_status_changed.emit(true, "menu.connection_pending")
	if address.is_valid_ip_address():
		_connect_client(address)
	else:
		_client_resolve_id = IP.resolve_hostname_queue_item(address)
		if _client_resolve_id == IP.RESOLVER_INVALID_ID:
			_finish_client_attempt("menu.connection_address_failed")

func _connect_client(address: String) -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(address, _client_port) != OK:
		_finish_client_attempt("menu.connection_failed")
		return

	_client_disconnect_handler = _handle_client_disconnect.bind(peer)
	multiplayer.connection_failed.connect(_client_disconnect_handler, CONNECT_DEFERRED)
	multiplayer.server_disconnected.connect(_client_disconnect_handler, CONNECT_DEFERRED)
	multiplayer.multiplayer_peer = peer

func cancel_client_connection() -> void:
	if _client_connecting:
		_finish_client_attempt("menu.connection_cancelled")

func _on_client_connection_lost() -> void:
	var message := "menu.connection_failed" if _client_connecting else "menu.connection_lost"
	_finish_client_attempt(message)

func _finish_client_attempt(message: String) -> void:
	cleanup_session()
	client_connection_status_changed.emit(false, message)

func _start_round_audio() -> void:
	_ambient_director.start_schedule()
	if _audio_director:
		_audio_director.start_session_audio()

func _stop_round_audio() -> void:
	_ambient_director.stop_schedule()
	if _audio_director:
		_audio_director.stop_session_audio()
	for record in get_tree().get_nodes_in_group("narrative_records"):
		record.stop_audio()
	for player in players_container.get_children():
		player.stop_round_audio()

func _restart_round_audio() -> void:
	var was_active := _audio_director and _audio_director.is_session_audio_active()
	_stop_round_audio()
	if was_active and not _quitting:
		_start_round_audio()

func cleanup_session() -> void:
	# A synchronizer signal can run while Godot is still decoding a packet.
	var peer := multiplayer.multiplayer_peer
	if multiplayer.get_remote_sender_id() != 0:
		_cleanup_after_replication.call_deferred(peer)
		return
	_stop_round_audio()
	if _client_disconnect_handler.is_valid():
		multiplayer.connection_failed.disconnect(_client_disconnect_handler)
		multiplayer.server_disconnected.disconnect(_client_disconnect_handler)
		_client_disconnect_handler = Callable()
	if multiplayer.peer_connected.is_connected(_spawn_player):
		multiplayer.peer_connected.disconnect(_spawn_player)
	if multiplayer.peer_disconnected.is_connected(_remove_player):
		multiplayer.peer_disconnected.disconnect(_remove_player)
	if not peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		if peer:
			peer.close()
	_clear_players()
	_client_connecting = false
	if _client_resolve_id != IP.RESOLVER_INVALID_ID:
		IP.erase_resolve_item(_client_resolve_id)
		_client_resolve_id = IP.RESOLVER_INVALID_ID
	var game_manager := get_node_or_null("GameManager") as GameManager
	if game_manager:
		game_manager.reset_local_state()
	if menu_camera:
		menu_camera.current = true
		menu_camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _cleanup_after_replication(peer: MultiplayerPeer) -> void:
	if multiplayer.multiplayer_peer == peer:
		cleanup_session()

func _handle_client_disconnect(peer: ENetMultiplayerPeer) -> void:
	if multiplayer.multiplayer_peer == peer:
		_on_client_connection_lost()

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

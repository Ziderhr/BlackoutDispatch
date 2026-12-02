extends SceneTree

var _main: Node3D
var _net: MultiplayerAPI
var _players: Node3D
var _role: String
var _failures := 0
var _deltas_before_close := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or args[0] not in ["host", "client", "observer", "early-host", "early-client", "delta-host", "delta-client"]:
		push_error("Indica un rol para la prueba de cierre cooperativo")
		quit(2)
		return
	_role = args[0]
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if condition:
		print(_role, " PASS: ", description)
	else:
		_failures += 1
		push_error(_role + " FAIL: " + description)

func _wait_for(predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await physics_frame
	return predicate.call()

func _join() -> bool:
	_main.start_client("127.0.0.1", 7777)
	return await _wait_for(func() -> bool:
		return _net.multiplayer_peer is ENetMultiplayerPeer and _players.has_node(str(_net.get_unique_id())))

func _leave_to_menu() -> void:
	_main.get_node("UI/PauseMenu").main_menu_btn.pressed.emit()

func _run() -> void:
	_main = load("res://scenes/main.tscn").instantiate() as Node3D
	root.add_child(_main)
	_net = _main.get_multiplayer()
	_players = _main.get_node("Players")
	match _role:
		"host":
			_main.start_host(4)
			_check(await _wait_for(func() -> bool: return _players.get_child_count() == 3), "entran ambos clientes")
			_check(await _wait_for(func() -> bool: return _players.get_child_count() == 2), "retira al cliente que sale")
			_check(await _wait_for(func() -> bool: return _players.get_child_count() == 3), "crea una réplica al reconectar")
			_check(await _wait_for(func() -> bool: return _players.get_child_count() == 2), "retira al cliente que cierra la ventana")
			_leave_to_menu()
			_check(_players.get_child_count() == 0, "el host limpia sus jugadores")
		"client":
			_check(await _join(), "establece la primera conexión")
			var previous_id := _net.get_unique_id()
			_check(await _wait_for(func() -> bool: return _players.get_child_count() == 3), "ve a todos los jugadores")
			Input.action_press("move_forward")
			await create_timer(0.35).timeout
			_leave_to_menu()
			Input.action_release("move_forward")
			_check(_players.get_child_count() == 0 and _net.multiplayer_peer is OfflineMultiplayerPeer,
				"salir al menú limpia réplicas y sesión")
			await create_timer(0.75).timeout
			_check(await _join(), "reconecta tras el cierre")
			_check(_net.get_unique_id() != previous_id and not _players.has_node(str(previous_id)),
				"el cliente recibe una réplica nueva")
			Input.action_press("move_forward")
			await create_timer(0.45).timeout
			_main.tree_exiting.connect(func() -> void:
				_check(_net.multiplayer_peer is OfflineMultiplayerPeer and _players.get_child_count() == 0,
					"cerrar la ventana detiene la red antes de destruir la escena")
				_check(not (_main.get_node("AudioDirector") as AudioDirector).is_session_audio_active(),
					"el cierre normal detiene el audio antes de destruir la escena")
				print(_role, " SESSION_SHUTDOWN_RESULT failures=", _failures))
			root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
			return
		"observer":
			_check(await _join(), "observador entra")
			_check(await _wait_for(func() -> bool: return _players.get_child_count() == 3), "el observador ve al cliente")
			_check(await _wait_for(func() -> bool: return _players.get_child_count() == 2), "el observador pierde la réplica anterior")
			_check(await _wait_for(func() -> bool: return _players.get_child_count() == 3), "el observador recibe la réplica nueva")
			_check(await _wait_for(func() -> bool: return _net.multiplayer_peer is OfflineMultiplayerPeer),
				"el cierre del host devuelve el cliente al menú")
			_check(_players.get_child_count() == 0 and _main.get_node("UI/MainMenu").visible,
				"el observador limpia la réplica local y las remotas")
		"early-host":
			_main.start_host(4)
			_net.peer_connected.connect(func(_id: int) -> void: _leave_to_menu(), CONNECT_ONE_SHOT)
			_check(await _wait_for(func() -> bool: return _net.multiplayer_peer is OfflineMultiplayerPeer),
				"el host cierra mientras se replica una incorporación")
			await create_timer(0.15).timeout
			_check(_players.get_child_count() == 0, "el cierre durante una incorporación elimina las réplicas")
		"early-client":
			_main.start_client("127.0.0.1", 7777)
			_check(await _wait_for(func() -> bool: return _net.multiplayer_peer is OfflineMultiplayerPeer),
				"el cliente vuelve al menú si el host cierra durante la incorporación")
		"delta-host":
			_main.start_host(4)
			var player := _players.get_node("1") as CharacterBody3D
			player.set_physics_process(false)
			_check(await _wait_for(func() -> bool: return _players.get_child_count() == 2), "entra el cliente que recibirá las actualizaciones")
			await create_timer(1.2).timeout
			var entity := _main.get_node("Entity") as CharacterBody3D
			player.global_position.x += 0.5
			entity.global_position.x += 0.5
			_check(await _wait_for(func() -> bool: return _players.get_child_count() == 1), "un cierre durante un delta retira al cliente")
			_leave_to_menu()
		"delta-client":
			_check(await _join(), "cliente conectado antes de recibir deltas de movimiento")
			await create_timer(0.35).timeout
			var host_sync := _players.get_node("1/MultiplayerSynchronizer") as MultiplayerSynchronizer
			var entity_sync := _main.get_node("Entity/MultiplayerSynchronizer") as MultiplayerSynchronizer
			host_sync.delta_synchronized.connect(_leave_during_delta)
			entity_sync.delta_synchronized.connect(_leave_during_delta)
			_check(await _wait_for(func() -> bool: return _net.multiplayer_peer is OfflineMultiplayerPeer),
				"el cliente sale al menú durante la aplicación de un delta")
			_check(_deltas_before_close == 2, "se completan ambos deltas antes de retirar las réplicas")
	print(_role, " SESSION_SHUTDOWN_RESULT failures=", _failures)
	_main.cleanup_session()
	await AudioDirector.wait_for_playback_release(self)
	quit(0 if _failures == 0 else 1)

func _leave_during_delta() -> void:
	if _net.multiplayer_peer is ENetMultiplayerPeer:
		_deltas_before_close += 1
		_leave_to_menu()

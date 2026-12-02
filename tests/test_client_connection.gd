extends SceneTree

var _main: Node3D
var _menu: Control
var _net: MultiplayerAPI
var _status: Label
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		push_error("FAIL: " + message)

func _wait_for(predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 4500
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await physics_frame
	return predicate.call()

func _run() -> void:
	_main = load("res://scenes/main.tscn").instantiate() as Node3D
	root.add_child(_main)
	_menu = _main.get_node("UI/MainMenu")
	_net = _main.get_multiplayer()
	_status = _menu.get_node("MenuContainer/JoinPanel/JoinVBox/ConnectionStatus")
	var args := OS.get_cmdline_user_args()
	match args[0] if not args.is_empty() else "ui":
		"host":
			_main.start_host(4)
			_check(await _wait_for(func() -> bool: return _main.get_node("Players").get_child_count() == 2),
				"el anfitrión recibe un cliente")
			await create_timer(0.45).timeout
			_main.cleanup_session()
			await create_timer(0.15).timeout
		"client":
			await _test_connected()
		_:
			await _test_failures()
	print("CLIENT_CONNECTION_RESULT failures=", _failures)
	_main.cleanup_session()
	await AudioDirector.wait_for_playback_release(self)
	quit(0 if _failures == 0 else 1)

func _test_failures() -> void:
	_main.client_connection_timeout = 0.35
	_menu.join_btn.pressed.emit()
	_menu.join_port.text = "65536"
	_menu.join_connect.pressed.emit()
	_check(_status.text == TranslationServer.translate("menu.connection_invalid") and _menu.join_panel.visible,
		"un puerto inválido muestra el error sin cerrar el panel")
	_menu.join_port.text = "7777"
	_menu.join_connect.pressed.emit()
	_check(_status.is_visible_in_tree() and _menu.join_connect.disabled and not _menu.join_ip.editable
		and _status.text == TranslationServer.translate("menu.connection_pending"), "conectando bloquea el formulario y anuncia el estado")
	var translations := root.get_node("Translations")
	var known_labels := ["Conectando…", "Connecting…", "Conectando…", "Connexion en cours…"]
	for index in range(4):
		translations._on_language_changed(["es", "en", "pt", "fr"][index])
		_check(_status.text == known_labels[index]
			and _menu.join_back.text == TranslationServer.translate("menu.connect_cancel"),
			"el indicador y Cancelar se actualizan al cambiar de idioma")
	_menu.join_back.pressed.emit()
	_check(_status.text == TranslationServer.translate("menu.connection_cancelled")
		and not _menu.join_connect.disabled and _net.multiplayer_peer is OfflineMultiplayerPeer,
		"Cancelar detiene el intento y permite reintentar")
	_menu.join_connect.pressed.emit()
	_check(await _wait_for(func() -> bool: return _status.text == TranslationServer.translate("menu.connection_timeout")),
		"el plazo sin respuesta activa el error de timeout")
	_check(_menu.join_panel.visible and _menu.join_ip.text == "127.0.0.1" and _menu.join_port.text == "7777"
		and _menu.join_connect.text == TranslationServer.translate("menu.connect_retry"), "Reintentar conserva dirección y puerto")
	_main.client_connection_timeout = 2.0
	_menu.join_ip.text = "/invalid"
	_menu.join_connect.pressed.emit()
	_check(await _wait_for(func() -> bool: return _status.text == TranslationServer.translate("menu.connection_address_failed")),
		"un nombre que no resuelve muestra un error específico")
	_menu.join_ip.text = "localhost"
	_menu.join_connect.pressed.emit()
	_check(_main._on_pause_toggled() and _net.multiplayer_peer is OfflineMultiplayerPeer,
		"Escape cancela una resolución de nombre pendiente")
	await create_timer(0.1).timeout
	_check(_status.text == TranslationServer.translate("menu.connection_cancelled"),
		"una resolución cancelada no abre una conexión tardía")
	_check(_main._on_pause_toggled() and not _menu.join_panel.visible and _menu.buttons_vbox.visible,
		"Escape vuelve al menú principal desde el formulario")

func _test_connected() -> void:
	_menu.join_btn.pressed.emit()
	_menu.join_ip.text = "localhost"
	_menu.join_connect.pressed.emit()
	_check(_menu.visible and _menu.join_connect.disabled, "el indicador sigue visible durante la resolución del nombre")
	_check(await _wait_for(func() -> bool: return not _menu.visible), "el menú se oculta al entrar a la partida")
	_check(_main.has_node("Players/" + str(_net.get_unique_id())), "la entrada espera la réplica local")
	_check(await _wait_for(func() -> bool: return _status.text == TranslationServer.translate("menu.connection_lost")),
		"cerrar el host muestra el aviso y devuelve al formulario")
	_check(_menu.join_panel.is_visible_in_tree() and _menu.join_ip.text == "localhost"
		and _net.multiplayer_peer is OfflineMultiplayerPeer, "tras la desconexión conserva los datos para Reintentar")

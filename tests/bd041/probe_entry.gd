extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", message)

func _run() -> void:
	var socket := PacketPeerUDP.new()
	_check(socket.bind(7777) == OK, "UDP 7777 reservado para la prueba")
	var path := ProjectSettings.get_setting("application/run/main_scene") as String
	var main := (load(path) as PackedScene).instantiate()
	root.add_child(main)
	var menu := main.get_node("UI/MainMenu")
	_check(not menu.host_btn.visible and not menu.join_btn.visible and not menu.join_panel.visible,
		"la entrada de producción ofrece solo juego individual")
	main.start_host(4)
	main.start_client("127.0.0.1", 7777)
	_check(main.multiplayer.multiplayer_peer is OfflineMultiplayerPeer and not main.has_node("Players/1"),
		"la escena individual bloquea los accesos programáticos a ENet")
	menu.single_player_btn.pressed.emit()
	await physics_frame
	_check(main.has_node("Players/1") and main.get_node("Players").get_child_count() == 1,
		"una persona puede iniciar con el puerto ocupado")
	_check(not main.has_node("MultiplayerSpawner") and not main.has_node("Entity/MultiplayerSynchronizer")
		and not main.has_node("Players/1/MultiplayerSynchronizer"), "la escena individual prescinde de replicadores")
	menu = main.get_node("UI/MainMenu")
	main.get_node("UI/PauseMenu").main_menu_btn.pressed.emit()
	_check(menu.visible and not main.has_node("Players/1"), "volver al menú libera el avatar")
	socket.close()
	await AudioDirector.wait_for_playback_release(self)
	main.queue_free()
	await process_frame
	print("BD041_ENTRY_RESULT failures=", failures)
	quit(1 if failures else 0)

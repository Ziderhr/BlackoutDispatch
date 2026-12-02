extends SceneTree

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		_failures += 1
		push_error("FAIL: " + description)

func _run() -> void:
	var socket := PacketPeerUDP.new()
	if socket.bind(7777) != OK:
		push_error("El puerto debe estar libre para preparar la prueba de INC-01")
		quit(2)
		return
	var main := load("res://scenes/main.tscn").instantiate() as Node3D
	root.add_child(main)
	var menu := main.get_node("UI/MainMenu") as Control
	menu.single_player_btn.pressed.emit()
	await physics_frame
	await process_frame
	var player := main.get_node_or_null("Players/1") as CharacterBody3D
	var net := main.get_multiplayer()
	_check(player != null and not menu.visible and net.is_server() and net.get_unique_id() == 1
		and net.multiplayer_peer is OfflineMultiplayerPeer, "INC-01: el botón inicia una partida offline con UDP 7777 ocupado")
	if player:
		var manager := main.get_node("GameManager") as GameManager
		var director := main.get_node("PacingDirector") as PacingDirector
		var door := main.get_node("LevelGreybox/MainEntranceDoor") as Door
		door.get_node("DoorSound").stream = null
		player.global_position = door.global_position + Vector3(0, 0.1, -1.0)
		door.request_interact(1)
		_check(door.is_open() and director.player_count == 1, "INC-01: RPC local de puerta y director conservan autoridad")
		manager.reset_game()
		_check(not door.is_open() and player.is_alive and director._waiting_for_entry, "INC-01: Reintentar repone la partida offline")

		main.get_node("UI/PauseMenu")._on_main_menu()
		menu.single_player_btn.pressed.emit()
		_check(main.has_node("Players/1") and net.multiplayer_peer is OfflineMultiplayerPeer,
			"INC-01: volver al menú permite iniciar otra partida con el puerto ocupado")
	socket.close()
	main.cleanup_session()
	await AudioDirector.wait_for_playback_release(self)
	main.free()
	await physics_frame
	print("SOLO_REGRESSION_RESULT failures=", _failures)
	quit(0 if _failures == 0 else 1)

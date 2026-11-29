extends SceneTree

const PORT := 7777
const HOST := "127.0.0.1"
var role := ""
var failures: Array[String] = []

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a == "host" or a == "client":
			role = a
			break
	if role.is_empty():
		role = "client"
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if condition:
		print(role, " PASS: ", description)
	else:
		failures.append(description)
		push_error(role + " FAIL: " + description)

func _run() -> void:
	var main := load("res://scenes/main.tscn").instantiate() as Node3D
	root.add_child(main)
	await process_frame
	var net := main.get_multiplayer()
	if role == "host":
		main.start_host(2)
		var elapsed := 0.0
		while net.get_peers().is_empty() and elapsed < 12.0:
			await process_frame
			elapsed += 1.0 / 60.0
		_check(not net.get_peers().is_empty(), "cliente conecta al host ENet en puerto 7777")
		var entity := main.get_node("Entity") as Entity
		var director := main.get_node("PacingDirector") as PacingDirector
		await create_timer(0.3).timeout
		_check(director.player_count == 2, "el director adapta el ritmo al equipo de dos jugadores")
		_check(director._hunt_duration(2) == 32.0 and director._hunt_duration(3) == 35.0, "la cacería cooperativa usa la ventana más larga")
		entity.start_stalking(Vector3(2.0, 0.0, -7.0), Vector3(0.0, 0.0, 9.0))
		await create_timer(0.5).timeout
		entity.start_hunting(Vector3(2.0, 0.0, 9.0))
		entity.set_physics_process(false)
		entity._state = Entity.STATE_CHASE
		await create_timer(1.0).timeout
		_check((main.get_node("Players") as Node3D).get_child_count() == 2, "host crea la réplica del jugador cliente")
		var host_player := main.get_node("Players/1") as CharacterBody3D
		entity.start_stalking(Vector3(10.0, 0.0, 12.0), host_player.global_position)
		host_player.head.look_at(entity.global_position + Vector3.UP * 1.65)
		director._start_cooldown()
		director._phase_elapsed = PacingDirector.RETREAT_LIMIT
		var ambient := main.get_node("AmbientEventDirector") as Node3D
		ambient._play_event.rpc(0, NodePath("../LevelGreybox/Lights/EmergencyLightCorridor"), Vector3.ZERO)
		await create_timer(1.2).timeout
		_check(director.phase == PacingDirector.Phase.DORMANT and not entity.visible,
			"la autoridad completa la retirada con desvanecimiento")
		var game_manager := main.get_node("GameManager") as GameManager
		game_manager.set_process(false)
		game_manager.extraction_duration = 0.3
		var breakers := get_nodes_in_group("breakers")
		for breaker in breakers:
			(breaker as LightSwitch)._apply_state.rpc(true, 1)
		game_manager._check_breakers()
		_check(game_manager.breakers_activated == 3 and game_manager.extraction_enabled, "host cuenta y activa los tres generadores")
		var generator_door := main.get_node("LevelGreybox/GeneratorDoor") as Door
		generator_door._apply_state.rpc(true, 1)
		host_player.global_position = Vector3(0.0, 1.5, 12.0)
		await physics_frame
		await physics_frame
		await create_timer(0.4).timeout
		_check((main.get_node("LevelGreybox/ExtractionZone") as Area3D).get_overlapping_bodies().size() == 2, "ambos jugadores cooperativos están en el área de extracción")
		game_manager._check_extraction(0.1)
		_check(not game_manager.victory, "la extracción no termina antes de completar la secuencia")
		game_manager._check_extraction(0.1)
		game_manager._check_extraction(0.1)
		_check(game_manager.victory, "el host declara la victoria tras la extracción cooperativa")
		# Keep the authoritative peer alive until the client has checked the
		# synchronized objective and victory state.
		await create_timer(3.0).timeout
	else:
		main.start_client(HOST, PORT)
		var elapsed := 0.0
		while net.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED and elapsed < 12.0:
			await process_frame
			elapsed += 1.0 / 60.0
		_check(net.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED, "cliente completa el handshake ENet")
		var players_container := main.get_node("Players") as Node3D
		var my_id := str(net.get_unique_id())
		var player_wait := 0.0
		while players_container.get_node_or_null(my_id) == null and player_wait < 5.0:
			await process_frame
			player_wait += 1.0 / 60.0
		var client_player := players_container.get_node_or_null(my_id) as CharacterBody3D
		if client_player:
			client_player.get_node("HUD/Root/ExtractionSignal").stream = null
			client_player.global_position = Vector3(0.0, 1.5, 12.0)
		var entity := main.get_node("Entity") as Entity
		_check(not entity.visible, "la Entidad comienza ausente en el cliente")
		await create_timer(0.5).timeout
		_check(entity.visible and entity._pacing_mode == Entity.PacingMode.STALKING, "acecho y visibilidad se replican al cliente")
		var sync_elapsed := 0.0
		while (entity._state != Entity.STATE_CHASE or entity.global_position.distance_to(Vector3(2.0, 0.0, -7.0)) > 0.2) and sync_elapsed < 8.0:
			await process_frame
			sync_elapsed += 1.0 / 60.0
		_check(entity._state == Entity.STATE_CHASE, "estado de la entidad se replica del host al cliente")
		_check(entity.global_position.distance_to(Vector3(2.0, 0.0, -7.0)) <= 0.2, "posición de la entidad se replica del host al cliente")
		var fade_deadline := Time.get_ticks_msec() + 3500
		while (not entity.is_retreat_fading() or entity._retreat_opacity >= 1.0) and Time.get_ticks_msec() < fade_deadline:
			await physics_frame
		_check(entity.visible and entity._retreat_opacity > 0.0 and entity._retreat_opacity < 1.0,
			"el desvanecimiento de la retirada se replica antes de ocultar la Entidad")
		var light := main.get_node("LevelGreybox/Lights/EmergencyLightCorridor") as Light3D
		_check(light.get("_event_flicker_remaining") > 0.0, "el cliente recibe eventos ambientales durante la partida")
		await create_timer(2.0).timeout
		var game_manager := main.get_node("GameManager") as GameManager
		_check(game_manager.breakers_activated == 3 and game_manager.extraction_enabled, "objetivo de energía se replica en el cliente")
		_check((main.get_node("LevelGreybox/GeneratorDoor") as Door).is_open(), "estado de la puerta se replica al cliente")
		_check(game_manager.victory, "resultado de extracción se replica a todos los clientes")
		_check(not entity.visible and entity._pacing_mode == Entity.PacingMode.DORMANT, "el fin de ronda oculta la Entidad en el cliente")
	print(role, " NETWORK_RESULT failures=", failures.size())
	for audio in main.find_children("*", "AudioStreamPlayer3D", true, false):
		audio.stop()
	await create_timer(0.2).timeout
	quit(0 if failures.is_empty() else 1)

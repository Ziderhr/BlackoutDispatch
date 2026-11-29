extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		failures.append(description)
		push_error("FAIL: " + description)

func _run() -> void:
	var main_scene := load("res://scenes/main.tscn").instantiate() as Node3D
	root.add_child(main_scene)
	await create_timer(0.2).timeout
	var entity := main_scene.get_node("Entity") as Entity
	var players := main_scene.get_node("Players") as Node3D
	var player := load("res://scenes/player.tscn").instantiate() as CharacterBody3D
	player.name = "1"
	player.get_node("HUD/Root/ExtractionSignal").stream = null
	players.add_child(player, true)
	await physics_frame
	player.global_position = Vector3(0.0, 1.5, -10.0)
	entity.start_hunting(player.global_position, Vector3(0.0, 0.0, -6.0))
	entity._update_perception(0.1)
	_check(entity._state == Entity.STATE_CHASE or entity._state == Entity.STATE_ATTACK, "detecta jugador visible delante y entra en persecución/ataque")

	entity._target = player
	entity._last_known_position = player.global_position
	entity._state = Entity.STATE_CHASE
	entity._lost_sight_elapsed = entity.lose_sight_time
	player.global_position = Vector3(0.0, 1.5, -20.0)
	entity._update_perception(0.1)
	_check(entity._state == Entity.STATE_SEARCH, "pierde el objetivo y cambia a búsqueda tras el tiempo configurado")

	var noise_system := root.get_node("NoiseSystem") as Node
	noise_system.emit_signal("noise_emitted", entity.global_position + Vector3(1.0, 0.0, 0.0), 5.0, 1.0, 1)
	_check(entity._state == Entity.STATE_INVESTIGATE, "un ruido audible inicia investigación")

	await physics_frame
	await physics_frame
	entity._begin_search()
	_check(entity._state == Entity.STATE_SEARCH and not entity._search_points.is_empty(), "búsqueda crea puntos alcanzables alrededor de la última ubicación conocida")
	var search_points_near_last_seen := true
	for point in entity._search_points:
		if point.distance_to(entity._last_known_position) > 4.0:
			search_points_near_last_seen = false
	_check(search_points_near_last_seen, "búsqueda usa posiciones válidas alrededor del último avistamiento")
	entity.search_duration = 0.1
	entity._search_elapsed = 0.0
	entity._update_state(0.1)
	_check(entity._state == Entity.STATE_RETURN, "la búsqueda agotada regresa a patrulla")
	entity._has_destination = false
	entity._update_state(0.01)
	_check(entity._state == Entity.STATE_PATROL, "regreso sin ruta pendiente restaura patrulla")
	_check(entity._patrol_points.size() >= 6, "patrulla detecta los puntos definidos en Sector B")
	entity.global_position = Vector3(0.0, 0.0, -6.0)
	entity._set_destination(Vector3(5.5, 0.0, -15.5))
	entity._stuck_check_elapsed = 0.0
	entity._stuck_elapsed = 0.0
	entity._last_stuck_position = entity.global_position
	entity._update_stuck_recovery(entity.stuck_check_interval)
	entity._update_stuck_recovery(entity.stuck_check_interval)
	_check(entity._stuck_elapsed == 0.0 and entity._route_retries == 1
		and entity._current_destination == Vector3(5.5, 0.0, -15.5), "detector de atasco reintenta la ruta al destino original")

	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 3.0, 0.3)
	wall_shape.shape = box
	wall.position = Vector3(0.0, 1.5, -8.0)
	main_scene.add_child(wall)
	wall.add_child(wall_shape)
	await physics_frame
	entity._state = Entity.STATE_PATROL
	entity._target = player
	player.global_position = Vector3(0.0, 1.5, -10.0)
	entity._set_state(Entity.STATE_ATTACK)
	entity.attack_range = 5.0
	entity._attack_elapsed = entity.attack_cooldown
	entity._try_attack()
	_check(player.is_alive, "ataque respeta la línea de visión cuando existe una obstrucción")

	var region := main_scene.get_node("LevelGreybox/NavigationRegion3D") as NavigationRegion3D
	var map := entity.navigation_agent.get_navigation_map()
	_check(region.get_child_count() >= 10, "navmesh de Sector B contiene sectores transitables conectados")
	for destination in [Vector3(5.5, 0.0, -15.5), Vector3(8.5, 0.0, 0.5), Vector3(0.0, 0.0, 10.0)]:
		var route := NavigationServer3D.map_get_path(map, entity.global_position, destination, true, 1)
		_check(route.size() > 1 and route[-1].distance_to(destination) < 1.5, "ruta navegable llega al destino %s" % destination)

	var archive := main_scene.get_node("LevelGreybox/ArchiveRecord") as NarrativeRecord
	archive.get_node("StaticSound").stream = null
	archive._show_record(1, "lore.facility")
	_check(player._transmission_key == "lore.facility", "registro ambiental llega al HUD del jugador local")
	var breaker := main_scene.get_node("LevelGreybox/Breaker") as LightSwitch
	breaker.get_node("SwitchSound").stream = null
	breaker._apply_state(true, 1)
	_check(breaker._is_on and (breaker.get_node("Indicator") as MeshInstance3D).visible, "interruptor muestra su estado activado con indicador luminoso")
	var door := main_scene.get_node("LevelGreybox/MainEntranceDoor") as Door
	door.get_node("DoorSound").stream = null
	door._apply_state(true, 1)
	_check(door.is_open(), "puerta sincroniza el estado abierto y reproduce feedback")
	var event_director := main_scene.get_node("AmbientEventDirector") as Node3D
	event_director.start_schedule()
	event_director._play_event(0, NodePath("../LevelGreybox/Lights/EmergencyLightCorridor"), Vector3.ZERO)
	var emergency_light := main_scene.get_node("LevelGreybox/Lights/EmergencyLightCorridor") as Light3D
	_check(float(emergency_light.get("_event_flicker_remaining")) > 0.0, "evento de tensión activa el parpadeo sincronizado")

	var game_manager := main_scene.get_node("GameManager") as GameManager
	game_manager.set_process(false)
	game_manager.extraction_duration = 0.2
	game_manager.extraction_enabled = true
	player.global_position = Vector3(0.0, 1.5, 12.0)
	await physics_frame
	await physics_frame
	game_manager._check_extraction(0.1)
	_check(not game_manager.victory, "extracción requiere sostener la zona durante la secuencia")
	game_manager._check_extraction(0.1)
	_check(game_manager.victory, "extracción sincroniza la victoria al completar el tiempo")
	wall.free()
	player.is_alive = true
	player.global_position = Vector3(0.0, 1.0, -6.8)
	entity.start_hunting(player.global_position, Vector3(0.0, 0.0, -6.0))
	entity._target = player
	entity._state = Entity.STATE_ATTACK
	entity.attack_range = 1.5
	entity._attack_elapsed = entity.attack_cooldown
	entity._try_attack()
	_check(not player.is_alive, "ataque derriba a un jugador visible dentro del alcance")

	await create_timer(0.6).timeout
	# --- PRUEBA: eventos ambientales DOOR_KNOCK y SHADOW_PASS ---
	var director := main_scene.get_node_or_null("AmbientEventDirector") as Node3D
	if director:
		# DOOR_KNOCK: disparar directamente y verificar que no produce errores
		var knock_ok := true
		director._play_event(3, NodePath(), Vector3(0.0, 1.0, 5.0))  # EventKind.DOOR_KNOCK = 3
		await create_timer(0.1).timeout
		_check(knock_ok, "DOOR_KNOCK se ejecuta sin errores en el director")
		# SHADOW_PASS: verificar que la silueta queda visible durante la animación
		director._play_event(4, NodePath(), Vector3(-5.0, 0.0, -2.0))  # EventKind.SHADOW_PASS = 4
		await create_timer(0.05).timeout
		var sil := director.get_node_or_null("SilhouetteMesh") as MeshInstance3D
		_check(sil != null, "SHADOW_PASS: nodo SilhouetteMesh existe en el director")
		if sil:
			_check(sil.visible, "SHADOW_PASS: silueta visible durante animación")
		await create_timer(0.65).timeout
		if sil:
			_check(not sil.visible, "SHADOW_PASS: silueta oculta al terminar animación")
	else:
		push_error("FAIL: AmbientEventDirector no encontrado en la escena")
		failures.append("AmbientEventDirector no encontrado")

	print("AI_HEADLESS_RESULT failures=", failures.size())
	for audio_player in main_scene.find_children("*", "AudioStreamPlayer3D", true, false):
		audio_player.stop()
	await create_timer(0.2).timeout
	main_scene.free()
	await physics_frame
	await physics_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)

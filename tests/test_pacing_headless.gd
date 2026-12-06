extends SceneTree

const Phase := PacingDirector.Phase
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		failures += 1
		push_error("FAIL: " + description)

func _run() -> void:
	var main_scene := load("res://scenes/main.tscn")
	var main := main_scene.instantiate() as Node3D
	root.add_child(main)
	await process_frame
	await main.ready
	var manager := main.get_node("GameManager") as GameManager
	var director := main.get_node("PacingDirector") as PacingDirector
	var entity := main.get_node("Entity") as Entity
	var collision := entity.get_node("CollisionShape3D") as CollisionShape3D

	main._spawn_player(1)
	await process_frame
	manager.start_round()
	var player := main.get_node("Players/1") as CharacterBody3D
	for audio in main.find_children("*", "", true, false):
		if audio is AudioStreamPlayer or audio is AudioStreamPlayer3D:
			audio.stream = null
	await create_timer(0.15).timeout
	_check(director.phase == Phase.DORMANT and not entity.visible and collision.disabled and not entity.is_physics_processing(),
		"La Entidad empieza oculta, sin colisión y con navegación pausada")
	_check(director._waiting_for_entry and director._dormant_lock == 20.0, "el tiempo de gracia espera a que alguien entre")

	player.global_position = Vector3(0, 0.1, 3)
	await create_timer(0.1).timeout
	_check(not director._waiting_for_entry and director._dormant_lock > 19.0, "cruzar la entrada activa la gracia de 20 s")
	var door := main.get_node("LevelGreybox/MainEntranceDoor") as Door
	door.request_interact(1)
	_check(door.is_open() and director.noise_heat == 0.0, "una puerta se puede abrir durante la gracia sin generar calor")

	director._dormant_lock = 0.0
	director._calm_elapsed = PacingDirector.SOLO_CALM_LIMIT
	player.global_position = Vector3(0, 0.1, 12)
	await create_timer(0.1).timeout
	_check(director.phase == Phase.STALKING and entity.visible and not entity.is_physics_processing(),
		"el límite de calma dispara acecho estacionario")
	_check(entity.global_position.distance_to(player.global_position) >= 12.0 and director._phase_duration >= 8.0
		and director._phase_duration <= 12.0, "el acecho respeta distancia y duración")
	player.head.look_at(entity.global_position + Vector3.UP * 1.65)
	await create_timer(2.15).timeout
	_check(director.phase == Phase.COOLDOWN, "mirar fijamente provoca retirada")
	player.rotation.y += PI
	await create_timer(0.3).timeout
	_check(director.phase == Phase.DORMANT and not entity.visible and collision.disabled
		and director._dormant_lock >= 34.8 and director._dormant_lock <= 45.0,
		"perderla de vista tras la retirada inicia el respiro solo")

	var breakers := get_nodes_in_group("breakers")
	(breakers[0] as LightSwitch)._apply_state.rpc(true, 1)
	await process_frame
	_check(director._pending_milestone == 0, "el primer interruptor no provoca cacería")
	(breakers[1] as LightSwitch)._apply_state.rpc(true, 1)
	await create_timer(0.1).timeout
	_check(director.phase == Phase.DORMANT and director._pending_milestone == 2, "el segundo interruptor respeta el respiro")
	director._dormant_lock = 0.0
	await create_timer(0.1).timeout
	_check(director.phase == Phase.HUNTING and entity.visible and not collision.disabled and director._phase_duration == 22.0,
		"el segundo interruptor inicia cacería media solo")
	(breakers[2] as LightSwitch)._apply_state.rpc(true, 1)
	await create_timer(0.1).timeout
	_check(manager.extraction_enabled and director._phase_duration == 25.0, "el tercer interruptor eleva la alerta sin cortar la extracción")
	entity._set_state(Entity.STATE_SEARCH)
	entity._search_elapsed = entity.search_duration
	player.global_position = Vector3(12, 0.1, 17)
	await create_timer(0.1).timeout
	_check(director.phase != Phase.HUNTING, "agotar la búsqueda termina la cacería")

	manager._trigger_defeat()
	(main.get_node("UI/GameOverOverlay/RestartButton") as Button).pressed.emit()
	_check(director.phase == Phase.DORMANT and director._waiting_for_entry and director.player_count == 1
		and director.noise_heat == 0.0 and manager.breakers_activated == 0, "Reintentar reinicia misión y ritmo")
	player.global_position = Vector3(0, 0.1, 3)
	await create_timer(0.1).timeout
	director._dormant_lock = 0.0
	door.request_interact(1)
	_check(director.noise_heat > 0.0, "una interacción validada con la puerta aporta calor")
	var noise_system := root.get_node("NoiseSystem")
	noise_system.noise_emitted.emit(player.global_position, 4.4, 0.42, 1)
	_check(director.noise_heat < 1.0, "el ruido al caminar no añade calor")
	for _event in range(8):
		noise_system.noise_emitted.emit(player.global_position, 10.0, 1.0, 1)
	await create_timer(0.1).timeout
	_check(director.phase == Phase.HUNTING and director.noise_heat == 0.0
		and entity._last_known_position.distance_to(player.global_position) < 0.2, "el ruido acumulado inicia cacería hacia el último evento")

	manager.reset_game()
	player.global_position = Vector3(0, 0.1, 3)
	await create_timer(0.1).timeout
	director._dormant_lock = 0.0
	director._calm_elapsed = PacingDirector.SOLO_CALM_LIMIT
	player.global_position = Vector3(0, 0.1, 12)
	await create_timer(0.1).timeout
	player.set_physics_process(false)
	player._is_sprinting = true
	var toward := entity.global_position - player.global_position
	toward.y = 0.0
	player.global_position += toward.normalized() * 1.0
	await create_timer(0.1).timeout
	_check(director.phase == Phase.HUNTING, "correr hacia la Entidad escala el acecho a cacería")

	director._phase_elapsed = director._phase_duration
	await create_timer(0.1).timeout
	_check(director.phase == Phase.HUNTING and entity.has_visible_target(), "la visión directa prolonga una cacería vencida")
	player.global_position = Vector3(0, 0.1, -6)
	await create_timer(0.1).timeout
	_check(director.phase != Phase.HUNTING, "perder la visión directa acaba la prórroga")

	print("PACING_HEADLESS_RESULT failures=", failures)
	main.cleanup_session()
	await AudioDirector.wait_for_playback_release(self)
	main.free()
	await physics_frame
	quit(0 if failures == 0 else 1)

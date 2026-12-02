extends SceneTree

const SCENE := "res://scenes/vertical_slice/slice_01.tscn"
var failures := 0
var events: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, text: String) -> void:
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", text)

func _sweep(main: Node3D, source: Vector3, target: Vector3, height := 2.45) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.height = height
	capsule.radius = 0.45
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform.origin = source + Vector3.UP * (height * 0.5 + 0.025)
	query.motion = target - source
	query.collision_mask = 1
	query.exclude = [main.get_node("Entity").get_rid()]
	var space := main.get_world_3d().direct_space_state
	return space.intersect_shape(query).is_empty() and is_equal_approx(space.cast_motion(query)[0], 1.0)

func _tick() -> void:
	await physics_frame
	await process_frame
	await physics_frame

func _use(player: CharacterBody3D, terminal: Interactable) -> void:
	player.position = terminal.position + Vector3(0, -0.9, 0.85)
	terminal.request_interact(1)
	await _tick()

func _traverse(relay: Entity, source: Vector3, target: Vector3) -> bool:
	relay.start_stalking(source)
	relay.start_retreat(target)
	var timeout := Time.get_ticks_msec() + 7500
	while relay.position.distance_to(target) > 0.65 and Time.get_ticks_msec() < timeout:
		await physics_frame
	return relay.position.distance_to(target) <= 0.65

func _listen(audio: AudioDirector, gain: float) -> void:
	var deadline := Time.get_ticks_msec() + 3800
	while absf(audio.context_db - gain) > 0.28 and Time.get_ticks_msec() < deadline:
		await process_frame

func _run() -> void:
	Engine.max_fps = 120
	TranslationServer.set_locale("es")
	var service := root.get_node("SliceCampaign")
	var full := root.get_node("Campaign")
	_check(service.saves.directory != full.saves.directory, "perfil independiente del juego de tres objetivos")
	change_scene_to_file(SCENE)
	await scene_changed
	service.new_campaign()
	await service.chapter_started
	var main := current_scene as Node3D
	var level := main.get_node("LevelGreybox")
	var player := main.get_node("Players/1") as CharacterBody3D
	var mission := main.get_node("GameManager") as GameManager
	var relay := main.get_node("Entity") as Entity
	var director := main.get_node("PacingDirector") as PacingDirector
	var audio := main.get_node("AudioDirector") as AudioDirector
	var gate := level.get_node("SliceGate") as Door
	var entrance := level.get_node("MainEntranceDoor") as Door
	var door := level.get_node("GeneratorDoor") as Door
	var b01 := level.get_node("BreakerHallway") as LightSwitch
	var b02 := level.get_node("Breaker") as LightSwitch
	mission.power_updated.connect(func(event: Dictionary) -> void: events.append(event))
	_check(mission.max_breakers == 2 and not level.has_node("BreakerOffice") and main.multiplayer.multiplayer_peer is OfflineMultiplayerPeer,
		"solo B-01 y B-02 en la Vertical Slice y peer local")
	_check(player.objective_label.text.contains("0/2"), "HUD de dos objetivos")
	var capsule := relay.get_node("CollisionShape3D").shape as CapsuleShape3D
	_check(is_equal_approx(capsule.height, 2.45) and is_equal_approx(capsule.radius, 0.45), "proxy de 2,45 m × Ø0,90 m")
	await _tick()
	for step in 12:
		await physics_frame
	_check(audio._dispatch_player.playing, "voz de apertura empieza tras preparar el mezclador")
	var nav := relay.navigation_agent.get_navigation_map()
	var target := Vector3(14.1, 0, -11.7)
	var corridor := NavigationServer3D.map_get_path(nav, Vector3(0, 0, -5), Vector3(8, 0, -11.7), true, 1)
	print("NAV locked corridor=", corridor)
	_check(not corridor.is_empty() and corridor[-1].distance_to(Vector3(8, 0, -11.7)) < 0.2,
		"NavigationServer conecta el codo con el acceso este")
	var path := NavigationServer3D.map_get_path(nav, Vector3(0, 0, -5), target, true, 1)
	_check(path.is_empty() or path[-1].distance_to(target) > 0.5,
		"la búsqueda no declara alcanzable la salida cerrada")
	_check(not _sweep(main, Vector3(8, 0, -11.7), Vector3(10, 0, -11.7)), "Z5 bloquea físicamente con compuerta cerrada")
	gate._apply_state(true, 0)
	_check(not gate.is_open(), "la IA no puede abrir la salida antes de la restauración")
	await _use(player, b02)
	_check(not b02.staged and not b02._is_on and events.is_empty(), "B-02 no se puede preparar sin B-01")
	await _use(player, b01)
	await _use(player, b01)
	_check(mission.breakers_activated == 1 and events.size() == 1 and not gate.is_open(),
		"B-01 enclava el circuito sin anticipar la extracción")
	await _use(player, b02)
	_check(b02.staged and not b02._is_on and events.size() == 1, "primera acción de B-02 prepara el retorno")
	await _use(player, b02)
	_check(b02._is_on and mission.extraction_enabled and gate.is_open() and events.size() == 2
		and director._pending_milestone == 2 and director._milestone_position == b02.global_position
		and events.back().anchor_id == "b02" and events.back().ambient_state == "signal_restored" and audio.resonance_remaining > 0,
		"confirmación de B-02 restaura señal y encola una solicitud sin omitir la gracia")
	var resonance_time: float = audio.resonance_remaining
	main._on_power_updated(events.back())
	var stale: Dictionary = events.back().duplicate()
	stale.session_epoch += 1
	stale.power_revision += 1
	main._on_power_updated(stale)
	await _use(player, b02)
	_check(audio.resonance_remaining < resonance_time and events.size() == 2, "repeticiones y épocas obsoletas no disparan Resonancia")
	var voice := main.voice_for("return_voice") as AudioStream
	var playback_deadline := Time.get_ticks_msec() + 1200
	while audio._dispatch_player.stream != voice and Time.get_ticks_msec() < playback_deadline:
		await process_frame
	_check(audio._dispatch_player.stream == voice and mission._powerup_player.playing,
		"la locución usa Dispatch y el encendido conserva un único emisor")
	await create_timer(0.72).timeout
	entrance.sync_initial_state(true)
	door.sync_initial_state(true)
	await _tick()
	path = NavigationServer3D.map_get_path(nav, Vector3(0, 0, -5), target, true, 1)
	print("NAV path=", path)
	_check(not path.is_empty() and path[-1].distance_to(target) < 0.2,
		"el enlace nav conecta Z5 al abrirse la hoja")
	_check(_sweep(main, Vector3(0, 0, 6), Vector3(0, 0, 4))
		and _sweep(main, Vector3(4.8, 0, -12), Vector3(5.16, 0, -14.3))
		and _sweep(main, Vector3(8, 0, -11.7), Vector3(10, 0, -11.7)), "accesos abiertos aceptan cápsula y giros oblicuos")
	_check(not _sweep(main, Vector3(8, 0, -11.7), Vector3(10, 0, -11.7), 2.90)
		and not _sweep(main, Vector3(0, 0, -6), Vector3(1.5, 0, -6)), "límite vertical y muro lateral bloquean Jolt")
	director.set_physics_process(false)
	var start := Vector3(0, 0.02, -5)
	var exit := Vector3(14.1, 0.02, -11.7)
	_check(await _traverse(relay, start, exit), "The Relay real gira y cruza Z5 hacia la extracción")
	_check(await _traverse(relay, Vector3(14.1, 0.02, -11.7), start), "The Relay regresa por el mismo enlace en sentido contrario")
	gate.unlocked = false
	gate.sync_initial_state(false)
	await _tick()
	relay.start_stalking(Vector3(8.0, 0.02, -11.7))
	relay.start_retreat(exit)
	var retry_deadline := Time.get_ticks_msec() + 6000
	while not relay.retreat_route_failed() and Time.get_ticks_msec() < retry_deadline:
		await physics_frame
	_check(relay.retreat_route_failed(), "una retirada sin ruta agota la recuperación en lugar de cruzar la hoja")
	gate.unlocked = true
	gate.sync_initial_state(true)
	relay.enter_dormant()
	director.set_physics_process(true)
	player.position = Vector3(11.8, 0.1, -11.7)
	await _tick()
	var saved := service.saves.inspect() as Dictionary
	_check(saved.error == OK and saved.data.checkpoint == "powered" and saved.data.power_revision == 2,
		"el checkpoint guarda ambos circuitos y revisión")
	var previous: WeakRef = weakref(main)
	player.set_alive(false)
	await _tick()
	main.get_node("UI/GameOverOverlay/RestartButton").pressed.emit()
	await service.chapter_started
	main = current_scene as Node3D
	mission = main.get_node("GameManager")
	player = main.get_node("Players/1")
	audio = main.get_node("AudioDirector")
	relay = main.get_node("Entity")
	director = main.get_node("PacingDirector")
	_check(previous.get_ref() == null and mission.revision == 2 and mission.extraction_enabled
		and main.get_node("LevelGreybox/SliceGate").is_open()
		and audio.resonance_remaining == 0.0 and not audio._dispatch_player.playing and director._pending_milestone == 0 and not director._waiting_for_entry,
		"reintento descarga la escena y restaura la compuerta sin efectos históricos")

	player.position = Vector3(0, 0.03, 10)
	player.head.look_at(Vector3(4, 1.65, 11))
	relay.start_hunting(player.position, Vector3(4, 0.02, 11))
	relay.set_physics_process(false)
	relay._set_state(Entity.STATE_CHASE)
	await _listen(audio, -12.0)
	_check(audio.context_db < -11.7 and audio._radio_player.playing and audio._radio_player.volume_db > -16.0,
		"la persecución observable atenúa decoración y conserva radio esencial")
	relay.enter_dormant()
	await _listen(audio, 0.0)
	_check(absf(audio.context_db) < 0.28, "la mezcla vuelve a exploración al retirarse The Relay")
	main.prepare_campaign_unload()
	await AudioDirector.wait_for_playback_release(self)
	_check(not audio.is_session_audio_active() and is_zero_approx(audio.context_db)
		and is_zero_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambient_Layer"))),
		"la descarga cancela Resonancia y recupera la mezcla")
	var complete := (load("res://scenes/campaign/chapter_one.tscn") as PackedScene).instantiate()
	_check(complete.get_node("GameManager").max_breakers == 3 and complete.get_node("LevelGreybox").has_node("BreakerOffice"),
		"el capítulo original conserva su configuración de tres interruptores")
	complete.free()
	print("BD043_CONTRACT_RESULT failures=", failures)
	quit(1 if failures else 0)

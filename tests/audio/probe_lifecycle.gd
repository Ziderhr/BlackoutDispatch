extends SceneTree

var main: Node3D
var audio: AudioDirector
var ambient: Node3D
var relay: Entity
var failures := 0
var ambient_capture: AudioEffectCapture
var voice_capture: AudioEffectCapture

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		failures += 1
		push_error("FAIL: " + description)

func _relay_is_silent() -> bool:
	for player in relay.get_node("RelayAudio").get_children():
		if player.playing:
			return false
	return true

func _tap(bus: StringName) -> AudioEffectCapture:
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 2.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), capture)
	return capture

func _peak(capture: AudioEffectCapture) -> float:
	var peak := 0.0
	for frame in capture.get_buffer(capture.get_frames_available()):
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	return linear_to_db(peak)

func _check_radio() -> void:
	var radio := audio._radio_player
	var ambience := audio._amb_player
	var cam := (main.get_node("Players/1") as CharacterBody3D).camera as Camera3D
	var listener_pos := cam.global_position
	await create_timer(0.55).timeout
	var calm_voice_peak := _peak(voice_capture)
	var calm_ambient_peak := _peak(ambient_capture)
	print("RADIO calm voice_peak=", calm_voice_peak, " ambient_peak=", calm_ambient_peak)
	_check(calm_voice_peak < -75.0 and calm_ambient_peak > -55.0, "los buses aislados confirman ambiente audible y Voice en silencio")
	_check(radio.playing and ambience.playing and radio.volume_db <= -79.0,
		"en calma hay un transporte de radio inaudible y un bucle de ambiente")
	var position_before := radio.get_playback_position()
	relay.start_stalking(listener_pos + Vector3(0, -1.2, -4))
	await create_timer(0.6).timeout
	var near_voice_peak := _peak(voice_capture)
	print("RADIO nearby voice_peak=", near_voice_peak)
	_check(near_voice_peak > calm_voice_peak + 25.0, "Voice recibe la capa al acercarse The Relay")
	_check(radio.volume_db > -10.0 and radio.get_playback_position() > position_before + 0.4,
		"la cercanía hace audible la radio sin reiniciar el bucle")
	var near_db := radio.volume_db
	relay.global_position.z -= 11.0
	await create_timer(0.5).timeout
	_check(radio.volume_db < near_db - 4.0 and radio.volume_db > -35.0, "la transición de distancia tiene un nivel intermedio")
	position_before = radio.get_playback_position()
	relay.enter_dormant()
	await create_timer(1.4).timeout
	_check(radio.get_playback_position() > position_before + 1.1 and radio.volume_db <= -79.0,
		"la vuelta a la calma reduce la ganancia y conserva el transporte")
	_check(audio.get_children().filter(func(node: Node) -> bool: return node is AudioStreamPlayer).size() == 3,
		"hay un emisor por ambiente, radio y Dispatch")

func _check_alert_and_steps() -> void:
	relay.start_hunting(Vector3.ZERO, Vector3(0, 0, 8))
	relay.set_process(false)
	relay.set_physics_process(false)
	relay._set_state(Entity.STATE_CHASE)
	relay._set_state(Entity.STATE_SEARCH)
	await create_timer(0.10).timeout
	_check(relay._alert_audio.playing, "una alerta dentro de los primeros 100 ms sobrevive a un cambio inmediato a SEARCH")
	relay._set_state(Entity.STATE_CHASE)
	await create_timer(0.08).timeout
	_check(relay._alert_audio.playing and relay._alert_audio.get_playback_position() < 0.15,
		"un nuevo contacto visual vuelve a disparar la alerta")
	var alert_position := relay._alert_audio.get_playback_position()
	relay._set_state(Entity.STATE_ATTACK)
	relay._set_state(Entity.STATE_CHASE)
	await create_timer(0.12).timeout
	_check(relay._alert_audio.get_playback_position() > alert_position + 0.07, "CHASE/ATTACK comparten la misma alerta")

	var rng_state := relay._rng.state
	for pursuing in [false, true]:
		for cadence in [[60, 1], [120, 4], [144, 6]]:
			var render_hz: int = cadence[0]
			var update_every: int = cadence[1]
			relay.start_stalking(Vector3(0, 0, 8))
			if pursuing:
				relay._state = Entity.STATE_CHASE
			var steps := 0
			var previous_cooldown := 0.0
			for frame in range(render_hz * 2):
				if frame % update_every == 0:
					relay.global_position.x += 3.0 * update_every / render_hz
				relay._update_relay_audio(1.0 / render_hz)
				if relay._step_cooldown > previous_cooldown:
					steps += 1
				previous_cooldown = relay._step_cooldown
			var expected_steps := 5 if pursuing else 4
			var expected_remainder := 0.4 if pursuing else 0.2
			_check(steps == expected_steps and absf(relay._step_dist_accum - expected_remainder) < 0.02,
				"%d FPS / réplica cada %d fotogramas: %d pasos en seis metros" % [render_hz, update_every, expected_steps])
			relay.global_position.x += 20
			relay._update_relay_audio(1.0 / render_hz)
			_check(relay._step_dist_accum == 0.0, "un salto de posición no añade pasos")
	_check(relay._rng.state == rng_state, "las variantes y el tono de los pasos no avanzan el RNG de IA")
	relay.set_process(true)
	relay.enter_dormant()

func _check_door_aperture() -> void:
	for name in ["MainEntranceDoor", "GeneratorDoor"]:
		var door := main.get_node("LevelGreybox/" + name) as Door
		var collision := door.get_node("Collision") as CollisionShape3D
		door._apply_state(true, 1)
		await create_timer(0.12).timeout
		_check(not collision.disabled and absf(door._hinge.rotation.y) < Door.PASSABLE_ANGLE,
			"%s bloquea mientras la apertura sigue estrecha" % name)
		door._apply_state(false, 1)
		await create_timer(0.12).timeout
		_check(not collision.disabled, "%s invierte un giro parcial sin liberar el paso" % name)
		door._apply_state(true, 1)
		await create_timer(door.open_tween_time + 0.08).timeout
		_check(collision.disabled, "%s libera el paso al superar el ángulo" % name)
		door._apply_state(false, 1)
		await create_timer(0.12).timeout
		_check(collision.disabled and absf(door._hinge.rotation.y) > Door.PASSABLE_ANGLE,
			"%s sigue transitable al iniciar el cierre" % name)
		await create_timer(door.close_tween_time).timeout
		_check(not collision.disabled, "%s bloquea al cerrar" % name)
		door.sync_initial_state(true)
		await process_frame
		await physics_frame
		_check(collision.disabled and not door._door_sound.playing and not door._close_sound.playing,
			"%s aplica la instantánea tardía sin animación ni sonido" % name)
		door.sync_initial_state(false)

func _check_reset() -> void:
	var game := main.get_node("GameManager") as GameManager
	var player := main.get_node("Players/1")
	var door := main.get_node("LevelGreybox/MainEntranceDoor") as Door
	var switch := main.get_node("LevelGreybox/Breaker") as LightSwitch
	var record := main.get_node("LevelGreybox/ArchiveRecord") as NarrativeRecord
	_check(ambient._event_timer.time_left >= 0.0 and ambient._event_timer.time_left <= ambient.maximum_interval,
		"el temporizador ambiental conserva su ventana")
	ambient._play_event(2, NodePath(), Vector3(0, 1, 8))
	_check(ambient._audio.bus == &"Voice" and ambient._audio.stream.resource_path.ends_with("/radio_static.wav"),
		"la estática de evento pertenece a Voice y usa su muestra independiente")
	voice_capture.clear_buffer()
	await create_timer(0.21).timeout
	var event_peak := _peak(voice_capture)
	print("RADIO ambient_event voice_peak=", event_peak)
	_check(event_peak > -65.0 and audio._radio_player.volume_db <= -79.0,
		"un evento esporádico aún llega a Voice mientras la radio de proximidad está en silencio")
	ambient._play_event(3, NodePath(), Vector3(0, 1, 8))
	door._apply_state(true, 1)
	switch._apply_state(true, 1)
	record._show_record(1, record.message_key)
	player.play_extraction_success()
	for breaker in game._breakers:
		breaker._apply_state(true, 1)
	audio.play_dispatch_voice(preload("res://assets/audio/radio_static.wav"))
	await create_timer(0.16).timeout
	var active := [
		not ambient._knock_timer.is_stopped(), audio._dispatch_duck_weight > 0.0,
		audio._dispatch_player.playing, door._door_sound.playing, switch._switch_sound.playing,
		record._static_sound.playing, player.extraction_signal.playing, game._powerup_player.playing
	]
	_check(not active.has(false), "la preparación dejó capas y transitorios activos %s" % [active])
	game.reset_game()
	_check(not audio._amb_player.playing and not audio._radio_player.playing and not audio._dispatch_player.playing
		and not ambient._audio.playing and ambient._knock_timer.is_stopped() and _relay_is_silent(),
		"Reintentar corta bucles, segundo golpe, Dispatch y The Relay")
	_check(not door._door_sound.playing and not switch._switch_sound.playing and not record._static_sound.playing
		and not player.extraction_signal.playing and not game._powerup_player.playing,
		"Reintentar corta puerta, interruptor, registro, baliza y encendido")
	_check(audio._dispatch_duck_weight == 0.0 and audio._chase_duck_weight == 0.0
		and is_zero_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Radio_Static"))),
		"Reintentar restaura el ducking")
	await create_timer(0.18).timeout
	_check(audio._amb_player.playing and audio._radio_player.playing and audio._radio_player.volume_db <= -79.0
		and audio._amb_player.get_playback_position() < 0.35
		and ambient._event_timer.time_left >= ambient.minimum_interval - 0.5,
		"la ronda nueva arranca una vez con ganancia y calendario nuevos")
	main.get_node("UI/PauseMenu").main_menu_btn.pressed.emit()
	_check(not audio.is_session_audio_active() and not audio._amb_player.playing
		and not audio._radio_player.playing and not ambient._schedule_active and _relay_is_silent(),
		"el menú corta audio sin arrancar otra ronda")

func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate() as Node3D
	root.add_child(main)
	audio = main.get_node("AudioDirector") as AudioDirector
	ambient = main.get_node("AmbientEventDirector")
	relay = main.get_node("Entity") as Entity
	ambient_capture = _tap(&"Ambient")
	voice_capture = _tap(&"Voice")
	main.client_connection_timeout = 0.50
	main.start_client("127.0.0.1", 1)
	await create_timer(0.22).timeout
	_check(main._client_connecting and not audio.is_session_audio_active() and not audio._amb_player.playing
		and not audio._radio_player.playing and not ambient._schedule_active, "conexión pendiente por ENet sin ambiente ni radio")
	main.cancel_client_connection()
	main.start_single_player()
	await _check_radio()
	await _check_alert_and_steps()
	await _check_door_aperture()
	await _check_reset()
	await AudioDirector.wait_for_playback_release(self)
	print("LIFECYCLE_RESULT failures=", failures)
	quit(0 if failures == 0 else 1)

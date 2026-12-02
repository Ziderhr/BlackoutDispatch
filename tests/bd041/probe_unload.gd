extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", message)

func _await_playback(main: Node) -> void:
	var audio := main.get_node("AudioDirector") as AudioDirector
	var relay := main.get_node("Entity") as Entity
	var player := main.get_node("Players/1") as CharacterBody3D
	relay.start_hunting(player.position, Vector3(3, 0, 9))
	relay.set_physics_process(false)
	relay._set_state(Entity.STATE_CHASE)
	audio.play_dispatch_voice(load("res://assets/audio/radio_static.wav"))
	var events := main.get_node("AmbientEventDirector")
	events._play_event(3, NodePath(), Vector3(0, 1, 9))
	var door := main.get_node("LevelGreybox/MainEntranceDoor") as Door
	door._apply_state(true, 1)
	await create_timer(0.30).timeout
	_check(audio._amb_player.playing and audio._dispatch_player.playing and events._audio.playing
		and relay.get_node("RelayAudio/HumPlayer3D").playing and door.get_node("DoorSound").playing,
		"ambiente, Dispatch, Relay, golpe y puerta están activos antes de descargar")
	_check(not events._knock_timer.is_stopped(), "el segundo golpe aún está programado")

func _run() -> void:
	Engine.max_fps = 60
	var campaign := root.get_node("Campaign")
	change_scene_to_file("res://scenes/campaign/chapter_one.tscn")
	await scene_changed
	campaign.new_campaign()
	await campaign.chapter_started
	await _await_playback(current_scene)
	var previous: WeakRef = weakref(current_scene)
	var ambient: WeakRef = weakref(current_scene.get_node("AmbientEventDirector"))
	var audio: WeakRef = weakref(current_scene.get_node("AudioDirector"))
	var agent: WeakRef = weakref(current_scene.get_node("Entity/NavigationAgent3D"))
	var prior_generation: int = campaign.saves.inspect().generation
	# This deliberately skips Main.cleanup_session(), as in INC-08.
	unload_current_scene()
	await process_frame
	await AudioDirector.wait_for_playback_release(self)
	_check(previous.get_ref() == null and ambient.get_ref() == null and audio.get_ref() == null and agent.get_ref() == null,
		"la descarga directa libera escena, calendario, audio y agente")
	_check(campaign._world == null and campaign._snapshot.is_empty(), "la campaña suelta referencias al mundo destruido")
	for bus in ["Ambient_Layer", "Radio_Static"]:
		_check(is_zero_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))), "el bus " + bus + " recupera 0 dB")
	_check(campaign.saves.inspect().generation == prior_generation, "la descarga no altera el progreso persistido")
	campaign.resume()
	await campaign.chapter_started
	_check(current_scene.has_node("Players/1") and not current_scene.get_node("Entity").visible,
		"Continuar crea un mundo limpio a partir del archivo")
	await _await_playback(current_scene)
	previous = weakref(current_scene)
	campaign.retry_checkpoint()
	await campaign.chapter_started
	_check(previous.get_ref() == null and not current_scene.get_node("AudioDirector")._dispatch_player.playing,
		"la recarga preparada libera el mundo y no arrastra Dispatch")
	await _await_playback(current_scene)
	current_scene.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	_check(current_scene.get_node("Players").get_child_count() == 0
		and not current_scene.get_node("AudioDirector").is_session_audio_active(), "el cierre de ventana detiene la campaña antes de salir")
	print("BD041_UNLOAD_RESULT failures=", failures)
	if failures:
		quit(1)

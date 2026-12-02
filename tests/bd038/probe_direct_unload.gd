extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
	print("PASS: " if condition else "FAIL: ", description)

func _run() -> void:
	var world := load("res://scenes/experiments/bd035.tscn").instantiate() as Node3D
	root.add_child(world)
	world.start_single_player()
	var audio := world.get_node("AudioDirector") as AudioDirector
	var relay := world.get_node("Entity") as Entity
	var ambient := world.get_node("AmbientEventDirector") as Node3D
	var bus := AudioServer.get_bus_index("Ambient_Layer")

	relay.start_hunting(Vector3(0, 0, 9), Vector3(3, 0, 9))
	relay.set_physics_process(false)
	relay._set_state(Entity.STATE_CHASE)
	audio.play_dispatch_voice(load("res://assets/audio/radio_static.wav"))
	await create_timer(0.32).timeout
	ambient._play_event(1, NodePath(), Vector3(0, 1, 9))
	_check(audio._amb_player.playing and audio._dispatch_player.playing and ambient._audio.playing
		and AudioServer.get_bus_volume_db(bus) < -1.0, "ambiente, Dispatch, transitorio y duck activos")
	var relay_ref: WeakRef = weakref(relay)
	var events_ref: WeakRef = weakref(ambient)
	var audio_ref: WeakRef = weakref(audio)

	world.queue_free()
	await process_frame
	await AudioDirector.wait_for_playback_release(self)
	_check(relay_ref.get_ref() == null and events_ref.get_ref() == null and audio_ref.get_ref() == null,
		"actores, calendario y mezclador de sesión destruidos")
	_check(is_zero_approx(AudioServer.get_bus_volume_db(bus)), "el bus decorativo vuelve a 0 dB")
	print("DIRECT_UNLOAD_RESULT failures=", failures)
	quit(1 if failures else 0)
